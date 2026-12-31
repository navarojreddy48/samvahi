-- One result for each check: name | t or f. Made-up identities only. Runs after mutual_test.sql on a temporary database.
\set cases `cat ../tests/group_cases.json`
select set_config('test.cases', :'cases', false) \g /dev/null
create temp table results (n serial, check_name text, ok boolean);
create function pg_temp.say(name text, ok boolean) returns void language sql as $$ insert into results (check_name, ok) values (name, coalesce(ok, false)) $$;
create function pg_temp.uid(prefix int, n int) returns uuid language sql as $$ select (prefix || '0000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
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
create function pg_temp.op() returns text language sql as $$ select quote_literal(pg_temp.uid(6, nextval('pg_temp.ops')::int)) $$;
create function pg_temp.code(r jsonb) returns text language sql as $$ select case r ->> 'status' when 'applied' then 'applied' else r ->> 'code' end $$;

insert into auth.users select pg_temp.uid(0, i) from generate_series(21, 27) i;
do $$
begin
  for i in 21..27 loop
    perform pg_temp.ask(i, format('register_profile(%s, %L, true)', pg_temp.op(), 'Invented ' || i));
    perform pg_temp.ask(i, format('register_device(%s)', pg_temp.op()));
  end loop;
end $$;

-- Person [who] joins through an invitation from the owner, 21.
create function pg_temp.join(scope uuid, who int, guest uuid default null) returns uuid language plpgsql as $$
declare invite jsonb; redeemed jsonb;
begin
  invite := pg_temp.ask(21, format('create_group_invitation(%s, %L, %L)', pg_temp.op(), scope, guest));
  redeemed := pg_temp.ask(who, format('redeem_group_invitation(%s, %L)', pg_temp.op(), invite ->> 'code'));
  return (pg_temp.ask(21, format('decide_group_join(%s, %L, true, true)', pg_temp.op(), redeemed ->> 'invitation_id')) ->> 'member_id')::uuid;
end $$;

-- A new group of four: A (21, owner), B, C and D.
create function pg_temp.four(out scope uuid, out ids uuid[]) language plpgsql as $$
declare made jsonb;
begin
  made := pg_temp.ask(21, format('create_group(%s, ''Invented group'')', pg_temp.op()));
  scope := (made ->> 'scope_id')::uuid;
  ids := array[(made ->> 'member_id')::uuid];
  for i in 22..24 loop ids := ids || pg_temp.join(scope, i); end loop;
end $$;

create function pg_temp.spend(who int, scope uuid, bill uuid, payer uuid, amount int, among uuid[]) returns text language sql as $$
  select pg_temp.code(pg_temp.ask(who, format('record_expense(%s, %L, %L, %L, %L, current_date, ''words'', %L::uuid[])', pg_temp.op(), scope, bill, payer, amount::text, among::text)))
$$;
create function pg_temp.pay(who int, scope uuid, pay uuid, payer uuid, receiver uuid, amount int, replaces uuid default null) returns jsonb language sql as $$
  select pg_temp.ask(who, format('record_settlement(%s, %L, %L, %L, %L, %L, current_date, %L)', pg_temp.op(), scope, pay, payer, receiver, amount::text, replaces))
$$;
create function pg_temp.decide(who int, pay uuid, what text) returns text language sql as $$
  select pg_temp.code(pg_temp.ask(who, format('decide_settlement(%s, %L, %s, %L)', pg_temp.op(), pay,
    (select t.version_no from ledger.settlement t where t.settlement_id = pay), what)))
$$;
create function pg_temp.dispute(who int, bill uuid, turn_on boolean) returns text language sql as $$
  select pg_temp.code(pg_temp.ask(who, format('set_expense_dispute(%s, %L, %L)', pg_temp.op(), bill, turn_on)))
$$;
create function pg_temp.change(who int, bill uuid, void boolean, amount int, among uuid[]) returns text language sql as $$
  select pg_temp.code(pg_temp.ask(who, format('change_expense(%s, %L, %s, %L, %L, current_date, null, %L::uuid[])', pg_temp.op(), bill,
    (select e.version_no from ledger.expense e where e.expense_id = bill), void, amount::text, among::text)))
$$;
create function pg_temp.manage(who int, scope uuid, what text, member uuid default null) returns text language sql as $$
  select pg_temp.code(pg_temp.ask(who, format('manage_group(%s, %L, %L, %L)', pg_temp.op(), scope, what, member)))
$$;
-- plpgsql, so that each reading sees what the same line has just changed.
create function pg_temp.bal(scope uuid, member uuid) returns bigint language plpgsql as $$ begin return (private.group_ledger(scope) ->> member::text)::bigint; end $$;
create function pg_temp.role_of(member uuid) returns text language plpgsql as $$ begin return (select m.role from ledger.member m where m.member_id = member); end $$;
create function pg_temp.status(pay uuid) returns text language sql as $$ select t.status from ledger.settlement t where t.settlement_id = pay $$;
create function pg_temp.state(scope uuid) returns text language sql as $$ select s.state from ledger.scope s where s.scope_id = scope $$;

-- The shared cases. The app's own balance rules run the same file.
do $$
declare c jsonb; s jsonb; g record; k int := 0; got text; bad text; who int; id uuid; among uuid[]; book jsonb; held jsonb;
  function_of constant text := 'ABCD';
begin
  for c in select * from jsonb_array_elements(current_setting('test.cases')::jsonb) loop
    k := k + 1; bad := null;
    g := pg_temp.four();
    for s in select * from jsonb_array_elements(c -> 'steps') loop
      who := 20 + position(s ->> 1 in function_of);
      id := pg_temp.uid(5, k * 100 + (s ->> 2)::int);
      if s ->> 0 in ('expense', 'correct') then
        select array_agg(g.ids[position(x in function_of)]) into among
          from regexp_split_to_table(s ->> (case s ->> 0 when 'expense' then 5 else 4 end), '') x;
      end if;
      got := case s ->> 0
        when 'expense' then pg_temp.spend(who, g.scope, id, g.ids[position(s ->> 3 in function_of)], (s ->> 4)::int, among)
        when 'pay' then pg_temp.code(pg_temp.pay(who, g.scope, id, g.ids[position(s ->> 1 in function_of)], g.ids[position(s ->> 3 in function_of)], (s ->> 4)::int))
        when 'confirm' then pg_temp.decide(who, id, 'confirm')
        when 'dispute' then pg_temp.dispute(who, id, true)
        when 'withdraw' then pg_temp.dispute(who, id, false)
        when 'correct' then pg_temp.change(who, id, false, (s ->> 3)::int, among)
      end;
      if got is distinct from 'applied' then bad := coalesce(bad, s::text || ' got ' || got); end if;
    end loop;
    book := private.group_ledger(g.scope);
    held := private.group_held(g.scope, book);
    for i in 1..4 loop
      if (book ->> g.ids[i]::text)::bigint <> (c -> 'ledger' ->> (i - 1))::bigint or (held ->> g.ids[i]::text)::bigint <> (c -> 'disputed' ->> (i - 1))::bigint then
        bad := coalesce(bad, 'ledger ' || book::text || ' held ' || held::text);
      end if;
    end loop;
    perform pg_temp.say(c ->> 'name' || coalesce(': ' || bad, ''), bad is null);
  end loop;
end $$;

-- Joining, roles, reservations and who may do what.
do $$
declare g record; bill uuid := gen_random_uuid(); p1 uuid := gen_random_uuid(); p2 uuid := gen_random_uuid(); p3 uuid := gen_random_uuid(); r jsonb; invite jsonb; redeemed jsonb;
begin
  g := pg_temp.four();
  perform pg_temp.say('an admin approval is needed to see a group', jsonb_array_length(pg_temp.ask(25, 'group_pull(''{}'')') -> 'scopes') = 0);
  invite := pg_temp.ask(21, format('create_group_invitation(%s, %L)', pg_temp.op(), g.scope));
  redeemed := pg_temp.ask(25, format('redeem_group_invitation(%s, %L)', pg_temp.op(), invite ->> 'code'));
  perform pg_temp.say('redeeming shows only the group and the inviter', redeemed ->> 'group_name' = 'Invented group' and redeemed ->> 'inviter_name' = 'Invented 21'
    and jsonb_array_length(pg_temp.ask(25, 'group_pull(''{}'')') -> 'scopes') = 0);
  perform pg_temp.say('a member cannot approve a joiner', pg_temp.code(pg_temp.ask(22, format('decide_group_join(%s, %L, true, true)', pg_temp.op(), redeemed ->> 'invitation_id'))) = 'NOT_FOUND');
  perform pg_temp.say('a member cannot invite', pg_temp.code(pg_temp.ask(22, format('create_group_invitation(%s, %L)', pg_temp.op(), g.scope))) = 'FORBIDDEN');
  perform pg_temp.ask(21, format('decide_group_join(%s, %L, false, false)', pg_temp.op(), redeemed ->> 'invitation_id'));

  perform pg_temp.say('a stranger cannot add a bill', pg_temp.spend(26, g.scope, gen_random_uuid(), g.ids[1], 100, g.ids) = 'NOT_FOUND');
  perform pg_temp.say('a member adds a bill', pg_temp.spend(22, g.scope, bill, g.ids[1], 10001, g.ids[1:3]) = 'applied');
  perform pg_temp.say('BR-10 leftover paise go to the payer first', pg_temp.bal(g.scope, g.ids[2]) = -3334 and pg_temp.bal(g.scope, g.ids[3]) = -3333);
  perform pg_temp.say('only the creator or payer corrects', pg_temp.change(23, bill, false, 9000, g.ids) = 'FORBIDDEN');
  perform pg_temp.say('only a person on the bill disputes', pg_temp.dispute(24, bill, true) = 'FORBIDDEN');
  perform pg_temp.say('nobody records another''s payment', pg_temp.code(pg_temp.pay(23, g.scope, p1, g.ids[2], g.ids[1], 100)) = 'FORBIDDEN');
  perform pg_temp.say('BR-14 no more than is owed', pg_temp.pay(22, g.scope, p1, g.ids[2], g.ids[1], 3335) ->> 'available' = '3334');
  perform pg_temp.say('a payment waits for its receiver', pg_temp.pay(22, g.scope, p1, g.ids[2], g.ids[1], 3000) ->> 'status' = 'applied' and pg_temp.status(p1) = 'pending' and pg_temp.bal(g.scope, g.ids[2]) = -3334);
  perform pg_temp.say('BR-14 the waiting amount is reserved', pg_temp.pay(22, g.scope, p2, g.ids[2], g.ids[1], 335) ->> 'available' = '334');
  perform pg_temp.say('the payer cannot confirm it', pg_temp.decide(22, p1, 'confirm') = 'FORBIDDEN');
  perform pg_temp.say('the owner''s word is not the receiver''s', pg_temp.decide(23, p1, 'confirm') = 'FORBIDDEN');
  perform pg_temp.say('BR-28 a correction sets aside a payment that no longer fits', pg_temp.change(21, bill, false, 3000, g.ids[1:3]) = 'applied' and pg_temp.status(p1) = 'cannot_confirm');
  perform pg_temp.say('BR-28 it cannot be confirmed', pg_temp.decide(21, p1, 'confirm') = 'OUTDATED');
  perform pg_temp.say('BR-28 the part that fits replaces it', pg_temp.pay(22, g.scope, p2, g.ids[2], g.ids[1], 1000, p1) ->> 'status' = 'applied' and pg_temp.status(p1) = 'replaced');
  perform pg_temp.say('the receiver confirms', pg_temp.decide(21, p2, 'confirm') = 'applied' and pg_temp.bal(g.scope, g.ids[2]) = 0);
  perform pg_temp.say('one side cannot reverse', pg_temp.decide(22, p2, 'reverse') = 'applied' and pg_temp.status(p2) = 'confirmed' and pg_temp.decide(22, p2, 'reverse') = 'applied' and pg_temp.status(p2) = 'confirmed');
  perform pg_temp.say('both sides reverse, and the balance returns', pg_temp.decide(21, p2, 'reverse') = 'applied' and pg_temp.status(p2) = 'reversed' and pg_temp.bal(g.scope, g.ids[2]) = -1000);
  perform pg_temp.say('the payer cancels their own', pg_temp.pay(22, g.scope, p3, g.ids[2], g.ids[1], 500) ->> 'status' = 'applied' and pg_temp.decide(21, p3, 'cancel') = 'FORBIDDEN' and pg_temp.decide(22, p3, 'cancel') = 'applied');

  -- Leaving (BR-21, BR-29).
  perform pg_temp.say('the owner must hand over before leaving', pg_temp.manage(21, g.scope, 'leave') = 'TRANSFER_FIRST');
  perform pg_temp.say('a member leaves owing money', pg_temp.manage(23, g.scope, 'leave') = 'applied');
  perform pg_temp.say('someone who left adds nothing', pg_temp.spend(23, g.scope, gen_random_uuid(), g.ids[3], 100, g.ids[3:4]) = 'FORBIDDEN');
  perform pg_temp.say('no new bill for someone who left', pg_temp.spend(22, g.scope, gen_random_uuid(), g.ids[1], 100, g.ids) = 'INVALID');
  perform pg_temp.say('their share cannot grow', pg_temp.change(21, bill, false, 9000, g.ids[1:3]) = 'FORMER_PROTECTED');
  perform pg_temp.say('their share can shrink', pg_temp.change(21, bill, false, 2400, g.ids[1:3]) = 'applied' and pg_temp.bal(g.scope, g.ids[3]) = -800);
  select x into r from jsonb_array_elements(pg_temp.ask(23, 'group_pull(''{}'')') -> 'scopes') x where x ->> 'scope_id' = g.scope::text;
  perform pg_temp.say('FR-39 they see their own position and only their own bills and payments',
    jsonb_path_exists(r, '$.records[*] ? (@.type == "position" && @.content.ledger == "-800")')
    and jsonb_array_length(jsonb_path_query_array(r, '$.records[*] ? (@.type == "expense")')) = 1
    and not jsonb_path_exists(r, '$.records[*] ? (@.type == "settlement")'));

  -- History.
  r := pg_temp.ask(21, format('group_history(%L)', g.scope));
  perform pg_temp.say('history gives a correction''s amount before and after', jsonb_path_exists(r, '$.events[*] ? (@.action == "correct" && @.was == "10001" && @.amount == "3000")')
    and jsonb_path_exists(r, '$.events[*] ? (@.action == "correct" && @.was == "3000" && @.amount == "2400")')
    and jsonb_path_exists(r, '$.events[*] ? (@.action == "expense" && @.amount == "10001")'));
  perform pg_temp.say('an admin sees invitations in the history', jsonb_path_exists(r, '$.events[*] ? (@.action == "invite")'));
  perform pg_temp.say('a member does not see invitations', not jsonb_path_exists(pg_temp.ask(22, format('group_history(%L)', g.scope)), '$.events[*] ? (@.action == "invite")'));
  r := pg_temp.ask(23, format('group_history(%L)', g.scope));
  perform pg_temp.say('someone who left sees only what concerns them', jsonb_path_exists(r, '$.events[*] ? (@.action == "correct")')
    and not jsonb_path_exists(r, '$.events[*] ? (@.action == "pay" || @.action == "create")'));
  perform pg_temp.say('a stranger reads no history', pg_temp.code(pg_temp.ask(26, format('group_history(%L)', g.scope))) = 'NOT_FOUND');
end $$;

-- Guests (BR-20, BR-26, BR-27).
do $$
declare g record; guest uuid; bill uuid := gen_random_uuid(); p1 uuid := gen_random_uuid(); r jsonb;
begin
  g := pg_temp.four();
  r := pg_temp.ask(21, format('add_guest(%s, %L, ''Invented guest'')', pg_temp.op(), g.scope));
  guest := (r ->> 'member_id')::uuid;
  perform pg_temp.spend(21, g.scope, bill, guest, 30000, array[g.ids[2], guest]);
  perform pg_temp.say('a payment to a guest is recorded for them', pg_temp.pay(22, g.scope, p1, g.ids[2], guest, 15000) ->> 'status' = 'applied' and pg_temp.status(p1) = 'on_behalf' and pg_temp.bal(g.scope, guest) = 15000);
  perform pg_temp.say('its payer cannot acknowledge it', pg_temp.decide(22, p1, 'acknowledge') = 'FORBIDDEN');
  perform pg_temp.say('a plain member cannot acknowledge it', pg_temp.decide(23, p1, 'acknowledge') = 'FORBIDDEN');
  perform pg_temp.say('BR-20 an independent admin acknowledges', pg_temp.decide(21, p1, 'acknowledge') = 'applied' and pg_temp.status(p1) = 'acknowledged' and pg_temp.bal(g.scope, guest) = 0);
  perform pg_temp.say('BR-27 and can withdraw it', pg_temp.decide(21, p1, 'withdraw_acknowledgement') = 'applied' and pg_temp.status(p1) = 'on_behalf' and pg_temp.bal(g.scope, guest) = 15000);
  perform pg_temp.decide(21, p1, 'acknowledge');
  perform pg_temp.say('WF-04 the guest is linked with their history', pg_temp.join(g.scope, 25, guest) = guest);
  perform pg_temp.say('BR-26 the guest can dispute the acknowledgement', pg_temp.decide(25, p1, 'dispute') = 'applied' and pg_temp.status(p1) = 'disputed');
  perform pg_temp.say('BR-26 no second payment is asked for', (private.group_held(g.scope, private.group_ledger(g.scope)) ->> g.ids[2]::text)::bigint = -15000
    and pg_temp.pay(22, g.scope, gen_random_uuid(), g.ids[2], guest, 1) ->> 'available' = '0');
  perform pg_temp.say('the guest confirms it after all', pg_temp.decide(25, p1, 'confirm') = 'applied' and pg_temp.status(p1) = 'confirmed');
end $$;

-- Ownership, closing and the end of a group (BR-30).
do $$
declare g record; bill uuid := gen_random_uuid(); other uuid := gen_random_uuid(); p1 uuid := gen_random_uuid(); g2 record;
begin
  g := pg_temp.four();
  perform pg_temp.spend(21, g.scope, bill, g.ids[1], 200, g.ids[1:2]);
  perform pg_temp.say('only the owner closes', pg_temp.manage(22, g.scope, 'close') = 'FORBIDDEN');
  perform pg_temp.say('closing with money owed stays closing', pg_temp.manage(21, g.scope, 'close') = 'applied' and pg_temp.state(g.scope) = 'closing');
  perform pg_temp.say('a closing group takes no new bill', pg_temp.spend(21, g.scope, other, g.ids[1], 200, g.ids[1:2]) = 'SCOPE_CLOSED');
  perform pg_temp.say('it still takes payments', pg_temp.pay(22, g.scope, p1, g.ids[2], g.ids[1], 100) ->> 'status' = 'applied');
  perform pg_temp.say('and ends when nothing is left open', pg_temp.decide(21, p1, 'confirm') = 'applied' and pg_temp.state(g.scope) = 'finalized');
  perform pg_temp.say('a finished group changes no more', pg_temp.dispute(22, bill, true) = 'OUTDATED');

  g2 := pg_temp.four();
  perform pg_temp.say('the owner hands over', pg_temp.manage(21, g2.scope, 'make_owner', g2.ids[2]) = 'applied'
    and pg_temp.role_of(g2.ids[1]) = 'admin' and pg_temp.role_of(g2.ids[2]) = 'owner');
  perform pg_temp.say('an owner who cuts contact is replaced by the longest-serving admin', pg_temp.manage(22, g2.scope, 'disconnect') = 'applied'
    and pg_temp.role_of(g2.ids[1]) = 'owner');
  perform pg_temp.say('someone who cut contact sees nothing of the group',
    not jsonb_path_exists(pg_temp.ask(22, 'group_pull(''{}'')'), '$.scopes[*] ? (@.scope_id == $s)', jsonb_build_object('s', g2.scope)));
  for i in 23..24 loop perform pg_temp.manage(i, g2.scope, 'leave'); end loop;
  perform pg_temp.spend(21, g2.scope, other, g2.ids[1], 100, g2.ids[1:1]);
  perform pg_temp.say('a group with nobody left is frozen', pg_temp.manage(21, g2.scope, 'disconnect') = 'applied' and pg_temp.state(g2.scope) = 'frozen');
end $$;

-- Rename, blocking and credits from corrections.
create function pg_temp.pulled(who int, scope uuid) returns jsonb language sql as $$
  select s from jsonb_array_elements(pg_temp.ask(who, 'group_pull(''{}'')') -> 'scopes') s where s ->> 'scope_id' = scope::text
$$;
do $$
declare g record; bill uuid := gen_random_uuid(); p1 uuid := gen_random_uuid(); made jsonb; r jsonb;
begin
  g := pg_temp.four();
  perform pg_temp.say('a member cannot rename the group', pg_temp.code(pg_temp.ask(22, format('rename_group(%s, %L, ''New name'')', pg_temp.op(), g.scope))) = 'FORBIDDEN');
  perform pg_temp.say('a stranger cannot rename it', pg_temp.code(pg_temp.ask(26, format('rename_group(%s, %L, ''New name'')', pg_temp.op(), g.scope))) = 'NOT_FOUND');
  perform pg_temp.say('an empty name is refused', pg_temp.code(pg_temp.ask(21, format('rename_group(%s, %L, ''  '')', pg_temp.op(), g.scope))) = 'INVALID');
  perform pg_temp.say('the owner renames it', pg_temp.code(pg_temp.ask(21, format('rename_group(%s, %L, '' Flat 4 '')', pg_temp.op(), g.scope))) = 'applied');
  perform pg_temp.say('the new name is kept, trimmed, with its history', (select x.name from ledger.grp x where x.scope_id = g.scope) = 'Flat 4'
    and exists (select 1 from ledger.group_history h where h.scope_id = g.scope and h.action = 'rename'));

  perform pg_temp.say('a member is blocked', pg_temp.code(pg_temp.ask(21, format('set_group_block(%s, %L, true)', pg_temp.op(), g.ids[2]))) = 'applied');
  perform pg_temp.say('only the one who blocked is told', (pg_temp.pulled(21, g.scope) -> 'blocked') = to_jsonb(array[g.ids[2]])
    and (pg_temp.pulled(22, g.scope) -> 'blocked') = '[]'::jsonb);
  perform pg_temp.say('nobody outside the group can be blocked through it',
    pg_temp.code(pg_temp.ask(26, format('set_group_block(%s, %L, true)', pg_temp.op(), g.ids[2]))) = 'NOT_FOUND');
  perform pg_temp.say('WF-05 blocked people still share bills', pg_temp.spend(22, g.scope, gen_random_uuid(), g.ids[2], 400, g.ids[1:2]) = 'applied');
  made := pg_temp.ask(22, format('create_group(%s, ''Second group'')', pg_temp.op()));
  r := pg_temp.ask(22, format('create_group_invitation(%s, %L)', pg_temp.op(), made ->> 'scope_id'));
  perform pg_temp.say('FR-28 a blocked person''s invitation is not accepted',
    pg_temp.code(pg_temp.ask(21, format('redeem_group_invitation(%s, %L)', pg_temp.op(), r ->> 'code'))) = 'CODE_NOT_ACCEPTED');
  perform pg_temp.ask(21, format('set_group_block(%s, %L, false)', pg_temp.op(), g.ids[2]));
  perform pg_temp.say('after unblocking it works',
    pg_temp.code(pg_temp.ask(21, format('redeem_group_invitation(%s, %L)', pg_temp.op(), r ->> 'code'))) = 'applied');

  g := pg_temp.four();
  perform pg_temp.spend(21, g.scope, bill, g.ids[1], 90000, g.ids[1:2]);
  perform pg_temp.pay(22, g.scope, p1, g.ids[2], g.ids[1], 45000);
  perform pg_temp.decide(21, p1, 'confirm');
  perform pg_temp.say('BR-25 a paid bill alone makes no credit', (pg_temp.pulled(21, g.scope) -> 'credits') = '{}'::jsonb);
  perform pg_temp.change(21, bill, false, 60000, g.ids[1:2]);
  perform pg_temp.say('BR-25 correcting it after payment gives the payer a labelled credit',
    (pg_temp.pulled(22, g.scope) -> 'credits') = jsonb_build_object(g.ids[2]::text, '15000'));
  perform pg_temp.change(21, bill, true, 60000, g.ids[1:2]);
  perform pg_temp.say('BR-25 removing it gives back all that was paid',
    (pg_temp.pulled(21, g.scope) -> 'credits') = jsonb_build_object(g.ids[2]::text, '45000'));
end $$;

-- Notifications (FR-50, FR-28). Run as the sender is: with the service role.
create function pg_temp.sent() returns jsonb language plpgsql as $$
declare r jsonb;
begin
  set local role service_role;
  select api.take_notices() into r;
  reset role;
  return r;
end $$;
do $$
declare g record; bill uuid := gen_random_uuid(); p1 uuid := gen_random_uuid(); r jsonb; scope uuid; made jsonb; invite jsonb;
begin
  g := pg_temp.four();
  perform pg_temp.sent(); -- Clears what the set-up queued.
  perform pg_temp.say('a phone gives its address', pg_temp.code(pg_temp.ask(21, 'set_push_token(''token-21'')')) = 'applied'
    and pg_temp.code(pg_temp.ask(22, 'set_push_token(''token-22'')')) = 'applied');
  perform pg_temp.spend(21, g.scope, bill, g.ids[1], 400, g.ids[1:2]);
  r := pg_temp.sent();
  perform pg_temp.say('FR-50 the other person on a new bill is told, not the one who added it',
    jsonb_array_length(r) = 1 and r -> 0 ->> 'token' = 'token-22' and not (r -> 0 ? 'amount'));
  perform pg_temp.say('a notice is taken once', pg_temp.sent() = '[]'::jsonb);
  perform pg_temp.pay(22, g.scope, p1, g.ids[2], g.ids[1], 100);
  perform pg_temp.say('FR-50 the receiver is told of a payment', pg_temp.sent() -> 0 ->> 'token' = 'token-21');
  perform pg_temp.ask(22, format('set_group_block(%s, %L, true)', pg_temp.op(), g.ids[1]));
  perform pg_temp.decide(21, p1, 'confirm');
  perform pg_temp.say('FR-28 a blocked person''s action tells nothing', pg_temp.sent() = '[]'::jsonb);
  perform pg_temp.ask(22, format('set_group_block(%s, %L, false)', pg_temp.op(), g.ids[1]));
  perform pg_temp.say('FR-51 a phone turns payments off', pg_temp.code(pg_temp.ask(21, 'set_muted(''{payments}'')')) = 'applied');
  perform pg_temp.pay(22, g.scope, gen_random_uuid(), g.ids[2], g.ids[1], 100);
  perform pg_temp.say('FR-51 a payment is then not sent', pg_temp.sent() = '[]'::jsonb);
  perform pg_temp.dispute(22, bill, true);
  r := pg_temp.sent();
  perform pg_temp.say('FR-51 other kinds still arrive, saying only what to open',
    jsonb_array_length(r) = 1 and r -> 0 ->> 'token' = 'token-21' and r -> 0 ->> 'scope' = g.scope::text and r -> 0 ->> 'kind' = 'group');
  perform pg_temp.say('FR-51 an unknown kind is refused', pg_temp.code(pg_temp.ask(21, 'set_muted(''{everything}'')')) = 'INVALID');
  perform pg_temp.ask(21, 'set_muted(''{}'')');
  perform pg_temp.ask(22, 'set_push_token(null)');
  perform pg_temp.spend(21, g.scope, gen_random_uuid(), g.ids[1], 400, g.ids[1:2]);
  perform pg_temp.say('no address, no notice', pg_temp.sent() = '[]'::jsonb);
  perform pg_temp.say('only the sender takes notices', not has_function_privilege('authenticated', 'api.take_notices()', 'execute')
    and not has_function_privilege('authenticated', 'api.drop_push_token(text)', 'execute'));

  scope := (pg_temp.ask(22, format('create_mutual_account(%s)', pg_temp.op())) ->> 'scope_id')::uuid;
  invite := pg_temp.ask(22, format('create_invitation(%s, %L)', pg_temp.op(), scope));
  perform pg_temp.ask(22, 'set_push_token(''token-22'')');
  r := pg_temp.ask(21, format('redeem_invitation(%s, %L)', pg_temp.op(), invite ->> 'code'));
  perform pg_temp.say('the inviter is told the code was used', pg_temp.sent() -> 0 ->> 'token' = 'token-22');
  perform pg_temp.ask(22, format('decide_join(%s, %L, true, true)', pg_temp.op(), r ->> 'invitation_id'));
  perform pg_temp.sent();
  perform pg_temp.ask(21, format('propose_mutual_entry(%s, %L, %L, (select p.participant_id from ledger.participant p where p.scope_id = %L and p.join_order = 1), ''received'', ''100'', current_date)',
    pg_temp.op(), scope, gen_random_uuid(), scope));
  r := pg_temp.sent();
  perform pg_temp.say('FR-50 the other person is told of a proposal', r -> 0 ->> 'token' = 'token-22');
  perform pg_temp.say('the notice of a proposal names who added it, and nothing about the money',
    r -> 0 ->> 'name' is not null and not (r -> 0 ? 'amount') and not (r -> 0 ? 'note'));

  perform pg_temp.say('the one who recorded it can remind', pg_temp.code(pg_temp.ask(21, format('nudge(%s, %L)', pg_temp.op(), scope))) = 'applied');
  r := pg_temp.sent();
  perform pg_temp.say('the reminder goes to the person asked for, with a name and nothing about the money',
    jsonb_array_length(r) = 1 and r -> 0 ->> 'token' = 'token-22' and (r -> 0 ->> 'reminder')::boolean
    and r -> 0 ->> 'name' is not null and not (r -> 0 ? 'amount'));
  perform pg_temp.say('a second reminder soon after is refused', pg_temp.code(pg_temp.ask(21, format('nudge(%s, %L)', pg_temp.op(), scope))) = 'TOO_SOON');
  perform pg_temp.say('nobody can remind about their own wait', pg_temp.code(pg_temp.ask(22, format('nudge(%s, %L)', pg_temp.op(), scope))) = 'NOTHING_WAITING');
  perform pg_temp.say('a stranger reminds nobody', pg_temp.code(pg_temp.ask(24, format('nudge(%s, %L)', pg_temp.op(), scope))) = 'NOTHING_WAITING');

  perform pg_temp.ask(22, format('decide_mutual_entry(%s, (select e.entry_id from ledger.mutual_entry e where e.scope_id = %L and e.state = ''pending''), 1, ''approve'')', pg_temp.op(), scope));
  r := pg_temp.sent();
  perform pg_temp.say('the one who recorded it is told who accepted it, and nothing about the money',
    jsonb_array_length(r) = 1 and r -> 0 ->> 'token' = 'token-21' and r -> 0 ->> 'answer' = 'approve'
    and r -> 0 ->> 'answered_by' is not null and r -> 0 ->> 'name' is null and not (r -> 0 ? 'amount') and not (r -> 0 ? 'note'));
  perform pg_temp.ask(21, format('propose_mutual_entry(%s, %L, %L, (select p.participant_id from ledger.participant p where p.scope_id = %L and p.join_order = 1), ''received'', ''50'', current_date)',
    pg_temp.op(), scope, gen_random_uuid(), scope));
  perform pg_temp.sent();
  perform pg_temp.ask(22, format('decide_mutual_entry(%s, (select e.entry_id from ledger.mutual_entry e where e.scope_id = %L and e.state = ''pending''), 1, ''reject'')', pg_temp.op(), scope));
  r := pg_temp.sent();
  perform pg_temp.say('or who rejected it', r -> 0 ->> 'token' = 'token-21' and r -> 0 ->> 'answer' = 'reject' and r -> 0 ->> 'answered_by' is not null);
end $$;

-- Deleting an account reaches groups too.
do $$
declare g record; bill uuid := gen_random_uuid(); p1 uuid := gen_random_uuid(); made jsonb; scope uuid; mine uuid; theirs uuid; r jsonb;
begin
  made := pg_temp.ask(27, format('create_group(%s, ''Leaving group'')', pg_temp.op()));
  scope := (made ->> 'scope_id')::uuid; mine := (made ->> 'member_id')::uuid;
  r := pg_temp.ask(27, format('create_group_invitation(%s, %L)', pg_temp.op(), scope));
  r := pg_temp.ask(26, format('redeem_group_invitation(%s, %L)', pg_temp.op(), r ->> 'code'));
  theirs := (pg_temp.ask(27, format('decide_group_join(%s, %L, true, true)', pg_temp.op(), r ->> 'invitation_id')) ->> 'member_id')::uuid;
  perform pg_temp.spend(27, scope, bill, mine, 200, array[mine, theirs]);
  perform pg_temp.pay(26, scope, p1, theirs, mine, 100);
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.uid(0, 27), 'session_id', pg_temp.uid(1, 27),
    'app_metadata', json_build_object('provider', 'google'), 'amr', json_build_array(json_build_object('method', 'oauth', 'timestamp', extract(epoch from now())::bigint - 30)))::text, true);
  set local role authenticated;
  r := api.request_deletion(gen_random_uuid(), true);
  reset role;
  perform pg_temp.say('the group owner deletes their account', r ->> 'status' = 'applied');
  perform pg_temp.say('their place is kept without the account, and ownership passes',
    (select m.state = 'deleted' and m.role = 'member' from ledger.member m where m.member_id = mine)
    and (select m.role = 'owner' from ledger.member m where m.member_id = theirs));
  perform pg_temp.say('what was waiting is cancelled, their words are cleared and the money stays',
    pg_temp.status(p1) = 'cancelled' and pg_temp.bal(scope, mine) = 100
    and (select v.description is null from ledger.expense_version v where v.expense_id = bill));
  perform pg_temp.say('the others keep the history without the name', jsonb_path_exists(pg_temp.ask(26, 'group_pull(''{}'')'),
    '$.scopes[*] ? (@.scope_id == $s).records[*] ? (@.type == "member" && @.content.state == "deleted" && @.content.name == null)', jsonb_build_object('s', scope)));
