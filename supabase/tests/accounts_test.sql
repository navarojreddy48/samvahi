-- One result for each check: name | t or f. Made-up identities only. Runs on a temporary database.
create temp table results (n serial, check_name text, ok boolean);

create function pg_temp.ask(who int, session int, q text, provider text default 'google') returns jsonb language plpgsql as $$
declare r jsonb;
begin
  perform set_config('request.jwt.claims', json_build_object(
    'sub', '00000000-0000-0000-0000-' || lpad(who::text, 12, '0'),
    'session_id', '10000000-0000-0000-0000-' || lpad(session::text, 12, '0'),
    'app_metadata', json_build_object('provider', provider))::text, true);
  set local role authenticated;
  execute q into r;
  reset role;
  return r;
end $$;

create function pg_temp.denied(as_role text, q text) returns boolean language plpgsql as $$
begin
  execute format('set local role %I', as_role);
  execute q;
  reset role;
  return false;
exception when insufficient_privilege then
  return true; -- Leaving the block also restores the role.
end $$;

create function pg_temp.op(n int) returns text language sql as $$ select quote_literal('20000000-0000-0000-0000-' || lpad(n::text, 12, '0')) $$;
create function pg_temp.say(name text, ok boolean) returns void language sql as $$ insert into results (check_name, ok) values (name, coalesce(ok, false)) $$;

insert into auth.users select ('00000000-0000-0000-0000-' || lpad(i::text, 12, '0'))::uuid from generate_series(1, 3) i;

do $$
declare
  a jsonb; b jsonb;
  reg text := format('select api.register_profile(%s, %L, true)', pg_temp.op(1), 'Invented One');
begin
  perform pg_temp.say('RT-01 signed-out role cannot call', pg_temp.denied('anon', reg));
  perform pg_temp.say('RT-01 no token is refused', pg_temp.ask(1, 1, reg, 'none') ->> 'code' = 'SIGNED_OUT');
  perform pg_temp.say('sign-in by email is refused', pg_temp.ask(1, 1, reg, 'email') ->> 'code' = 'SIGNED_OUT');
  perform pg_temp.say('under age is refused', pg_temp.ask(1, 1, format('select api.register_profile(%s, %L, false)', pg_temp.op(2), 'x')) ->> 'code' = 'AGE_REQUIRED');
  perform pg_temp.say('empty name is refused', pg_temp.ask(1, 1, format('select api.register_profile(%s, %L, true)', pg_temp.op(2), '  ')) ->> 'code' = 'INVALID');
  perform pg_temp.say('long name is refused', pg_temp.ask(1, 1, format('select api.register_profile(%s, %L, true)', pg_temp.op(2), repeat('a', 61))) ->> 'code' = 'INVALID');

  a := pg_temp.ask(1, 1, reg);
  b := pg_temp.ask(1, 1, reg);
  perform pg_temp.say('profile is created', a ->> 'status' = 'applied' and a ->> 'person_id' is not null and a ->> 'generation' is not null);
  perform pg_temp.say('BR-09 a repeat returns the first answer', a = b and (select count(*) from ledger.app_user) = 1);
  perform pg_temp.say('REUSED_ID for other content', pg_temp.ask(1, 1, format('select api.register_profile(%s, %L, true)', pg_temp.op(1), 'Other')) ->> 'code' = 'REUSED_ID');
  perform pg_temp.say('REUSED_ID for another account', pg_temp.ask(2, 2, reg) ->> 'code' = 'REUSED_ID' and (select count(*) from ledger.app_user) = 1);
  perform pg_temp.say('reused IDs are recorded', (select count(*) from ledger.security_event) = 2);
  perform pg_temp.say('a second profile is refused', pg_temp.ask(1, 1, format('select api.register_profile(%s, %L, true)', pg_temp.op(3), 'Again')) ->> 'code' = 'INVALID');
  perform pg_temp.say('no device without a profile', pg_temp.ask(3, 9, format('select api.register_device(%s)', pg_temp.op(4))) ->> 'code' = 'INVALID');

  perform pg_temp.ask(1, 1, format('select api.register_device(%s)', pg_temp.op(5)));
  perform pg_temp.ask(1, 3, format('select api.register_device(%s)', pg_temp.op(6)));
  perform pg_temp.say('two phones are registered', (select count(*) from ledger.device_session) = 2);
  perform pg_temp.say('an unregistered session cannot sign others out', pg_temp.ask(1, 4, format('select api.revoke_other_sessions(%s)', pg_temp.op(7))) ->> 'code' = 'INVALID');
  a := pg_temp.ask(1, 1, format('select api.revoke_other_sessions(%s)', pg_temp.op(8)));
  perform pg_temp.say('FR-07 the other phone is signed out', a ->> 'revoked' = '1');
  perform pg_temp.say('RT-09 the revoked phone is refused', pg_temp.ask(1, 3, format('select api.register_device(%s)', pg_temp.op(9))) ->> 'code' = 'SIGNED_OUT');
  perform pg_temp.say('RT-09 its earlier operation is refused too', pg_temp.ask(1, 3, format('select api.register_device(%s)', pg_temp.op(6))) ->> 'code' = 'SIGNED_OUT');
  perform pg_temp.say('this phone still works', pg_temp.ask(1, 1, format('select api.register_device(%s)', pg_temp.op(10))) ->> 'status' = 'applied');

  update ledger.server_state set accepting_changes = false;
  perform pg_temp.say('a restored server takes no changes', pg_temp.ask(1, 1, format('select api.register_device(%s)', pg_temp.op(11))) ->> 'code' = 'SERVER_CHANGED');
  update ledger.server_state set accepting_changes = true;
