-- One group code that several people can use, shown as a QR code, and members adding people themselves (owner's
-- request, 2026-12-29). Each person who uses the code still waits for an admin's approval, as a request of their own.

alter table ledger.group_invite add column reusable boolean not null default false;
alter table ledger.group_invite add column from_invite uuid references ledger.group_invite;

grant create on schema api to ledger_fn; -- Needed only to hand over ownership and replace.

create function api.create_group_code(operation_id uuid, p_scope uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me record; print bytea := private.print(p_scope::text); again jsonb; mine ledger.member; inv uuid; code text := '';
  alphabet constant text := '23456789ABCDEFGHJKLMNPQRSTUVWXYZ'; bytes bytea;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'create_group_code', print);
  if again is not null then return again; end if;
  mine := private.lock_group(p_scope, me.person);
  if mine.member_id is null then return private.refused('NOT_FOUND'); end if;
  if not private.is_admin(mine) then return private.refused('FORBIDDEN'); end if;
  if private.group_state(p_scope) <> 'active' then return private.refused('SCOPE_CLOSED'); end if;
  -- A new code ends the one before it. Requests already made stay.
  update ledger.group_invite i set revoked_at = now() where i.scope_id = p_scope and i.reusable and i.revoked_at is null;
  bytes := sha256(uuid_send(gen_random_uuid()) || uuid_send(gen_random_uuid()));
  for i in 0..19 loop code := code || substr(alphabet, (get_byte(bytes, i) & 31) + 1, 1); end loop;
  insert into ledger.group_invite (scope_id, created_by, reusable, code_hash, expires_at)
    values (p_scope, mine.member_id, true, sha256(convert_to(code, 'UTF8')), now() + interval '24 hours') returning invite_id into inv;
  perform private.group_changed(p_scope, inv, mine.member_id, 'invite');
  return private.done(operation_id, me.person, 'create_group_code', print, jsonb_build_object('invitation_id', inv)) || jsonb_build_object('code', code);
end $$;
revoke execute on function api.create_group_code(uuid, uuid) from public;
grant execute on function api.create_group_code(uuid, uuid) to authenticated;
alter function api.create_group_code(uuid, uuid) owner to ledger_fn;

set role ledger_fn;

create or replace function api.redeem_group_invitation(operation_id uuid, p_code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me record; inviter uuid; code text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); print bytea; again jsonb;
  door ledger.group_invite; asked uuid; failures integer;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  select * into door from ledger.group_invite i where i.code_hash = sha256(convert_to(code, 'UTF8'));
  select m.person_id into inviter from ledger.member m where m.member_id = door.created_by;
  if exists (select 1 from ledger.block b where b.active
      and ((b.blocker_id = inviter and b.blocked_id = me.person) or (b.blocker_id = me.person and b.blocked_id = inviter)))
     and not exists (select 1 from ledger.operation o where o.operation_id = redeem_group_invitation.operation_id) then
    return private.refused('CODE_NOT_ACCEPTED');
  end if;
  if door.reusable is not true then return private.redeem_group_invitation(operation_id, p_code); end if;
  if operation_id is null then return private.refused('INVALID'); end if;
  print := private.print(code);
  again := private.repeat(operation_id, me.person, 'redeem_group_invitation', print);
  if again is not null then return again; end if;
  select coalesce(sum(r.attempts), 0) into failures from ledger.rate_limit r
    where r.person_id = me.person and r.action = 'wrong_code' and r.window_start = date_bin(interval '1 hour', now(), timestamptz '2000-01-01');
  if failures >= 5 then return private.refused('RATE_LIMITED'); end if;
  perform 1 from ledger.scope s where s.scope_id = door.scope_id for update;
  select * into door from ledger.group_invite i where i.invite_id = door.invite_id;
  -- Someone an admin turned away can't ask again with the same code.
  if door.expires_at <= now() or door.revoked_at is not null or private.group_state(door.scope_id) <> 'active'
     or exists (select 1 from ledger.member m where m.scope_id = door.scope_id and m.person_id = me.person)
     or exists (select 1 from ledger.group_invite i where i.from_invite = door.invite_id and i.redeemed_by = me.person and i.revoked_at is not null) then
    perform private.within(me.person, 'wrong_code', 5, interval '1 hour');
    insert into ledger.security_event (person_id, kind) values (me.person, 'invitation_not_accepted');
    return private.refused('CODE_NOT_ACCEPTED');
  end if;
  select i.invite_id into asked from ledger.group_invite i
    where i.scope_id = door.scope_id and i.redeemed_by = me.person and i.approved_at is null and i.revoked_at is null and i.expires_at > now() limit 1;
  if asked is null then
    if (select count(*) from ledger.member m where m.scope_id = door.scope_id)
       + (select count(*) from ledger.group_invite i where i.scope_id = door.scope_id and i.from_invite is not null and i.approved_at is null and i.revoked_at is null and i.expires_at > now()) >= 50 then
      return private.refused('LIMIT');
    end if;
    insert into ledger.group_invite (scope_id, created_by, from_invite, code_hash, expires_at, redeemed_by)
      values (door.scope_id, door.created_by, door.invite_id, sha256(uuid_send(gen_random_uuid())), now() + interval '7 days', me.person) returning invite_id into asked;
    perform private.group_changed(door.scope_id, asked, null, 'redeem');
  end if;
  return private.done(operation_id, me.person, 'redeem_group_invitation', print, jsonb_build_object(
    'invitation_id', asked,
    'group_name', (select g.name from ledger.grp g where g.scope_id = door.scope_id),
    'inviter_name', (select n.display_name from ledger.person_profile n where n.person_id = inviter),
    'check_code', private.check_code(asked, me.person)));
