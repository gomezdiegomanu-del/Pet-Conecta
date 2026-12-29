-- Public bucket URLs remain downloadable, but clients must not enumerate
-- every uploaded pet photo or unpublished campaign asset.
drop policy if exists "announcement images public read" on storage.objects;
drop policy if exists "pet photos public read" on storage.objects;

-- Pet owners can list/read their own objects when Storage needs SELECT
-- for owner-scoped operations such as replacing an existing upload.
create policy "users read own pet photos for storage operations"
on storage.objects
for select
to authenticated
using (
  bucket_id = 'pet-photos'
  and (storage.foldername(name))[1] = (select auth.uid())::text
);
