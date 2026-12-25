-- CI ONLY. A rough stand-in for what Supabase provides. A pass here does not prove Supabase behaviour.
create role anon nologin;
create role authenticated nologin;
create role service_role nologin bypassrls;
-- Like Supabase's `postgres`: may create roles and schemas, is not a superuser.
create role migrator login createrole bypassrls;
grant anon, authenticated, service_role to migrator;
grant create on database probe to migrator;

create schema auth;
create table auth.sessions (id uuid primary key);
grant usage on schema auth to anon, authenticated, service_role, migrator;
grant select on auth.sessions to migrator;
