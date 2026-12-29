-- Attachments for Community posts: public JPG/PNG flyers and PDF information.
begin;

alter table public.community_posts
  add column if not exists media_url text,
  add column if not exists media_type text,
  add column if not exists media_name text;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'community-media',
  'community-media',
  true,
  10485760,
  array['image/jpeg', 'image/png', 'application/pdf']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Community media is publicly readable" on storage.objects;
create policy "Community media is publicly readable"
  on storage.objects for select
  to anon, authenticated
  using (bucket_id = 'community-media');

drop policy if exists "Users upload own community media" on storage.objects;
create policy "Users upload own community media"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'community-media'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "Users delete own community media" on storage.objects;
create policy "Users delete own community media"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'community-media'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

commit;
