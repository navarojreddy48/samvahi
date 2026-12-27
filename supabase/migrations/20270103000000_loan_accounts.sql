-- Shared loans between two linked people. A loan account is a shared account of another kind, so every rule about
-- approving, disputing, correcting and returning applies to it unchanged: the owner of the money is the lender,
-- 'received' is money lent and 'returned' is money paid back. NOT applied to any Supabase project.

alter table ledger.scope drop constraint scope_kind_check;
alter table ledger.scope add constraint scope_kind_check check (kind in ('mutual', 'group', 'loan'));

create function api.create_loan_account(operation_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; print bytea := private.print('loan'); again jsonb; scope uuid; place uuid;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'create_loan_account', print);
  if again is not null then return again; end if;
  if not private.within(me.person, 'create_account', 20, interval '1 day') then return private.refused('RATE_LIMITED'); end if;
  insert into ledger.scope (kind) values ('loan') returning scope_id into scope;
  insert into ledger.participant (scope_id, person_id, join_order) values (scope, me.person, 1) returning participant_id into place;
  perform private.changed(scope, array['scope', 'participant'], array[scope, place]);
  return private.done(operation_id, me.person, 'create_loan_account', print, jsonb_build_object('scope_id', scope));
end $$;

revoke execute on function api.create_loan_account(uuid) from public;
grant execute on function api.create_loan_account(uuid) to authenticated;
grant create on schema api to ledger_fn; -- Needed only to hand over ownership.
alter function api.create_loan_account(uuid) owner to ledger_fn;
revoke create on schema api from ledger_fn;

-- The download now also says when each version was recorded.
create or replace function private.sync_pull(p_positions jsonb) returns jsonb language plpgsql stable security invoker set search_path = '' as $$
declare me uuid := private.me(); result jsonb;
begin
  if me is null then return jsonb_build_object('status', 'refused', 'code', 'SIGNED_OUT'); end if;
  select coalesce(jsonb_agg(jsonb_build_object(
    'scope_id', s.scope_id, 'position', s.head_version,
    'records', coalesce((
      select jsonb_agg(jsonb_build_object('type', c.entity_type, 'id', c.entity_id, 'version', c.change_no, 'content',
        case c.entity_type
          when 'scope' then (select jsonb_build_object('state', x.state) from ledger.scope x where x.scope_id = c.entity_id)
          when 'participant' then (select jsonb_build_object('join_order', p.join_order, 'me', p.person_id = me,
              'name', (select n.display_name from ledger.person_profile n where n.person_id = p.person_id))
            from ledger.participant p where p.participant_id = c.entity_id)
          when 'invitation' then (select jsonb_build_object(
              'state', case when i.approved_at is not null then 'approved' when i.revoked_at is not null then 'revoked' when i.redeemed_by is not null then 'redeemed' else 'open' end,
              'expires_at', i.expires_at,
              'name', (select n.display_name from ledger.person_profile n where n.person_id = i.redeemed_by),
              'check_code', case when i.redeemed_by is not null then private.check_code(i.invitation_id, i.redeemed_by) end)
            from ledger.invitation i where i.invitation_id = c.entity_id)
          else (select jsonb_build_object('owner', e.owner_id, 'kind', e.kind, 'state', e.state, 'version', e.current_version, 'corrects', e.corrects_entry_id,
              'versions', (select jsonb_agg(jsonb_build_object('amount', v.amount_paise::text, 'date', v.transaction_date, 'note', v.note, 'by', v.proposed_by, 'at', v.created_at) order by v.version_no)
                from ledger.mutual_entry_version v where v.entry_id = e.entry_id))
            from ledger.mutual_entry e where e.entry_id = c.entity_id)
        end))
      from (select distinct on (ce.entity_type, ce.entity_id) ce.entity_type, ce.entity_id, ce.change_no from ledger.change_event ce
        where ce.scope_id = s.scope_id and ce.change_no > coalesce((p_positions ->> s.scope_id::text)::bigint, 0)
        order by ce.entity_type, ce.entity_id, ce.change_no desc) c), '[]'))), '[]')
    into result from ledger.scope s where s.scope_id in (select private.active_scope_ids());
  return jsonb_build_object('status', 'applied', 'scopes', result);
end $$;

