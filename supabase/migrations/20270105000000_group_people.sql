-- Groups with linked people: add one directly, keep the time on bills and payments, delete a group from your own list,
-- and tell the phone which linked person each member is. Applied as one transaction.

-- Kept beside the bill or payment, which stays as it was: a correction keeps the original time.
create table ledger.group_entry_time (
  record_id uuid primary key,
  happened_time text not null check (happened_time ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$')
);
-- A group a person removed from their own list. It comes back if anything happens in it afterwards.
create table ledger.group_hidden (
  scope_id uuid not null references ledger.grp,
  person_id uuid not null,
  at_version bigint not null,
  primary key (scope_id, person_id)
);
alter table ledger.group_entry_time enable row level security;
alter table ledger.group_hidden enable row level security;
create policy fn_read on ledger.group_entry_time for select to ledger_fn using (true);
create policy fn_add on ledger.group_entry_time for insert to ledger_fn with check (true);
create policy fn_read on ledger.group_hidden for select to ledger_fn using (true);
create policy fn_add on ledger.group_hidden for insert to ledger_fn with check (true);
create policy fn_change on ledger.group_hidden for update to ledger_fn using (true) with check (true);
grant select, insert on ledger.group_entry_time to ledger_fn;
grant select, insert, update on ledger.group_hidden to ledger_fn;

grant create on schema api, private to ledger_fn; -- Needed only for this hand-over.
grant usage on schema api to ledger_fn; -- To name the functions already there.
set role ledger_fn;

-- The earlier functions move aside unchanged, and only the new ones in front of them can call them.
alter function api.record_expense(uuid, uuid, uuid, uuid, text, date, text, uuid[]) set schema private;
alter function api.record_settlement(uuid, uuid, uuid, uuid, uuid, text, date, uuid) set schema private;
revoke execute on function private.record_expense(uuid, uuid, uuid, uuid, text, date, text, uuid[]),
  private.record_settlement(uuid, uuid, uuid, uuid, uuid, text, date, uuid) from authenticated;

create function api.record_expense(operation_id uuid, p_scope uuid, p_expense uuid, p_payer uuid, p_amount text, p_date date, p_description text, p_among uuid[], p_time text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare answer jsonb;
begin
  if p_time is not null and p_time !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then return private.refused('INVALID'); end if;
  answer := private.record_expense(operation_id, p_scope, p_expense, p_payer, p_amount, p_date, p_description, p_among);
  if p_time is not null and answer ->> 'status' = 'applied' then
    insert into ledger.group_entry_time (record_id, happened_time) values ((answer ->> 'expense_id')::uuid, p_time) on conflict do nothing;
  end if;
  return answer;
end $$;

create function api.record_settlement(operation_id uuid, p_scope uuid, p_settlement uuid, p_payer uuid, p_receiver uuid, p_amount text, p_date date, p_replaces uuid default null, p_time text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare answer jsonb;
begin
  if p_time is not null and p_time !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then return private.refused('INVALID'); end if;
  answer := private.record_settlement(operation_id, p_scope, p_settlement, p_payer, p_receiver, p_amount, p_date, p_replaces);
  if p_time is not null and answer ->> 'status' = 'applied' then
    insert into ledger.group_entry_time (record_id, happened_time) values ((answer ->> 'settlement_id')::uuid, p_time) on conflict do nothing;
  end if;
  return answer;
end $$;

-- Adds the person the caller is already linked with. Both agreed to that link, so no code is needed. A guest who is
-- this person becomes them, keeping their bills and payments.
create function api.add_linked_member(operation_id uuid, p_scope uuid, p_account uuid, p_guest uuid default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; print bytea := private.print(p_scope::text, p_account::text, p_guest::text); again jsonb; mine ledger.member; there ledger.member; other uuid; joined uuid;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null or p_account is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'add_linked_member', print);
  if again is not null then return again; end if;
  mine := private.lock_group(p_scope, me.person);
  if mine.member_id is null then return private.refused('NOT_FOUND'); end if;
  if not private.is_admin(mine) then return private.refused('FORBIDDEN'); end if;
  if private.group_state(p_scope) <> 'active' then return private.refused('SCOPE_CLOSED'); end if;
  select p.person_id into other from ledger.participant p join ledger.participant me_there on me_there.scope_id = p.scope_id
    where p.scope_id = p_account and p.person_id <> me.person and p.state = 'active' and me_there.person_id = me.person and me_there.state = 'active';
  -- A block either way answers like someone who isn't linked.
  if other is null or exists (select 1 from ledger.block b where b.active
      and ((b.blocker_id = other and b.blocked_id = me.person) or (b.blocker_id = me.person and b.blocked_id = other))) then
    return private.refused('NOT_FOUND');
  end if;
  select * into there from ledger.member m where m.scope_id = p_scope and m.person_id = other;
  if there.member_id is not null then
    -- Someone who left is not brought back without asking them.
    if there.state <> 'active' or (p_guest is not null and p_guest <> there.member_id) then return private.refused('OUTDATED'); end if;
    return private.done(operation_id, me.person, 'add_linked_member', print, jsonb_build_object('member_id', there.member_id));
  end if;
  if p_guest is not null then
    update ledger.member m set person_id = other, guest_name = null
      where m.member_id = p_guest and m.scope_id = p_scope and m.person_id is null and m.state = 'active' returning m.member_id into joined;
    if joined is null then return private.refused('OUTDATED'); end if;
  else
    if (select count(*) from ledger.member m where m.scope_id = p_scope) >= 50 then return private.refused('INVALID'); end if;
    insert into ledger.member (scope_id, person_id, join_order)
      values (p_scope, other, (select max(m.join_order) + 1 from ledger.member m where m.scope_id = p_scope)) returning member_id into joined;
  end if;
  perform private.group_changed(p_scope, joined, mine.member_id, 'join');
  return private.done(operation_id, me.person, 'add_linked_member', print, jsonb_build_object('member_id', joined));
end $$;

-- Takes a group off the caller's own list. Nothing in it changes, so it is only allowed when nothing depends on the
-- caller: nobody else there has an account, or the caller has left, or the caller is settled.
create function api.delete_group(operation_id uuid, p_scope uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; print bytea := private.print(p_scope::text); again jsonb; mine ledger.member;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'delete_group', print);
  if again is not null then return again; end if;
  mine := private.lock_group(p_scope, me.person);
  if mine.member_id is null then return private.refused('NOT_FOUND'); end if;
  if mine.state = 'active'
     and exists (select 1 from ledger.member m where m.scope_id = p_scope and m.member_id <> mine.member_id and m.state = 'active' and m.person_id is not null)
     and ((private.group_ledger(p_scope) ->> mine.member_id::text)::bigint <> 0
       or exists (select 1 from ledger.settlement t where t.scope_id = p_scope and t.status in ('pending', 'on_behalf', 'disputed', 'cannot_confirm')
         and mine.member_id in (t.payer, t.receiver))) then
    return private.refused('UNSETTLED');
  end if;
  insert into ledger.group_hidden (scope_id, person_id, at_version)
    values (p_scope, me.person, (select s.head_version from ledger.scope s where s.scope_id = p_scope))
    on conflict (scope_id, person_id) do update set at_version = excluded.at_version;
  return private.done(operation_id, me.person, 'delete_group', print, '{}');
end $$;

-- As before, and also: the time of each bill and payment, the account that links the caller with each member (so the
-- phone can show the name the caller saved), and whether the caller removed the group.
create or replace function api.group_pull(p_positions jsonb) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := private.me(); result jsonb := private.group_pull(p_positions);
begin
  if result ->> 'status' <> 'applied' then return result; end if;
  return jsonb_set(result, '{scopes}', coalesce((
    select jsonb_agg(s || jsonb_build_object(
      'records', coalesce((select jsonb_agg(case when t.happened_time is null then r else jsonb_set(r, '{content,time}', to_jsonb(t.happened_time)) end order by n)
        from jsonb_array_elements(s -> 'records') with ordinality x(r, n)
        left join ledger.group_entry_time t on r ->> 'type' in ('expense', 'settlement') and t.record_id = (r ->> 'id')::uuid), '[]'),
      'accounts', coalesce((select jsonb_object_agg(m.member_id, a.scope_id) from ledger.member m
        join lateral (select p.scope_id from ledger.participant p join ledger.participant mine on mine.scope_id = p.scope_id
          where p.person_id = m.person_id and mine.person_id = me and p.state = 'active' and mine.state = 'active'
          order by p.scope_id limit 1) a on true
        where m.scope_id = (s ->> 'scope_id')::uuid and m.person_id <> me), '{}'),
      'hidden', exists (select 1 from ledger.group_hidden h join ledger.scope x on x.scope_id = h.scope_id
        where h.scope_id = (s ->> 'scope_id')::uuid and h.person_id = me and h.at_version >= x.head_version),
      'blocked', coalesce((select jsonb_agg(m.member_id) from ledger.member m join ledger.block b on b.blocked_id = m.person_id
        where m.scope_id = (s ->> 'scope_id')::uuid and b.blocker_id = me and b.active), '[]'),
      'credits', (select case when mine.state = 'active' then c.all_credits
          else jsonb_strip_nulls(jsonb_build_object(mine.member_id::text, c.all_credits -> mine.member_id::text)) end
        from ledger.member mine, lateral (select private.correction_credits(mine.scope_id) as all_credits) c
        where mine.scope_id = (s ->> 'scope_id')::uuid and mine.person_id = me)))
    from jsonb_array_elements(result -> 'scopes') s), '[]'));
end $$;

-- New functions of this role would otherwise be callable by everyone.
revoke execute on function api.record_expense(uuid, uuid, uuid, uuid, text, date, text, uuid[], text),
  api.record_settlement(uuid, uuid, uuid, uuid, uuid, text, date, uuid, text), api.add_linked_member(uuid, uuid, uuid, uuid), api.delete_group(uuid, uuid) from public;
grant execute on function api.record_expense(uuid, uuid, uuid, uuid, text, date, text, uuid[], text),
  api.record_settlement(uuid, uuid, uuid, uuid, uuid, text, date, uuid, text), api.add_linked_member(uuid, uuid, uuid, uuid), api.delete_group(uuid, uuid) to authenticated;
reset role;
revoke create on schema api, private from ledger_fn;
revoke usage on schema api from ledger_fn;
