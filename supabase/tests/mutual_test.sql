-- One result for each check: name | t or f. Made-up identities only. Runs after accounts_test.sql on a temporary database.
\set cases `cat ../tests/mutual_cases.json`
select set_config('test.cases', :'cases', false) \g /dev/null
create temp table results (n serial, check_name text, ok boolean);
create function pg_temp.say(name text, ok boolean) returns void language sql as $$ insert into results (check_name, ok) values (name, coalesce(ok, false)) $$;

create function pg_temp.uid(prefix int, n int) returns uuid language sql as $$ select (prefix || '0000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;

-- Calls one api function as person [who] on their own phone, as the app's role.
create function pg_temp.ask(who int, call text) returns jsonb language plpgsql as $$
declare r jsonb;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.uid(0, who), 'session_id', pg_temp.uid(1, who),
    'app_metadata', json_build_object('provider', 'google'))::text, true);
  set local role authenticated;
  execute 'select api.' || call into r;
  reset role;
  return r;
end $$;

create sequence pg_temp.ops;
create function pg_temp.op() returns text language sql as $$ select quote_literal(pg_temp.uid(3, nextval('pg_temp.ops')::int)) $$;

insert into auth.users select pg_temp.uid(0, i) from generate_series(11, 13) i;
do $$
begin
  for i in 11..13 loop
    perform pg_temp.ask(i, format('register_profile(%s, %L, true)', pg_temp.op(), 'Invented ' || i));
    perform pg_temp.ask(i, format('register_device(%s)', pg_temp.op()));
  end loop;
end $$;

-- A new account that both people are in: its ID and each one's place.
create function pg_temp.pair(out scope uuid, out a uuid, out b uuid) language plpgsql as $$
declare invite jsonb; redeemed jsonb;
begin
  scope := (pg_temp.ask(11, format('create_mutual_account(%s)', pg_temp.op())) ->> 'scope_id')::uuid;
  invite := pg_temp.ask(11, format('create_invitation(%s, %L)', pg_temp.op(), scope));
  redeemed := pg_temp.ask(12, format('redeem_invitation(%s, %L)', pg_temp.op(), invite ->> 'code'));
  b := (pg_temp.ask(11, format('decide_join(%s, %L, true, true)', pg_temp.op(), redeemed ->> 'invitation_id')) ->> 'participant_id')::uuid;
  select p.participant_id into a from ledger.participant p where p.scope_id = scope and p.join_order = 1;
end $$;

