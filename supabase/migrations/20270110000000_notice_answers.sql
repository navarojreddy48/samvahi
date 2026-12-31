-- The person who recorded something is told who accepted or rejected it (owner's request, 2026-12-31). The name is read
-- when the notice is sent and is not stored with it. No amount or note is ever added.

grant create, usage on schema api to ledger_fn; -- Needed only to replace the function.
set role ledger_fn;
create or replace function api.take_notices() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare result jsonb;
begin
  with due as (select n.notice_id from ledger.notice n where n.sent_at is null order by n.created_at limit 100 for update skip locked),
  taken as (update ledger.notice n set sent_at = now() from due where n.notice_id = due.notice_id returning n.*)
  select coalesce(jsonb_agg(jsonb_build_object('id', t.notice_id, 'token', d.push_token, 'scope', t.scope_id, 'kind', s.kind,
    'reminder', t.nudged_by is not null,
    'name', coalesce((select p.display_name from ledger.person_profile p where p.person_id = t.nudged_by),
      (select p2.display_name from ledger.mutual_entry e
      join ledger.mutual_entry_version v on v.entry_id = e.entry_id and v.version_no = e.current_version
      join ledger.participant p on p.participant_id = v.proposed_by
      join ledger.person_profile p2 on p2.person_id = p.person_id
      where e.scope_id = t.scope_id and e.state = 'pending' and p.person_id <> t.person_id
        and v.created_at >= t.created_at and t.topic <> 'disputes'
      order by v.created_at desc limit 1)),
    -- Who approved or rejected what this person recorded, when that is what happened.
    'answer', a.action, 'answered_by', a.display_name)), '[]') into result
  from taken t join ledger.app_user u on u.person_id = t.person_id and u.state = 'active'
    join ledger.scope s on s.scope_id = t.scope_id
    join ledger.device_session d on d.person_id = t.person_id and d.push_token is not null and d.revoked_at is null and not t.topic = any(d.muted)
    left join lateral (select x.action, p3.display_name from ledger.mutual_entry e
      join ledger.mutual_decision x on x.entry_id = e.entry_id
      join ledger.participant p on p.participant_id = x.participant_id
      join ledger.person_profile p3 on p3.person_id = p.person_id
      where e.scope_id = t.scope_id and p.person_id <> t.person_id and x.action in ('approve', 'reject')
        and x.created_at >= t.created_at and t.topic <> 'disputes'
      order by x.decision_id desc limit 1) a on true
  where t.created_at > now() - interval '1 day';
  return result;
end $$;
reset role;
revoke create, usage on schema api from ledger_fn;
