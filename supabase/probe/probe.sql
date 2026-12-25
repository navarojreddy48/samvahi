-- Step 2.2 probe: P1 to P5. Creates only probe_* objects and returns one table of results.
-- It runs as one transaction in the SQL Editor: if a statement fails, nothing is left behind, and the error is the result.

create role probe_ledger_fn nologin nobypassrls;
grant probe_ledger_fn to current_user with set true, inherit false;

-- New functions can be run by everyone by default. Only a role-wide change removes that; remove.sql restores it.
alter default privileges revoke execute on functions from public;

create schema probe_private;
create schema probe_api;
revoke all on schema probe_private, probe_api from public;

create table probe_private.scope (id int primary key, owner_id uuid not null, head_version bigint not null default 0);
create table probe_private.change (
  scope_id int not null references probe_private.scope, version bigint not null, note text not null,
  primary key (scope_id, version));
create table probe_private.hidden (secret text);
create table probe_private.ungranted (secret text);
alter table probe_private.scope enable row level security;
alter table probe_private.change enable row level security;
alter table probe_private.hidden enable row level security;
insert into probe_private.scope values
  (1, '00000000-0000-0000-0000-00000000000a'), (2, '00000000-0000-0000-0000-00000000000b');
insert into probe_private.hidden values ('not for functions');

create function probe_private.uid() returns uuid language sql stable set search_path = '' as
  $$ select (nullif(current_setting('request.jwt.claims', true), '')::json ->> 'sub')::uuid $$;

-- A change number that is not the next one for its scope is refused.
create function probe_private.next_only() returns trigger language plpgsql set search_path = '' as $$
begin
  if new.version <> (select coalesce(max(c.version), 0) + 1 from probe_private.change c where c.scope_id = new.scope_id) then
    raise exception 'not the next change number';
  end if;
  return new;
end $$;
create trigger next_only before insert on probe_private.change for each row execute function probe_private.next_only();

grant usage on schema probe_private to probe_ledger_fn;
grant usage on schema probe_api to authenticated;
grant select, update on probe_private.scope to probe_ledger_fn;
grant select, insert on probe_private.change to probe_ledger_fn;
grant select on probe_private.hidden to probe_ledger_fn;
grant execute on function probe_private.uid(), probe_private.next_only() to probe_ledger_fn;
create policy own_read on probe_private.scope for select to probe_ledger_fn using (owner_id = probe_private.uid());
create policy own_write on probe_private.scope for update to probe_ledger_fn using (owner_id = probe_private.uid());
create policy own_read on probe_private.change for select to probe_ledger_fn
  using (exists (select 1 from probe_private.scope s where s.id = scope_id));
create policy own_write on probe_private.change for insert to probe_ledger_fn
  with check (exists (select 1 from probe_private.scope s where s.id = scope_id));

create function probe_api.add_change(p_scope int, p_note text) returns bigint
language plpgsql security definer set search_path = '' as $$
declare v bigint;
begin
  -- The update locks the scope row until commit, so the next number can't be taken before then.
  update probe_private.scope set head_version = head_version + 1 where id = p_scope returning head_version into v;
  if v is null then raise exception 'not allowed'; end if;
  insert into probe_private.change values (p_scope, v, p_note);
  return v;
end $$;

create function probe_api.hidden_rows() returns bigint language sql security definer set search_path = '' as
  $$ select count(*) from probe_private.hidden $$;
create function probe_api.ungranted_rows() returns bigint language sql security definer set search_path = '' as
  $$ select count(*) from probe_private.ungranted $$;

-- P5 and auth.uid(): try to give the role what it would need, and report what really happened.
do $$ begin grant usage on schema auth to probe_ledger_fn; exception when others then null; end $$;
do $$ begin grant select on auth.sessions to probe_ledger_fn; exception when others then null; end $$;

-- Grant while we still own them: afterwards we can't, and the restricted role has no rights on the schema to do it.
grant execute on function probe_api.add_change(int, text), probe_api.hidden_rows(), probe_api.ungranted_rows() to authenticated;

-- Hand the functions to the restricted role. It needs CREATE on the schema only for this moment.
grant create on schema probe_api to probe_ledger_fn;
alter function probe_api.add_change(int, text) owner to probe_ledger_fn;
alter function probe_api.hidden_rows() owner to probe_ledger_fn;
alter function probe_api.ungranted_rows() owner to probe_ledger_fn;
revoke create on schema probe_api from probe_ledger_fn;

-- Created after the default was removed, with no grant of its own.
create function probe_private.late() returns int language sql set search_path = '' as $$ select 1 $$;

