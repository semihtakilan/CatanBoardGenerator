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
insert into storage.objects (bucket_id, name, owner_id) values ('party', :'party' || '/3f2a9c.heic', :'a');
select test.same((select count(*) from storage.objects), 1::bigint, 'A member adds a photo to the party''s folder and sees it');
select test.refused($$insert into storage.objects (bucket_id, name) values ('party', 'loose.heic')$$, 'No photo outside a party''s folder');
select test.refused($$insert into storage.objects (bucket_id, name) values ('party', 'not-a-party/3f2a9c.heic')$$, 'No photo in a folder that is no party''s');
select test.refused(format($$insert into storage.objects (bucket_id, name) values ('other', %L)$$, :'party' || '/3f2a9c.heic'), 'No photo in another bucket');

select test.as(:'b');
select test.same((select count(*) from storage.objects), 0::bigint, 'A stranger sees no photo');
select test.refused(format($$insert into storage.objects (bucket_id, name) values ('party', %L)$$, :'party' || '/5b7d4e.heic'), 'A stranger adds no photo');
-- Files go through the storage service, which says so before it deletes.
select test.refused($$delete from storage.objects$$, 'No file is deleted behind the service''s back');
select set_config('storage.allow_delete_query', 'true', true);
select test.same(test.changed($$delete from storage.objects$$), 0::bigint, 'A stranger removes no photo');
select public.join_party(:'invite');
select test.same((select count(*) from storage.objects), 1::bigint, 'Once in the party, its photos are there');
select test.same(test.changed($$delete from storage.objects$$), 0::bigint, 'Nobody removes another member''s photo');
insert into storage.objects (bucket_id, name, owner_id) values
    ('party', :'party' || '/5b7d4e.heic', :'b'),
    ('party', :'party' || '/9c1e07.heic', :'b');
select test.same(test.changed(format($$delete from storage.objects where name = %L$$, :'party' || '/5b7d4e.heic')), 1::bigint,
    'Whoever added a photo removes it');
select test.as(:'a');
select test.same(test.changed($$delete from storage.objects$$), 2::bigint, 'The founder removes any photo of the party');
rollback;
