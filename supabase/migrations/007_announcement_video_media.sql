-- Permite campañas con piezas gráficas o video promocional.
begin;
alter table public.app_announcements
  add column if not exists media_type text not null default 'image';
alter table public.app_announcements
  drop constraint if exists app_announcements_media_type_check,
  add constraint app_announcements_media_type_check
    check (media_type in ('image','video'));
update storage.buckets
set file_size_limit = 52428800,
    allowed_mime_types = array['image/jpeg','image/png','image/webp','video/mp4']
where id = 'app-announcements';
commit;