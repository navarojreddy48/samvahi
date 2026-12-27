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

-- And which accounts are loans.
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
