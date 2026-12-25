-- Stage 3: shared groups (BR-10 to BR-14, BR-20 to BR-30). Applied as one transaction.
-- Groups have their own tables, so nothing written for two-person accounts can act on them.

alter table ledger.scope drop constraint scope_kind_check;
alter table ledger.scope add constraint scope_kind_check check (kind in ('mutual', 'group'));

create table ledger.grp (
  scope_id uuid primary key references ledger.scope,
  name text not null check (char_length(name) between 1 and 60)
);

create table ledger.member (
  member_id uuid primary key default gen_random_uuid(),
  scope_id uuid not null references ledger.grp,
  person_id uuid references ledger.app_user, -- Null for a guest, who has no account and no access.
  guest_name text check (char_length(guest_name) between 1 and 60),
  role text not null default 'member' check (role in ('owner', 'admin', 'member')),
  state text not null default 'active' check (state in ('active', 'former', 'disconnected', 'deleted')),
  join_order integer not null,
  unique (scope_id, join_order),
  unique (scope_id, person_id)
);
create index member_person on ledger.member (person_id);

create table ledger.group_invite (
  invite_id uuid primary key default gen_random_uuid(),
  scope_id uuid not null references ledger.grp,
  created_by uuid not null references ledger.member,
  guest_member uuid references ledger.member, -- Set when the invitation links a guest (WF-04).
  code_hash bytea not null unique,
  expires_at timestamptz not null,
  redeemed_by uuid references ledger.app_user,
  approved_at timestamptz,
  revoked_at timestamptz
);
create index group_invite_scope on ledger.group_invite (scope_id);

create table ledger.expense (
  expense_id uuid primary key,
  scope_id uuid not null references ledger.grp,
  created_by uuid not null references ledger.member,
  version_no integer not null default 1,
  voided boolean not null default false,
  seq bigint generated always as identity
);
create index expense_scope on ledger.expense (scope_id);

-- Versions and their shares are only ever added.
create table ledger.expense_version (
  expense_id uuid not null references ledger.expense,
  version_no integer not null,
  payer uuid not null references ledger.member,
  amount_paise bigint not null check (amount_paise between 1 and 1000000000),
  expense_date date not null,
  description text check (char_length(description) <= 200),
  changed_by uuid not null references ledger.member,
  created_at timestamptz not null default now(),
  primary key (expense_id, version_no)
);
create table ledger.expense_share (
  expense_id uuid not null,
  version_no integer not null,
  member_id uuid not null references ledger.member,
  share_paise bigint not null check (share_paise > 0),
  primary key (expense_id, version_no, member_id),
  foreign key (expense_id, version_no) references ledger.expense_version
);

create table ledger.dispute (
  expense_id uuid not null references ledger.expense,
  member_id uuid not null references ledger.member,
  active boolean not null default true,
  seq bigint generated always as identity,
  primary key (expense_id, member_id)
);

create table ledger.settlement (
  settlement_id uuid primary key,
  scope_id uuid not null references ledger.grp,
  payer uuid not null references ledger.member,
  receiver uuid not null references ledger.member,
  recorded_by uuid not null references ledger.member,
  amount_paise bigint not null check (amount_paise between 1 and 1000000000),
  paid_date date not null,
  status text not null check (status in ('pending', 'confirmed', 'on_behalf', 'acknowledged', 'disputed', 'cannot_confirm', 'replaced', 'closed', 'rejected', 'cancelled', 'reversed')),
  version_no integer not null default 1,
  reversal_asked_by uuid references ledger.member,
  replaced_by uuid references ledger.settlement,
  seq bigint generated always as identity,
  check (payer <> receiver)
);
create index settlement_scope on ledger.settlement (scope_id);

create table ledger.group_history (
  history_id bigint generated always as identity primary key,
  scope_id uuid not null references ledger.grp,
  subject uuid not null,
  member_id uuid references ledger.member,
  action text not null,
  created_at timestamptz not null default now()
);
create index group_history_scope on ledger.group_history (scope_id);

do $$
declare t text;
begin
  foreach t in array array['grp', 'member', 'group_invite', 'expense', 'expense_version', 'expense_share', 'dispute', 'settlement', 'group_history'] loop
    execute format('alter table ledger.%I enable row level security', t);
    execute format('create policy fn_read on ledger.%I for select to ledger_fn using (true)', t);
    execute format('create policy fn_add on ledger.%I for insert to ledger_fn with check (true)', t);
    execute format('grant select, insert on ledger.%I to ledger_fn', t);
  end loop;
  foreach t in array array['member', 'group_invite', 'expense', 'dispute', 'settlement'] loop
    execute format('create policy fn_change on ledger.%I for update to ledger_fn using (true) with check (true)', t);
    execute format('grant update on ledger.%I to ledger_fn', t);
  end loop;
end $$;

-- BR-10: leftover paise to the payer first, if included, then in joining order.
create function private.split(total bigint, payer uuid, among uuid[]) returns table (member_id uuid, share bigint) language sql stable set search_path = '' as $$
  select x.member_id, total / cardinality(among) + case when x.n <= total % cardinality(among) then 1 else 0 end
  from (select m.member_id, row_number() over (order by (m.member_id <> payer), m.join_order) as n from ledger.member m where m.member_id = any(among)) x
$$;

-- BR-11: what each person has put in, less their share, counting only agreed or acknowledged payments.
create function private.group_ledger(scope uuid) returns jsonb language sql stable set search_path = '' as $$
  select coalesce(jsonb_object_agg(m.member_id, (
    coalesce((select sum(case when v.payer = m.member_id then s.share_paise else 0 end) - sum(case when s.member_id = m.member_id then s.share_paise else 0 end)
      from ledger.expense e
      join ledger.expense_version v on v.expense_id = e.expense_id and v.version_no = e.version_no
      join ledger.expense_share s on s.expense_id = e.expense_id and s.version_no = e.version_no
      where e.scope_id = scope and not e.voided), 0)
    + coalesce((select sum(case when t.payer = m.member_id then t.amount_paise else -t.amount_paise end) from ledger.settlement t
      where t.scope_id = scope and t.status in ('confirmed', 'acknowledged') and m.member_id in (t.payer, t.receiver)), 0))::bigint), '{}')
  from ledger.member m where m.scope_id = scope