-- Linking two people for loans uses a six-digit code. Whoever enters it sees the inviter's name and, on saying yes, is
-- linked at once; the inviter is not asked again (the owner's choice, in place of FR-20 and FR-21 for loan accounts).
-- Six digits can be guessed, so wrong tries are limited for each person and for everyone together.
create function private.loan_code(person uuid, typed text, out invitation uuid, out refusal jsonb) language plpgsql set search_path = '' as $$
declare
  slot timestamptz := date_bin(interval '1 hour', now(), timestamptz '2000-01-01'); inv ledger.invitation; inviter uuid;
begin
  if (select coalesce(sum(r.attempts), 0) from ledger.rate_limit r where r.person_id = person and r.action = 'wrong_code' and r.window_start = slot) >= 5
     or (select coalesce(sum(r.attempts), 0) from ledger.rate_limit r where r.action = 'wrong_code' and r.window_start = slot) >= 100 then
    refusal := private.refused('RATE_LIMITED'); return;
  end if;
  select i.* into inv from ledger.invitation i join ledger.scope s on s.scope_id = i.scope_id
    where i.code_hash = sha256(convert_to(regexp_replace(coalesce(typed, ''), '[^0-9]', '', 'g'), 'UTF8')) and s.kind = 'loan' and s.state = 'active';
  select p.person_id into inviter from ledger.participant p where p.participant_id = inv.created_by;
  if inv.invitation_id is null or inv.expires_at <= now() or inv.redeemed_by is not null or inv.revoked_at is not null or inviter = person
     or exists (select 1 from ledger.block b where b.active
       and ((b.blocker_id = inviter and b.blocked_id = person) or (b.blocker_id = person and b.blocked_id = inviter))) then
    perform private.within(person, 'wrong_code', 5, interval '1 hour');
    insert into ledger.security_event (person_id, kind) values (person, 'invitation_not_accepted');
    refusal := private.refused('CODE_NOT_ACCEPTED'); return;
  end if;
  invitation := inv.invitation_id;
end $$;
revoke execute on function private.loan_code(uuid, text) from public;
grant execute on function private.loan_code(uuid, text) to ledger_fn;

-- Shows whose code it is. Nothing is joined or used up.
create function api.peek_code(operation_id uuid, p_code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; found record;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  found := private.loan_code(me.person, p_code);
  if found.refusal is not null then return found.refusal; end if;
  return private.answer('applied', jsonb_build_object('inviter_name', (select n.display_name from ledger.person_profile n
    join ledger.participant p on p.person_id = n.person_id join ledger.invitation i on i.created_by = p.participant_id
    where i.invitation_id = found.invitation)));
end $$;

-- Joins the loan account and uses the code up.
create function api.link_by_code(operation_id uuid, p_code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; print bytea := private.print(coalesce(p_code, '')); again jsonb; found record; inv ledger.invitation; joined uuid;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'link_by_code', print);
  if again is not null then return again; end if;
  found := private.loan_code(me.person, p_code);
  if found.refusal is not null then return found.refusal; end if;
  select * into inv from ledger.invitation i where i.invitation_id = found.invitation;
  perform 1 from ledger.scope s where s.scope_id = inv.scope_id for update;
  select * into inv from ledger.invitation i where i.invitation_id = found.invitation;
  if inv.redeemed_by is not null or inv.revoked_at is not null
     or (select count(*) from ledger.participant p where p.scope_id = inv.scope_id) >= 2 then return private.refused('CODE_NOT_ACCEPTED'); end if;
  insert into ledger.participant (scope_id, person_id, join_order) values (inv.scope_id, me.person, 2) returning participant_id into joined;
  update ledger.invitation i set redeemed_by = me.person, approved_at = now() where i.invitation_id = inv.invitation_id;
  perform private.changed(inv.scope_id, array['scope', 'participant', 'participant', 'invitation'],
    array[inv.scope_id, inv.created_by, joined, inv.invitation_id]);
  return private.done(operation_id, me.person, 'link_by_code', print, jsonb_build_object('scope_id', inv.scope_id));
end $$;

revoke execute on function api.peek_code(uuid, text), api.link_by_code(uuid, text) from public;
grant execute on function api.peek_code(uuid, text), api.link_by_code(uuid, text) to authenticated;
grant create on schema api to ledger_fn; -- Needed only for this hand-over.
grant usage on schema api to ledger_fn;
alter function api.peek_code(uuid, text) owner to ledger_fn;
alter function api.link_by_code(uuid, text) owner to ledger_fn;
set role ledger_fn;
create or replace function api.create_invitation(operation_id uuid, p_scope uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me record; print bytea := private.print(p_scope::text); again jsonb; place uuid; inv uuid; code text := '';
  alphabet constant text := '23456789ABCDEFGHJKLMNPQRSTUVWXYZ'; bytes bytea; answer jsonb; loan boolean; old uuid[];
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'create_invitation', print);
  if again is not null then return again; end if;
  place := private.lock_scope(p_scope, me.person);
  if place is null then return private.refused('NOT_FOUND'); end if;
  if not exists (select 1 from ledger.participant p where p.participant_id = place and p.join_order = 1) then return private.refused('FORBIDDEN'); end if;
  if (select s.state from ledger.scope s where s.scope_id = p_scope) <> 'active'
     or (select count(*) from ledger.participant p where p.scope_id = p_scope) >= 2 then return private.refused('SCOPE_CLOSED'); end if;
  loan := (select s.kind from ledger.scope s where s.scope_id = p_scope) = 'loan';
  if loan then
    -- A new code ends the one before it.
    with ended as (update ledger.invitation i set revoked_at = now()
      where i.scope_id = p_scope and i.redeemed_by is null and i.revoked_at is null returning i.invitation_id)
    select array_agg(e.invitation_id) into old from ended e;
    loop
      code := lpad((('x' || substr(encode(sha256(uuid_send(gen_random_uuid()) || uuid_send(gen_random_uuid())), 'hex'), 1, 8))::bit(32)::bigint % 1000000)::text, 6, '0');
      -- A finished invitation gives its number back.
      update ledger.invitation i set code_hash = sha256(uuid_send(i.invitation_id))
        where i.code_hash = sha256(convert_to(code, 'UTF8')) and (i.revoked_at is not null or i.redeemed_by is not null or i.expires_at <= now());
      exit when not exists (select 1 from ledger.invitation i where i.code_hash = sha256(convert_to(code, 'UTF8')));
    end loop;
  else
    -- 20 characters of 32 is 100 random bits, from two random UUIDs hashed together.
    bytes := sha256(uuid_send(gen_random_uuid()) || uuid_send(gen_random_uuid()));
    for i in 0..19 loop code := code || substr(alphabet, (get_byte(bytes, i) & 31) + 1, 1); end loop;
  end if;
  insert into ledger.invitation (scope_id, created_by, code_hash, expires_at)
    values (p_scope, place, sha256(convert_to(code, 'UTF8')), now() + interval '24 hours') returning invitation_id into inv;
  perform private.changed(p_scope, array_fill('invitation'::text, array[1 + coalesce(cardinality(old), 0)]), array_prepend(inv, coalesce(old, '{}')));
  answer := private.done(operation_id, me.person, 'create_invitation', print, jsonb_build_object('invitation_id', inv));
  return answer || jsonb_build_object('code', code);
end $$;

create or replace function api.redeem_invitation(operation_id uuid, p_code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; inviter uuid;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  -- Six-digit codes link two people for loans, and only link_by_code takes them.
  if length(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')) = 6 then return private.refused('CODE_NOT_ACCEPTED'); end if;
  select p.person_id into inviter from ledger.invitation i join ledger.participant p on p.participant_id = i.created_by
    where i.code_hash = sha256(convert_to(upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')), 'UTF8'));
  if exists (select 1 from ledger.block b where b.active
      and ((b.blocker_id = inviter and b.blocked_id = me.person) or (b.blocker_id = me.person and b.blocked_id = inviter)))
     and not exists (select 1 from ledger.operation o where o.operation_id = redeem_invitation.operation_id) then
    return private.refused('CODE_NOT_ACCEPTED');
  end if;
  return private.redeem_invitation(operation_id, p_code);
end $$;

-- And which accounts are loans. This function has been ledger_fn's since the shared groups script.
create or replace function api.sync_pull(p_positions jsonb) returns jsonb language plpgsql stable security invoker set search_path = '' as $$
declare me uuid := private.me(); result jsonb := private.sync_pull(p_positions);
begin
  if result ->> 'status' <> 'applied' then return result; end if;
  return jsonb_set(result, '{scopes}', coalesce((
    select jsonb_agg(s || jsonb_build_object('loan', (select x.kind = 'loan' from ledger.scope x where x.scope_id = (s ->> 'scope_id')::uuid), 'blocked', exists (
      select 1 from ledger.participant p join ledger.block b on b.blocked_id = p.person_id
      where p.scope_id = (s ->> 'scope_id')::uuid and b.blocker_id = me and b.active)))
    from jsonb_array_elements(result -> 'scopes') s), '[]'));
end $$;
reset role;
revoke create on schema api from ledger_fn;
revoke usage on schema api from ledger_fn;
