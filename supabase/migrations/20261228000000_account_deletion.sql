-- Stage 2, step 2.6: account deletion (FR-66). The provisional answer to legal question L1, approved by the owner and still
-- awaiting legal review: confirmed shared history stays for the other person; the leaver's name, notes and sign-in are removed.
-- This removes identity. It does not make the records anonymous.

-- Owned by the migrating role, not by ledger_fn: this is the one function that may remove rows and clear notes.
create function api.request_deletion(operation_id uuid, p_confirm boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me record;
  auth_id uuid := (select c.auth_id from private.caller() c);
  signed_in bigint;
  mine record;
  waiting uuid[];
  entries uuid[];
  invites uuid[];
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null or p_confirm is not true then return private.refused('INVALID'); end if;
  -- Only just after signing in. Renewing a session keeps the original time.
  select max((a ->> 'timestamp')::bigint) into signed_in
    from jsonb_array_elements(nullif(current_setting('request.jwt.claims', true), '')::jsonb -> 'amr') a;
  if signed_in is null or signed_in < extract(epoch from now()) - 600 then return private.refused('REAUTH_REQUIRED'); end if;

  for mine in select p.scope_id, p.participant_id from ledger.participant p where p.person_id = me.person order by p.scope_id loop
    perform 1 from ledger.scope s where s.scope_id = mine.scope_id for update;
    select coalesce(array_agg(e.entry_id), '{}') into waiting from ledger.mutual_entry e where e.scope_id = mine.scope_id and e.state = 'pending';
    insert into ledger.mutual_decision (entry_id, version_no, participant_id, action)
      select e.entry_id, e.current_version, mine.participant_id, 'cancel' from ledger.mutual_entry e where e.entry_id = any(waiting);
    update ledger.mutual_entry e set state = 'cancelled' where e.entry_id = any(waiting);
    update ledger.invitation i set revoked_at = now() where i.scope_id = mine.scope_id and i.approved_at is null and i.revoked_at is null;
    update ledger.participant p set state = 'deleted' where p.participant_id = mine.participant_id;
    update ledger.scope s set state = 'frozen' where s.scope_id = mine.scope_id;
    -- Notes may hold personal details. Amounts, dates, decisions and ledger lines are never touched.
    update ledger.mutual_entry_version v set note = null where v.proposed_by = mine.participant_id and v.note is not null;
    select coalesce(array_agg(e.entry_id), '{}') into entries from ledger.mutual_entry e where e.scope_id = mine.scope_id;
    select coalesce(array_agg(i.invitation_id), '{}') into invites from ledger.invitation i where i.scope_id = mine.scope_id;
    perform private.changed(mine.scope_id,
      array['scope', 'participant'] || array_fill('entry'::text, array[cardinality(entries)]) || array_fill('invitation'::text, array[cardinality(invites)]),
      array[mine.scope_id, mine.participant_id] || entries || invites);
  end loop;

  -- Requests to join someone else's account that were never answered.
  for mine in select i.scope_id, i.invitation_id from ledger.invitation i
      where i.redeemed_by = me.person and i.approved_at is null and i.revoked_at is null order by i.scope_id loop
    perform 1 from ledger.scope s where s.scope_id = mine.scope_id for update;
    update ledger.invitation i set revoked_at = now() where i.invitation_id = mine.invitation_id;
    perform private.changed(mine.scope_id, array['invitation'], array[mine.invitation_id]);
  end loop;

  update ledger.block b set active = false where b.blocker_id = me.person or b.blocked_id = me.person;
  delete from ledger.rate_limit r where r.person_id = me.person;
  delete from ledger.person_profile n where n.person_id = me.person;
  update ledger.device_session d set revoked_at = coalesce(d.revoked_at, now()) where d.person_id = me.person;
  update ledger.app_user u set state = 'deleted', auth_user_id = null where u.person_id = me.person;
  delete from auth.users u where u.id = auth_id;
  insert into ledger.audit_event (operation_id, action, outcome) values (request_deletion.operation_id, 'request_deletion', 'applied');
  return private.answer('applied');
end $$;

revoke execute on function api.request_deletion(uuid, boolean) from public;
grant execute on function api.request_deletion(uuid, boolean) to authenticated;
