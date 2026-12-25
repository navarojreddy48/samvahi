create temp table verdict (check_name text, passed boolean, detail text);
insert into verdict
select 'P6 numbers have no gap or repeat', count(*) > 500 and min(version) = 1 and max(version) = count(*)
  and max(version) = (select head_version from probe_private.scope where id = 1), count(*) || ' committed changes'
  from probe_private.change where scope_id = 1
union all
select 'P7 a reader never saw a number with an earlier one missing', not exists (select 1 from probe_ci.seen where source = 'design' and total <> highest),
  (select count(*) || ' looks, ' || count(distinct highest) || ' different heights' from probe_ci.seen where source = 'design')
union all
select 'P7 the reader was looking while writes ran', (select count(distinct highest) from probe_ci.seen where source = 'design') > 5, ''
union all
select 'P7 deliberate fault is caught', exists (select 1 from probe_ci.seen where source = 'fault' and total <> highest),
  (select count(*) || ' looks found a missing number' from probe_ci.seen where source = 'fault' and total <> highest);
do $$
declare refused boolean := false;
begin
  begin insert into probe_private.change values (1, 999999, 'skip'); exception when others then refused := sqlerrm = 'not the next change number'; end;
  insert into verdict values ('P6 a wrong change number is refused', refused, '');
end $$;
select * from verdict;
