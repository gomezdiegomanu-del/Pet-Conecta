-- Private bucket for advertiser material awaiting moderation.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'advertiser-submissions',
  'advertiser-submissions',
  false,
  52428800,
  array[
    'image/jpeg',
    'image/png',
    'image/webp',
    'application/pdf',
    'video/mp4'
  ]::text[]
)
on conflict (id) do update
set public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Advertisers can upload pending campaign files" on storage.objects;
create policy "Advertisers can upload pending campaign files"
on storage.objects
for insert
to anon, authenticated
with check (
  bucket_id = 'advertiser-submissions'
  and (storage.foldername(name))[1] = 'advertiser-requests'
  and name ~ '^advertiser-requests/[0-9a-fA-F-]{36}[.](jpg|jpeg|png|webp|pdf|mp4)$'
);

drop policy if exists "Admins can review advertiser submission files" on storage.objects;
create policy "Admins can review advertiser submission files"
on storage.objects
for select
to authenticated
using (
  bucket_id = 'advertiser-submissions'
  and (select public.is_admin())
);