do $$
declare scope uuid; invite jsonb; redeemed jsonb; r jsonb; op text; code text;
begin
  scope := (pg_temp.ask(11, format('create_mutual_account(%s)', pg_temp.op())) ->> 'scope_id')::uuid;
  perform pg_temp.say('an account is created', scope is not null);
  op := pg_temp.op();
  invite := pg_temp.ask(11, format('create_invitation(%s, %L)', op, scope));
  code := invite ->> 'code';
  perform pg_temp.say('FR-20 the code is long and unambiguous', code ~ '^[2-9A-HJ-NP-Z]{20}$');
  perform pg_temp.say('FR-20 a repeat does not show the code again', pg_temp.ask(11, format('create_invitation(%s, %L)', op, scope)) ->> 'code' is null);
  perform pg_temp.say('FR-20 the code itself is not stored',
    not exists (select 1 from ledger.invitation i where encode(i.code_hash, 'escape') = code)
    and not exists (select 1 from ledger.operation o where o.result::text like '%' || code || '%'));
  perform pg_temp.say('nobody else can invite to it', pg_temp.ask(13, format('create_invitation(%s, %L)', pg_temp.op(), scope)) ->> 'code' = 'NOT_FOUND');
  perform pg_temp.say('FR-22 one''s own code is not accepted', pg_temp.ask(11, format('redeem_invitation(%s, %L)', pg_temp.op(), code)) ->> 'code' = 'CODE_NOT_ACCEPTED');
  redeemed := pg_temp.ask(12, format('redeem_invitation(%s, %L)', pg_temp.op(), lower(substr(code, 1, 10) || '-' || substr(code, 11))));
  perform pg_temp.say('FR-21 redeeming shows the inviter and a check code', redeemed ->> 'inviter_name' = 'Invented 11' and redeemed ->> 'check_code' ~ '^[0-9]{6}$');
  r := pg_temp.ask(12, 'sync_pull(''{}'')');
  perform pg_temp.say('RT-11 nothing is readable before approval', jsonb_array_length(r -> 'scopes') = 0);
  r := pg_temp.ask(11, 'sync_pull(''{}'')');
  perform pg_temp.say('the inviter sees who is waiting and the same check code',
    jsonb_path_exists(r, '$.scopes[*].records[*] ? (@.type == "invitation" && @.content.state == "redeemed" && @.content.name == "Invented 12" && @.content.check_code == $c)',
      jsonb_build_object('c', redeemed ->> 'check_code')));
  perform pg_temp.say('a used code is not accepted', pg_temp.ask(13, format('redeem_invitation(%s, %L)', pg_temp.op(), code)) ->> 'code' = 'CODE_NOT_ACCEPTED');
  perform pg_temp.say('approval needs matching codes', pg_temp.ask(11, format('decide_join(%s, %L, true, false)', pg_temp.op(), redeemed ->> 'invitation_id')) ->> 'code' = 'INVALID');
  perform pg_temp.say('only the inviter approves', pg_temp.ask(12, format('decide_join(%s, %L, true, true)', pg_temp.op(), redeemed ->> 'invitation_id')) ->> 'code' = 'NOT_FOUND');
  perform pg_temp.say('the inviter approves', pg_temp.ask(11, format('decide_join(%s, %L, true, true)', pg_temp.op(), redeemed ->> 'invitation_id')) ->> 'status' = 'applied');
  r := pg_temp.ask(12, 'sync_pull(''{}'')');
  perform pg_temp.say('the joiner now downloads the account and both people',
    jsonb_array_length(r -> 'scopes') = 1 and jsonb_array_length(jsonb_path_query_array(r, '$.scopes[0].records[*] ? (@.type == "participant" && @.content.name != null)')) = 2);
  perform pg_temp.say('the joiner sees no invitation', not jsonb_path_exists(r, '$.scopes[*].records[*] ? (@.type == "invitation").content.state'));
  perform pg_temp.say('a second download from that position is empty',
    pg_temp.ask(12, format('sync_pull(%L)', jsonb_build_object(scope::text, r -> 'scopes' -> 0 -> 'position'))) -> 'scopes' -> 0 -> 'records' = '[]');
  perform pg_temp.say('RT-02 a stranger downloads nothing', jsonb_array_length(pg_temp.ask(13, 'sync_pull(''{}'')') -> 'scopes') = 0);
  perform pg_temp.say('RT-10 a stranger cannot add to it', pg_temp.ask(13, format('propose_mutual_entry(%s, %L, %L, %L, ''received'', ''100'', current_date)',
    pg_temp.op(), scope, gen_random_uuid(), gen_random_uuid())) ->> 'code' = 'NOT_FOUND');
  for i in 1..5 loop perform pg_temp.ask(13, format('redeem_invitation(%s, %L)', pg_temp.op(), 'WRONGWRONGWRONGWRON' || i)); end loop;
  perform pg_temp.say('FR-22 guessing is blocked', pg_temp.ask(13, format('redeem_invitation(%s, %L)', pg_temp.op(), 'WRONGWRONGWRONGWRONG')) ->> 'code' = 'RATE_LIMITED');
end $$;

-- The shared cases. The app's own balance rules run the same file.
do $$
declare
  c jsonb; s jsonb; acc record; r jsonb; got text; who int; k int := 0; call text; entry uuid; bad text;
