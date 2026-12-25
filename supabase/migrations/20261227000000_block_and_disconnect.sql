-- Step 2.6: blocking (FR-28, BR-21) and complete disconnection (FR-29, BR-22). Account deletion is not here (L1).

-- A closed account takes no more changes from anyone. Every changing function starts by asking for the caller's place.
create or replace function private.lock_scope(scope uuid, person uuid) returns uuid language plpgsql set search_path = '' as $$
begin
  perform 1 from ledger.scope s where s.scope_id = scope for update;
  return (select p.participant_id from ledger.participant p join ledger.scope s on s.scope_id = p.scope_id
    where p.scope_id = scope and p.person_id = person and p.state = 'active' and s.state = 'active');
end $$;

-- Unblocking switches the row off, so that the function role never needs to delete.
create table ledger.block (
  blocker_id uuid not null references ledger.app_user,
  blocked_id uuid not null references ledger.app_user,
  active boolean not null default true,
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);
create index block_blocked on ledger.block (blocked_id);
alter table ledger.block enable row level security;
create policy fn_read on ledger.block for select to ledger_fn using (true);
create policy fn_add on ledger.block for insert to ledger_fn with check (true);
create policy fn_change on ledger.block for update to ledger_fn using (true) with check (true);
create policy blocker_read on ledger.block for select to authenticated using (blocker_id = (select private.me()));
grant select, insert, update on ledger.block to ledger_fn;
grant select on ledger.block to authenticated; -- Row security shows only one's own blocks.

-- Has the other person in this account blocked [person]?
create function private.blocked_in(scope uuid, person uuid) returns boolean language sql stable set search_path = '' as $$
  select exists (select 1 from ledger.participant p join ledger.block b on b.blocker_id = p.person_id
    where p.scope_id = scope and b.blocked_id = person and b.active)
$$;
grant execute on function private.blocked_in(uuid, uuid) to ledger_fn;

grant create on schema api, private to ledger_fn; -- Needed only for this hand-over.
grant usage on schema api to ledger_fn; -- To name the functions already there.
set role ledger_fn;
-- The earlier functions move aside unchanged, and only the new ones in front of them can call them.
alter function api.redeem_invitation(uuid, text) set schema private;
alter function api.propose_mutual_entry(uuid, uuid, uuid, uuid, text, text, date, text) set schema private;
alter function api.propose_mutual_correction(uuid, uuid, uuid, integer, text, date, text) set schema private;
alter function api.counter_mutual_entry(uuid, uuid, integer, text, date, text) set schema private;
revoke execute on function private.redeem_invitation(uuid, text), private.propose_mutual_entry(uuid, uuid, uuid, uuid, text, text, date, text),
  private.propose_mutual_correction(uuid, uuid, uuid, integer, text, date, text), private.counter_mutual_entry(uuid, uuid, integer, text, date, text)
  from authenticated;

