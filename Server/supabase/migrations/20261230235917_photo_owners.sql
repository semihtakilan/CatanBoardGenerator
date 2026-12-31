-- A photo is removed by whoever added it, as its memory is: the storage service writes
-- down who that was. The founder removes any of them, as the party's last files go when
-- it closes.

alter policy party_photos_remove on storage.objects
    using (bucket_id = 'party' and public.is_member(public.photo_party(name))
        and (owner_id = (select auth.uid())::text or public.is_founder(public.photo_party(name))));
