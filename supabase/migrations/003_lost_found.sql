-- PET CONECTA - Migración 003: Mascotas perdidas y encontradas
-- Ejecutar una sola vez en Supabase > SQL Editor.

begin;

create table if not exists public.lost_found_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  report_type text not null check (report_type in ('lost', 'found')),
  species public.pet_species not null,
  pet_name text,
  breed text not null,
  neighborhood text not null,
  city text not null default 'Corrientes',
  contact_phone text not null,
  description text not null,
  photo_url text,
  event_date date not null default current_date,
  status text not null default 'active' check (status in ('active', 'reunited')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists lost_found_reports_active_created_idx
  on public.lost_found_reports (status, created_at desc);
create index if not exists lost_found_reports_city_idx
  on public.lost_found_reports (city);

alter table public.lost_found_reports enable row level security;

grant select on public.lost_found_reports to anon, authenticated;
grant insert, update on public.lost_found_reports to authenticated;

drop policy if exists "public reads active lost found reports" on public.lost_found_reports;
create policy "public reads active lost found reports"
  on public.lost_found_reports for select to anon, authenticated
  using (status = 'active' or reporter_id = auth.uid());

drop policy if exists "users publish own lost found reports" on public.lost_found_reports;
create policy "users publish own lost found reports"
  on public.lost_found_reports for insert to authenticated
  with check (reporter_id = auth.uid() and status = 'active');

drop policy if exists "owners update own lost found reports" on public.lost_found_reports;
create policy "owners update own lost found reports"
  on public.lost_found_reports for update to authenticated
  using (reporter_id = auth.uid())
  with check (reporter_id = auth.uid());

commit;
