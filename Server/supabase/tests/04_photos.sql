-- Who reads and adds a party's photos.
\o /dev/null
\set a aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa
\set b bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb
begin;
insert into auth.users (id) values (:'a'), (:'b');
insert into public.profiles (id, name) values (:'a', 'Ada'), (:'b', 'Bora');
insert into storage.buckets (id, name) values ('other', 'other');

select test.as(:'a');
select id as party, invite from public.create_party('Friday') \gset
insert into storage.objects (bucket_id, name) values ('party', :'party' || '/3f2a9c.heic');
select test.same((select count(*) from storage.objects), 1::bigint, 'A member adds a photo to the party''s folder and sees it');
select test.refused($$insert into storage.objects (bucket_id, name) values ('party', 'loose.heic')$$, 'No photo outside a party''s folder');
select test.refused($$insert into storage.objects (bucket_id, name) values ('party', 'not-a-party/3f2a9c.heic')$$, 'No photo in a folder that is no party''s');
select test.refused(format($$insert into storage.objects (bucket_id, name) values ('other', %L)$$, :'party' || '/3f2a9c.heic'), 'No photo in another bucket');

select test.as(:'b');
select test.same((select count(*) from storage.objects), 0::bigint, 'A stranger sees no photo');
select test.refused(format($$insert into storage.objects (bucket_id, name) values ('party', %L)$$, :'party' || '/5b7d4e.heic'), 'A stranger adds no photo');
select test.same(test.changed($$delete from storage.objects$$), 0::bigint, 'A stranger removes no photo');
select public.join_party(:'invite');
select test.same((select count(*) from storage.objects), 1::bigint, 'Once in the party, its photos are there');
select test.same(test.changed($$delete from storage.objects$$), 1::bigint, 'A member removes a photo');
rollback;
