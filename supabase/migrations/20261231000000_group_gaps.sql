-- Shared groups: rename, blocking a member, and saying when money owed back comes from a correction (BR-25, FR-28, WF-05).

create policy fn_change on ledger.grp for update to ledger_fn using (true) with check (true);
grant update on ledger.grp to ledger_fn;

-- What each person is owed only because a bill was corrected or removed after they had paid: their balance now, less
-- what it would be above zero had no bill been changed, and never more than they paid.
create function private.correction_credits(scope uuid) returns jsonb language sql stable set search_path = '' as $$
  with book as (select key::uuid as member_id, value::bigint as now from jsonb_each_text(private.group_ledger(scope))),
  bills as (
    select x.member_id, sum(x.paise)::bigint as moved from (
      -- As they stand now, counted in; as first entered, counted out.
      select v.payer as member_id, s.share_paise * w.sign as paise from ledger.expense e
        cross join lateral (values (e.version_no, 1, not e.voided), (1, -1, true)) w(version_no, sign, counts)
        join ledger.expense_version v on v.expense_id = e.expense_id and v.version_no = w.version_no
        join ledger.expense_share s on s.expense_id = e.expense_id and s.version_no = w.version_no
        where e.scope_id = scope and w.counts
      union all
      select s.member_id, -s.share_paise * w.sign from ledger.expense e
        cross join lateral (values (e.version_no, 1, not e.voided), (1, -1, true)) w(version_no, sign, counts)
        join ledger.expense_share s on s.expense_id = e.expense_id and s.version_no = w.version_no
        where e.scope_id = scope and w.counts
    ) x group by x.member_id),
  paid as (select t.payer as member_id, sum(t.amount_paise)::bigint as paise from ledger.settlement t
    where t.scope_id = scope and t.status in ('confirmed', 'acknowledged') group by t.payer)
  select coalesce(jsonb_object_agg(c.member_id, c.credit::text), '{}') from (
    select b.member_id, least(p.paise, greatest(0, b.now - greatest(0, b.now - coalesce(x.moved, 0)))) as credit
    from book b join paid p on p.member_id = b.member_id left join bills x on x.member_id = b.member_id
  ) c where c.credit > 0
$$;
revoke execute on function private.correction_credits(uuid) from public;
grant execute on function private.correction_credits(uuid) to ledger_fn;

grant create on schema api, private to ledger_fn; -- Needed only for this hand-over.
grant usage on schema api to ledger_fn; -- To name the functions already there.
set role ledger_fn;

-- The earlier functions move aside unchanged, and only the new ones in front of them can call them.
alter function api.redeem_group_invitation(uuid, text) set schema private;
alter function api.group_pull(jsonb) set schema private;
revoke execute on function private.redeem_group_invitation(uuid, text), private.group_pull(jsonb) from authenticated;

-- A code between two people with a block either way answers like any wrong code.
create function api.redeem_group_invitation(operation_id uuid, p_code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; inviter uuid;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  select m.person_id into inviter from ledger.group_invite i join ledger.member m on m.member_id = i.created_by
    where i.code_hash = sha256(convert_to(upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')), 'UTF8'));
  if exists (select 1 from ledger.block b where b.active
      and ((b.blocker_id = inviter and b.blocked_id = me.person) or (b.blocker_id = me.person and b.blocked_id = inviter)))
     and not exists (select 1 from ledger.operation o where o.operation_id = redeem_group_invitation.operation_id) then
    return private.refused('CODE_NOT_ACCEPTED');
  end if;
  return private.redeem_group_invitation(operation_id, p_code);
end $$;

-- The download also says whom in the group the caller has blocked, and who is owed back because of a correction.
-- Both are worked out each time, so the other person sees no change. Someone who left is told of their own credit only.
create function api.group_pull(p_positions jsonb) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := private.me(); result jsonb := private.group_pull(p_positions);
begin
  if result ->> 'status' <> 'applied' then return result; end if;
  return jsonb_set(result, '{scopes}', coalesce((
    select jsonb_agg(s || jsonb_build_object(
      'blocked', coalesce((select jsonb_agg(m.member_id) from ledger.member m join ledger.block b on b.blocked_id = m.person_id
        where m.scope_id = (s ->> 'scope_id')::uuid and b.blocker_id = me and b.active), '[]'),
      'credits', (select case when mine.state = 'active' then c.all_credits
          else jsonb_strip_nulls(jsonb_build_object(mine.member_id::text, c.all_credits -> mine.member_id::text)) end
        from ledger.member mine, lateral (select private.correction_credits(mine.scope_id) as all_credits) c
        where mine.scope_id = (s ->> 'scope_id')::uuid and mine.person_id = me)))
    from jsonb_array_elements(result -> 'scopes') s), '[]'));
end $$;

create function api.rename_group(operation_id uuid, p_scope uuid, p_name text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; print bytea := private.print(p_scope::text, p_name); again jsonb; mine ledger.member; refusal jsonb;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'rename_group', print);
  if again is not null then return again; end if;
  refusal := private.name_refusal(p_name);
  if refusal is not null then return refusal; end if;
  mine := private.lock_group(p_scope, me.person);
  if mine.member_id is null then return private.refused('NOT_FOUND'); end if;
  if not private.is_admin(mine) then return private.refused('FORBIDDEN'); end if;
  if private.group_state(p_scope) not in ('active', 'closing') then return private.refused('SCOPE_CLOSED'); end if;
  update ledger.grp g set name = btrim(p_name) where g.scope_id = p_scope;
  perform private.group_changed(p_scope, p_scope, mine.member_id, 'rename');
  return private.done(operation_id, me.person, 'rename_group', print, '{}');
end $$;

-- Needs nobody's agreement and isn't announced. Bills and payments between the two carry on as before.
create function api.set_group_block(operation_id uuid, p_member uuid, p_on boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; print bytea := private.print(p_member::text, p_on::text); again jsonb; other uuid;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null or p_on is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'set_group_block', print);
  if again is not null then return again; end if;
  select m.person_id into other from ledger.member m where m.member_id = p_member and m.person_id <> me.person
    and exists (select 1 from ledger.member mine where mine.scope_id = m.scope_id and mine.person_id = me.person and mine.state in ('active', 'former'));
  if other is null then return private.refused('NOT_FOUND'); end if;
  insert into ledger.block (blocker_id, blocked_id, active) values (me.person, other, p_on)
    on conflict (blocker_id, blocked_id) do update set active = excluded.active;
  return private.done(operation_id, me.person, 'set_group_block', print, '{}');
end $$;

-- New functions of this role would otherwise be callable by everyone.
revoke execute on function api.redeem_group_invitation(uuid, text), api.group_pull(jsonb), api.rename_group(uuid, uuid, text),
  api.set_group_block(uuid, uuid, boolean) from public;
grant execute on function api.redeem_group_invitation(uuid, text), api.group_pull(jsonb), api.rename_group(uuid, uuid, text),
  api.set_group_block(uuid, uuid, boolean) to authenticated;
reset role;
revoke create on schema api, private from ledger_fn;
revoke usage on schema api from ledger_fn;
