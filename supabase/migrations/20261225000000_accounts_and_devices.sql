-- Step 2.4, first migration: profiles, signed-in phones and safe repeats. Shared features only.
-- Applied as one transaction. Nothing is created in "public", where Supabase gives app roles rights by default.
-- NOT applied to any Supabase project. Tested only against an imitation (supabase/probe/imitate_supabase.sql).

create role ledger_fn nologin nobypassrls; -- Owns the changing functions. Cannot sign in, skip row security or delete.
grant ledger_fn to current_user with set true, inherit false;

-- New functions can be run by everyone by default. Only a role-wide change removes that.
alter default privileges revoke execute on functions from public;

create schema api; -- The only schema the app may reach.
create schema ledger;
create schema private;
revoke all on schema api, ledger, private from public;

create table ledger.server_state (
  generation_id uuid primary key default gen_random_uuid(),
  accepting_changes boolean not null default true,
  started_at timestamptz not null default now()
);
create unique index server_state_one_row on ledger.server_state ((true));
insert into ledger.server_state default values;

create table ledger.app_user (
  person_id uuid primary key default gen_random_uuid(),
  auth_user_id uuid unique references auth.users (id) on delete set null,
  state text not null default 'active' check (state in ('active', 'deleting', 'deleted')),
  age_confirmed_at timestamptz not null,
  feed_version bigint not null default 0 check (feed_version >= 0)
);

create table ledger.person_profile (
  person_id uuid primary key references ledger.app_user,
  display_name text not null check (char_length(display_name) between 1 and 60),
  updated_at timestamptz not null default now()
);

create table ledger.device_session (
  session_id uuid primary key,
  person_id uuid not null references ledger.app_user,
  created_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  revoked_at timestamptz
);
create index device_session_person on ledger.device_session (person_id);

create table ledger.operation (
  operation_id uuid primary key,
  person_id uuid not null references ledger.app_user,
  action text not null,
  fingerprint bytea not null,
  result jsonb not null,
  created_at timestamptz not null default now()
);
create index operation_person on ledger.operation (person_id, created_at);

create table ledger.audit_event (
  audit_id bigint generated always as identity primary key,
  operation_id uuid not null,
  action text not null,
  outcome text not null,
  created_at timestamptz not null default now()
);

create table ledger.security_event (
  event_id bigint generated always as identity primary key,
  person_id uuid references ledger.app_user,
  kind text not null,
  created_at timestamptz not null default now()
);
create index security_event_person on ledger.security_event (person_id);

-- Row security everywhere, denying by default. App roles get no table rights at all until reading functions exist.
alter table ledger.server_state enable row level security;
alter table ledger.app_user enable row level security;
alter table ledger.person_profile enable row level security;
alter table ledger.device_session enable row level security;
alter table ledger.operation enable row level security;
alter table ledger.audit_event enable row level security;
alter table ledger.security_event enable row level security;

grant usage on schema ledger, private to ledger_fn;
grant select on ledger.server_state to ledger_fn;
grant select, insert, update on ledger.app_user, ledger.person_profile, ledger.device_session to ledger_fn;
grant select, insert on ledger.operation to ledger_fn;
grant insert on ledger.audit_event, ledger.security_event to ledger_fn; -- History: added to, never read or changed.

create policy fn_read on ledger.server_state for select to ledger_fn using (true);
create policy fn_all on ledger.app_user for all to ledger_fn using (true) with check (true);
create policy fn_all on ledger.person_profile for all to ledger_fn using (true) with check (true);
create policy fn_all on ledger.device_session for all to ledger_fn using (true) with check (true);
create policy fn_read on ledger.operation for select to ledger_fn using (true);
create policy fn_add on ledger.operation for insert to ledger_fn with check (true);
create policy fn_add on ledger.audit_event for insert to ledger_fn with check (true);
create policy fn_add on ledger.security_event for insert to ledger_fn with check (true);

-- Who is calling, from the verified token only. Null unless it is a Google sign-in with a session.
create function private.caller(out auth_id uuid, out session_id uuid) language plpgsql stable set search_path = '' as $$
declare claims jsonb := nullif(current_setting('request.jwt.claims', true), '')::jsonb;
begin
  if claims -> 'app_metadata' ->> 'provider' = 'google' and claims ->> 'session_id' is not null then
    auth_id := (claims ->> 'sub')::uuid;
    session_id := (claims ->> 'session_id')::uuid;
  end if;
end $$;

create function private.answer(status text, extra jsonb default '{}') returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('status', status, 'generation', (select generation_id from ledger.server_state)) || extra
$$;

create function private.refused(code text) returns jsonb language sql stable set search_path = '' as $$
  select private.answer('refused', jsonb_build_object('code', code))
$$;

-- The first answer for a repeated operation, a refusal for a reused ID, or null for a new one.
create function private.repeat(op uuid, person uuid, act text, print bytea) returns jsonb language plpgsql set search_path = '' as $$
declare o ledger.operation;
begin
  select * into o from ledger.operation where operation_id = op;
  if not found then return null; end if;
  if o.person_id is distinct from person or o.action <> act or o.fingerprint <> print then
    insert into ledger.security_event (person_id, kind) values (person, 'reused_operation_id');
    return private.refused('REUSED_ID');
  end if;
  return private.answer('applied', o.result);