end $$;

-- Any active member may add a name, or someone they are linked with. Turning a named person into an account is
-- still for admins, as it hands that person's bills to someone.
create or replace function api.add_guest(operation_id uuid, p_scope uuid, p_name text) returns jsonb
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
  if mine.state <> 'active' then return private.refused('FORBIDDEN'); end if;
  if private.group_state(p_scope) <> 'active' then return private.refused('SCOPE_CLOSED'); end if;
  if (select count(*) from ledger.member m where m.scope_id = p_scope) >= 50 then return private.refused('INVALID'); end if;
  insert into ledger.member (scope_id, guest_name, join_order)
    values (p_scope, btrim(p_name), (select max(m.join_order) + 1 from ledger.member m where m.scope_id = p_scope)) returning member_id into guest;
  perform private.group_changed(p_scope, guest, mine.member_id, 'add_guest');
  return private.done(operation_id, me.person, 'add_guest', print, jsonb_build_object('member_id', guest));
end $$;

create or replace function api.add_linked_member(operation_id uuid, p_scope uuid, p_account uuid, p_guest uuid default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; print bytea := private.print(p_scope::text, p_account::text, p_guest::text); again jsonb; mine ledger.member; there ledger.member; other uuid; joined uuid;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null or p_account is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'add_linked_member', print);
  if again is not null then return again; end if;
  mine := private.lock_group(p_scope, me.person);
  if mine.member_id is null then return private.refused('NOT_FOUND'); end if;
  if mine.state <> 'active' or (p_guest is not null and not private.is_admin(mine)) then return private.refused('FORBIDDEN'); end if;
  if private.group_state(p_scope) <> 'active' then return private.refused('SCOPE_CLOSED'); end if;
  select p.person_id into other from ledger.participant p join ledger.participant me_there on me_there.scope_id = p.scope_id
    where p.scope_id = p_account and p.person_id <> me.person and p.state = 'active' and me_there.person_id = me.person and me_there.state = 'active';
  -- A block either way answers like someone who isn't linked.
  if other is null or exists (select 1 from ledger.block b where b.active
      and ((b.blocker_id = other and b.blocked_id = me.person) or (b.blocker_id = me.person and b.blocked_id = other))) then
    return private.refused('NOT_FOUND');
  end if;
  select * into there from ledger.member m where m.scope_id = p_scope and m.person_id = other;
  if there.member_id is not null then
    -- Someone who left is not brought back without asking them.
    if there.state <> 'active' or (p_guest is not null and p_guest <> there.member_id) then return private.refused('OUTDATED'); end if;
    return private.done(operation_id, me.person, 'add_linked_member', print, jsonb_build_object('member_id', there.member_id));
  end if;
  if p_guest is not null then
    update ledger.member m set person_id = other, guest_name = null
      where m.member_id = p_guest and m.scope_id = p_scope and m.person_id is null and m.state = 'active' returning m.member_id into joined;
    if joined is null then return private.refused('OUTDATED'); end if;
  else
    if (select count(*) from ledger.member m where m.scope_id = p_scope) >= 50 then return private.refused('INVALID'); end if;
    insert into ledger.member (scope_id, person_id, join_order)
      values (p_scope, other, (select max(m.join_order) + 1 from ledger.member m where m.scope_id = p_scope)) returning member_id into joined;
  end if;
  perform private.group_changed(p_scope, joined, mine.member_id, 'join');
  return private.done(operation_id, me.person, 'add_linked_member', print, jsonb_build_object('member_id', joined));
end $$;

reset role;
revoke create on schema api from ledger_fn;