end $$;

do $$
declare a jsonb; load text := 'select api.load_private_backup(%s)'; save text := 'select api.save_private_backup(%s, %L)';
begin
  perform pg_temp.say('backup: none yet', pg_temp.ask(1, 1, format(load, 0)) ->> 'version' = '0');
  perform pg_temp.say('backup: first save', pg_temp.ask(1, 1, format(save, 0, 'one')) ->> 'version' = '1');
  perform pg_temp.say('backup: an older start is refused', pg_temp.ask(1, 1, format(save, 0, 'two')) ->> 'code' = 'CHANGED');
  a := pg_temp.ask(1, 1, format(load, 0));
  perform pg_temp.say('backup: comes back to the same account', a ->> 'content' = 'one' and a ->> 'version' = '1');
  perform pg_temp.say('backup: not sent again when already held', pg_temp.ask(1, 1, format(load, 1)) ->> 'content' is null);
  perform pg_temp.ask(2, 2, format('select api.register_profile(%s, %L, true)', pg_temp.op(30), 'Invented Two'));
  perform pg_temp.ask(2, 2, format('select api.register_device(%s)', pg_temp.op(31)));
  perform pg_temp.say('backup: another account sees nothing', pg_temp.ask(2, 2, format(load, 0)) ->> 'version' = '0');
  perform pg_temp.say('backup: too large is refused', pg_temp.ask(1, 1, format(save, 1, repeat('a', 5000001))) ->> 'code' = 'TOO_LARGE');
  perform pg_temp.say('backup: signed-out role cannot call', pg_temp.denied('anon', format(load, 0)));
  perform pg_temp.say('backup: the table cannot be read directly', pg_temp.denied('authenticated', 'select * from ledger.private_backup'));
end $$;

-- Tables are named by object ID, as a text name could be looked up before the schema filter applies.
select pg_temp.say('RT-03 app roles cannot touch ' || c.relname || ' (' || r || ')',
  -- Signed-in users may read some tables, under row security. Nobody may change one.
  not has_table_privilege(r, c.oid, 'insert, update, delete, truncate') and (r = 'authenticated' or not has_table_privilege(r, c.oid, 'select')))
from pg_class c, unnest(array['anon', 'authenticated']) r where c.relnamespace = 'ledger'::regnamespace and c.relkind = 'r';
select pg_temp.say('direct read is refused', pg_temp.denied('authenticated', 'select * from ledger.app_user'));
select pg_temp.say('RT-14 helpers cannot be called', pg_temp.denied('authenticated', 'select private.enter()'));

select pg_temp.say('row security on every table', bool_and(c.relrowsecurity))
from pg_class c where c.relnamespace = 'ledger'::regnamespace and c.relkind = 'r';
select pg_temp.say('RT-20 every changing api function is restricted', count(*) = 47 and bool_and(
    p.prosecdef and p.proowner = 'ledger_fn'::regrole and coalesce(p.proconfig @> array['search_path=""'], false)
    and not has_function_privilege('anon', p.oid, 'execute')))
from pg_proc p where p.pronamespace = 'api'::regnamespace and p.proname not in ('sync_pull', 'request_deletion');
select pg_temp.say('RT-20 account deletion is restricted', p.prosecdef and coalesce(p.proconfig @> array['search_path=""'], false)
  and not has_function_privilege('anon', p.oid, 'execute'))
from pg_proc p where p.pronamespace = 'api'::regnamespace and p.proname = 'request_deletion';
select pg_temp.say('RT-20 the reading function runs with the caller''s rights', not p.prosecdef and not has_function_privilege('anon', p.oid, 'execute'))
from pg_proc p where p.pronamespace = 'api'::regnamespace and p.proname = 'sync_pull';
select pg_temp.say('the function role cannot delete, or change history',
  not exists (select 1 from pg_class c where c.relnamespace = 'ledger'::regnamespace and c.relkind = 'r' and has_table_privilege('ledger_fn', c.oid, 'delete, truncate'))
  and not has_table_privilege('ledger_fn', 'ledger.operation', 'update')
  and not has_table_privilege('ledger_fn', 'ledger.audit_event', 'update, select')
  and not has_schema_privilege('ledger_fn', 'api', 'create'));
select pg_temp.say('nothing was created in public', not exists (select 1 from pg_class where relnamespace = 'public'::regnamespace));

select check_name, ok from results order by n;