end $$;

create function private.done(op uuid, person uuid, act text, print bytea, result jsonb) returns jsonb language plpgsql set search_path = '' as $$
begin
  insert into ledger.operation (operation_id, person_id, action, fingerprint, result) values (op, person, act, print, result);
  insert into ledger.audit_event (operation_id, action, outcome) values (op, act, 'applied');
  return private.answer('applied', result);
end $$;

-- What every changing function does first: who is it, one change at a time for each account, is the session still allowed.
create function private.enter(out auth_id uuid, out session_id uuid, out person uuid, out refusal jsonb)
language plpgsql set search_path = '' as $$
begin
  select c.auth_id, c.session_id into auth_id, session_id from private.caller() c;
  if auth_id is null then refusal := private.refused('SIGNED_OUT'); return; end if;
  perform pg_advisory_xact_lock(hashtextextended(auth_id::text, 0));
  if not (select accepting_changes from ledger.server_state) then refusal := private.refused('SERVER_CHANGED'); return; end if;
  -- Read after the lock, in new statements, so a change that finished while this one waited is seen.
  select u.person_id into person from ledger.app_user u where u.auth_user_id = auth_id and u.state = 'active';
  if exists (select 1 from ledger.device_session d where d.session_id = enter.session_id and (d.revoked_at is not null or d.person_id is distinct from person)) then
    refusal := private.refused('SIGNED_OUT');
  end if;
end $$;

create function api.register_profile(operation_id uuid, display_name text, age_confirmed boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_column
declare
  me record;
  name text := btrim(register_profile.display_name);
  print bytea;
  again jsonb;
  person uuid;
begin
  me := private.enter();
  if me.refusal is not null then return me.refusal; end if;
  if register_profile.age_confirmed is not true then return private.refused('AGE_REQUIRED'); end if;
  if name is null or char_length(name) not between 1 and 60 or register_profile.operation_id is null then return private.refused('INVALID'); end if;
  print := sha256(convert_to(name, 'UTF8'));
  again := private.repeat(register_profile.operation_id, me.person, 'register_profile', print);
  if again is not null then return again; end if;
  if me.person is not null then return private.refused('INVALID'); end if; -- Already registered.
  insert into ledger.app_user (auth_user_id, age_confirmed_at) values (me.auth_id, now()) returning person_id into person;
  insert into ledger.person_profile (person_id, display_name) values (person, name);
  return private.done(register_profile.operation_id, person, 'register_profile', print, jsonb_build_object('person_id', person));
end $$;

create function api.register_device(operation_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me record;
  again jsonb;
  print bytea;
begin
  me := private.enter();
  if me.refusal is not null then return me.refusal; end if;
  if me.person is null or register_device.operation_id is null then return private.refused('INVALID'); end if;
  print := sha256(convert_to(me.session_id::text, 'UTF8'));
  again := private.repeat(register_device.operation_id, me.person, 'register_device', print);
  if again is not null then return again; end if;
  insert into ledger.device_session as d (session_id, person_id) values (me.session_id, me.person)
    on conflict (session_id) do update set last_seen_at = now();
  return private.done(register_device.operation_id, me.person, 'register_device', print, '{}');
end $$;

create function api.revoke_other_sessions(operation_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  me record;
  again jsonb;
  print bytea := sha256(''::bytea);
  revoked integer;
begin
  me := private.enter();
  if me.refusal is not null then return me.refusal; end if;
  -- Only a registered phone may sign the others out.
  if me.person is null or revoke_other_sessions.operation_id is null
     or not exists (select 1 from ledger.device_session d where d.session_id = me.session_id) then
    return private.refused('INVALID');
  end if;
  again := private.repeat(revoke_other_sessions.operation_id, me.person, 'revoke_other_sessions', print);
  if again is not null then return again; end if;
  update ledger.device_session d set revoked_at = now()
    where d.person_id = me.person and d.session_id <> me.session_id and d.revoked_at is null;
  get diagnostics revoked = row_count;
  return private.done(revoke_other_sessions.operation_id, me.person, 'revoke_other_sessions', print, jsonb_build_object('revoked', revoked));
end $$;

grant execute on function private.caller(), private.answer(text, jsonb), private.refused(text), private.repeat(uuid, uuid, text, bytea),
  private.done(uuid, uuid, text, bytea, jsonb), private.enter() to ledger_fn;

grant usage on schema api to authenticated;
-- Granted while we still own them: afterwards we can't.
grant execute on function api.register_profile(uuid, text, boolean), api.register_device(uuid), api.revoke_other_sessions(uuid) to authenticated;

grant create on schema api to ledger_fn; -- Needed only to hand over ownership.
alter function api.register_profile(uuid, text, boolean) owner to ledger_fn;
alter function api.register_device(uuid) owner to ledger_fn;
alter function api.revoke_other_sessions(uuid) owner to ledger_fn;
revoke create on schema api from ledger_fn;
