-- Each kind of notification can be turned off (FR-51), and a tap can open what it is about.
-- A choice belongs to the phone. A notice still holds no name, amount or note: only a kind and random IDs.

alter table ledger.device_session add column muted text[] not null default '{}' check (muted <@ array['changes', 'disputes', 'payments']);
alter table ledger.notice add column topic text not null default 'changes' check (topic in ('changes', 'disputes', 'payments'));
drop index ledger.notice_waiting;
create unique index notice_waiting on ledger.notice (person_id, scope_id, topic) where sent_at is null; -- One of a kind at a time.

drop function private.notify(uuid, uuid, uuid);
create function private.notify(recipient uuid, actor uuid, scope uuid, about text) returns void language plpgsql set search_path = '' as $$
begin
  if recipient is null or recipient is not distinct from actor then return; end if;
  if not exists (select 1 from ledger.device_session d
    where d.person_id = recipient and d.push_token is not null and d.revoked_at is null and not about = any(d.muted)) then return; end if;
  if exists (select 1 from ledger.block b where b.active and b.blocker_id = recipient and b.blocked_id = actor) then return; end if;
  insert into ledger.notice (person_id, scope_id, topic) values (recipient, scope, about)
  on conflict (person_id, scope_id, topic) where sent_at is null do nothing;
end $$;
revoke execute on function private.notify(uuid, uuid, uuid, text) from public;

create or replace function private.notice_mutual() returns trigger language plpgsql security definer set search_path = '' as $$
declare actor ledger.participant; other record; about text := 'changes';
begin
  if tg_table_name = 'mutual_entry_version' then
    select * into actor from ledger.participant p where p.participant_id = new.proposed_by;
    if exists (select 1 from ledger.mutual_entry e where e.entry_id = new.entry_id and e.kind = 'returned') then about := 'payments'; end if;
  else
    if new.action = 'counter' then return new; end if; -- Its new version already told them.
    select * into actor from ledger.participant p where p.participant_id = new.participant_id;
    if new.action = 'dispute' then about := 'disputes';
    elsif exists (select 1 from ledger.mutual_entry e where e.entry_id = new.entry_id and e.kind = 'returned') then about := 'payments'; end if;
  end if;
  for other in select p.person_id from ledger.participant p where p.scope_id = actor.scope_id and p.state = 'active' loop
    perform private.notify(other.person_id, actor.person_id, actor.scope_id, about);
  end loop;
  return new;
end $$;

create or replace function private.notice_invitation() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.notify((select p.person_id from ledger.participant p where p.participant_id = new.created_by), new.redeemed_by, new.scope_id, 'changes');
  return new;
end $$;

create or replace function private.notice_group() returns trigger language plpgsql security definer set search_path = '' as $$
declare actor uuid; who record; about text;
begin
  select m.person_id into actor from ledger.member m where m.member_id = new.member_id;
  about := case
    when new.action like '%dispute%' then 'disputes'
    when exists (select 1 from ledger.settlement t where t.settlement_id = new.subject) then 'payments'
    else 'changes' end;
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
    perform private.notify(who.person_id, actor, new.scope_id, about);
  end loop;
  return new;
end $$;

-- This phone's choice of what not to be told.
create function api.set_muted(p_muted text[]) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record;
begin
  me := private.enter();
  if me.refusal is not null then return me.refusal; end if;
  if me.person is null or p_muted is null or not p_muted <@ array['changes', 'disputes', 'payments']
    or not exists (select 1 from ledger.device_session d where d.session_id = me.session_id) then
    return private.refused('INVALID');
  end if;
  update ledger.device_session d set muted = p_muted where d.session_id = me.session_id;
  return jsonb_build_object('status', 'applied');
end $$;

revoke execute on function api.set_muted(text[]) from public;
grant execute on function api.set_muted(text[]) to authenticated;

grant create, usage on schema api to ledger_fn; -- Needed only to hand over ownership.
alter function api.set_muted(text[]) owner to ledger_fn;

-- take_notices already belongs to ledger_fn, so it is replaced as that role.
set role ledger_fn;
create or replace function api.take_notices() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare result jsonb;
begin
  with due as (select n.notice_id from ledger.notice n where n.sent_at is null order by n.created_at limit 100 for update skip locked),
  taken as (update ledger.notice n set sent_at = now() from due where n.notice_id = due.notice_id returning n.*)
  select coalesce(jsonb_agg(jsonb_build_object('id', t.notice_id, 'token', d.push_token, 'scope', t.scope_id, 'kind', s.kind)), '[]') into result
  from taken t join ledger.app_user u on u.person_id = t.person_id and u.state = 'active'
    join ledger.scope s on s.scope_id = t.scope_id
    join ledger.device_session d on d.person_id = t.person_id and d.push_token is not null and d.revoked_at is null and not t.topic = any(d.muted)
  where t.created_at > now() - interval '1 day';
  return result;
end $$;
reset role;
revoke create, usage on schema api from ledger_fn;
