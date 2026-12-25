-- Step 2.5: invitations and mutual accounts (BR-15 to BR-17, WF-01). Applied as one transaction.
-- NOT applied to any Supabase project. Tested only against an imitation.

create table ledger.scope (
  scope_id uuid primary key default gen_random_uuid(),
  kind text not null check (kind = 'mutual'), -- Groups come in stage 3.
  state text not null default 'active' check (state in ('active', 'closing', 'finalized', 'frozen')),
  head_version bigint not null default 0 check (head_version >= 0),
  created_at timestamptz not null default now()
);

create table ledger.participant (
  participant_id uuid primary key default gen_random_uuid(),
  scope_id uuid not null references ledger.scope,
  person_id uuid not null references ledger.app_user,
  join_order integer not null check (join_order in (1, 2)), -- A mutual account has two places.
  state text not null default 'active' check (state in ('active', 'former', 'disconnected', 'deleted')),
  unique (scope_id, join_order),
  unique (scope_id, person_id)
);
create index participant_person on ledger.participant (person_id);

create table ledger.invitation (
  invitation_id uuid primary key default gen_random_uuid(),
  scope_id uuid not null references ledger.scope,
  created_by uuid not null references ledger.participant,
  code_hash bytea not null unique, -- The code itself is never stored.
  expires_at timestamptz not null,
  redeemed_by uuid references ledger.app_user,
  approved_at timestamptz,
  revoked_at timestamptz
);
create index invitation_scope on ledger.invitation (scope_id);
create index invitation_creator on ledger.invitation (created_by);
create index invitation_redeemer on ledger.invitation (redeemed_by);

create table ledger.mutual_entry (
  entry_id uuid primary key,
  scope_id uuid not null references ledger.scope,
  owner_id uuid not null references ledger.participant, -- Whose money it is.
  kind text not null check (kind in ('received', 'returned', 'opening')),
  state text not null check (state in ('pending', 'confirmed', 'rejected', 'cancelled', 'disputed', 'reversed')),
  current_version integer not null check (current_version >= 1),
  corrects_entry_id uuid references ledger.mutual_entry
);
create index mutual_entry_scope on ledger.mutual_entry (scope_id, state);
create index mutual_entry_owner on ledger.mutual_entry (owner_id);
-- One open correction at a time.
create unique index mutual_entry_one_correction on ledger.mutual_entry (corrects_entry_id) where state in ('pending', 'disputed');

create table ledger.mutual_entry_version (
  entry_id uuid not null references ledger.mutual_entry,
  version_no integer not null,
  amount_paise bigint not null check (amount_paise between 1 and 1000000000),
  transaction_date date not null,
  note text check (char_length(note) <= 200),
  proposed_by uuid not null references ledger.participant,
  created_at timestamptz not null default now(),
  primary key (entry_id, version_no)
);
create index mutual_entry_version_proposer on ledger.mutual_entry_version (proposed_by);

create table ledger.mutual_decision (
  decision_id bigint generated always as identity primary key,
  entry_id uuid not null,
  version_no integer not null,
  participant_id uuid not null references ledger.participant,
  action text not null check (action in ('approve', 'reject', 'dispute', 'counter', 'cancel')),
  created_at timestamptz not null default now(),
  foreign key (entry_id, version_no) references ledger.mutual_entry_version
);
create index mutual_decision_entry on ledger.mutual_decision (entry_id, version_no);
create index mutual_decision_participant on ledger.mutual_decision (participant_id);

-- Ledger lines. Balances come from here. Each approval adds two that sum to zero.
create table ledger.posting (
  posting_id bigint generated always as identity primary key,
  scope_id uuid not null references ledger.scope,
  change_no bigint not null,
  track_id uuid not null references ledger.participant,
  participant_id uuid not null references ledger.participant,
  amount_paise bigint not null check (amount_paise <> 0),
  source_id uuid not null references ledger.mutual_entry
);
create index posting_balance on ledger.posting (scope_id, track_id, participant_id);
create index posting_track on ledger.posting (track_id);
create index posting_participant on ledger.posting (participant_id);
create index posting_source on ledger.posting (source_id);