$$;

-- BR-12: hold only what is still owed, first against the payer of the disputed bill, then the largest amount due.
-- The app runs the same calculation; the shared cases check that they agree.
create function private.group_held(scope uuid, book jsonb) returns jsonb language plpgsql stable set search_path = '' as $$
declare
  held jsonb; debt jsonb; due jsonb; item record; h bigint; g bigint; who text;
begin
  select coalesce(jsonb_object_agg(key, 0), '{}'), coalesce(jsonb_object_agg(key, greatest(0, -value::bigint)), '{}'), coalesce(jsonb_object_agg(key, greatest(0, value::bigint)), '{}')
    into held, debt, due from jsonb_each_text(book);
  for item in
    select 1 as kind, e.seq, m.join_order, s.member_id as person, v.payer as creditor, s.share_paise as amount
    from ledger.expense e
    join ledger.expense_version v on v.expense_id = e.expense_id and v.version_no = e.version_no
    join ledger.expense_share s on s.expense_id = e.expense_id and s.version_no = e.version_no
    join ledger.member m on m.member_id = s.member_id
    cross join lateral (select bool_or(x.member_id = v.payer) as by_payer, array_agg(x.member_id) as by_who
      from ledger.dispute x where x.expense_id = e.expense_id and x.active) d
    where e.scope_id = scope and not e.voided and s.member_id <> v.payer and (d.by_payer or s.member_id = any(d.by_who))
    union all
    select 2, t.seq, 0, t.payer, t.receiver, t.amount_paise from ledger.settlement t where t.scope_id = scope and t.status = 'disputed'
    order by 1, 2, 3
  loop
    h := least(item.amount, (debt ->> item.person::text)::bigint);
    debt := jsonb_set(debt, array[item.person::text], to_jsonb((debt ->> item.person::text)::bigint - h));
    held := jsonb_set(held, array[item.person::text], to_jsonb((held ->> item.person::text)::bigint - h));
    for who in select m.member_id::text from ledger.member m where m.scope_id = scope
        order by (m.member_id <> item.creditor), case when m.member_id = item.creditor then 0 else -(due ->> m.member_id::text)::bigint end, m.join_order loop
      g := least(h, (due ->> who)::bigint);
      due := jsonb_set(due, array[who], to_jsonb((due ->> who)::bigint - g));
      held := jsonb_set(held, array[who], to_jsonb((held ->> who)::bigint + g));
      h := h - g;
    end loop;
  end loop;
  return held;
end $$;

-- Locks the group and returns the caller's place in it, whatever its state. Empty when they have none or have cut contact.
create function private.lock_group(scope uuid, person uuid) returns ledger.member language plpgsql set search_path = '' as $$
declare m ledger.member;
begin
  perform 1 from ledger.scope s where s.scope_id = scope and s.kind = 'group' for update;
  select * into m from ledger.member x where x.scope_id = scope and x.person_id = person and x.state in ('active', 'former');
  return m;
end $$;

create function private.group_state(scope uuid) returns text language sql stable set search_path = '' as $$
  select s.state from ledger.scope s where s.scope_id = scope
$$;

create function private.is_admin(m ledger.member) returns boolean language sql immutable set search_path = '' as $$
  select m.state = 'active' and m.role in ('owner', 'admin')
$$;

-- Guests and people who cut contact can't answer for themselves.
create function private.absent(member uuid) returns boolean language sql stable set search_path = '' as $$
  select m.person_id is null or m.state in ('disconnected', 'deleted') from ledger.member m where m.member_id = member
$$;

create function private.reserved(scope uuid, member uuid, as_payer boolean) returns bigint language sql stable set search_path = '' as $$
  select coalesce(sum(t.amount_paise), 0)::bigint from ledger.settlement t
  where t.scope_id = scope and t.status in ('pending', 'on_behalf') and case when as_payer then t.payer else t.receiver end = member
$$;

-- After every change: payments that no longer fit are set aside (BR-28), ownership and group state are kept right
-- (BR-30), and the change is numbered so that phones download it.
create function private.group_changed(scope uuid, subject uuid, actor uuid, act text) returns void language plpgsql set search_path = '' as $$
declare book jsonb := private.group_ledger(scope); t record; left_to_pay jsonb; due_left jsonb; now_state text; heir uuid;
begin
  left_to_pay := book;
  due_left := book;
  for t in select x.* from ledger.settlement x where x.scope_id = scope and x.status in ('pending', 'on_behalf') order by x.seq loop
    if t.amount_paise > -(left_to_pay ->> t.payer::text)::bigint or t.amount_paise > (due_left ->> t.receiver::text)::bigint then
      update ledger.settlement x set status = 'cannot_confirm', version_no = x.version_no + 1 where x.settlement_id = t.settlement_id;
      insert into ledger.group_history (scope_id, subject, action) values (scope, t.settlement_id, 'cannot_confirm');
    else
      left_to_pay := jsonb_set(left_to_pay, array[t.payer::text], to_jsonb((left_to_pay ->> t.payer::text)::bigint + t.amount_paise));
      due_left := jsonb_set(due_left, array[t.receiver::text], to_jsonb((due_left ->> t.receiver::text)::bigint - t.amount_paise));
    end if;
  end loop;
  -- Ownership passes to the longest-serving admin, then member, who has an account and is still in the group.
  if not exists (select 1 from ledger.member m where m.scope_id = scope and m.role = 'owner' and m.state = 'active') then
    update ledger.member m set role = 'member' where m.scope_id = scope and m.role = 'owner';
    select m.member_id into heir from ledger.member m where m.scope_id = scope and m.state = 'active' and m.person_id is not null
      order by (m.role <> 'admin'), m.join_order limit 1;
    update ledger.member m set role = 'owner' where m.member_id = heir;
  end if;
  now_state := private.group_state(scope);
  if now_state in ('active', 'closing') and not exists (select 1 from ledger.member m where m.scope_id = scope and m.state = 'active' and m.person_id is not null) then
    now_state := 'frozen'; -- Balances stay as they are and are never shown as settled.
  elsif now_state = 'closing'
     and not exists (select 1 from jsonb_each_text(book) b where b.value::bigint <> 0)
     and not exists (select 1 from ledger.dispute d join ledger.expense e on e.expense_id = d.expense_id where e.scope_id = scope and not e.voided and d.active)
     and not exists (select 1 from ledger.settlement x where x.scope_id = scope and x.status in ('pending', 'on_behalf', 'disputed', 'cannot_confirm')) then
    now_state := 'finalized';
  end if;
  update ledger.scope s set state = now_state, head_version = s.head_version + 1 where s.scope_id = scope;
  insert into ledger.group_history (scope_id, subject, member_id, action) values (scope, subject, actor, act);
