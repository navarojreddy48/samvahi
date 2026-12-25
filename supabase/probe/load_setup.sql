-- CI ONLY, P6 and P7. The fault table takes numbers from one sequence without a lock: the reader must catch it.
create schema probe_ci;
create table probe_ci.fault (version bigint generated always as identity);
create table probe_ci.seen (source text, total bigint, highest bigint);
truncate probe_private.change;
update probe_private.scope set head_version = 0;