create table ledger.change_event (
  scope_id uuid not null references ledger.scope,
  change_no bigint not null,
  item smallint not null,
  entity_type text not null check (entity_type in ('scope', 'participant', 'invitation', 'entry')),
  entity_id uuid not null,
  primary key (scope_id, change_no, item)
);

create table ledger.rate_limit (
  person_id uuid not null references ledger.app_user,
  action text not null,
  window_start timestamptz not null,
  attempts integer not null,
  primary key (person_id, action, window_start)
);

do $$
declare t text;
begin
  foreach t in array array['scope', 'participant', 'invitation', 'mutual_entry', 'mutual_entry_version', 'mutual_decision', 'posting', 'change_event', 'rate_limit'] loop
    execute format('alter table ledger.%I enable row level security', t);
    execute format('create policy fn_read on ledger.%I for select to ledger_fn using (true)', t);
    execute format('create policy fn_add on ledger.%I for insert to ledger_fn with check (true)', t);
    execute format('grant select, insert on ledger.%I to ledger_fn', t);
  end loop;
  foreach t in array array['scope', 'participant', 'invitation', 'mutual_entry', 'rate_limit'] loop
    execute format('create policy fn_change on ledger.%I for update to ledger_fn using (true) with check (true)', t);
    execute format('grant update on ledger.%I to ledger_fn', t);
  end loop;
end $$;

-- The caller's person, only for a registered phone that hasn't been signed out. Takes no input, so it can't ask about others.
create function private.me() returns uuid language sql stable security definer set search_path = '' as $$
  select u.person_id from private.caller() c
  join ledger.app_user u on u.auth_user_id = c.auth_id and u.state = 'active'
  join ledger.device_session d on d.session_id = c.session_id and d.person_id = u.person_id and d.revoked_at is null
$$;
create function private.active_scope_ids() returns setof uuid language sql stable security definer set search_path = '' as $$
  select p.scope_id from ledger.participant p where p.person_id = private.me() and p.state = 'active'
$$;

create function private.enter_phone(out person uuid, out refusal jsonb) language plpgsql set search_path = '' as $$
declare me record;
begin
  me := private.enter();
  if me.refusal is not null then refusal := me.refusal; return; end if;
  person := me.person;
  if person is null or not exists (select 1 from ledger.device_session d where d.session_id = me.session_id) then
    refusal := private.refused('INVALID');
  end if;
end $$;

create function private.print(variadic parts text[]) returns bytea language sql immutable set search_path = '' as $$
  select sha256(convert_to(to_jsonb(parts)::text, 'UTF8'))
$$;

-- Locks the account for this change, then reads the caller's place in it. Null when they have none.
create function private.lock_scope(scope uuid, person uuid) returns uuid language plpgsql set search_path = '' as $$
begin
  perform 1 from ledger.scope s where s.scope_id = scope for update;
  return (select p.participant_id from ledger.participant p where p.scope_id = scope and p.person_id = person and p.state = 'active');
end $$;

-- Numbers one change and lists what it touched. The account must already be locked.
create function private.changed(scope uuid, types text[], ids uuid[]) returns bigint language plpgsql set search_path = '' as $$
declare n bigint;
begin
  update ledger.scope s set head_version = s.head_version + 1 where s.scope_id = scope returning s.head_version into n;
  insert into ledger.change_event (scope_id, change_no, item, entity_type, entity_id)
    select scope, n, i, types[i], ids[i] from generate_subscripts(types, 1) i;
  return n;
end $$;

-- Counts attempts in a fixed window. False once the limit is passed.
create function private.within(person uuid, act text, most integer, width interval) returns boolean language plpgsql set search_path = '' as $$
declare slot timestamptz := date_bin(width, now(), timestamptz '2000-01-01'); n integer;
begin
  insert into ledger.rate_limit as r (person_id, action, window_start, attempts) values (person, act, slot, 1)
    on conflict (person_id, action, window_start) do update set attempts = r.attempts + 1 returning r.attempts into n;
  return n <= most;
end $$;

create function private.balance(track uuid) returns bigint language sql stable set search_path = '' as $$
  select coalesce(sum(p.amount_paise), 0)::bigint from ledger.posting p where p.track_id = track and p.participant_id = track