end $$;

-- Linked people, times and removing a group. 21 and 25 are linked through a loan account.
do $$
declare made jsonb; account uuid; code text; g jsonb; scope uuid; mine uuid; guest uuid; theirs uuid; r jsonb; bill uuid := pg_temp.uid(7, 901); seen jsonb;
begin
  made := pg_temp.ask(21, format('create_loan_account(%s)', pg_temp.op()));
  account := (made ->> 'scope_id')::uuid;
  code := pg_temp.ask(21, format('create_invitation(%s, %L)', pg_temp.op(), account)) ->> 'code';
  perform pg_temp.say('two people are linked', pg_temp.code(pg_temp.ask(25, format('link_by_code(%s, %L)', pg_temp.op(), code))) = 'applied');
  g := pg_temp.ask(21, format('create_group(%s, ''Linked group'')', pg_temp.op()));
  scope := (g ->> 'scope_id')::uuid;
  mine := (g ->> 'member_id')::uuid;
  guest := (pg_temp.ask(21, format('add_guest(%s, %L, ''Friend'')', pg_temp.op(), scope)) ->> 'member_id')::uuid;
  r := pg_temp.ask(21, format('record_expense(%s, %L, %L, %L, ''300'', current_date, ''words'', %L::uuid[], ''18:45'')', pg_temp.op(), scope, bill, mine, array[mine, guest]::text));
  perform pg_temp.say('a bill keeps its time', r ->> 'status' = 'applied' and (select x.happened_time = '18:45' from ledger.group_entry_time x where x.record_id = bill));
  perform pg_temp.say('a wrong time is refused', pg_temp.code(pg_temp.ask(21, format('record_expense(%s, %L, %L, %L, ''300'', current_date, ''w'', %L::uuid[], ''25:00'')', pg_temp.op(), scope, pg_temp.uid(7, 902), mine, array[mine, guest]::text))) = 'INVALID');
  perform pg_temp.say('someone not linked cannot be added that way', pg_temp.code(pg_temp.ask(21, format('add_linked_member(%s, %L, %L)', pg_temp.op(), scope, scope))) = 'NOT_FOUND');
  perform pg_temp.say('an outsider cannot add to the group', pg_temp.code(pg_temp.ask(26, format('add_linked_member(%s, %L, %L)', pg_temp.op(), scope, account))) = 'NOT_FOUND');
  r := pg_temp.ask(21, format('add_linked_member(%s, %L, %L, %L)', pg_temp.op(), scope, account, guest));
  theirs := (r ->> 'member_id')::uuid;
  perform pg_temp.say('the guest becomes the linked person and keeps the bill', theirs = guest
    and (select m.person_id is not null and m.guest_name is null from ledger.member m where m.member_id = guest)
    and (private.group_ledger(scope) ->> guest::text)::bigint = -150);
  perform pg_temp.say('adding them again changes nothing', pg_temp.ask(21, format('add_linked_member(%s, %L, %L)', pg_temp.op(), scope, account)) ->> 'member_id' = guest::text);
  seen := pg_temp.ask(25, 'group_pull(''{}'')');
  perform pg_temp.say('the linked person sees the group, its time and who is linked', jsonb_path_exists(seen,
    '$.scopes[*] ? (@.scope_id == $s && @.hidden == false && exists(@.accounts.*)).records[*] ? (@.type == "expense" && @.content.time == "18:45")', jsonb_build_object('s', scope)));
  perform pg_temp.say('a group with money still owed cannot be removed', pg_temp.code(pg_temp.ask(25, format('delete_group(%s, %L)', pg_temp.op(), scope))) = 'UNSETTLED');
  r := pg_temp.ask(25, format('record_settlement(%s, %L, %L, %L, %L, ''150'', current_date, null, ''09:05'')', pg_temp.op(), scope, pg_temp.uid(7, 903), theirs, mine));
  perform pg_temp.say('a payment keeps its time', r ->> 'status' = 'applied' and (select x.happened_time = '09:05' from ledger.group_entry_time x where x.record_id = pg_temp.uid(7, 903)));
  perform pg_temp.decide(21, pg_temp.uid(7, 903), 'confirm');
  perform pg_temp.say('once settled it can be removed from their own list', pg_temp.code(pg_temp.ask(25, format('delete_group(%s, %L)', pg_temp.op(), scope))) = 'applied');
  perform pg_temp.say('only their list changes', jsonb_path_exists(pg_temp.ask(25, 'group_pull(''{}'')'), '$.scopes[*] ? (@.scope_id == $s && @.hidden == true)', jsonb_build_object('s', scope))
    and jsonb_path_exists(pg_temp.ask(21, 'group_pull(''{}'')'), '$.scopes[*] ? (@.scope_id == $s && @.hidden == false)', jsonb_build_object('s', scope)));
  perform pg_temp.spend(21, scope, pg_temp.uid(7, 904), mine, 100, array[mine, theirs]);
  perform pg_temp.say('it comes back when something happens in it', jsonb_path_exists(pg_temp.ask(25, 'group_pull(''{}'')'), '$.scopes[*] ? (@.scope_id == $s && @.hidden == false)', jsonb_build_object('s', scope)));
