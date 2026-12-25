-- Removes everything probe.sql made and restores the default it changed. Every row of the result must be true.
drop schema if exists probe_api, probe_private cascade;
do $$ begin revoke select on auth.sessions from probe_ledger_fn; exception when others then null; end $$;
do $$ begin revoke usage on schema auth from probe_ledger_fn; exception when others then null; end $$;
alter default privileges grant execute on functions to public;
drop role if exists probe_ledger_fn;

select 'probe schemas gone' as check_name,
  not exists (select 1 from pg_namespace where nspname like 'probe\_%') as passed
union all
select 'probe role gone', not exists (select 1 from pg_roles where rolname like 'probe\_%')
union all
select 'default execute restored', not exists (
  select 1 from pg_default_acl d where d.defaclnamespace = 0 and d.defaclobjtype = 'f'
  and pg_get_userbyid(d.defaclrole) = current_user);