$$;

-- BR-16: the confirmed amount less returns already waiting. Corrections don't reserve.
create function private.returnable(track uuid, except_entry uuid) returns bigint language sql stable set search_path = '' as $$
  select private.balance(track) - coalesce((
    select sum(v.amount_paise) from ledger.mutual_entry e
    join ledger.mutual_entry_version v on v.entry_id = e.entry_id and v.version_no = e.current_version
    where e.owner_id = track and e.kind = 'returned' and e.state = 'pending' and e.corrects_entry_id is null
      and e.entry_id is distinct from except_entry), 0)::bigint
$$;

create function private.signed(kind text, amount bigint) returns bigint language sql immutable set search_path = '' as $$
  select case when kind = 'returned' then -amount else amount end
$$;

-- Why this amount can't stand, or null. [original] is set for a correction (BR-17).
create function private.amount_refusal(track uuid, kind text, amount bigint, entry uuid, original uuid) returns jsonb
language plpgsql stable set search_path = '' as $$
declare bal bigint := private.balance(track); result bigint; free bigint;
begin
  if original is null then
    result := bal + private.signed(kind, amount);
    if kind = 'returned' then
      free := private.returnable(track, entry);
      if amount > free then return private.answer('refused', jsonb_build_object('code', 'LIMIT', 'available', free::text)); end if;
    end if;
  else
    result := bal + private.signed(kind, amount) - private.signed(kind, (
      select v.amount_paise from ledger.mutual_entry e join ledger.mutual_entry_version v
      on v.entry_id = e.entry_id and v.version_no = e.current_version where e.entry_id = original));
    if result < 0 then
      return private.answer('refused', jsonb_build_object('code', 'FIX_FIRST', 'entries', coalesce((
        select jsonb_agg(e.entry_id) from ledger.mutual_entry e
        where e.owner_id = track and e.kind = 'returned' and e.state = 'confirmed' and e.entry_id <> original), '[]')));
    end if;
  end if;
  if result > 1000000000000000 then return private.refused('TOTAL_TOO_LARGE'); end if;
  return null;
end $$;

create function private.details_refusal(amount text, day date, note text) returns jsonb language plpgsql stable set search_path = '' as $$
begin
  if amount is null or amount !~ '^[0-9]{1,10}$' or amount::bigint not between 1 and 1000000000
     or day is null or day > ((now() at time zone 'UTC') + interval '14 hours')::date or char_length(note) > 200 then
    return private.refused('INVALID'); -- BR-02, BR-05.
  end if;
  return null;
end $$;

create function api.create_mutual_account(operation_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; print bytea := private.print('mutual'); again jsonb; scope uuid; place uuid;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'create_mutual_account', print);
  if again is not null then return again; end if;
  if not private.within(me.person, 'create_account', 20, interval '1 day') then return private.refused('RATE_LIMITED'); end if;
  insert into ledger.scope (kind) values ('mutual') returning scope_id into scope;
  insert into ledger.participant (scope_id, person_id, join_order) values (scope, me.person, 1) returning participant_id into place;
  perform private.changed(scope, array['scope', 'participant'], array[scope, place]);
  return private.done(operation_id, me.person, 'create_mutual_account', print, jsonb_build_object('scope_id', scope));
end $$;