end $$;

select pg_temp.say('BR-24 every group''s balances add up to zero', not exists (select 1 from ledger.grp g
  where (select coalesce(sum(b.value::bigint), 0) from jsonb_each_text(private.group_ledger(g.scope_id)) b) <> 0));
select pg_temp.say('BR-24 every bill''s shares add up to the bill', not exists (select 1 from ledger.expense_version v
  where v.amount_paise <> (select sum(s.share_paise) from ledger.expense_share s where s.expense_id = v.expense_id and s.version_no = v.version_no)));
select pg_temp.say('the function role cannot edit bill history', not has_table_privilege('ledger_fn', 'ledger.expense_version', 'delete')
  and not has_table_privilege('ledger_fn', 'ledger.expense_share', 'update') and not has_table_privilege('ledger_fn', 'ledger.group_history', 'update'));
select pg_temp.say('the app role reads no group table', not has_table_privilege('authenticated', 'ledger.expense', 'select')
  and not has_table_privilege('authenticated', 'ledger.member', 'select') and not has_table_privilege('authenticated', 'ledger.group_invite', 'select'));
select pg_temp.say('RT-01 signed-out role cannot call any of it', not exists (
  select 1 from pg_proc p where p.pronamespace in ('api'::regnamespace, 'private'::regnamespace) and has_function_privilege('anon', p.oid, 'execute')));

