\set undo random(1, 10)
begin;
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-00000000000a","role":"authenticated"}', true);
select probe_api.add_change(1, 'load');
select pg_sleep(random() * 0.005);
\if :undo = 1
rollback;
\else
commit;
\endif