-- The code is returned once and only its hash is kept. A repeat returns the invitation without the code.
create function api.create_invitation(operation_id uuid, p_scope uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me record; print bytea := private.print(p_scope::text); again jsonb; place uuid; inv uuid; code text := '';
  alphabet constant text := '23456789ABCDEFGHJKLMNPQRSTUVWXYZ'; bytes bytea; answer jsonb;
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
  -- 20 characters of 32 is 100 random bits, from two random UUIDs hashed together.
  bytes := sha256(uuid_send(gen_random_uuid()) || uuid_send(gen_random_uuid()));
  for i in 0..19 loop code := code || substr(alphabet, (get_byte(bytes, i) & 31) + 1, 1); end loop;
  insert into ledger.invitation (scope_id, created_by, code_hash, expires_at)
    values (p_scope, place, sha256(convert_to(code, 'UTF8')), now() + interval '24 hours') returning invitation_id into inv;
  perform private.changed(p_scope, array['invitation'], array[inv]);
  answer := private.done(operation_id, me.person, 'create_invitation', print, jsonb_build_object('invitation_id', inv));
  return answer || jsonb_build_object('code', code);
end $$;

create function api.revoke_invitation(operation_id uuid, p_invitation uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; print bytea := private.print(p_invitation::text); again jsonb; inv ledger.invitation; place uuid;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'revoke_invitation', print);
  if again is not null then return again; end if;
  select * into inv from ledger.invitation i where i.invitation_id = p_invitation;
  place := private.lock_scope(inv.scope_id, me.person);
  if place is null or place <> inv.created_by then return private.refused('NOT_FOUND'); end if;
  select * into inv from ledger.invitation i where i.invitation_id = p_invitation;
  if inv.approved_at is not null or inv.revoked_at is not null then return private.refused('OUTDATED'); end if;
  update ledger.invitation i set revoked_at = now() where i.invitation_id = p_invitation;
  perform private.changed(inv.scope_id, array['invitation'], array[inv.invitation_id]);
  return private.done(operation_id, me.person, 'revoke_invitation', print, '{}');
end $$;

-- Both people see the same six digits and compare them before the joiner is let in.
create function private.check_code(invitation uuid, person uuid) returns text language sql immutable set search_path = '' as $$
  select lpad((('x' || substr(encode(sha256(convert_to(invitation::text || person::text, 'UTF8')), 'hex'), 1, 8))::bit(32)::bigint % 1000000)::text, 6, '0')
$$;

create function api.redeem_invitation(operation_id uuid, p_code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me record; code text := upper(regexp_replace(coalesce(p_code, ''), '[^A-Za-z0-9]', '', 'g')); print bytea; again jsonb;
  inv ledger.invitation; failures integer;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null then return private.refused('INVALID'); end if;
  print := private.print(code);
  again := private.repeat(operation_id, me.person, 'redeem_invitation', print);
  if again is not null then return again; end if;
  -- FR-22: 5 wrong codes an hour, then no code is looked at.
  select coalesce(sum(r.attempts), 0) into failures from ledger.rate_limit r
    where r.person_id = me.person and r.action = 'wrong_code' and r.window_start = date_bin(interval '1 hour', now(), timestamptz '2000-01-01');
  if failures >= 5 then return private.refused('RATE_LIMITED'); end if;
  select * into inv from ledger.invitation i where i.code_hash = sha256(convert_to(code, 'UTF8'));
  if inv.invitation_id is not null then
    perform private.lock_scope(inv.scope_id, me.person);
    select * into inv from ledger.invitation i where i.invitation_id = inv.invitation_id;
  end if;
  -- Wrong, expired, used, revoked and one's own all answer the same.
  if inv.invitation_id is null or inv.expires_at <= now() or inv.redeemed_by is not null or inv.revoked_at is not null
     or exists (select 1 from ledger.participant p where p.scope_id = inv.scope_id and p.person_id = me.person) then
    perform private.within(me.person, 'wrong_code', 5, interval '1 hour');
    insert into ledger.security_event (person_id, kind) values (me.person, 'invitation_not_accepted');
    return private.refused('CODE_NOT_ACCEPTED');
  end if;
  update ledger.invitation i set redeemed_by = me.person where i.invitation_id = inv.invitation_id;
  perform private.changed(inv.scope_id, array['invitation'], array[inv.invitation_id]);
  return private.done(operation_id, me.person, 'redeem_invitation', print, jsonb_build_object(
    'invitation_id', inv.invitation_id,
    'inviter_name', (select n.display_name from ledger.person_profile n join ledger.participant p on p.person_id = n.person_id where p.participant_id = inv.created_by),
    'check_code', private.check_code(inv.invitation_id, me.person)));
end $$;

create function api.decide_join(operation_id uuid, p_invitation uuid, p_approve boolean, p_codes_matched boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me record; print bytea := private.print(p_invitation::text, p_approve::text, p_codes_matched::text); again jsonb;
  inv ledger.invitation; place uuid; joined uuid;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null or p_approve is null or (p_approve and p_codes_matched is not true) then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'decide_join', print);
  if again is not null then return again; end if;
  select * into inv from ledger.invitation i where i.invitation_id = p_invitation;
  place := private.lock_scope(inv.scope_id, me.person);
  if place is null or place <> inv.created_by then return private.refused('NOT_FOUND'); end if;
  select * into inv from ledger.invitation i where i.invitation_id = p_invitation;
  if inv.redeemed_by is null or inv.approved_at is not null or inv.revoked_at is not null or inv.expires_at <= now() then return private.refused('OUTDATED'); end if;
  if not p_approve then
    update ledger.invitation i set revoked_at = now() where i.invitation_id = p_invitation;
    perform private.changed(inv.scope_id, array['invitation'], array[inv.invitation_id]);
    return private.done(operation_id, me.person, 'decide_join', print, '{}');
  end if;
  if (select count(*) from ledger.participant p where p.scope_id = inv.scope_id) >= 2 then return private.refused('ALREADY_JOINED'); end if;
  insert into ledger.participant (scope_id, person_id, join_order) values (inv.scope_id, inv.redeemed_by, 2) returning participant_id into joined;
  update ledger.invitation i set approved_at = now() where i.invitation_id = p_invitation;
  -- The newcomer downloads from the start, so the account and both people are listed again.
  perform private.changed(inv.scope_id, array['scope', 'participant', 'participant', 'invitation'], array[inv.scope_id, place, joined, inv.invitation_id]);
  return private.done(operation_id, me.person, 'decide_join', print, jsonb_build_object('participant_id', joined));
end $$;

create function api.propose_mutual_entry(operation_id uuid, p_scope uuid, p_entry uuid, p_owner uuid, p_kind text, p_amount text, p_date date, p_note text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me record; print bytea := private.print(p_scope::text, p_entry::text, p_owner::text, p_kind, p_amount, p_date::text, p_note);
  again jsonb; place uuid; why jsonb;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null or p_entry is null or p_kind is null or p_kind not in ('received', 'returned', 'opening') then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'propose_mutual_entry', print);
  if again is not null then return again; end if;
  place := private.lock_scope(p_scope, me.person);
  if place is null then return private.refused('NOT_FOUND'); end if;
  if (select s.state from ledger.scope s where s.scope_id = p_scope) <> 'active'
     or (select count(*) from ledger.participant p where p.scope_id = p_scope and p.state = 'active') <> 2 then return private.refused('SCOPE_CLOSED'); end if;
  if not exists (select 1 from ledger.participant p where p.participant_id = p_owner and p.scope_id = p_scope) then return private.refused('INVALID'); end if;
  why := private.details_refusal(p_amount, p_date, p_note);
  if why is null then why := private.amount_refusal(p_owner, p_kind, p_amount::bigint, p_entry, null); end if;
  if why is not null then return why; end if;
  if exists (select 1 from ledger.mutual_entry e where e.entry_id = p_entry) then return private.refused('INVALID'); end if;
  insert into ledger.mutual_entry (entry_id, scope_id, owner_id, kind, state, current_version) values (p_entry, p_scope, p_owner, p_kind, 'pending', 1);
  insert into ledger.mutual_entry_version (entry_id, version_no, amount_paise, transaction_date, note, proposed_by)
    values (p_entry, 1, p_amount::bigint, p_date, p_note, place);
  perform private.changed(p_scope, array['entry'], array[p_entry]);
  return private.done(operation_id, me.person, 'propose_mutual_entry', print, jsonb_build_object('entry_id', p_entry, 'version', 1));
end $$;

create function api.propose_mutual_correction(operation_id uuid, p_original uuid, p_entry uuid, p_expected integer, p_amount text, p_date date, p_note text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me record; print bytea := private.print(p_original::text, p_entry::text, p_expected::text, p_amount, p_date::text, p_note);
  again jsonb; place uuid; why jsonb; o ledger.mutual_entry;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null or p_entry is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'propose_mutual_correction', print);
  if again is not null then return again; end if;
  select * into o from ledger.mutual_entry e where e.entry_id = p_original;
  place := private.lock_scope(o.scope_id, me.person);
  if place is null then return private.refused('NOT_FOUND'); end if;
  select * into o from ledger.mutual_entry e where e.entry_id = p_original;
  if o.state <> 'confirmed' or o.current_version is distinct from p_expected
     or exists (select 1 from ledger.mutual_entry e where e.corrects_entry_id = p_original and e.state in ('pending', 'disputed'))
     or (select s.state from ledger.scope s where s.scope_id = o.scope_id) <> 'active' then return private.refused('OUTDATED'); end if;
  why := private.details_refusal(p_amount, p_date, p_note);
  if why is null then why := private.amount_refusal(o.owner_id, o.kind, p_amount::bigint, p_entry, p_original); end if;
  if why is not null then return why; end if;
  if exists (select 1 from ledger.mutual_entry e where e.entry_id = p_entry) then return private.refused('INVALID'); end if;
  insert into ledger.mutual_entry (entry_id, scope_id, owner_id, kind, state, current_version, corrects_entry_id)
    values (p_entry, o.scope_id, o.owner_id, o.kind, 'pending', 1, p_original);
  insert into ledger.mutual_entry_version (entry_id, version_no, amount_paise, transaction_date, note, proposed_by)
    values (p_entry, 1, p_amount::bigint, p_date, p_note, place);
  perform private.changed(o.scope_id, array['entry'], array[p_entry]);
  return private.done(operation_id, me.person, 'propose_mutual_correction', print, jsonb_build_object('entry_id', p_entry, 'version', 1));
end $$;

create function api.counter_mutual_entry(operation_id uuid, p_entry uuid, p_expected integer, p_amount text, p_date date, p_note text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me record; print bytea := private.print(p_entry::text, p_expected::text, p_amount, p_date::text, p_note);
  again jsonb; place uuid; why jsonb; e ledger.mutual_entry; proposer uuid;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'counter_mutual_entry', print);
  if again is not null then return again; end if;
  select * into e from ledger.mutual_entry m where m.entry_id = p_entry;
  place := private.lock_scope(e.scope_id, me.person);
  if place is null then return private.refused('NOT_FOUND'); end if;
  select * into e from ledger.mutual_entry m where m.entry_id = p_entry;
  if e.state not in ('pending', 'disputed') or e.current_version is distinct from p_expected then return private.refused('OUTDATED'); end if;
  select v.proposed_by into proposer from ledger.mutual_entry_version v where v.entry_id = p_entry and v.version_no = e.current_version;
  if e.state = 'pending' and proposer = place then return private.refused('OWN_PROPOSAL'); end if;
  why := private.details_refusal(p_amount, p_date, p_note);
  if why is null then why := private.amount_refusal(e.owner_id, e.kind, p_amount::bigint, p_entry, e.corrects_entry_id); end if;
  if why is not null then return why; end if;
  insert into ledger.mutual_decision (entry_id, version_no, participant_id, action) values (p_entry, e.current_version, place, 'counter');
  insert into ledger.mutual_entry_version (entry_id, version_no, amount_paise, transaction_date, note, proposed_by)
    values (p_entry, e.current_version + 1, p_amount::bigint, p_date, p_note, place);
  update ledger.mutual_entry m set state = 'pending', current_version = m.current_version + 1 where m.entry_id = p_entry;
  perform private.changed(e.scope_id, array['entry'], array[p_entry]);
  return private.done(operation_id, me.person, 'counter_mutual_entry', print, jsonb_build_object('entry_id', p_entry, 'version', e.current_version + 1));
end $$;

create function api.decide_mutual_entry(operation_id uuid, p_entry uuid, p_expected integer, p_decision text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me record; print bytea := private.print(p_entry::text, p_expected::text, p_decision); again jsonb; place uuid; why jsonb;
  e ledger.mutual_entry; v ledger.mutual_entry_version; other uuid; n bigint; delta bigint;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null or p_decision is null or p_decision not in ('approve', 'reject', 'dispute') then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'decide_mutual_entry', print);
  if again is not null then return again; end if;
  select * into e from ledger.mutual_entry m where m.entry_id = p_entry;
  place := private.lock_scope(e.scope_id, me.person);
  if place is null then return private.refused('NOT_FOUND'); end if;
  select * into e from ledger.mutual_entry m where m.entry_id = p_entry;
  if e.state <> 'pending' or e.current_version is distinct from p_expected then return private.refused('OUTDATED'); end if;
  select * into v from ledger.mutual_entry_version x where x.entry_id = p_entry and x.version_no = e.current_version;
  if v.proposed_by = place then return private.refused('OWN_PROPOSAL'); end if;
  if p_decision = 'approve' then
    -- BR-16 and BR-17 again, against what is confirmed now.
    if e.corrects_entry_id is null then
      if e.kind = 'returned' and v.amount_paise > private.balance(e.owner_id) then
        return private.answer('refused', jsonb_build_object('code', 'LIMIT', 'available', private.balance(e.owner_id)::text));
      end if;
      if private.balance(e.owner_id) + private.signed(e.kind, v.amount_paise) > 1000000000000000 then return private.refused('TOTAL_TOO_LARGE'); end if;
    else
      why := private.amount_refusal(e.owner_id, e.kind, v.amount_paise, p_entry, e.corrects_entry_id);
      if why is not null then return why; end if;
    end if;
  end if;
  insert into ledger.mutual_decision (entry_id, version_no, participant_id, action) values (p_entry, e.current_version, place, p_decision);
  update ledger.mutual_entry m set state = case p_decision when 'approve' then 'confirmed' when 'reject' then 'rejected' else 'disputed' end
    where m.entry_id = p_entry;
  if p_decision = 'approve' and e.corrects_entry_id is not null then
    update ledger.mutual_entry m set state = 'reversed' where m.entry_id = e.corrects_entry_id;
    n := private.changed(e.scope_id, array['entry', 'entry'], array[p_entry, e.corrects_entry_id]);
    insert into ledger.posting (scope_id, change_no, track_id, participant_id, amount_paise, source_id)
      select x.scope_id, n, x.track_id, x.participant_id, -x.amount_paise, x.source_id from ledger.posting x where x.source_id = e.corrects_entry_id;
  else
    n := private.changed(e.scope_id, array['entry'], array[p_entry]);
  end if;
  if p_decision = 'approve' then
    select p.participant_id into other from ledger.participant p where p.scope_id = e.scope_id and p.participant_id <> e.owner_id;
    delta := private.signed(e.kind, v.amount_paise);
    insert into ledger.posting (scope_id, change_no, track_id, participant_id, amount_paise, source_id)
      values (e.scope_id, n, e.owner_id, e.owner_id, delta, p_entry), (e.scope_id, n, e.owner_id, other, -delta, p_entry);
  end if;
  return private.done(operation_id, me.person, 'decide_mutual_entry', print, jsonb_build_object('entry_id', p_entry, 'version', e.current_version));
end $$;

create function api.cancel_mutual_entry(operation_id uuid, p_entry uuid, p_expected integer) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; print bytea := private.print(p_entry::text, p_expected::text); again jsonb; place uuid; e ledger.mutual_entry;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if operation_id is null then return private.refused('INVALID'); end if;
  again := private.repeat(operation_id, me.person, 'cancel_mutual_entry', print);
  if again is not null then return again; end if;
  select * into e from ledger.mutual_entry m where m.entry_id = p_entry;
  place := private.lock_scope(e.scope_id, me.person);
  if place is null then return private.refused('NOT_FOUND'); end if;
  select * into e from ledger.mutual_entry m where m.entry_id = p_entry;
  if e.state not in ('pending', 'disputed') or e.current_version is distinct from p_expected then return private.refused('OUTDATED'); end if;
  if (select v.proposed_by from ledger.mutual_entry_version v where v.entry_id = p_entry and v.version_no = e.current_version) <> place then
    return private.refused('FORBIDDEN');
  end if;
  insert into ledger.mutual_decision (entry_id, version_no, participant_id, action) values (p_entry, e.current_version, place, 'cancel');
  update ledger.mutual_entry m set state = 'cancelled' where m.entry_id = p_entry;
  perform private.changed(e.scope_id, array['entry'], array[p_entry]);
  return private.done(operation_id, me.person, 'cancel_mutual_entry', print, jsonb_build_object('entry_id', p_entry));
end $$;

-- Reading runs with the caller's own rights, so row security is a second check (RLS_AUTHORIZATION_DESIGN.md).
grant usage on schema ledger, private to authenticated;
grant select on ledger.scope, ledger.participant, ledger.mutual_entry, ledger.mutual_entry_version, ledger.mutual_decision, ledger.posting, ledger.change_event to authenticated;
grant select (invitation_id, scope_id, created_by, expires_at, redeemed_by, approved_at, revoked_at) on ledger.invitation to authenticated;
grant select (person_id, display_name) on ledger.person_profile to authenticated;
do $$
declare t text;
begin
  foreach t in array array['scope', 'participant', 'mutual_entry', 'posting', 'change_event'] loop
    execute format('create policy member_read on ledger.%I for select to authenticated using (scope_id in (select private.active_scope_ids()))', t);
  end loop;
end $$;
create policy member_read on ledger.mutual_entry_version for select to authenticated
  using (entry_id in (select e.entry_id from ledger.mutual_entry e));
create policy member_read on ledger.mutual_decision for select to authenticated
  using (entry_id in (select e.entry_id from ledger.mutual_entry e));
create policy creator_read on ledger.invitation for select to authenticated
  using (created_by in (select p.participant_id from ledger.participant p where p.person_id = (select private.me()))
    and scope_id in (select private.active_scope_ids()));
-- Own name, people in a shared account, and whoever is waiting on one of the caller's invitations.
create policy shared_read on ledger.person_profile for select to authenticated
  using (person_id = (select private.me())
    or person_id in (select p.person_id from ledger.participant p)
    or person_id in (select i.redeemed_by from ledger.invitation i where i.revoked_at is null));

create function api.sync_pull(p_positions jsonb) returns jsonb language plpgsql stable security invoker set search_path = '' as $$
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
              'versions', (select jsonb_agg(jsonb_build_object('amount', v.amount_paise::text, 'date', v.transaction_date, 'note', v.note, 'by', v.proposed_by) order by v.version_no)
                from ledger.mutual_entry_version v where v.entry_id = e.entry_id))
            from ledger.mutual_entry e where e.entry_id = c.entity_id)
        end))
      from (select distinct on (ce.entity_type, ce.entity_id) ce.entity_type, ce.entity_id, ce.change_no from ledger.change_event ce
        where ce.scope_id = s.scope_id and ce.change_no > coalesce((p_positions ->> s.scope_id::text)::bigint, 0)
        order by ce.entity_type, ce.entity_id, ce.change_no desc) c), '[]'))), '[]')
    into result from ledger.scope s where s.scope_id in (select private.active_scope_ids());
  return jsonb_build_object('status', 'applied', 'scopes', result);
end $$;

grant execute on function private.me(), private.active_scope_ids(), private.check_code(uuid, uuid) to authenticated;
grant execute on function private.me(), private.active_scope_ids(), private.check_code(uuid, uuid), private.enter_phone(), private.print(text[]),
  private.lock_scope(uuid, uuid), private.changed(uuid, text[], uuid[]), private.within(uuid, text, integer, interval), private.balance(uuid),
  private.returnable(uuid, uuid), private.signed(text, bigint), private.amount_refusal(uuid, text, bigint, uuid, uuid), private.details_refusal(text, date, text) to ledger_fn;

grant execute on all functions in schema api to authenticated; -- Granted while we still own the new ones.
grant create on schema api, private to ledger_fn; -- Needed only to hand over ownership.
do $$
declare f regprocedure;
begin
  for f in select p.oid::regprocedure from pg_proc p where p.pronamespace = 'api'::regnamespace and p.proname <> 'sync_pull'
    and p.proowner = current_user::regrole loop
    execute format('alter function %s owner to ledger_fn', f);
  end loop;
end $$;
alter function private.me() owner to ledger_fn;
alter function private.active_scope_ids() owner to ledger_fn;
revoke create on schema api, private from ledger_fn;
