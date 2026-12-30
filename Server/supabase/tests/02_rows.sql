-- What members may do with the party's players, memories and comments, and how the
-- changes are numbered.
\o /dev/null
\set a aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa
\set b bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb
\set c cccccccc-cccc-cccc-cccc-cccccccccccc
begin;
insert into auth.users (id) values (:'a'), (:'b'), (:'c');
insert into public.profiles (id, name) values (:'a', 'Ada'), (:'b', 'Bora'), (:'c', 'Cem');

select test.as(:'a');
select id as party, invite from public.create_party('Friday') \gset
insert into public.players (party_id, id, profile_id, name, created_at) values
    (:'party', 'player-ada', :'a', 'Ada', now()),
    (:'party', 'player-guest', null, 'Guest', now()),
    (:'party', 'player-other', null, 'Other', now());
select test.same((select seq from public.parties), 3::bigint, 'Every change takes the party''s next number');
select test.same((select array_agg(seq order by seq) from public.players), array[1, 2, 3]::bigint[], 'Each row carries its own number');

-- MARK: Players

select test.as(:'b');
select public.join_party(:'invite');
select test.same((select count(*) from public.players), 3::bigint, 'A member sees the roster');
select test.same(test.changed($$update public.players set name = 'Deniz' where id = 'player-guest'$$), 1::bigint, 'Anyone changes a guest');
select test.same(test.changed($$update public.players set name = 'Hacked' where id = 'player-ada'$$), 0::bigint, 'Nobody changes another member''s player');
select test.refused(format($$insert into public.players (party_id, id, profile_id, name, created_at) values (%L, 'player-fake', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'Ada', now())$$, :'party'),
    'Nobody adds a player as someone else');
select test.refused($$update public.players set profile_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' where id = 'player-other'$$,
    'Nobody makes a guest someone else''s player');
