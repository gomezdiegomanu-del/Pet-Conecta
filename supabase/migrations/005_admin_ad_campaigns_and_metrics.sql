-- PET CONECTA: administración de campañas y métricas de anuncios.
-- Extiende app_announcements existente sin borrar campañas ni modificar IDs.

begin;

alter table public.app_announcements
  add column if not exists advertiser_type text not null default 'local',
  add column if not exists advertiser_name text not null default '',
  add column if not exists city text,
  add column if not exists province text,
  add column if not exists whatsapp text,
  add column if not exists starts_at timestamptz not null default now(),
  add column if not exists duration_value integer not null default 7,
  add column if not exists duration_unit text not null default 'days',
  add column if not exists status text not null default 'active';

alter table public.app_announcements
  drop constraint if exists app_announcements_advertiser_type_check,
  add constraint app_announcements_advertiser_type_check
    check (advertiser_type in ('local', 'national')),
  drop constraint if exists app_announcements_duration_value_check,
  add constraint app_announcements_duration_value_check
    check (duration_value between 1 and 365),
  drop constraint if exists app_announcements_duration_unit_check,
  add constraint app_announcements_duration_unit_check
    check (duration_unit in ('hours', 'days', 'weeks', 'months')),
  drop constraint if exists app_announcements_status_check,
  add constraint app_announcements_status_check
    check (status in ('draft', 'active', 'paused', 'blocked', 'expired'));

update public.app_announcements
set status = case when active then 'active' else 'paused' end
where status is null or status not in ('draft', 'active', 'paused', 'blocked', 'expired');

create index if not exists app_announcements_status_expiry_idx
  on public.app_announcements(status, expires_at);
create index if not exists app_announcements_advertiser_type_idx
  on public.app_announcements(advertiser_type, created_at desc);

create table if not exists public.announcement_events (
  id uuid primary key default gen_random_uuid(),
  announcement_id uuid not null references public.app_announcements(id) on delete cascade,
  event_type text not null check (event_type in ('impression', 'click', 'whatsapp_click', 'website_click')),
  session_id uuid,
  actor_id uuid references auth.users(id) on delete set null,
  event_date date not null default ((now() at time zone 'utc')::date),
  created_at timestamptz not null default now()
);

create unique index if not exists announcement_events_dedupe_idx
  on public.announcement_events(announcement_id, event_type, session_id, event_date)
  where session_id is not null;
create index if not exists announcement_events_announcement_type_idx
  on public.announcement_events(announcement_id, event_type, created_at desc);

alter table public.announcement_events enable row level security;
revoke all on public.announcement_events from anon, authenticated;
grant select on public.announcement_events to authenticated;
drop policy if exists "admins read announcement metrics" on public.announcement_events;
create policy "admins read announcement metrics" on public.announcement_events
  for select to authenticated using ((select public.is_admin()));

-- La función privada valida el anuncio y deduplica una misma acción por sesión/día.
create or replace function private.track_announcement_event(
  p_announcement_id uuid,
  p_event_type text,
  p_session_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  inserted_rows integer;
begin
  if p_event_type not in ('impression', 'click', 'whatsapp_click', 'website_click')
     or p_session_id is null then
    return false;
  end if;

  if not exists (
    select 1
    from public.app_announcements a
    where a.id = p_announcement_id
      and a.active = true
      and a.status = 'active'
      and a.starts_at <= now()
      and a.expires_at > now()
  ) then
    return false;
  end if;

  insert into public.announcement_events(
    announcement_id, event_type, session_id, actor_id
  )
  values (p_announcement_id, p_event_type, p_session_id, (select auth.uid()))
  on conflict (announcement_id, event_type, session_id, event_date)
    where session_id is not null
  do nothing;

  get diagnostics inserted_rows = row_count;
  return inserted_rows = 1;
end;
$function$;

revoke all on function private.track_announcement_event(uuid, text, uuid) from public;
grant usage on schema private to anon, authenticated;
grant execute on function private.track_announcement_event(uuid, text, uuid) to anon, authenticated;

create or replace function public.track_announcement_event(
  p_announcement_id uuid,
  p_event_type text,
  p_session_id uuid
)
returns boolean
language sql
security invoker
set search_path = ''
as $function$
  select private.track_announcement_event(p_announcement_id, p_event_type, p_session_id);
$function$;

revoke all on function public.track_announcement_event(uuid, text, uuid) from public;
grant execute on function public.track_announcement_event(uuid, text, uuid) to anon, authenticated;

-- Conserva el bucket existente y limita las cargas a imágenes de hasta 10 MB.
insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values ('app-announcements', 'app-announcements', true, 10485760,
        array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "announcement images public read" on storage.objects;
create policy "announcement images public read" on storage.objects
  for select to anon, authenticated
  using (bucket_id = 'app-announcements');

drop policy if exists "admins upload announcement images" on storage.objects;
create policy "admins upload announcement images" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'app-announcements' and (select public.is_admin()));

drop policy if exists "admins update announcement images" on storage.objects;
create policy "admins update announcement images" on storage.objects
  for update to authenticated
  using (bucket_id = 'app-announcements' and (select public.is_admin()))
  with check (bucket_id = 'app-announcements' and (select public.is_admin()));

drop policy if exists "admins delete announcement images" on storage.objects;
create policy "admins delete announcement images" on storage.objects
  for delete to authenticated
  using (bucket_id = 'app-announcements' and (select public.is_admin()));

commit;
