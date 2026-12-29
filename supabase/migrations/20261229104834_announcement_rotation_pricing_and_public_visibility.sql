-- Applied to Supabase production through the migration API.
-- Keep this file in version control so the repository and database history stay aligned.
alter table public.app_announcements
  add column if not exists display_seconds integer not null default 10,
  add column if not exists price_per_10_seconds_ars bigint,
  add column if not exists price_ars bigint;

alter table public.app_announcements drop constraint if exists app_announcements_display_seconds_check;
alter table public.app_announcements add constraint app_announcements_display_seconds_check
  check (display_seconds between 10 and 120 and display_seconds % 10 = 0);
alter table public.app_announcements drop constraint if exists app_announcements_price_per_10_seconds_check;
alter table public.app_announcements add constraint app_announcements_price_per_10_seconds_check
  check (price_per_10_seconds_ars is null or price_per_10_seconds_ars >= 0);
alter table public.app_announcements drop constraint if exists app_announcements_price_ars_check;
alter table public.app_announcements add constraint app_announcements_price_ars_check
  check (price_ars is null or price_ars >= 0);

create table if not exists public.announcement_pricing (
  id smallint primary key default 1 check (id = 1),
  price_per_10_seconds_ars bigint,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id)
);
insert into public.announcement_pricing (id, price_per_10_seconds_ars)
values (1, null) on conflict (id) do nothing;
alter table public.announcement_pricing enable row level security;
revoke all on public.announcement_pricing from anon, authenticated;
grant select, insert, update on public.announcement_pricing to authenticated;
drop policy if exists "admins manage announcement pricing" on public.announcement_pricing;
create policy "admins manage announcement pricing" on public.announcement_pricing
for all to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));

create or replace function public.enforce_announcement_activation()
returns trigger language plpgsql set search_path = '' as $$
declare configured_rate bigint;
begin
  if new.display_seconds is null or new.display_seconds < 10 or new.display_seconds > 120 or new.display_seconds % 10 <> 0 then
    raise exception 'La duración debe ser de 10 a 120 segundos, en bloques de 10.';
  end if;
  if new.status = 'active' then
    select price_per_10_seconds_ars into configured_rate from public.announcement_pricing where id = 1;
    if configured_rate is null or configured_rate <= 0 then
      raise exception 'Configurá primero una tarifa mayor que cero por cada 10 segundos.';
    end if;
    if coalesce(new.title, '') = '' or coalesce(new.advertiser_name, '') = ''
       or (coalesce(new.image_url, '') = '' and coalesce(new.body, '') = '') then
      raise exception 'El anuncio necesita título, anunciante y contenido.';
    end if;
    if new.starts_at is null or new.expires_at is null or new.expires_at <= new.starts_at then
      raise exception 'Configurá fechas válidas para la campaña.';
    end if;
    new.active := true;
    new.price_per_10_seconds_ars := configured_rate;
    new.price_ars := ceil(new.display_seconds::numeric / 10)::bigint * configured_rate;
  else
    new.active := false;
  end if;
  return new;
end;
$$;
drop trigger if exists trg_enforce_announcement_activation on public.app_announcements;
create trigger trg_enforce_announcement_activation
before insert or update of status, display_seconds, title, advertiser_name, image_url, body, starts_at, expires_at
on public.app_announcements for each row execute function public.enforce_announcement_activation();

drop policy if exists "read active announcements" on public.app_announcements;
create policy "read active announcements" on public.app_announcements
for select to authenticated
using ((active = true and status = 'active' and starts_at <= now() and expires_at > now()) or (select public.is_admin()));

grant execute on function public.track_announcement_event(uuid, text, uuid) to authenticated;
create index if not exists idx_app_announcements_public_rotation
on public.app_announcements (status, starts_at, expires_at, created_at) where active = true;