end $$;

create function private.name_refusal(name text) returns jsonb language plpgsql stable set search_path = '' as $$
begin
  if name is null or char_length(btrim(name)) not between 1 and 60 then return private.refused('INVALID'); end if;
  return null;
end $$;

create function api.create_group(operation_id uuid, p_name text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; print bytea := private.print(p_name); again jsonb; scope uuid; place uuid;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null then return private.refused('INVALID'); end if;
  if private.name_refusal(p_name) is not null then return private.name_refusal(p_name); end if;
  again := private.repeat(operation_id, me.person, 'create_group', print);
  if again is not null then return again; end if;
  if not private.within(me.person, 'create_account', 20, interval '1 day') then return private.refused('RATE_LIMITED'); end if;
  insert into ledger.scope (kind) values ('group') returning scope_id into scope;
  insert into ledger.grp (scope_id, name) values (scope, btrim(p_name));
  insert into ledger.member (scope_id, person_id, role, join_order) values (scope, me.person, 'owner', 1) returning member_id into place;
  perform private.group_changed(scope, scope, place, 'create');
  return private.done(operation_id, me.person, 'create_group', print, jsonb_build_object('scope_id', scope, 'member_id', place));
end $$;

create function api.add_guest(operation_id uuid, p_scope uuid, p_name text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; print bytea := private.print(p_scope::text, p_name); again jsonb; mine ledger.member; guest uuid;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null then return private.refused('INVALID'); end if;
  if private.name_refusal(p_name) is not null then return private.name_refusal(p_name); end if;
  again := private.repeat(operation_id, me.person, 'add_guest', print);
  if again is not null then return again; end if;
  mine := private.lock_group(p_scope, me.person);
  if mine.member_id is null then return private.refused('NOT_FOUND'); end if;
  if not private.is_admin(mine) then return private.refused('FORBIDDEN'); end if;
  if private.group_state(p_scope) <> 'active' then return private.refused('SCOPE_CLOSED'); end if;
  if (select count(*) from ledger.member m where m.scope_id = p_scope) >= 50 then return private.refused('INVALID'); end if;
  insert into ledger.member (scope_id, guest_name, join_order)
    values (p_scope, btrim(p_name), (select max(m.join_order) + 1 from ledger.member m where m.scope_id = p_scope)) returning member_id into guest;
  perform private.group_changed(p_scope, guest, mine.member_id, 'add_guest');
  return private.done(operation_id, me.person, 'add_guest', print, jsonb_build_object('member_id', guest));
end $$;

create function api.create_group_invitation(operation_id uuid, p_scope uuid, p_guest uuid default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me record; print bytea := private.print(p_scope::text, p_guest::text); again jsonb; mine ledger.member; inv uuid; code text := '';
  alphabet constant text := '23456789ABCDEFGHJKLMNPQRSTUVWXYZ'; bytes bytea;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'create_group_invitation', print);
  if again is not null then return again; end if;
  mine := private.lock_group(p_scope, me.person);
  if mine.member_id is null then return private.refused('NOT_FOUND'); end if;
  if not private.is_admin(mine) then return private.refused('FORBIDDEN'); end if;
  -- A closing group takes no new people, but a guest may still be linked.
  if private.group_state(p_scope) not in ('active', 'closing') or (private.group_state(p_scope) = 'closing' and p_guest is null) then return private.refused('SCOPE_CLOSED'); end if;
  if p_guest is not null and not exists (select 1 from ledger.member m where m.member_id = p_guest and m.scope_id = p_scope and m.person_id is null) then
    return private.refused('NOT_FOUND');
  end if;
  bytes := sha256(uuid_send(gen_random_uuid()) || uuid_send(gen_random_uuid()));
  for i in 0..19 loop code := code || substr(alphabet, (get_byte(bytes, i) & 31) + 1, 1); end loop;
  insert into ledger.group_invite (scope_id, created_by, guest_member, code_hash, expires_at)
    values (p_scope, mine.member_id, p_guest, sha256(convert_to(code, 'UTF8')), now() + interval '24 hours') returning invite_id into inv;
  perform private.group_changed(p_scope, inv, mine.member_id, 'invite');
  return private.done(operation_id, me.person, 'create_group_invitation', print, jsonb_build_object('invitation_id', inv)) || jsonb_build_object('code', code);
end $$;

create function api.redeem_group_invitation(operation_id uuid, p_code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me record; code text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); print bytea; again jsonb;
  inv ledger.group_invite; failures integer;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null then return private.refused('INVALID'); end if;
  print := private.print(code);
  again := private.repeat(operation_id, me.person, 'redeem_group_invitation', print);
  if again is not null then return again; end if;
  select coalesce(sum(r.attempts), 0) into failures from ledger.rate_limit r
    where r.person_id = me.person and r.action = 'wrong_code' and r.window_start = date_bin(interval '1 hour', now(), timestamptz '2000-01-01');
  if failures >= 5 then return private.refused('RATE_LIMITED'); end if;
  select * into inv from ledger.group_invite i where i.code_hash = sha256(convert_to(code, 'UTF8'));
  if inv.invite_id is not null then
    perform 1 from ledger.scope s where s.scope_id = inv.scope_id for update;
    select * into inv from ledger.group_invite i where i.invite_id = inv.invite_id;
  end if;
  if inv.invite_id is null or inv.expires_at <= now() or inv.redeemed_by is not null or inv.revoked_at is not null
     or exists (select 1 from ledger.member m where m.scope_id = inv.scope_id and m.person_id = me.person) then
    perform private.within(me.person, 'wrong_code', 5, interval '1 hour');
    insert into ledger.security_event (person_id, kind) values (me.person, 'invitation_not_accepted');
    return private.refused('CODE_NOT_ACCEPTED');
  end if;
  update ledger.group_invite i set redeemed_by = me.person where i.invite_id = inv.invite_id;
  perform private.group_changed(inv.scope_id, inv.invite_id, null, 'redeem');
  -- The joiner learns the group's name and who invited them, and nothing else until an admin allows it (RT-11).
  return private.done(operation_id, me.person, 'redeem_group_invitation', print, jsonb_build_object(
    'invitation_id', inv.invite_id,
    'group_name', (select g.name from ledger.grp g where g.scope_id = inv.scope_id),
    'inviter_name', (select n.display_name from ledger.person_profile n join ledger.member m on m.person_id = n.person_id where m.member_id = inv.created_by),
    'check_code', private.check_code(inv.invite_id, me.person)));
end $$;

-- Approval refuses the invitation, or lets the person in: as a new member, or in a guest's place with that guest's history.
create function api.decide_group_join(operation_id uuid, p_invitation uuid, p_approve boolean, p_codes_matched boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; print bytea := private.print(p_invitation::text, p_approve::text, p_codes_matched::text); again jsonb; inv ledger.group_invite; mine ledger.member; joined uuid;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null or p_approve is null or (p_approve and p_codes_matched is not true) then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'decide_group_join', print);
  if again is not null then return again; end if;
  select * into inv from ledger.group_invite i where i.invite_id = p_invitation;
  mine := private.lock_group(inv.scope_id, me.person);
  if mine.member_id is null or not private.is_admin(mine) then return private.refused('NOT_FOUND'); end if;
  select * into inv from ledger.group_invite i where i.invite_id = p_invitation;
  if inv.redeemed_by is null or inv.approved_at is not null or inv.revoked_at is not null or inv.expires_at <= now() then return private.refused('OUTDATED'); end if;
  if not p_approve then
    update ledger.group_invite i set revoked_at = now() where i.invite_id = p_invitation;
    perform private.group_changed(inv.scope_id, inv.invite_id, mine.member_id, 'refuse_join');
    return private.done(operation_id, me.person, 'decide_group_join', print, '{}');
  end if;
  if private.group_state(inv.scope_id) not in ('active', 'closing') then return private.refused('SCOPE_CLOSED'); end if;
  if exists (select 1 from ledger.member m where m.scope_id = inv.scope_id and m.person_id = inv.redeemed_by) then return private.refused('OUTDATED'); end if;
  if inv.guest_member is not null then
    update ledger.member m set person_id = inv.redeemed_by, guest_name = null where m.member_id = inv.guest_member and m.person_id is null returning m.member_id into joined;
    if joined is null then return private.refused('OUTDATED'); end if;
  else
    insert into ledger.member (scope_id, person_id, join_order)
      values (inv.scope_id, inv.redeemed_by, (select max(m.join_order) + 1 from ledger.member m where m.scope_id = inv.scope_id)) returning member_id into joined;
  end if;
  update ledger.group_invite i set approved_at = now() where i.invite_id = p_invitation;
  perform private.group_changed(inv.scope_id, joined, mine.member_id, 'join');
  return private.done(operation_id, me.person, 'decide_group_join', print, jsonb_build_object('member_id', joined));
end $$;

create function api.revoke_group_invitation(operation_id uuid, p_invitation uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; print bytea := private.print(p_invitation::text); again jsonb; inv ledger.group_invite; mine ledger.member;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'revoke_group_invitation', print);
  if again is not null then return again; end if;
  select * into inv from ledger.group_invite i where i.invite_id = p_invitation;
  mine := private.lock_group(inv.scope_id, me.person);
  if mine.member_id is null or not private.is_admin(mine) then return private.refused('NOT_FOUND'); end if;
  select * into inv from ledger.group_invite i where i.invite_id = p_invitation;
  if inv.approved_at is not null or inv.revoked_at is not null then return private.refused('OUTDATED'); end if;
  update ledger.group_invite i set revoked_at = now() where i.invite_id = p_invitation;
  perform private.group_changed(inv.scope_id, inv.invite_id, mine.member_id, 'revoke_invite');
  return private.done(operation_id, me.person, 'revoke_group_invitation', print, '{}');
end $$;

-- Adds one version of a bill with its shares. The caller has already checked who may.
create function private.add_version(expense uuid, version integer, payer uuid, amount bigint, day date, what text, among uuid[], actor uuid) returns void
language sql set search_path = '' as $$
  insert into ledger.expense_version (expense_id, version_no, payer, amount_paise, expense_date, description, changed_by)
    values (expense, version, payer, amount, day, what, actor);
  insert into ledger.expense_share (expense_id, version_no, member_id, share_paise)
    select expense, version, s.member_id, s.share from private.split(amount, payer, among) s;
$$;

create function api.record_expense(operation_id uuid, p_scope uuid, p_expense uuid, p_payer uuid, p_amount text, p_date date, p_description text, p_among uuid[]) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me record; print bytea := private.print(p_scope::text, p_expense::text, p_payer::text, p_amount, p_date::text, p_description, p_among::text);
  again jsonb; mine ledger.member; bad jsonb; people integer;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null or p_expense is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'record_expense', print);
  if again is not null then return again; end if;
  bad := private.details_refusal(p_amount, p_date, p_description);
  if bad is not null then return bad; end if;
  mine := private.lock_group(p_scope, me.person);
  if mine.member_id is null then return private.refused('NOT_FOUND'); end if;
  if mine.state <> 'active' then return private.refused('FORBIDDEN'); end if;
  if private.group_state(p_scope) <> 'active' then return private.refused('SCOPE_CLOSED'); end if;
  select count(*) into people from ledger.member m where m.member_id = any(p_among) and m.scope_id = p_scope and m.state = 'active';
  if people = 0 or people <> cardinality(p_among) or p_amount::bigint < people
     or not exists (select 1 from ledger.member m where m.member_id = p_payer and m.scope_id = p_scope and m.state = 'active') then
    return private.refused('INVALID');
  end if;
  if exists (select 1 from ledger.expense e where e.expense_id = p_expense) then return private.refused('INVALID'); end if;
  insert into ledger.expense (expense_id, scope_id, created_by) values (p_expense, p_scope, mine.member_id);
  perform private.add_version(p_expense, 1, p_payer, p_amount::bigint, p_date, p_description, p_among, mine.member_id);
  perform private.group_changed(p_scope, p_expense, mine.member_id, 'expense');
  return private.done(operation_id, me.person, 'record_expense', print, jsonb_build_object('expense_id', p_expense));
end $$;

-- Changes or voids a bill. Disputes stay with it (BR-23), shares of people who left can't grow (BR-21), and nobody who
-- left can be made worse off (BR-29).
create function api.change_expense(operation_id uuid, p_expense uuid, p_expected integer, p_void boolean, p_amount text default null, p_date date default null,
  p_description text default null, p_among uuid[] default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me record; print bytea := private.print(p_expense::text, p_expected::text, p_void::text, p_amount, p_date::text, p_description, p_among::text);
  again jsonb; mine ledger.member; e ledger.expense; v ledger.expense_version; bad jsonb; scope uuid; before jsonb; after jsonb; people integer;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null or p_void is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'change_expense', print);
  if again is not null then return again; end if;
  select x.scope_id into scope from ledger.expense x where x.expense_id = p_expense;
  mine := private.lock_group(scope, me.person);
  if mine.member_id is null then return private.refused('NOT_FOUND'); end if;
  select * into e from ledger.expense x where x.expense_id = p_expense;
  select * into v from ledger.expense_version x where x.expense_id = p_expense and x.version_no = e.version_no;
  if e.voided or e.version_no is distinct from p_expected then return private.refused('OUTDATED'); end if;
  if private.group_state(scope) not in ('active', 'closing') then return private.refused('SCOPE_CLOSED'); end if;
  if mine.member_id <> v.payer and (mine.state <> 'active' or mine.member_id <> e.created_by) then return private.refused('FORBIDDEN'); end if;
  before := private.group_ledger(scope);
  if not p_void then
    bad := private.details_refusal(p_amount, p_date, p_description);
    if bad is not null then return bad; end if;
    select count(*) into people from ledger.member m where m.member_id = any(p_among) and m.scope_id = scope;
    if people = 0 or people <> cardinality(p_among) or p_amount::bigint < people then return private.refused('INVALID'); end if;
    -- Someone no longer here can keep or lose a share, never gain one.
    if exists (select 1 from private.split(p_amount::bigint, v.payer, p_among) n join ledger.member m on m.member_id = n.member_id
        where m.state <> 'active' and n.share > coalesce((select s.share_paise from ledger.expense_share s
          where s.expense_id = p_expense and s.version_no = e.version_no and s.member_id = n.member_id), 0)) then
      return private.refused('FORMER_PROTECTED');
    end if;
    if mine.state <> 'active' and (p_amount::bigint > v.amount_paise or exists (
        select 1 from unnest(p_among) a where not exists (select 1 from ledger.expense_share s where s.expense_id = p_expense and s.version_no = e.version_no and s.member_id = a))) then
      return private.refused('FORBIDDEN');
    end if;
    perform private.add_version(p_expense, e.version_no + 1, v.payer, p_amount::bigint, p_date, p_description, p_among, mine.member_id);
    update ledger.expense x set version_no = x.version_no + 1 where x.expense_id = p_expense;
  else
    update ledger.expense x set voided = true, version_no = x.version_no + 1 where x.expense_id = p_expense;
    perform private.add_version(p_expense, e.version_no + 1, v.payer, v.amount_paise, v.expense_date, v.description,
      (select array_agg(s.member_id) from ledger.expense_share s where s.expense_id = p_expense and s.version_no = e.version_no), mine.member_id);
  end if;
  after := private.group_ledger(scope);
  -- A former payer changing their own bill may lower only their own position.
  if exists (select 1 from ledger.member m where m.scope_id = scope and m.state <> 'active' and m.member_id <> mine.member_id
      and (after ->> m.member_id::text)::bigint < (before ->> m.member_id::text)::bigint) then
    raise exception using errcode = 'P0001', message = 'FORMER_PROTECTED';
  end if;
  -- A dispute ends when its person is no longer part of the bill.
  update ledger.dispute d set active = false where d.expense_id = p_expense and d.active and not p_void and d.member_id <> v.payer
    and not d.member_id = any(p_among);
  perform private.group_changed(scope, p_expense, mine.member_id, case when p_void then 'void' else 'correct' end);
  return private.done(operation_id, me.person, 'change_expense', print, jsonb_build_object('expense_id', p_expense));
exception when raise_exception then
  if sqlerrm = 'FORMER_PROTECTED' then return private.refused('FORMER_PROTECTED'); end if;
  raise;
end $$;

create function api.set_expense_dispute(operation_id uuid, p_expense uuid, p_on boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; print bytea := private.print(p_expense::text, p_on::text); again jsonb; mine ledger.member; e ledger.expense; scope uuid;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null or p_on is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'set_expense_dispute', print);
  if again is not null then return again; end if;
  select x.scope_id into scope from ledger.expense x where x.expense_id = p_expense;
  mine := private.lock_group(scope, me.person);
  if mine.member_id is null then return private.refused('NOT_FOUND'); end if;
  select * into e from ledger.expense x where x.expense_id = p_expense;
  if e.voided or private.group_state(scope) = 'finalized' then return private.refused('OUTDATED'); end if;
  if not exists (select 1 from ledger.expense_version v where v.expense_id = p_expense and v.version_no = e.version_no and v.payer = mine.member_id)
     and not exists (select 1 from ledger.expense_share s where s.expense_id = p_expense and s.version_no = e.version_no and s.member_id = mine.member_id) then
    return private.refused('FORBIDDEN');
  end if;
  insert into ledger.dispute as d (expense_id, member_id, active) values (p_expense, mine.member_id, p_on)
    on conflict (expense_id, member_id) do update set active = excluded.active;
  perform private.group_changed(scope, p_expense, mine.member_id, case when p_on then 'dispute' else 'withdraw_dispute' end);
  return private.done(operation_id, me.person, 'set_expense_dispute', print, '{}');
end $$;

-- BR-14 and BR-20. [p_replaces] links the part that still fits of a payment that could not be confirmed (BR-28).
create function api.record_settlement(operation_id uuid, p_scope uuid, p_settlement uuid, p_payer uuid, p_receiver uuid, p_amount text, p_date date, p_replaces uuid default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me record; print bytea := private.print(p_scope::text, p_settlement::text, p_payer::text, p_receiver::text, p_amount, p_date::text, p_replaces::text);
  again jsonb; mine ledger.member; bad jsonb; book jsonb; held jsonb; free bigint; kind text;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null or p_settlement is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'record_settlement', print);
  if again is not null then return again; end if;
  bad := private.details_refusal(p_amount, p_date, null);
  if bad is not null then return bad; end if;
  mine := private.lock_group(p_scope, me.person);
  if mine.member_id is null then return private.refused('NOT_FOUND'); end if;
  if private.group_state(p_scope) = 'finalized' then return private.refused('SCOPE_CLOSED'); end if;
  if p_payer = p_receiver or exists (select 1 from ledger.settlement t where t.settlement_id = p_settlement)
     or (select count(*) from ledger.member m where m.scope_id = p_scope and m.member_id in (p_payer, p_receiver)) <> 2 then
    return private.refused('INVALID');
  end if;
  -- A person records what they paid or received. Others may only record for someone who can't answer.
  if mine.member_id not in (p_payer, p_receiver) and (mine.state <> 'active' or not private.absent(p_receiver)) then return private.refused('FORBIDDEN'); end if;
  book := private.group_ledger(p_scope);
  held := private.group_held(p_scope, book);
  free := least(
    -((book ->> p_payer::text)::bigint - (held ->> p_payer::text)::bigint) - private.reserved(p_scope, p_payer, true),
    (book ->> p_receiver::text)::bigint - (held ->> p_receiver::text)::bigint - private.reserved(p_scope, p_receiver, false));
  if p_amount::bigint > free then return private.answer('refused', jsonb_build_object('code', 'LIMIT', 'available', greatest(free, 0)::text)); end if;
  kind := case when mine.member_id = p_receiver then 'confirmed' when private.absent(p_receiver) then 'on_behalf' else 'pending' end;
  if p_replaces is not null and not exists (select 1 from ledger.settlement t where t.settlement_id = p_replaces and t.scope_id = p_scope
      and t.status = 'cannot_confirm' and t.payer = p_payer and t.receiver = p_receiver) then
    return private.refused('OUTDATED');
  end if;
  insert into ledger.settlement (settlement_id, scope_id, payer, receiver, recorded_by, amount_paise, paid_date, status)
    values (p_settlement, p_scope, p_payer, p_receiver, mine.member_id, p_amount::bigint, p_date, kind);
  update ledger.settlement t set status = 'replaced', replaced_by = p_settlement, version_no = t.version_no + 1 where t.settlement_id = p_replaces;
  perform private.group_changed(p_scope, p_settlement, mine.member_id, 'pay');
  return private.done(operation_id, me.person, 'record_settlement', print, jsonb_build_object('settlement_id', p_settlement, 'status', kind));
end $$;

-- Every later step on a payment (BR-20, BR-26, BR-27, BR-28). Nobody confirms their own payment or another person's receipt.
create function api.decide_settlement(operation_id uuid, p_settlement uuid, p_expected integer, p_decision text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me record; print bytea := private.print(p_settlement::text, p_expected::text, p_decision); again jsonb; mine ledger.member; t ledger.settlement;
  scope uuid; book jsonb; independent boolean; party boolean; became text; asked uuid;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null or p_decision is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'decide_settlement', print);
  if again is not null then return again; end if;
  select x.scope_id into scope from ledger.settlement x where x.settlement_id = p_settlement;
  mine := private.lock_group(scope, me.person);
  if mine.member_id is null then return private.refused('NOT_FOUND'); end if;
  select * into t from ledger.settlement x where x.settlement_id = p_settlement;
  if t.version_no is distinct from p_expected then return private.refused('OUTDATED'); end if;
  if private.group_state(scope) = 'finalized' then return private.refused('SCOPE_CLOSED'); end if;
  independent := private.is_admin(mine) and mine.member_id not in (t.payer, t.receiver, t.recorded_by);
  party := mine.member_id in (t.payer, t.receiver);
  book := private.group_ledger(scope);
  asked := t.reversal_asked_by;

  if p_decision = 'confirm' then
    if mine.member_id <> t.receiver then return private.refused('FORBIDDEN'); end if;
    if t.status not in ('pending', 'on_behalf', 'acknowledged', 'disputed') then return private.refused('OUTDATED'); end if;
    -- An acknowledged payment already counts; the others must still fit what is owed.
    if t.status <> 'acknowledged' and (t.amount_paise > -(book ->> t.payer::text)::bigint or t.amount_paise > (book ->> t.receiver::text)::bigint) then
      return private.refused('LIMIT');
    end if;
    became := 'confirmed';
  elsif p_decision = 'reject' then
    if t.status not in ('pending', 'on_behalf') then return private.refused('OUTDATED'); end if;
    if mine.member_id <> t.receiver and not (t.status = 'on_behalf' and independent) then return private.refused('FORBIDDEN'); end if;
    became := 'rejected';
  elsif p_decision = 'cancel' then
    if t.status not in ('pending', 'on_behalf') then return private.refused('OUTDATED'); end if;
    if mine.member_id <> t.recorded_by then return private.refused('FORBIDDEN'); end if;
    became := 'cancelled';
  elsif p_decision = 'acknowledge' then
    if t.status <> 'on_behalf' then return private.refused('OUTDATED'); end if;
    if not independent then return private.refused('FORBIDDEN'); end if;
    if t.amount_paise > -(book ->> t.payer::text)::bigint or t.amount_paise > (book ->> t.receiver::text)::bigint then return private.refused('LIMIT'); end if;
    became := 'acknowledged';
  elsif p_decision = 'withdraw_acknowledgement' then
    if t.status <> 'acknowledged' then return private.refused('OUTDATED'); end if;
    -- Never on an admin's word alone if it would leave someone who left worse off (BR-27, BR-29).
    if not independent or exists (select 1 from ledger.member m where m.member_id = t.payer and m.state <> 'active') then return private.refused('FORBIDDEN'); end if;
    became := 'on_behalf';
  elsif p_decision = 'dispute' then
    if t.status <> 'acknowledged' then return private.refused('OUTDATED'); end if;
    if mine.member_id <> t.receiver then return private.refused('FORBIDDEN'); end if;
    became := 'disputed';
  elsif p_decision = 'reverse' then
    if t.status not in ('confirmed', 'disputed') then return private.refused('OUTDATED'); end if;
    if not party then return private.refused('FORBIDDEN'); end if;
    -- Payer and receiver must both ask. Nobody approves their own request.
    if asked is null or asked = mine.member_id then
      became := t.status; asked := mine.member_id;
    else
      became := 'reversed';
    end if;
  elsif p_decision in ('not_paid', 'tracked_elsewhere') then
    if t.status <> 'cannot_confirm' then return private.refused('OUTDATED'); end if;
    if not party and mine.member_id <> t.recorded_by then return private.refused('FORBIDDEN'); end if;
    became := 'closed';
  else
    return private.refused('INVALID');
  end if;

  update ledger.settlement x set status = became, version_no = x.version_no + 1,
    reversal_asked_by = case when p_decision = 'reverse' then asked else null end
    where x.settlement_id = p_settlement;
  perform private.group_changed(scope, p_settlement, mine.member_id, p_decision);
  return private.done(operation_id, me.person, 'decide_settlement', print, jsonb_build_object('status', became));
end $$;

-- Leaving, removing, roles, closing and cutting contact.
create function api.manage_group(operation_id uuid, p_scope uuid, p_action text, p_member uuid default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; print bytea := private.print(p_scope::text, p_action, p_member::text); again jsonb; mine ledger.member; other ledger.member;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null or p_action is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'manage_group', print);
  if again is not null then return again; end if;
  mine := private.lock_group(p_scope, me.person);
  if mine.member_id is null then return private.refused('NOT_FOUND'); end if;
  if p_member is not null then select * into other from ledger.member m where m.member_id = p_member and m.scope_id = p_scope; end if;

  if p_action = 'leave' then
    if mine.state <> 'active' then return private.refused('OUTDATED'); end if;
    if mine.role = 'owner' then return private.refused('TRANSFER_FIRST'); end if;
    update ledger.member m set state = 'former', role = 'member' where m.member_id = mine.member_id;
  elsif p_action = 'disconnect' then
    update ledger.settlement t set status = 'cancelled', version_no = t.version_no + 1
      where t.scope_id = p_scope and t.status = 'pending' and mine.member_id in (t.payer, t.receiver);
    update ledger.member m set state = 'disconnected' where m.member_id = mine.member_id;
  elsif p_action = 'remove' then
    if not private.is_admin(mine) or other.member_id is null or other.role = 'owner' or other.member_id = mine.member_id then return private.refused('FORBIDDEN'); end if;
    if other.state <> 'active' then return private.refused('OUTDATED'); end if;
    update ledger.member m set state = 'former', role = 'member' where m.member_id = p_member;
  elsif p_action in ('make_admin', 'make_member', 'make_owner') then
    if mine.role <> 'owner' or other.member_id is null or other.member_id = mine.member_id or other.state <> 'active' or other.person_id is null then
      return private.refused('FORBIDDEN');
    end if;
    if p_action = 'make_owner' then update ledger.member m set role = 'admin' where m.member_id = mine.member_id; end if;
    update ledger.member m set role = substr(p_action, 6) where m.member_id = p_member;
  elsif p_action = 'close' then
    if mine.role <> 'owner' then return private.refused('FORBIDDEN'); end if;
    if private.group_state(p_scope) <> 'active' then return private.refused('OUTDATED'); end if;
    update ledger.scope s set state = 'closing' where s.scope_id = p_scope;
    update ledger.group_invite i set revoked_at = now() where i.scope_id = p_scope and i.approved_at is null and i.revoked_at is null and i.guest_member is null;
  else
    return private.refused('INVALID');
  end if;
  perform private.group_changed(p_scope, coalesce(p_member, mine.member_id), mine.member_id, p_action);
  return private.done(operation_id, me.person, 'manage_group', print, '{}');
end $$;

-- A whole group as one snapshot when anything changed. Someone who left sees only what concerns them (FR-39).
create function api.group_pull(p_positions jsonb) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare me uuid := private.me(); result jsonb := '[]'; g record; records jsonb; former boolean; book jsonb;
begin
  if me is null then return jsonb_build_object('status', 'refused', 'code', 'SIGNED_OUT'); end if;
  for g in select s.scope_id, s.state, s.head_version, x.name, m.member_id, m.state as mine, m.role
      from ledger.member m join ledger.scope s on s.scope_id = m.scope_id join ledger.grp x on x.scope_id = m.scope_id
      where m.person_id = me and m.state in ('active', 'former') loop
    records := '[]';
    if g.head_version > coalesce((p_positions ->> g.scope_id::text)::bigint, 0) then
      former := g.mine = 'former';
      book := private.group_ledger(g.scope_id);
      select jsonb_agg(jsonb_build_object('type', r.type, 'id', r.id, 'version', g.head_version, 'content', r.content)) into records from (
        select 'group' as type, g.scope_id as id, jsonb_build_object('name', g.name, 'state', g.state, 'me', g.member_id) as content
        union all
        select 'member', m.member_id, jsonb_build_object('order', m.join_order, 'state', m.state, 'role', m.role, 'guest', m.person_id is null,
            'name', coalesce(m.guest_name, (select n.display_name from ledger.person_profile n where n.person_id = m.person_id)))
          from ledger.member m where m.scope_id = g.scope_id
        union all
        select 'expense', e.expense_id, jsonb_build_object('seq', e.seq, 'version', e.version_no, 'voided', e.voided, 'payer', v.payer,
            'created_by', e.created_by, 'amount', v.amount_paise::text, 'date', v.expense_date, 'description', v.description,
            'shares', (select jsonb_object_agg(s.member_id, s.share_paise::text) from ledger.expense_share s where s.expense_id = e.expense_id and s.version_no = e.version_no),
            'disputes', coalesce((select jsonb_agg(d.member_id order by d.seq) from ledger.dispute d where d.expense_id = e.expense_id and d.active), '[]'))
          from ledger.expense e join ledger.expense_version v on v.expense_id = e.expense_id and v.version_no = e.version_no
          where e.scope_id = g.scope_id and (not former or v.payer = g.member_id
            or exists (select 1 from ledger.expense_share s where s.expense_id = e.expense_id and s.member_id = g.member_id))
        union all
        select 'settlement', t.settlement_id, jsonb_build_object('seq', t.seq, 'version', t.version_no, 'payer', t.payer, 'receiver', t.receiver,
            'recorded_by', t.recorded_by, 'amount', t.amount_paise::text, 'date', t.paid_date, 'status', t.status, 'reversal_asked_by', t.reversal_asked_by)
          from ledger.settlement t where t.scope_id = g.scope_id and (not former or g.member_id in (t.payer, t.receiver, t.recorded_by))
        union all
        -- A former member can't work out the balances from a partial list, so they are given their own.
        select 'position', g.member_id, jsonb_build_object('ledger', book ->> g.member_id::text,
            'held', private.group_held(g.scope_id, book) ->> g.member_id::text)
          where former
        union all
        select 'invitation', i.invite_id, jsonb_build_object(
            'state', case when i.approved_at is not null then 'approved' when i.revoked_at is not null then 'revoked' when i.redeemed_by is not null then 'redeemed' else 'open' end,
            'guest', i.guest_member,
            'name', (select n.display_name from ledger.person_profile n where n.person_id = i.redeemed_by),
            'check_code', case when i.redeemed_by is not null then private.check_code(i.invite_id, i.redeemed_by) end)
          from ledger.group_invite i where i.scope_id = g.scope_id and g.mine = 'active' and g.role in ('owner', 'admin')
      ) r;
    end if;
    result := result || jsonb_build_object('scope_id', g.scope_id, 'position', g.head_version, 'snapshot', true, 'records', coalesce(records, '[]'));
  end loop;
  return jsonb_build_object('status', 'applied', 'scopes', result);
end $$;

grant execute on function private.split(bigint, uuid, uuid[]), private.group_ledger(uuid), private.group_held(uuid, jsonb), private.lock_group(uuid, uuid),
  private.group_state(uuid), private.is_admin(ledger.member), private.absent(uuid), private.reserved(uuid, uuid, boolean),
  private.group_changed(uuid, uuid, uuid, text), private.name_refusal(text), private.add_version(uuid, integer, uuid, bigint, date, text, uuid[], uuid),
  private.check_code(uuid, uuid), private.me() to ledger_fn;

grant execute on all functions in schema api to authenticated; -- Granted while we still own the new ones.
grant create on schema api to ledger_fn; -- Needed only to hand over ownership.
grant usage on schema api to ledger_fn;
do $$
declare f regprocedure;
begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'api'::regnamespace and p.proowner = current_user::regrole and p.proname <> 'request_deletion' loop
    execute format('alter function %s owner to ledger_fn', f);
  end loop;
end $$;
revoke create on schema api from ledger_fn;
revoke usage on schema api from ledger_fn;

-- Account deletion now covers groups too: the same function, with one added step before the person's name is removed.
create function private.leave_groups(person uuid) returns void language plpgsql set search_path = '' as $$
declare m record;
begin
  for m in select x.* from ledger.member x where x.person_id = person order by x.scope_id loop
    perform 1 from ledger.scope s where s.scope_id = m.scope_id for update;
    update ledger.settlement t set status = 'cancelled', version_no = t.version_no + 1
      where t.scope_id = m.scope_id and t.status = 'pending' and m.member_id in (t.payer, t.receiver);
    update ledger.expense_version v set description = null where v.changed_by = m.member_id and v.description is not null;
    update ledger.member x set state = 'deleted' where x.member_id = m.member_id;
    perform private.group_changed(m.scope_id, m.member_id, m.member_id, 'deleted');
  end loop;
  for m in select i.* from ledger.group_invite i where i.redeemed_by = person and i.approved_at is null and i.revoked_at is null loop
    perform 1 from ledger.scope s where s.scope_id = m.scope_id for update;
    update ledger.group_invite i set revoked_at = now() where i.invite_id = m.invite_id;
    perform private.group_changed(m.scope_id, m.invite_id, null, 'revoke_invite');
  end loop;
end $$;

create function private.on_account_deleted() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.leave_groups(new.person_id);
  return new;
end $$;
revoke execute on function private.on_account_deleted() from public;
create trigger leave_groups after update of state on ledger.app_user
  for each row when (new.state = 'deleted' and old.state <> 'deleted') execute function private.on_account_deleted();
