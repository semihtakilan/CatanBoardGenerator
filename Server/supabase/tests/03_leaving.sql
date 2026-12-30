-- Leaving, being taken out, closing a party and deleting an account.
\o /dev/null
\set a aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa
\set b bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb
\set c cccccccc-cccc-cccc-cccc-cccccccccccc
begin;
insert into auth.users (id) values (:'a'), (:'b'), (:'c');
insert into public.profiles (id, name) values (:'a', 'Ada'), (:'b', 'Bora'), (:'c', 'Cem');

select test.as(:'a');
select id as party, invite from public.create_party('Friday') \gset
insert into public.players (party_id, id, profile_id, name, created_at) values (:'party', 'player-ada', :'a', 'Ada', now());
insert into public.memories (party_id, id, author_id, author_name, date, winner, created_at) values (:'party', 'memory-ada', :'a', 'Ada', now(), 'Ada', now());

select test.as(:'b');
select public.join_party(:'invite');
insert into public.players (party_id, id, profile_id, name, created_at) values (:'party', 'player-bora', :'b', 'Bora', now());
insert into public.memories (party_id, id, author_id, author_name, date, winner, title, created_at) values (:'party', 'memory-bora', :'b', 'Bora', now(), 'Bora', 'My night', now());
insert into public.comments (party_id, id, memory_id, author_id, author_name, text, created_at) values (:'party', 'comment-bora', 'memory-ada', :'b', 'Bora', 'Well played', now());

select test.as(:'c');
select public.join_party(:'invite');
insert into public.players (party_id, id, profile_id, name, created_at) values (:'party', 'player-cem', :'c', 'Cem', now());

-- MARK: Leaving and being taken out

select test.refused(format($$select public.remove_member(%L, 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb')$$, :'party'), 'A member takes nobody else out');
select public.remove_member(:'party', :'c');
select test.same((select count(*) from public.parties) + (select count(*) from public.players) + (select count(*) from public.memories), 0::bigint,
    'Whoever left sees nothing of the party');
select test.ok(public.changes(:'party', 0) is null, 'And is told nothing of its changes');

select test.as(:'a');
select test.same((select count(*) from public.members), 2::bigint, 'Leaving takes the member off the list');
select test.ok((select profile_id is null and name = 'Cem' and deleted_at is null from public.players where id = 'player-cem'),
    'Their player stays on the roster as a guest');
select test.ok((select seq from public.players where id = 'player-cem') = (select seq from public.parties), 'The others hear of it as a change');

select public.remove_member(:'party', :'b');
select test.same((select count(*) from public.members), 1::bigint, 'The founder takes a member out');
select test.ok((select profile_id is null from public.players where id = 'player-bora'), 'Their player becomes a guest too');
select test.same((select title from public.memories where id = 'memory-bora'), 'My night', 'What they shared stays');

-- MARK: Deleting an account

select test.as(:'b');
select public.join_party(:'invite');
update public.players set profile_id = :'b' where id = 'player-bora';
select public.delete_account();

reset role;
select test.same((select count(*) from auth.users where id = :'b'), 0::bigint, 'The account is gone');
select test.same((select count(*) from public.profiles where id = :'b'), 0::bigint, 'Its profile is gone');
select test.same((select count(*) from public.members where profile_id = :'b'), 0::bigint, 'It is in no party');

select test.as(:'a');
select test.ok((select deleted_at is not null and title = '' and author_id is null from public.memories where id = 'memory-bora'), 'The memories it shared are removed');
select test.ok((select deleted_at is not null and text = '' from public.comments where id = 'comment-bora'), 'The comments it wrote are removed');
select test.ok((select profile_id is null and name = 'Bora' and deleted_at is null from public.players where id = 'player-bora'),
    'Its player stays as a guest, under the name the others know');
select test.ok((select deleted_at is null from public.memories where id = 'memory-ada'), 'Other members'' memories are untouched');

-- MARK: Closing

select test.as(:'c');
select public.join_party(:'invite');
select test.as(:'a');
select public.remove_member(:'party', :'a');
select test.same((select count(*) from public.parties), 0::bigint, 'When the founder leaves, the party closes');
reset role;
select test.same((select count(*) from public.players) + (select count(*) from public.memories) + (select count(*) from public.comments) + (select count(*) from public.members), 0::bigint,
    'Nothing of a closed party is kept');
select test.same((select count(*) from public.profiles), 2::bigint, 'The members'' accounts stay');

-- A founder's account goes: so do the parties it founded, and only those.
select test.as(:'c');
select id as theirs, invite as link from public.create_party('Cem''s table') \gset
select test.as(:'a');
select id as mine from public.create_party('Ada''s table') \gset
select public.join_party(:'link');
insert into public.players (party_id, id, profile_id, name, created_at) values (:'theirs', 'player-ada', :'a', 'Ada', now());
select public.delete_account();
reset role;
select test.same((select count(*) from public.parties where id = :'mine'), 0::bigint, 'The parties it founded close');
select test.same((select count(*) from public.parties where id = :'theirs'), 1::bigint, 'A party it was only in stays');
select test.ok((select profile_id is null from public.players where party_id = :'theirs' and id = 'player-ada'), 'Where its player becomes a guest');
rollback;
