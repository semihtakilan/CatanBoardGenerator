-- The photos of a party: one private bucket with a folder per party, named by the
-- party's id. Whoever is in the party reads and adds its photos; nobody else does.
-- A file is named after what is in it, so the same photo is kept once and never changes.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('party', 'party', false, 1048576, array['image/heic', 'image/jpeg'])
on conflict (id) do nothing;

-- The party a file belongs to: its top folder. Null where that is no party's id.
create function public.photo_party(name text) returns uuid
language plpgsql immutable set search_path = '' as $$
begin
    return (storage.foldername(name))[1]::uuid;
exception when others then
    return null;
end $$;

create policy party_photos_read on storage.objects for select to authenticated
    using (bucket_id = 'party' and public.is_member(public.photo_party(name)));
create policy party_photos_add on storage.objects for insert to authenticated
    with check (bucket_id = 'party' and public.is_member(public.photo_party(name)));
-- A memory's photo goes with the memory; the party's last files go when it closes.
create policy party_photos_remove on storage.objects for delete to authenticated
    using (bucket_id = 'party' and public.is_member(public.photo_party(name)));

revoke all on function public.photo_party(text) from public, anon;
grant execute on function public.photo_party(text) to authenticated;