drop table if exists pg_temp.probe_result, pg_temp.scope;
create temp table probe_result (n int, check_name text, passed boolean, detail text);

do $$
declare r bigint; own boolean := false; other boolean := false; substitute boolean := false; hidden bigint; denied boolean := false;
  msg text := '';
begin
  perform set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000000a","role":"authenticated"}', true);
  set local role authenticated;
  begin r := probe_api.add_change(1, 'own'); own := r = 1; exception when others then msg := sqlerrm; end;
  begin perform probe_api.add_change(2, 'other'); exception when others then other := sqlerrm = 'not allowed'; end;
  begin
    create temp table scope (id int, owner_id uuid, head_version bigint);
    r := probe_api.add_change(1, 'substitute');
    substitute := r = 2;
  exception when others then msg := msg || ' ' || sqlerrm; end;
  begin hidden := probe_api.hidden_rows(); exception when others then msg := msg || ' ' || sqlerrm; end;
  begin perform probe_api.ungranted_rows(); exception when insufficient_privilege then denied := true; end;
  reset role;
  insert into probe_result values
    (30, 'P3 a substitute temp table is ignored', substitute, 'change went to the real table'),
    (40, 'P4 own scope works through the function', own, msg),
    (41, 'P4 another person''s scope is refused', other, ''),
    (42, 'P4 row-level security applies to the function role', coalesce(hidden = 0, false), 'granted table without a policy shows 0 rows'),
    (43, 'P4 a table without a grant is refused', denied, '');
end $$;

insert into probe_result
select 0, 'server version', null, current_setting('server_version')
union all
select 10, 'P1 role cannot log in or bypass row-level security', not rolcanlogin and not rolbypassrls and not rolsuper, ''
  from pg_roles where rolname = 'probe_ledger_fn'
union all
select 11, 'P1 role owns the api functions and no table',
  (select count(*) from pg_proc p where p.pronamespace = 'probe_api'::regnamespace and pg_get_userbyid(p.proowner) = 'probe_ledger_fn') = 3
  and not exists (select 1 from pg_class c where pg_get_userbyid(c.relowner) = 'probe_ledger_fn'), ''
union all
select 20, 'P2 anon can run no probe function', not exists (
  select 1 from pg_proc p where p.pronamespace in ('probe_api'::regnamespace, 'probe_private'::regnamespace)
  and has_function_privilege('anon', p.oid, 'execute')), ''
union all
select 21, 'P2 signed-in users can run only the three api functions', (
  select count(*) filter (where p.pronamespace = 'probe_api'::regnamespace) = 3 and count(*) = 3 from pg_proc p
  where p.pronamespace in ('probe_api'::regnamespace, 'probe_private'::regnamespace)
  and has_function_privilege('authenticated', p.oid, 'execute')),
  (select coalesce(string_agg(p.oid::regprocedure::text, ', '), '') from pg_proc p
  where p.pronamespace in ('probe_api'::regnamespace, 'probe_private'::regnamespace)
  and has_function_privilege('authenticated', p.oid, 'execute'))
union all
select 22, 'P2 a later function is closed by default', not has_function_privilege('authenticated', 'probe_private.late()', 'execute'), ''
union all
select 23, 'P2 the app roles cannot reach the private tables', not exists (
  select 1 from pg_class c, (values ('anon'), ('authenticated')) as who(name)
  where c.relnamespace = 'probe_private'::regnamespace and c.relkind = 'r'
  and (has_table_privilege(who.name, c.oid, 'select, insert, update, delete') or has_schema_privilege(who.name, 'probe_private', 'usage'))), ''
union all
select 24, 'P2 info: default grants already set in this database', null, coalesce((
  select string_agg(pg_get_userbyid(d.defaclrole) || ' in ' || coalesce(d.defaclnamespace::regnamespace::text, 'all schemas') || ' for '
  || d.defaclobjtype::text || ': ' || array_to_string(d.defaclacl, ' '), '; ') from pg_default_acl d), 'none')
union all
select 31, 'P3 every definer function has an empty search_path', not exists (
  select 1 from pg_proc p where p.pronamespace in ('probe_api'::regnamespace, 'probe_private'::regnamespace)
  and p.prosecdef and not coalesce(p.proconfig @> array['search_path=""'], false)), ''
union all
select 50, 'P5 info: role can read auth.sessions', null,
  (has_schema_privilege('probe_ledger_fn', 'auth', 'usage') and has_table_privilege('probe_ledger_fn', 'auth.sessions', 'select'))::text
union all
select 51, 'P5 info: role can use the auth schema (auth.uid)', null, has_schema_privilege('probe_ledger_fn', 'auth', 'usage')::text;

select check_name, passed, detail from probe_result order by n;
