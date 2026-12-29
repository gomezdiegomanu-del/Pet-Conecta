-- Solicitudes públicas de adhesión comercial a PET CONECTA.
-- Los comprobantes quedan en un bucket privado y solo los administradores pueden leerlos.
create table if not exists public.association_applications (
  id uuid primary key,
  created_at timestamptz not null default now(),
  contact_name text not null check (char_length(contact_name) between 2 and 120),
  business_name text not null check (char_length(business_name) between 2 and 160),
  category text not null check (category in ('veterinaria','pet_shop','anunciante_local','anunciante_nacional')),
  plan_code text not null check (char_length(plan_code) between 2 and 80),
  scope text not null check (scope in ('local','nacional')),
  phone text not null check (char_length(phone) between 6 and 40),
  contact_email text not null check (char_length(contact_email) between 5 and 254),
  invoice_email text not null check (char_length(invoice_email) between 5 and 254),
  tax_id text not null check (char_length(tax_id) between 7 and 20),
  tax_condition text not null check (char_length(tax_condition) between 2 and 80),
  billing_address text not null check (char_length(billing_address) between 3 and 200),
  locality text not null check (char_length(locality) between 2 and 100),
  province text not null check (char_length(province) between 2 and 100),
  receipt_path text not null check (char_length(receipt_path) between 10 and 300),
  notes text check (notes is null or char_length(notes) <= 1000),
  status text not null default 'pending_review' check (status in ('pending_review','approved','rejected','needs_info'))
);

create index if not exists association_applications_created_at_idx
  on public.association_applications (created_at desc);
create index if not exists association_applications_status_idx
  on public.association_applications (status, created_at desc);

alter table public.association_applications enable row level security;
revoke all on public.association_applications from public;
grant insert on public.association_applications to anon, authenticated;
grant select, update on public.association_applications to authenticated;

drop policy if exists "public can submit association applications" on public.association_applications;
create policy "public can submit association applications"
  on public.association_applications for insert to anon, authenticated
  with check (status = 'pending_review');

drop policy if exists "admins read association applications" on public.association_applications;
create policy "admins read association applications"
  on public.association_applications for select to authenticated
  using (public.is_admin());

drop policy if exists "admins update association applications" on public.association_applications;
create policy "admins update association applications"
  on public.association_applications for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('association-receipts', 'association-receipts', false, 10485760,
        array['application/pdf','image/jpeg','image/png','image/webp'])
on conflict (id) do update
set public = false,
    file_size_limit = 10485760,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "public can upload association receipts" on storage.objects;
create policy "public can upload association receipts"
  on storage.objects for insert to anon, authenticated
  with check (
    bucket_id = 'association-receipts'
    and (storage.foldername(name))[1] ~ '^[0-9a-f-]{36}$'
  );

drop policy if exists "admins read association receipts" on storage.objects;
create policy "admins read association receipts"
  on storage.objects for select to authenticated
  using (bucket_id = 'association-receipts' and public.is_admin());

drop policy if exists "admins delete association receipts" on storage.objects;
create policy "admins delete association receipts"
  on storage.objects for delete to authenticated
  using (bucket_id = 'association-receipts' and public.is_admin());
