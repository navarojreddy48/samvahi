-- A person can remind whoever hasn't approved what they recorded (owner's request, 2026-12-28). The reminder carries the
-- sender's name and nothing about the money. One per person and shared account or group every six hours.

alter table ledger.notice add column nudged_by uuid references ledger.app_user;

-- Queued the same way as other notices, so blocks and switched-off notifications still apply. False when sent too recently.
create function private.nudge_notice(recipient uuid, actor uuid, scope uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from ledger.notice n where n.person_id = recipient and n.scope_id = scope and n.nudged_by = actor
    and n.created_at > now() - interval '6 hours') then return false; end if;
  perform private.notify(recipient, actor, scope, 'changes');
  update ledger.notice n set nudged_by = actor, created_at = now()
  where n.person_id = recipient and n.scope_id = scope and n.topic = 'changes' and n.sent_at is null;
  return true;
end $$;
revoke execute on function private.nudge_notice(uuid, uuid, uuid) from public;
grant execute on function private.nudge_notice(uuid, uuid, uuid) to ledger_fn;

create function api.nudge(operation_id uuid, p_scope uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; other record; waiting boolean := false; queued boolean := false;
begin
  me := private.enter();
  if me.refusal is not null then return me.refusal; end if;
  if me.person is null or p_scope is null then return private.refused('INVALID'); end if;
  if not private.within(me.person, 'nudge', 30, interval '1 day') then return private.refused('RATE_LIMITED'); end if;
  for other in
    select o.person_id from ledger.participant mine
    join ledger.participant o on o.scope_id = mine.scope_id and o.participant_id <> mine.participant_id and o.state = 'active'
    where mine.scope_id = p_scope and mine.person_id = me.person and mine.state = 'active'
      and exists (select 1 from ledger.mutual_entry e
        join ledger.mutual_entry_version v on v.entry_id = e.entry_id and v.version_no = e.current_version
        where e.scope_id = p_scope and e.state = 'pending' and v.proposed_by = mine.participant_id)
    union
    select r.person_id from ledger.member mine
    join ledger.settlement s on s.scope_id = mine.scope_id and s.status = 'pending' and mine.member_id in (s.payer, s.recorded_by)
    join ledger.member r on r.member_id = s.receiver and r.state = 'active' and r.person_id is not null and r.member_id <> mine.member_id
    where mine.scope_id = p_scope and mine.person_id = me.person and mine.state = 'active'
  loop
    waiting := true;
    if private.nudge_notice(other.person_id, me.person, p_scope) then queued := true; end if;
  end loop;
  if not waiting then return private.refused('NOTHING_WAITING'); end if;
  if not queued then return private.refused('TOO_SOON'); end if;
  return jsonb_build_object('status', 'applied');
end $$;
revoke execute on function api.nudge(uuid, uuid) from public;
grant execute on function api.nudge(uuid, uuid) to authenticated;

grant create, usage on schema api to ledger_fn; -- Needed only to hand over ownership and replace.
alter function api.nudge(uuid, uuid) owner to ledger_fn;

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
      order by v.created_at desc limit 1)))), '[]') into result
  from taken t join ledger.app_user u on u.person_id = t.person_id and u.state = 'active'
    join ledger.scope s on s.scope_id = t.scope_id
    join ledger.device_session d on d.person_id = t.person_id and d.push_token is not null and d.revoked_at is null and not t.topic = any(d.muted)
  where t.created_at > now() - interval '1 day';
  return result;
end $$;
reset role;
revoke create, usage on schema api from ledger_fn;
