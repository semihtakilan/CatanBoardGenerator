-- Who gets into a party, and what someone outside it is told: nothing.
\o /dev/null
\set a aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa
\set b bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb
\set c cccccccc-cccc-cccc-cccc-cccccccccccc
begin;
insert into auth.users (id) values (:'a'), (:'b'), (:'c');

select test.as(null);
select test.refused($$select * from public.parties$$, 'Without a session nothing is read');
select test.refused($$select public.create_party('Friday')$$, 'Without a session no party is founded');
select test.refused($$select public.join_party('anything')$$, 'Without a session no party is joined');

select test.as(:'a');
select test.refused($$select public.create_party('Friday')$$, 'No party before a profile');
insert into public.profiles (id, name) values (:'a', 'Ada');
select test.refused($$insert into public.profiles (id, name) values ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'Bora')$$,
    'A profile is made by its owner');
select id as party, invite from public.create_party('  Friday night  ') \gset
select test.same((select title from public.parties), 'Friday night', 'The title is tidied');
select test.same((select count(*) from public.members), 1::bigint, 'The founder is the first member');
select test.same(public.changes(:'party', 0) ->> 'seq', '0', 'A new party has no changes yet');

select test.as(:'b');
insert into public.profiles (id, name) values (:'b', 'Bora');
select test.same((select count(*) from public.profiles), 1::bigint, 'Only one''s own profile is seen');
select test.same((select count(*) from public.parties), 0::bigint, 'A stranger sees no party');
select test.same((select count(*) from public.members), 0::bigint, 'A stranger sees no members');
select test.ok(public.changes(:'party', 0) is null, 'A stranger is told nothing of its changes');
select test.refused(format($$insert into public.players (party_id, id, name, created_at) values (%L, 'player-guest', 'Guest', now())$$, :'party'),
    'A stranger adds no player');
select test.refused(format($$insert into public.members (party_id, profile_id) values (%L, 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb')$$, :'party'),
    'Nobody makes themselves a member');
select test.refused($$select public.join_party('not-the-link')$$, 'A wrong link lets nobody in');
select test.refused(format($$select public.renew_invite(%L)$$, :'party'), 'A stranger renews no link');
select test.refused(format($$select public.remove_member(%L, 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa')$$, :'party'), 'A stranger takes nobody out');

select test.same((select title from public.join_party(:'invite')), 'Friday night', 'The link lets someone in');
select test.same((select title from public.join_party(:'invite')), 'Friday night', 'The link can be opened again');
select test.same((select count(*) from public.members), 2::bigint, 'Joining twice is joining once');
select test.same((select count(*) from public.parties), 1::bigint, 'A member sees the party');
select test.refused(format($$select public.renew_invite(%L)$$, :'party'), 'A member renews no link');
select test.refused(format($$update public.parties set title = 'Mine' where id = %L$$, :'party'), 'A member does not change the party itself');
select test.refused(format($$delete from public.members where party_id = %L$$, :'party'), 'Nobody deletes a member directly');

select test.as(:'a');
select public.renew_invite(:'party') as renewed \gset
select test.ok(:'renewed' <> :'invite', 'The founder gets a new link');

select test.as(:'c');
insert into public.profiles (id, name) values (:'c', 'Cem');
select test.refused(format($$select public.join_party(%L)$$, :'invite'), 'The old link stops working');
select test.same((select title from public.join_party(:'renewed')), 'Friday night', 'The new link works');

-- A founder's parties are counted.
select test.as(:'a');
select public.create_party('Two');
select public.create_party('Three');
select public.create_party('Four');
select public.create_party('Five');
select test.refused($$select public.create_party('Six')$$, 'Nobody founds parties without end');

-- A party holds as many members as a roster holds players.
reset role;
insert into auth.users (id) select gen_random_uuid() from generate_series(1, 18);
insert into public.profiles (id, name) select id, 'Friend' from auth.users where id not in (select id from public.profiles);
insert into public.members (party_id, profile_id)
    select :'party', id from public.profiles where id not in (select profile_id from public.members where party_id = :'party') limit 17;
select test.same((select count(*) from public.members where party_id = :'party'), 20::bigint, 'The party is at twenty');
select id as late from public.profiles where id not in (select profile_id from public.members where party_id = :'party') limit 1 \gset
select test.as(:'late');
select test.refused(format($$select public.join_party(%L)$$, :'renewed'), 'A full party takes nobody else');
select test.as(:'b');
select test.same((select title from public.join_party(:'renewed')), 'Friday night', 'Someone already in it still opens the link');
rollback;
