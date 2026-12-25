-- CI ONLY. The part of Supabase's auth schema that the migrations refer to.
create table auth.users (id uuid primary key);
grant references, select, insert on auth.users to migrator;
