-- Notifications for shared activity (FR-50, TD-06). A notice holds no name, amount or note: only who to tell and
-- which account or group, under a random ID. A blocked person's actions send nothing (FR-28).

alter table ledger.device_session add column push_token text check (char_length(push_token) between 1 and 4096);

create table ledger.notice (
  notice_id uuid primary key default gen_random_uuid(),
  person_id uuid not null references ledger.app_user,
  scope_id uuid not null references ledger.scope,
  created_at timestamptz not null default now(),
  sent_at timestamptz
);
create unique index notice_waiting on ledger.notice (person_id, scope_id) where sent_at is null; -- One at a time.
alter table ledger.notice enable row level security;
create policy fn_read on ledger.notice for select to ledger_fn using (true);
create policy fn_change on ledger.notice for update to ledger_fn using (true) with check (true);
grant select, update on ledger.notice to ledger_fn;

create function private.notify(recipient uuid, actor uuid, scope uuid) returns void language plpgsql set search_path = '' as $$
begin
  if recipient is null or recipient is not distinct from actor then return; end if;
  if not exists (select 1 from ledger.device_session d where d.person_id = recipient and d.push_token is not null and d.revoked_at is null) then return; end if;
  if exists (select 1 from ledger.block b where b.active and b.blocker_id = recipient and b.blocked_id = actor) then return; end if;
  insert into ledger.notice (person_id, scope_id) values (recipient, scope) on conflict (person_id, scope_id) where sent_at is null do nothing;
end $$;
revoke execute on function private.notify(uuid, uuid, uuid) from public;

-- Shared accounts: a new or countered entry, a decision on one, and someone using an invitation.
create function private.notice_mutual() returns trigger language plpgsql security definer set search_path = '' as $$
declare actor ledger.participant; other record; scope uuid;
begin
  if tg_table_name = 'mutual_entry_version' then
    select * into actor from ledger.participant p where p.participant_id = new.proposed_by;
    scope := actor.scope_id;
  else
    if new.action = 'counter' then return new; end if; -- Its new version already told them.
    select * into actor from ledger.participant p where p.participant_id = new.participant_id;
    scope := actor.scope_id;
  end if;
  for other in select p.person_id from ledger.participant p where p.scope_id = scope and p.state = 'active' loop
    perform private.notify(other.person_id, actor.person_id, scope);
  end loop;
  return new;
end $$;
create function private.notice_invitation() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.notify((select p.person_id from ledger.participant p where p.participant_id = new.created_by), new.redeemed_by, new.scope_id);
  return new;
end $$;

-- Shared groups: every change is already written to the history, so it is the one place to look.
create function private.notice_group() returns trigger language plpgsql security definer set search_path = '' as $$
declare actor uuid; who record;
begin
  select m.person_id into actor from ledger.member m where m.member_id = new.member_id;
  for who in
    select distinct m.person_id from ledger.member m where m.scope_id = new.scope_id and m.state in ('active', 'former') and m.person_id is not null and (
      (new.action = 'redeem' and m.role in ('owner', 'admin') and m.state = 'active')
      or (new.action in ('join', 'remove', 'make_admin', 'make_member', 'make_owner') and m.member_id = new.subject)
      or (new.action in ('expense', 'correct', 'void', 'dispute', 'withdraw_dispute') and exists (select 1 from ledger.expense e
        join ledger.expense_version v on v.expense_id = e.expense_id and v.version_no = e.version_no
        where e.expense_id = new.subject and (v.payer = m.member_id or e.created_by = m.member_id
          or (new.action not in ('dispute', 'withdraw_dispute') and exists (select 1 from ledger.expense_share s
            where s.expense_id = e.expense_id and s.version_no = e.version_no and s.member_id = m.member_id)))))
      or exists (select 1 from ledger.settlement t where t.settlement_id = new.subject and m.member_id in (t.payer, t.receiver, t.recorded_by)))
  loop
    perform private.notify(who.person_id, actor, new.scope_id);
  end loop;
  return new;
end $$;
revoke execute on function private.notice_mutual(), private.notice_invitation(), private.notice_group() from public;

create trigger notice after insert on ledger.mutual_entry_version for each row execute function private.notice_mutual();
create trigger notice after insert on ledger.mutual_decision for each row execute function private.notice_mutual();
create trigger notice after update of redeemed_by on ledger.invitation
  for each row when (old.redeemed_by is null and new.redeemed_by is not null) execute function private.notice_invitation();
create trigger notice after insert on ledger.group_history for each row execute function private.notice_group();

-- This phone's address for notifications; null to stop them, as at sign-out.
create function api.set_push_token(p_token text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record;
begin
  me := private.enter(); -- Not enter_phone: the sign-in session itself is needed here.
  if me.refusal is not null then return me.refusal; end if;
  if me.person is null or not exists (select 1 from ledger.device_session d where d.session_id = me.session_id) then
    return private.refused('INVALID');
  end if;
  if p_token is not null and char_length(p_token) not between 1 and 4096 then return private.refused('INVALID'); end if;
  -- An address belongs to one phone: a new sign-in on it takes over from the old one.
  update ledger.device_session d set push_token = null where d.push_token = p_token and d.session_id <> me.session_id;
  update ledger.device_session d set push_token = p_token where d.session_id = me.session_id;
  return jsonb_build_object('status', 'applied');
end $$;

-- For the sender only: what is waiting, marked as taken. Anything older than a day is dropped.
create function api.take_notices() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare result jsonb;
begin
  with due as (select n.notice_id from ledger.notice n where n.sent_at is null order by n.created_at limit 100 for update skip locked),
  taken as (update ledger.notice n set sent_at = now() from due where n.notice_id = due.notice_id returning n.*)
  select coalesce(jsonb_agg(jsonb_build_object('id', t.notice_id, 'token', d.push_token)), '[]') into result
  from taken t join ledger.app_user u on u.person_id = t.person_id and u.state = 'active'
    join ledger.device_session d on d.person_id = t.person_id and d.push_token is not null and d.revoked_at is null
  where t.created_at > now() - interval '1 day';
  return result;
end $$;

create function api.drop_push_token(p_token text) returns void
language sql security definer set search_path = '' as $$
  update ledger.device_session d set push_token = null where d.push_token = p_token
$$;

revoke execute on function api.set_push_token(text), api.take_notices(), api.drop_push_token(text) from public;
grant execute on function api.set_push_token(text) to authenticated;
grant execute on function api.take_notices(), api.drop_push_token(text) to service_role;
grant usage on schema api to service_role;

grant create, usage on schema api to ledger_fn; -- Needed only to hand over ownership.
alter function api.set_push_token(text) owner to ledger_fn;
alter function api.take_notices() owner to ledger_fn;
alter function api.drop_push_token(text) owner to ledger_fn;
revoke create, usage on schema api from ledger_fn;