-- A code between two people with a block either way answers like any wrong code.
create function api.redeem_invitation(operation_id uuid, p_code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; inviter uuid;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  select p.person_id into inviter from ledger.invitation i join ledger.participant p on p.participant_id = i.created_by
    where i.code_hash = sha256(convert_to(upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')), 'UTF8'));
  if exists (select 1 from ledger.block b where b.active
      and ((b.blocker_id = inviter and b.blocked_id = me.person) or (b.blocker_id = me.person and b.blocked_id = inviter)))
     and not exists (select 1 from ledger.operation o where o.operation_id = redeem_invitation.operation_id) then
    return private.refused('CODE_NOT_ACCEPTED');
  end if;
  return private.redeem_invitation(operation_id, p_code);
end $$;

-- A blocked person can't send proposals. The answer is the general one, so the block isn't announced.
-- A repeat of something already applied still gets its first answer.
create function api.propose_mutual_entry(operation_id uuid, p_scope uuid, p_entry uuid, p_owner uuid, p_kind text, p_amount text, p_date date, p_note text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if private.blocked_in(p_scope, me.person) and not exists (select 1 from ledger.operation o where o.operation_id = propose_mutual_entry.operation_id) then
    return private.refused('NOT_FOUND');
  end if;
  return private.propose_mutual_entry(operation_id, p_scope, p_entry, p_owner, p_kind, p_amount, p_date, p_note);
end $$;

create function api.propose_mutual_correction(operation_id uuid, p_original uuid, p_entry uuid, p_expected integer, p_amount text, p_date date, p_note text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if private.blocked_in((select e.scope_id from ledger.mutual_entry e where e.entry_id = p_original), me.person)
     and not exists (select 1 from ledger.operation o where o.operation_id = propose_mutual_correction.operation_id) then
    return private.refused('NOT_FOUND');
  end if;
  return private.propose_mutual_correction(operation_id, p_original, p_entry, p_expected, p_amount, p_date, p_note);
end $$;

create function api.counter_mutual_entry(operation_id uuid, p_entry uuid, p_expected integer, p_amount text, p_date date, p_note text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if private.blocked_in((select e.scope_id from ledger.mutual_entry e where e.entry_id = p_entry), me.person)
     and not exists (select 1 from ledger.operation o where o.operation_id = counter_mutual_entry.operation_id) then
    return private.refused('NOT_FOUND');
  end if;
  return private.counter_mutual_entry(operation_id, p_entry, p_expected, p_amount, p_date, p_note);
end $$;

-- Only the blocker learns of it: nothing is added to the account's changes.
create function api.set_block(operation_id uuid, p_participant uuid, p_on boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; print bytea := private.print(p_participant::text, p_on::text); again jsonb; other uuid;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null or p_on is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'set_block', print);
  if again is not null then return again; end if;
  select p.person_id into other from ledger.participant p where p.participant_id = p_participant and p.person_id <> me.person
    and exists (select 1 from ledger.participant mine where mine.scope_id = p.scope_id and mine.person_id = me.person);
  if other is null then return private.refused('NOT_FOUND'); end if;
  insert into ledger.block (blocker_id, blocked_id, active) values (me.person, other, p_on)
    on conflict (blocker_id, blocked_id) do update set active = excluded.active;
  return private.done(operation_id, me.person, 'set_block', print, '{}');
end $$;

-- Needs nobody's agreement. Confirmed history and balances stay; what was waiting is cancelled; the account closes for both.
create function api.disconnect(operation_id uuid, p_scope uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; print bytea := private.print(p_scope::text); again jsonb; place uuid; waiting uuid[]; invites uuid[];
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'disconnect', print);
  if again is not null then return again; end if;
  perform 1 from ledger.scope s where s.scope_id = p_scope for update;
  select p.participant_id into place from ledger.participant p where p.scope_id = p_scope and p.person_id = me.person and p.state = 'active';
  if place is null then return private.refused('NOT_FOUND'); end if;
  select coalesce(array_agg(e.entry_id), '{}') into waiting from ledger.mutual_entry e where e.scope_id = p_scope and e.state = 'pending';
  select coalesce(array_agg(i.invitation_id), '{}') into invites from ledger.invitation i
    where i.scope_id = p_scope and i.approved_at is null and i.revoked_at is null;
  insert into ledger.mutual_decision (entry_id, version_no, participant_id, action)
    select e.entry_id, e.current_version, place, 'cancel' from ledger.mutual_entry e where e.entry_id = any(waiting);
  update ledger.mutual_entry e set state = 'cancelled' where e.entry_id = any(waiting);
  update ledger.invitation i set revoked_at = now() where i.invitation_id = any(invites);
  update ledger.participant p set state = 'disconnected' where p.participant_id = place;
  update ledger.scope s set state = 'frozen' where s.scope_id = p_scope;
  perform private.changed(p_scope, array['scope'] || array_fill('entry'::text, array[cardinality(waiting)]) || array_fill('invitation'::text, array[cardinality(invites)]),
    array[p_scope] || waiting || invites);
  return private.done(operation_id, me.person, 'disconnect', print, '{}');
end $$;

-- New functions of this role would otherwise be callable by everyone.
revoke execute on function api.redeem_invitation(uuid, text), api.propose_mutual_entry(uuid, uuid, uuid, uuid, text, text, date, text),
  api.propose_mutual_correction(uuid, uuid, uuid, integer, text, date, text), api.counter_mutual_entry(uuid, uuid, integer, text, date, text),
  api.set_block(uuid, uuid, boolean), api.disconnect(uuid, uuid) from public;
grant execute on function api.redeem_invitation(uuid, text), api.propose_mutual_entry(uuid, uuid, uuid, uuid, text, text, date, text),
  api.propose_mutual_correction(uuid, uuid, uuid, integer, text, date, text), api.counter_mutual_entry(uuid, uuid, integer, text, date, text),
  api.set_block(uuid, uuid, boolean), api.disconnect(uuid, uuid) to authenticated;
reset role;
revoke create on schema api, private from ledger_fn;
revoke usage on schema api from ledger_fn;

-- The download also says whom the caller has blocked. It is worked out each time, so the other person sees no change.
alter function api.sync_pull(jsonb) set schema private;
create function api.sync_pull(p_positions jsonb) returns jsonb language plpgsql stable security invoker set search_path = '' as $$
declare me uuid := private.me(); result jsonb := private.sync_pull(p_positions);
begin
  if result ->> 'status' <> 'applied' then return result; end if;
  return jsonb_set(result, '{scopes}', coalesce((
    select jsonb_agg(s || jsonb_build_object('blocked', exists (
      select 1 from ledger.participant p join ledger.block b on b.blocked_id = p.person_id
      where p.scope_id = (s ->> 'scope_id')::uuid and b.blocker_id = me and b.active)))
    from jsonb_array_elements(result -> 'scopes') s), '[]'));
end $$;
grant execute on function api.sync_pull(jsonb) to authenticated;