begin
  for c in select * from jsonb_array_elements(current_setting('test.cases')::jsonb) loop
    k := k + 1; bad := null;
    acc := pg_temp.pair();
    for s in select * from jsonb_array_elements(c -> 'steps') loop
      who := case s ->> 'as' when 'A' then 11 else 12 end;
      entry := pg_temp.uid(4, k * 100 + (s ->> 'entry')::int);
      call := case s ->> 'do'
        when 'propose' then format('propose_mutual_entry(%s, %L, %L, %L, %L, %L, current_date)', pg_temp.op(), acc.scope, entry,
          case s ->> 'owner' when 'A' then acc.a else acc.b end, s ->> 'kind', s ->> 'amount')
        when 'correct' then format('propose_mutual_correction(%s, %L, %L, %s, %L, current_date)', pg_temp.op(),
          pg_temp.uid(4, k * 100 + (s ->> 'of')::int), entry, s ->> 'version', s ->> 'amount')
        when 'counter' then format('counter_mutual_entry(%s, %L, %s, %L, current_date)', pg_temp.op(), entry, s ->> 'version', s ->> 'amount')
        when 'cancel' then format('cancel_mutual_entry(%s, %L, %s)', pg_temp.op(), entry, s ->> 'version')
        else format('decide_mutual_entry(%s, %L, %s, %L)', pg_temp.op(), entry, s ->> 'version', s ->> 'do')
      end;
      r := pg_temp.ask(who, call);
      got := case r ->> 'status' when 'applied' then 'applied' else r ->> 'code' end;
      if got is distinct from coalesce(s ->> 'expect', 'applied') then bad := coalesce(bad, s::text || ' got ' || got); end if;
      if s ? 'a' and (private.balance(acc.a) <> (s ->> 'a')::bigint or private.balance(acc.b) <> (s ->> 'b')::bigint) then
        bad := coalesce(bad, s::text || ' balances ' || private.balance(acc.a) || ' ' || private.balance(acc.b));
      end if;
    end loop;
    perform pg_temp.say((c ->> 'name') || coalesce(' -- ' || bad, ''), bad is null);
  end loop;
end $$;

-- Blocking and disconnecting (step 2.6).
do $$
declare
  acc record; other_scope uuid; op text; r jsonb; code text; head bigint; waiting uuid := gen_random_uuid(); done uuid := gen_random_uuid(); first text; again jsonb;
  procedure_text text;