-- One code, several people, and members adding others.
insert into auth.users select pg_temp.uid(0, i) from generate_series(28, 30) i;
do $$
declare g record; shown jsonb; code text; first jsonb; second jsonb; r jsonb;
begin
  for i in 28..30 loop
    perform pg_temp.ask(i, format('register_profile(%s, %L, true)', pg_temp.op(), 'Invented ' || i));
    perform pg_temp.ask(i, format('register_device(%s)', pg_temp.op()));
  end loop;
  g := pg_temp.four();
  perform pg_temp.say('a member cannot make a group code', pg_temp.code(pg_temp.ask(22, format('create_group_code(%s, %L)', pg_temp.op(), g.scope))) = 'FORBIDDEN');
  shown := pg_temp.ask(21, format('create_group_code(%s, %L)', pg_temp.op(), g.scope));
  code := shown ->> 'code';
  first := pg_temp.ask(28, format('redeem_group_invitation(%s, %L)', pg_temp.op(), code));
  second := pg_temp.ask(29, format('redeem_group_invitation(%s, %L)', pg_temp.op(), code));
  perform pg_temp.say('two people use one code', first ->> 'status' = 'applied' and second ->> 'status' = 'applied' and first ->> 'invitation_id' <> second ->> 'invitation_id');
  perform pg_temp.say('using it again asks only once', pg_temp.ask(28, format('redeem_group_invitation(%s, %L)', pg_temp.op(), code)) ->> 'invitation_id' = first ->> 'invitation_id');
  perform pg_temp.say('neither sees the group before approval', jsonb_array_length(pg_temp.ask(28, 'group_pull(''{}'')') -> 'scopes') = 0);
  perform pg_temp.say('the admin approves one', pg_temp.code(pg_temp.ask(21, format('decide_group_join(%s, %L, true, true)', pg_temp.op(), first ->> 'invitation_id'))) = 'applied');
  perform pg_temp.say('and turns the other away', pg_temp.code(pg_temp.ask(21, format('decide_group_join(%s, %L, false, false)', pg_temp.op(), second ->> 'invitation_id'))) = 'applied');
  perform pg_temp.say('someone turned away cannot ask again with that code', pg_temp.code(pg_temp.ask(29, format('redeem_group_invitation(%s, %L)', pg_temp.op(), code))) = 'CODE_NOT_ACCEPTED');
  r := pg_temp.ask(28, format('add_guest(%s, %L, ''Added by a member'')', pg_temp.op(), g.scope));
  perform pg_temp.say('a member adds a name without approval', r ->> 'status' = 'applied');
  perform pg_temp.say('a member cannot turn a name into an account', pg_temp.code(pg_temp.ask(28, format('add_linked_member(%s, %L, %L, %L)', pg_temp.op(), g.scope, g.scope, r ->> 'member_id'))) = 'FORBIDDEN');
  perform pg_temp.say('an outsider still adds nobody', pg_temp.code(pg_temp.ask(30, format('add_guest(%s, %L, ''Stranger'')', pg_temp.op(), g.scope))) = 'NOT_FOUND');
  perform pg_temp.ask(21, format('create_group_code(%s, %L)', pg_temp.op(), g.scope));
  perform pg_temp.say('a new code ends the old one', pg_temp.code(pg_temp.ask(30, format('redeem_group_invitation(%s, %L)', pg_temp.op(), code))) = 'CODE_NOT_ACCEPTED');
end $$;

select check_name, ok from results order by n;
