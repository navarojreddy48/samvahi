-- The time of day a person chose for a shared entry. Kept beside the entry, which stays as it was: a correction or a
-- changed version keeps the original time. NOT applied to any Supabase project.
create table ledger.mutual_entry_time (
  entry_id uuid primary key references ledger.mutual_entry,
  happened_time text not null check (happened_time ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$')
);
alter table ledger.mutual_entry_time enable row level security;
create policy fn_read on ledger.mutual_entry_time for select to ledger_fn using (true);
create policy fn_add on ledger.mutual_entry_time for insert to ledger_fn with check (true);
create policy member_read on ledger.mutual_entry_time for select to authenticated
  using (entry_id in (select e.entry_id from ledger.mutual_entry e));
grant select, insert on ledger.mutual_entry_time to ledger_fn;
grant select on ledger.mutual_entry_time to authenticated;

-- The same proposal as before, with its time. Every rule is checked by the function it calls.
create function api.propose_timed_entry(operation_id uuid, p_scope uuid, p_entry uuid, p_owner uuid, p_kind text, p_amount text, p_date date, p_note text default null, p_time text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; answer jsonb;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  -- As api.propose_mutual_entry: a blocked person can't send, and the answer doesn't say so.
  if private.blocked_in(p_scope, me.person) and not exists (select 1 from ledger.operation o where o.operation_id = propose_timed_entry.operation_id) then
    return private.refused('NOT_FOUND');
  end if;
  if p_time is not null and p_time !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then return private.refused('INVALID'); end if;
  answer := private.propose_mutual_entry(operation_id, p_scope, p_entry, p_owner, p_kind, p_amount, p_date, p_note);
  if p_time is not null and answer ->> 'status' = 'applied' then
    insert into ledger.mutual_entry_time (entry_id, happened_time) values ((answer ->> 'entry_id')::uuid, p_time) on conflict do nothing;
  end if;
  return answer;
end $$;
revoke execute on function api.propose_timed_entry(uuid, uuid, uuid, uuid, text, text, date, text, text) from public;
grant execute on function api.propose_timed_entry(uuid, uuid, uuid, uuid, text, text, date, text, text) to authenticated;
grant create on schema api to ledger_fn; -- Needed only for this hand-over.
alter function api.propose_timed_entry(uuid, uuid, uuid, uuid, text, text, date, text, text) owner to ledger_fn;
revoke create on schema api from ledger_fn;

-- The download carries the time too.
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
              'time', (select x.happened_time from ledger.mutual_entry_time x where x.entry_id in (e.entry_id, e.corrects_entry_id)
                order by (x.entry_id = e.entry_id) desc limit 1),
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

-- The person's own name, the one detail of the account the app holds. The email address is Google's.
create function api.my_profile() returns jsonb language plpgsql security definer set search_path = '' as $$
declare me record;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  return private.answer('applied', jsonb_build_object('display_name',
    (select n.display_name from ledger.person_profile n where n.person_id = me.person)));
end $$;

create function api.update_profile(operation_id uuid, p_name text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare me record; name text := btrim(p_name); print bytea; again jsonb; place record;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null or name is null or char_length(name) not between 1 and 60 then return private.refused('INVALID'); end if;
  print := private.print(name);
  again := private.repeat(operation_id, me.person, 'update_profile', print);
  if again is not null then return again; end if;
  update ledger.person_profile n set display_name = name where n.person_id = me.person;
  -- The people who share something with this person download the new name.
  for place in select p.scope_id, p.participant_id as id, 'participant' as kind from ledger.participant p where p.person_id = me.person and p.state = 'active'
      union all select m.scope_id, m.member_id, 'member' from ledger.member m where m.person_id = me.person and m.state = 'active' order by 1 loop
    perform private.changed(place.scope_id, array[place.kind], array[place.id]);
  end loop;
  return private.done(operation_id, me.person, 'update_profile', print, '{}'::jsonb);
end $$;

revoke execute on function api.my_profile(), api.update_profile(uuid, text) from public;
grant execute on function api.my_profile(), api.update_profile(uuid, text) to authenticated;
grant create on schema api to ledger_fn; -- Needed only for this hand-over.
alter function api.my_profile() owner to ledger_fn;
alter function api.update_profile(uuid, text) owner to ledger_fn;
revoke create on schema api from ledger_fn;