begin
  acc := pg_temp.pair();
  procedure_text := format('propose_mutual_entry(%%s, %L, %%L, %L, ''received'', ''500'', current_date)', acc.scope, acc.a);
  first := pg_temp.op();
  perform pg_temp.ask(12, format(procedure_text, first, done));
  perform pg_temp.ask(11, format('decide_mutual_entry(%s, %L, 1, ''approve'')', pg_temp.op(), done));
  select s.head_version into head from ledger.scope s where s.scope_id = acc.scope;
  perform pg_temp.say('a person cannot block themselves', pg_temp.ask(11, format('set_block(%s, %L, true)', pg_temp.op(), acc.a)) ->> 'code' = 'NOT_FOUND');
  perform pg_temp.say('a stranger cannot block someone they share nothing with', pg_temp.ask(13, format('set_block(%s, %L, true)', pg_temp.op(), acc.b)) ->> 'code' = 'NOT_FOUND');
  perform pg_temp.say('FR-28 a person is blocked', pg_temp.ask(11, format('set_block(%s, %L, true)', pg_temp.op(), acc.b)) ->> 'status' = 'applied');
  perform pg_temp.say('RT-12 blocking adds no change the other can see', (select s.head_version from ledger.scope s where s.scope_id = acc.scope) = head);
  perform pg_temp.say('RT-12 the blocked person is told nothing',
    not jsonb_path_exists(pg_temp.ask(12, 'sync_pull(''{}'')'), '$.scopes[*] ? (@.blocked == true)'));
  perform pg_temp.say('the blocker sees the block',
    jsonb_path_exists(pg_temp.ask(11, 'sync_pull(''{}'')'), '$.scopes[*] ? (@.scope_id == $s && @.blocked == true)', jsonb_build_object('s', acc.scope)));
  perform pg_temp.say('FR-28 a blocked person cannot propose', pg_temp.ask(12, format(procedure_text, pg_temp.op(), gen_random_uuid())) ->> 'code' = 'NOT_FOUND');
  perform pg_temp.say('a repeat of what was applied before the block still answers', pg_temp.ask(12, format(procedure_text, first, done)) ->> 'status' = 'applied');
  perform pg_temp.say('FR-28 nor correct', pg_temp.ask(12, format('propose_mutual_correction(%s, %L, %L, 1, ''100'', current_date)', pg_temp.op(), done, gen_random_uuid())) ->> 'code' = 'NOT_FOUND');
  perform pg_temp.say('the blocker can still propose', pg_temp.ask(11, format(procedure_text, pg_temp.op(), waiting)) ->> 'status' = 'applied');
  perform pg_temp.say('FR-28 the blocked cannot suggest a change', pg_temp.ask(12, format('counter_mutual_entry(%s, %L, 1, ''100'', current_date)', pg_temp.op(), waiting)) ->> 'code' = 'NOT_FOUND');

  other_scope := (pg_temp.ask(11, format('create_mutual_account(%s)', pg_temp.op())) ->> 'scope_id')::uuid;
  code := pg_temp.ask(11, format('create_invitation(%s, %L)', pg_temp.op(), other_scope)) ->> 'code';
  perform pg_temp.say('FR-28 a blocked person cannot accept an invitation', pg_temp.ask(12, format('redeem_invitation(%s, %L)', pg_temp.op(), code)) ->> 'code' = 'CODE_NOT_ACCEPTED');
  perform pg_temp.ask(11, format('set_block(%s, %L, false)', pg_temp.op(), acc.b));
  perform pg_temp.say('unblocking lets them again', pg_temp.ask(12, format('redeem_invitation(%s, %L)', pg_temp.op(), code)) ->> 'status' = 'applied');

  op := pg_temp.op();
  perform pg_temp.say('a stranger cannot disconnect it', pg_temp.ask(13, format('disconnect(%s, %L)', pg_temp.op(), acc.scope)) ->> 'code' = 'NOT_FOUND');
  perform pg_temp.say('FR-29 disconnecting needs no agreement', pg_temp.ask(12, format('disconnect(%s, %L)', op, acc.scope)) ->> 'status' = 'applied');
  perform pg_temp.say('a repeated disconnect changes nothing', pg_temp.ask(12, format('disconnect(%s, %L)', op, acc.scope)) ->> 'status' = 'applied');
  perform pg_temp.say('BR-22 the account is frozen and waiting entries are cancelled',
    (select s.state from ledger.scope s where s.scope_id = acc.scope) = 'frozen'
    and (select e.state from ledger.mutual_entry e where e.entry_id = waiting) = 'cancelled');
  perform pg_temp.say('BR-22 confirmed history and the balance are unchanged',
    (select e.state from ledger.mutual_entry e where e.entry_id = done) = 'confirmed' and private.balance(acc.a) = 500);
  r := pg_temp.ask(12, 'sync_pull(''{}'')');
  perform pg_temp.say('RT-05 the one who left downloads nothing of it', not jsonb_path_exists(r, '$.scopes[*] ? (@.scope_id == $s)', jsonb_build_object('s', acc.scope)));
  perform pg_temp.say('RT-05 nor can they change it', pg_temp.ask(12, format(procedure_text, pg_temp.op(), gen_random_uuid())) ->> 'code' = 'NOT_FOUND');
  r := pg_temp.ask(11, 'sync_pull(''{}'')');
  perform pg_temp.say('the other keeps the history, marked closed',
    jsonb_path_exists(r, '$.scopes[*] ? (@.scope_id == $s).records[*] ? (@.type == "scope" && @.content.state == "frozen")', jsonb_build_object('s', acc.scope)));
  perform pg_temp.say('a closed account takes no changes from the other either',
    pg_temp.ask(11, format(procedure_text, pg_temp.op(), gen_random_uuid())) ->> 'code' = 'NOT_FOUND'
    and pg_temp.ask(11, format('propose_mutual_correction(%s, %L, %L, 1, ''100'', current_date)', pg_temp.op(), done, gen_random_uuid())) ->> 'code' = 'NOT_FOUND');
  perform pg_temp.say('the moved functions cannot be called by the app role', not exists (
    select 1 from pg_proc p where p.pronamespace = 'private'::regnamespace and has_function_privilege('authenticated', p.oid, 'execute')
      and p.proname in ('redeem_invitation', 'propose_mutual_entry', 'propose_mutual_correction', 'counter_mutual_entry')));
