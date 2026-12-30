alter table public.association_applications
  add column if not exists business_id uuid references public.businesses(id) on delete set null;

create index if not exists association_applications_business_id_idx
  on public.association_applications(business_id)
  where business_id is not null;
