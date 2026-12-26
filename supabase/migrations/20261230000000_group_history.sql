-- What has happened in a shared group, for the people in it. Reading only; asked for when someone opens the history.
-- Someone who left sees only what concerns them. Invitations are shown to admins only.
create function api.group_history(p_scope uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := private.me(); mine ledger.member; events jsonb;
begin
  if me is null then return private.refused('SIGNED_OUT'); end if;
  select * into mine from ledger.member x where x.scope_id = p_scope and x.person_id = me and x.state in ('active', 'former');
  if mine.member_id is null then return private.refused('NOT_FOUND'); end if;
  -- A bill's n-th correction or removal made its version n + 1, which gives the amount before and after.
  select coalesce(jsonb_agg(jsonb_build_object('action', h.action, 'by', h.member_id, 'subject', h.subject, 'at', h.created_at,
      'amount', v.amount_paise::text, 'was', p.amount_paise::text, 'words', v.description) order by h.history_id desc), '[]') into events
  from (select x.* from ledger.group_history x where x.scope_id = p_scope
      and (private.is_admin(mine) or x.action not in ('invite', 'redeem', 'refuse_join', 'revoke_invite'))
      and (mine.state = 'active' or x.subject = mine.member_id
        or exists (select 1 from ledger.expense_version w where w.expense_id = x.subject and (w.payer = mine.member_id
          or exists (select 1 from ledger.expense_share s where s.expense_id = w.expense_id and s.version_no = w.version_no and s.member_id = mine.member_id)))
        or exists (select 1 from ledger.settlement t where t.settlement_id = x.subject and mine.member_id in (t.payer, t.receiver, t.recorded_by)))
    order by x.history_id desc limit 200) h
  left join ledger.expense_version v on h.action in ('expense', 'correct', 'void') and v.expense_id = h.subject
    and v.version_no = 1 + (select count(*) from ledger.group_history y where y.scope_id = p_scope and y.subject = h.subject
      and y.action in ('correct', 'void') and y.history_id <= h.history_id)
  left join ledger.expense_version p on p.expense_id = v.expense_id and p.version_no = v.version_no - 1;
  return jsonb_build_object('status', 'applied', 'events', events);
end $$;

revoke execute on function api.group_history(uuid) from public;
grant execute on function api.group_history(uuid) to authenticated; -- Granted while we still own it.
grant create, usage on schema api to ledger_fn; -- Needed only to hand over ownership.
alter function api.group_history(uuid) owner to ledger_fn;
revoke create, usage on schema api from ledger_fn;