end $$;

-- Account deletion (step 2.6). [age] is how long ago the person signed in, in seconds; null sends no sign-in time.
create function pg_temp.erase(who int, age int) returns jsonb language plpgsql as $$
declare r jsonb; call text := format('select api.request_deletion(%s, true)', pg_temp.op());
begin
  perform set_config('request.jwt.claims', jsonb_strip_nulls(jsonb_build_object('sub', pg_temp.uid(0, who), 'session_id', pg_temp.uid(1, who),
    'app_metadata', jsonb_build_object('provider', 'google'),
    'amr', case when age is not null then jsonb_build_array(jsonb_build_object('method', 'oauth', 'timestamp', floor(extract(epoch from now()))::bigint - age)) end))::text, true);
  set local role authenticated;
  execute call into r;
  reset role;
  return r;
end $$;

do $$
declare acc record; mine uuid := gen_random_uuid(); theirs uuid := gen_random_uuid(); waiting uuid := gen_random_uuid(); r jsonb; person uuid;
begin
  acc := pg_temp.pair();
  perform pg_temp.ask(12, format('propose_mutual_entry(%s, %L, %L, %L, ''received'', ''700'', current_date, ''leaver words'')', pg_temp.op(), acc.scope, mine, acc.a));
  perform pg_temp.ask(11, format('decide_mutual_entry(%s, %L, 1, ''approve'')', pg_temp.op(), mine));
  perform pg_temp.ask(11, format('propose_mutual_entry(%s, %L, %L, %L, ''received'', ''300'', current_date, ''stayer words'')', pg_temp.op(), acc.scope, theirs, acc.a));
  perform pg_temp.ask(12, format('decide_mutual_entry(%s, %L, 1, ''approve'')', pg_temp.op(), theirs));
  perform pg_temp.ask(11, format('propose_mutual_entry(%s, %L, %L, %L, ''received'', ''100'', current_date)', pg_temp.op(), acc.scope, waiting, acc.a));
  select p.person_id into person from ledger.participant p where p.participant_id = acc.b;
  perform pg_temp.say('FR-66 deletion needs a sign-in time', pg_temp.erase(12, null) ->> 'code' = 'REAUTH_REQUIRED');
  perform pg_temp.say('FR-66 deletion needs a recent sign-in', pg_temp.erase(12, 3600) ->> 'code' = 'REAUTH_REQUIRED');
  perform pg_temp.say('nothing changed by a refused deletion', (select s.state from ledger.scope s where s.scope_id = acc.scope) = 'active');
  perform pg_temp.say('FR-66 the account is deleted', pg_temp.erase(12, 30) ->> 'status' = 'applied');
  perform pg_temp.say('the sign-in and the name are gone',
    not exists (select 1 from auth.users u where u.id = pg_temp.uid(0, 12))
    and not exists (select 1 from ledger.person_profile n where n.person_id = person)
    and (select u.state = 'deleted' and u.auth_user_id is null from ledger.app_user u where u.person_id = person));
  perform pg_temp.say('L1 approved history and the balance stay', private.balance(acc.a) = 1000
    and (select count(*) from ledger.mutual_entry e where e.scope_id = acc.scope and e.state = 'confirmed') = 2);
  perform pg_temp.say('what was waiting is cancelled and the account closes',
    (select e.state from ledger.mutual_entry e where e.entry_id = waiting) = 'cancelled'
    and (select s.state from ledger.scope s where s.scope_id = acc.scope) = 'frozen');
  perform pg_temp.say('only the leaver''s notes are cleared',
    (select v.note is null from ledger.mutual_entry_version v where v.entry_id = mine)
    and (select v.note = 'stayer words' from ledger.mutual_entry_version v where v.entry_id = theirs));
  r := pg_temp.ask(11, 'sync_pull(''{}'')');
  perform pg_temp.say('the other person keeps the history without the name', jsonb_path_exists(r,
    '$.scopes[*] ? (@.scope_id == $s).records[*] ? (@.type == "participant" && @.content.me == false && @.content.name == null)', jsonb_build_object('s', acc.scope)));
  perform pg_temp.say('the deleted account''s session reads nothing', pg_temp.ask(12, 'sync_pull(''{}'')') ->> 'code' = 'SIGNED_OUT');
  perform pg_temp.say('nor can it register again', pg_temp.ask(12, format('register_profile(%s, ''Back'', true)', pg_temp.op())) ->> 'code' = 'SIGNED_OUT');
