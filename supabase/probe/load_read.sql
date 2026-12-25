-- One statement is one snapshot: everything up to the highest number seen must be there.
insert into probe_ci.seen select 'design', count(*), coalesce(max(version), 0) from probe_private.change where scope_id = 1;
insert into probe_ci.seen select 'fault', count(*), coalesce(max(version), 0) from probe_ci.fault;
