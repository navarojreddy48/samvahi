begin;
insert into probe_ci.fault default values;
select pg_sleep(random() * 0.02);
commit;