end $$;

-- Loan accounts: the same rules, with the lender as the owner of the money.
insert into auth.users select pg_temp.uid(0, i) from generate_series(14, 15) i;
do $$
declare scope uuid; invite jsonb; redeemed jsonb; a uuid; r jsonb; entry uuid := gen_random_uuid();
begin
  for i in 14..15 loop
    perform pg_temp.ask(i, format('register_profile(%s, %L, true)', pg_temp.op(), 'Invented ' || i));
    perform pg_temp.ask(i, format('register_device(%s)', pg_temp.op()));
  end loop;
  scope := (pg_temp.ask(14, format('create_loan_account(%s)', pg_temp.op())) ->> 'scope_id')::uuid;
  perform pg_temp.say('a loan account is created', (select s.kind from ledger.scope s where s.scope_id = scope) = 'loan');
  invite := pg_temp.ask(14, format('create_invitation(%s, %L)', pg_temp.op(), scope));
  perform pg_temp.say('a loan code is six digits', invite ->> 'code' ~ '^[0-9]{6}$');
  redeemed := pg_temp.ask(14, format('create_invitation(%s, %L)', pg_temp.op(), scope));
  perform pg_temp.say('a new code ends the one before', (select count(*) from ledger.invitation i where i.scope_id = scope and i.revoked_at is null) = 1);
  invite := redeemed;
  perform pg_temp.say('one''s own code is not accepted', pg_temp.ask(14, format('peek_code(%s, %L)', pg_temp.op(), invite ->> 'code')) ->> 'code' = 'CODE_NOT_ACCEPTED');
  perform pg_temp.say('a six-digit code cannot go through the approval path', pg_temp.ask(15, format('redeem_invitation(%s, %L)', pg_temp.op(), invite ->> 'code')) ->> 'code' = 'CODE_NOT_ACCEPTED');
  r := pg_temp.ask(15, format('peek_code(%s, %L)', pg_temp.op(), invite ->> 'code'));
  perform pg_temp.say('looking up a code shows the name and joins nothing',
    r ->> 'inviter_name' = 'Invented 14' and (select count(*) from ledger.participant p where p.scope_id = scope) = 1);
  r := pg_temp.ask(15, format('link_by_code(%s, %L)', pg_temp.op(), invite ->> 'code'));
  perform pg_temp.say('saying yes links at once', r ->> 'scope_id' = scope::text and (select count(*) from ledger.participant p where p.scope_id = scope) = 2);
  perform pg_temp.say('the code works once', pg_temp.ask(15, format('peek_code(%s, %L)', pg_temp.op(), invite ->> 'code')) ->> 'code' = 'CODE_NOT_ACCEPTED');
  perform pg_temp.ask(15, format('peek_code(%s, ''000001'')', pg_temp.op())) from generate_series(1, 5);
  perform pg_temp.say('wrong guesses are stopped', pg_temp.ask(15, format('peek_code(%s, ''000001'')', pg_temp.op())) ->> 'code' = 'RATE_LIMITED');
  select p.participant_id into a from ledger.participant p where p.scope_id = scope and p.join_order = 1;
  perform pg_temp.ask(14, format('propose_mutual_entry(%s, %L, %L, %L, ''received'', ''50000'', current_date)', pg_temp.op(), scope, entry, a));
  perform pg_temp.say('money lent waits for the borrower', pg_temp.ask(14, format('decide_mutual_entry(%s, %L, 1, ''approve'')', pg_temp.op(), entry)) ->> 'code' = 'OWN_PROPOSAL');
  perform pg_temp.ask(15, format('decide_mutual_entry(%s, %L, 1, ''approve'')', pg_temp.op(), entry));
  perform pg_temp.say('an approved loan is owed to the lender', (select sum(p.amount_paise) from ledger.posting p where p.track_id = a and p.participant_id = a) = 50000);
  perform pg_temp.say('no more than is owed can be paid back', pg_temp.ask(15, format('propose_mutual_entry(%s, %L, %L, %L, ''returned'', ''50001'', current_date)', pg_temp.op(), scope, gen_random_uuid(), a)) ->> 'code' = 'LIMIT');
  r := pg_temp.ask(15, 'sync_pull(''{}'')');
  perform pg_temp.say('the download says it is a loan and when it was recorded',
    jsonb_path_exists(r, '$.scopes[*] ? (@.loan == true)') and jsonb_path_exists(r, '$.scopes[*].records[*].content.versions[*].at'));
  entry := gen_random_uuid();
  perform pg_temp.say('a time that is not a time is refused', pg_temp.ask(14, format('propose_timed_entry(%s, %L, %L, %L, ''received'', ''100'', current_date, null, ''25:00'')', pg_temp.op(), scope, entry, a)) ->> 'code' = 'INVALID');
  perform pg_temp.ask(14, format('propose_timed_entry(%s, %L, %L, %L, ''received'', ''100'', current_date, null, ''21:05'')', pg_temp.op(), scope, entry, a));
  perform pg_temp.ask(14, format('update_profile(%s, ''  Renamed 14  '')', pg_temp.op()));
  perform pg_temp.say('a person can change their own name', pg_temp.ask(14, 'my_profile()') ->> 'display_name' = 'Renamed 14');
  perform pg_temp.say('the other person downloads the new name', jsonb_path_exists(pg_temp.ask(15, 'sync_pull(''{}'')'), '$.scopes[*].records[*].content ? (@.name == "Renamed 14")'));
  perform pg_temp.say('an empty name is refused', pg_temp.ask(14, format('update_profile(%s, ''   '')', pg_temp.op())) ->> 'code' = 'INVALID');
  perform pg_temp.say('the chosen time comes down with the entry', jsonb_path_exists(pg_temp.ask(15, 'sync_pull(''{}'')'), '$.scopes[*].records[*].content ? (@.time == "21:05")'));
end $$;

select pg_temp.say('every ledger change sums to zero', not exists (select 1 from ledger.posting group by scope_id, change_no, track_id having sum(amount_paise) <> 0));
select pg_temp.say('no balance is negative', not exists (select 1 from ledger.posting where track_id = participant_id group by track_id having sum(amount_paise) < 0));
select pg_temp.say('the function role cannot edit history',
  not has_table_privilege('ledger_fn', 'ledger.mutual_entry_version', 'update')
  and not has_table_privilege('ledger_fn', 'ledger.mutual_decision', 'update')
  and not has_table_privilege('ledger_fn', 'ledger.posting', 'update')
  and not has_table_privilege('ledger_fn', 'ledger.change_event', 'update'));
select pg_temp.say('RT-01 signed-out role cannot read or call', not has_schema_privilege('anon', 'ledger', 'usage') and not exists (
  select 1 from pg_proc p where p.pronamespace in ('api'::regnamespace, 'private'::regnamespace) and has_function_privilege('anon', p.oid, 'execute')));
select pg_temp.say('the code hash cannot be read', not has_column_privilege('authenticated', 'ledger.invitation', 'code_hash', 'select'));

select check_name, ok from results order by n;
