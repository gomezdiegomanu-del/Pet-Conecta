alter table public.advertising_requests
  add column if not exists ad_title text,
  add column if not exists ad_description text,
  add column if not exists website_url text,
  add column if not exists whatsapp text,
  add column if not exists promo_files jsonb not null default '[]'::jsonb;

alter table public.advertising_requests
  add constraint advertising_requests_promo_files_array
  check (jsonb_typeof(promo_files) = 'array')
  not valid;