select test.same(test.changed($$update public.players set profile_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb' where id = 'player-guest'$$), 1::bigint,
    'A newcomer takes a guest as their own');
select test.refused(format($$insert into public.players (party_id, id, profile_id, name, created_at) values (%L, 'player-second', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'Bora', now())$$, :'party'),
    'A member has one player in a party');
select test.refused($$update public.players set deleted_at = now() where id = 'player-guest'$$, 'A member''s own player is not removed');
select test.refused($$update public.players set id = 'player-renamed' where id = 'player-other'$$, 'A row keeps its id');

select seq as before from public.players where id = 'player-other' \gset
select test.same(test.changed($$update public.players set name = 'First' where id = 'player-other'$$), 1::bigint, 'A change goes through');
select test.same(test.changed(format($$update public.players set name = 'Second' where id = 'player-other' and seq = %s$$, :'before')), 0::bigint,
    'A change made on an older version changes nothing');
select test.same((select name from public.players where id = 'player-other'), 'First', 'The newer version stands');

select test.as(:'a');
select test.same(test.changed($$update public.players set name = 'Mine' where id = 'player-guest'$$), 0::bigint, 'A taken player is its owner''s alone');
select test.same(test.changed($$update public.players set deleted_at = now() where id = 'player-other'$$), 1::bigint, 'A guest is removed');
select test.same((select name from public.players where id = 'player-other'), '', 'A removed player leaves an empty shell');

-- MARK: Memories

insert into public.memories (party_id, id, author_id, author_name, date, winner, winner_id, players, player_ids, title, scores, created_at) values
    (:'party', 'memory-ada', :'a', 'Ada', now(), 'Ada', 'player-ada', array['Ada', 'Deniz'], array['player-ada', 'player-guest'], 'A long night',
     '{"players": ["Ada", "Deniz"], "rounds": [[10, 7]]}', now()),
    (:'party', 'memory-old', null, '', now(), 'Deniz', null, null, null, '', null, now());
select test.same((select players from public.memories where id = 'memory-ada'), array['Ada', 'Deniz'], 'The table comes back as it was written');
select test.same((select scores -> 'rounds' -> 0 ->> 1 from public.memories where id = 'memory-ada'), '7', 'The scores come back as they were written');

select test.as(:'b');
select test.same((select count(*) from public.memories), 2::bigint, 'A member sees the memories');
select test.same(test.changed($$update public.memories set title = 'Hacked' where id = 'memory-ada'$$), 0::bigint, 'Nobody changes another member''s memory');
select test.refused(format($$insert into public.memories (party_id, id, author_id, date, winner, created_at) values (%L, 'memory-fake', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', now(), 'Ada', now())$$, :'party'),
    'Nobody adds a memory in another member''s name');
select test.refused(format($$insert into public.memories (party_id, id, author_id, date, winner, created_at) values (%L, 'memory-nobody', null, now(), 'Ada', now())$$, :'party'),
    'A member adds no memory without a name on it');
select test.same(test.changed($$update public.memories set title = 'Remembered' where id = 'memory-old'$$), 1::bigint, 'A memory nobody is known to have added is open to all');
select test.same(test.changed($$update public.memories set author_id = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb' where id = 'memory-old'$$), 1::bigint,
    'Its author puts their name back on it');
select test.refused($$update public.memories set author_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa' where id = 'memory-old'$$,
    'Nobody puts another member''s name on a memory');
insert into public.memories (party_id, id, author_id, author_name, date, winner, created_at)
    values (:'party', 'memory-bora', :'b', 'Bora', now(), 'Bora', now());

select test.as(:'a');
select test.same(test.changed($$update public.memories set title = 'Mine' where id = 'memory-old'$$), 0::bigint, 'With a name on it, it is its author''s alone');

-- MARK: Comments

insert into public.comments (party_id, id, memory_id, author_id, author_name, text, created_at)
    values (:'party', 'comment-ada', 'memory-ada', :'a', 'Ada', 'What a night', now());
select test.as(:'b');
insert into public.comments (party_id, id, memory_id, author_id, author_name, text, created_at)
    values (:'party', 'comment-bora', 'memory-ada', :'b', 'Bora', 'Next time I win', now());
select test.refused(format($$insert into public.comments (party_id, id, memory_id, author_id, text, created_at) values (%L, 'comment-fake', 'memory-ada', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'Not me', now())$$, :'party'),
    'Nobody comments in another member''s name');
select test.refused(format($$insert into public.comments (party_id, id, memory_id, author_id, text, created_at) values (%L, 'comment-lost', 'memory-none', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'Where', now())$$, :'party'),
    'A comment needs its memory');
select test.same(test.changed($$update public.comments set deleted_at = now() where id = 'comment-ada'$$), 0::bigint, 'Nobody removes another member''s comment');
select test.refused($$update public.comments set text = 'I always win' where id = 'comment-bora'$$, 'A comment is not rewritten');
select test.refused(format($$update public.comments set text = %L where id = 'comment-bora'$$, repeat('x', 501)), 'A comment has its length');

-- MARK: Removing, and the run of changes

select seq as mark from public.parties \gset
select test.as(:'a');
select test.same(test.changed($$update public.memories set deleted_at = now() where id = 'memory-ada'$$), 1::bigint, 'Its author removes a memory');
select test.same((select title || winner || coalesce(scores::text, '') from public.memories where id = 'memory-ada'), '', 'A removed memory leaves an empty shell');
select test.same((select count(*) from public.comments where memory_id = 'memory-ada' and deleted_at is null), 0::bigint, 'Its comments go with it, whoever wrote them');
select test.same((select string_agg(text, '') from public.comments where memory_id = 'memory-ada'), '', 'Their words go too');

select test.as(:'b');
select test.same(jsonb_array_length(public.changes(:'party', :'mark') -> 'memories'), 1, 'What changed since a number: the one memory');
select test.same(jsonb_array_length(public.changes(:'party', :'mark') -> 'comments'), 2, 'What changed since a number: its two comments');
select test.same(jsonb_array_length(public.changes(:'party', :'mark') -> 'players'), 0, 'What changed since a number: no player');
select test.same(public.changes(:'party', :'mark') ->> 'upto', (select seq::text from public.parties), 'The answer says how far it goes');
select test.same(jsonb_array_length(public.changes(:'party', 0) -> 'players'), 3, 'From the start: every player, the removed one too');
select test.ok((public.changes(:'party', 0) -> 'players' -> 0 ->> 'seq')::bigint < (public.changes(:'party', 0) -> 'players' -> 2 ->> 'seq')::bigint,
    'The changes come in their order');
select test.same((select count(distinct seq) from (select seq from public.players union all select seq from public.memories union all select seq from public.comments) every),
    (select count(*) from (select seq from public.players union all select seq from public.memories union all select seq from public.comments) every),
    'No two rows share a number');

-- A long run of changes comes in pieces.
select test.changed($$update public.players set modified_at = now() where id = 'player-guest'$$) from generate_series(1, 250);
select test.same((public.changes(:'party', :'mark') ->> 'upto')::bigint, :'mark'::bigint + 200, 'A long answer stops after two hundred changes');
select test.ok((public.changes(:'party', :'mark') ->> 'seq')::bigint > :'mark'::bigint + 200, 'And says there is more');

-- MARK: Someone outside

select test.as(:'c');
select test.same((select count(*) from public.players) + (select count(*) from public.memories) + (select count(*) from public.comments), 0::bigint,
    'A stranger sees none of it');
select test.same(test.changed($$update public.memories set title = 'Hacked'$$), 0::bigint, 'A stranger changes none of it');
select test.refused(format($$insert into public.comments (party_id, id, memory_id, author_id, text, created_at) values (%L, 'comment-cem', 'memory-bora', 'cccccccc-cccc-cccc-cccc-cccccccccccc', 'Hello', now())$$, :'party'),
    'A stranger writes no comment');
select test.refused($$delete from public.memories$$, 'No phone deletes a row');
rollback;
