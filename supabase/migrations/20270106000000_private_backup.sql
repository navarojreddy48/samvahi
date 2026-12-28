-- A copy of each account's own records, so they come back on a new phone. The phone sends the whole set; the server only
-- keeps it and hands it back to the same account. Applied as one transaction.

create table ledger.private_backup (
  person_id uuid primary key references ledger.app_user,
  version bigint not null,
  content text not null check (octet_length(content) <= 5000000),
  saved_at timestamptz not null default now()
);
alter table ledger.private_backup enable row level security;
create policy fn_read on ledger.private_backup for select to ledger_fn using (true);
create policy fn_add on ledger.private_backup for insert to ledger_fn with check (true);
create policy fn_change on ledger.private_backup for update to ledger_fn using (true) with check (true);
grant select, insert, update on ledger.private_backup to ledger_fn;

-- A deleted account keeps no copy. This runs as the database owner, as the function role can never delete.
create function private.drop_backup() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  delete from ledger.private_backup b where b.person_id = new.person_id;
  return new;
end $$;
create trigger drop_backup after update of state on ledger.app_user
  for each row when (new.state <> 'active') execute function private.drop_backup();

-- The content is returned only when this phone doesn't already have that version.
create function api.load_private_backup(p_known bigint default 0) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; held ledger.private_backup;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  select * into held from ledger.private_backup b where b.person_id = me.person;
  return private.answer('applied', jsonb_build_object('version', coalesce(held.version, 0),
    'content', case when held.version is distinct from p_known then held.content end));
end $$;

-- Saved only over the version the phone started from, so one phone never silently replaces what another saved.
create function api.save_private_backup(p_base bigint, p_content text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare me record; held bigint;
begin
  me := private.enter_phone();
  if me.refusal is not null then return me.refusal; end if;
  if p_base is null or p_content is null then return private.refused('INVALID'); end if;
  if octet_length(p_content) > 5000000 then return private.refused('TOO_LARGE'); end if;
  select b.version into held from ledger.private_backup b where b.person_id = me.person;
  if coalesce(held, 0) <> p_base then return private.refused('CHANGED'); end if;
  insert into ledger.private_backup as b (person_id, version, content) values (me.person, p_base + 1, p_content)
    on conflict (person_id) do update set version = excluded.version, content = excluded.content, saved_at = now();
  return private.answer('applied', jsonb_build_object('version', p_base + 1));
end $$;

revoke execute on function api.load_private_backup(bigint), api.save_private_backup(bigint, text) from public;
grant execute on function api.load_private_backup(bigint), api.save_private_backup(bigint, text) to authenticated;

revoke execute on function private.drop_backup() from public;
grant create on schema api to ledger_fn; -- Needed only for this hand-over.
alter function api.load_private_backup(bigint) owner to ledger_fn;
alter function api.save_private_backup(bigint, text) owner to ledger_fn;
revoke create on schema api from ledger_fn;
