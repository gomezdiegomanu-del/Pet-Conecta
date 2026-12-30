alter table public.advertising_requests
  drop constraint if exists advertising_requests_status_check;
alter table public.advertising_requests
  add constraint advertising_requests_status_check
  check (status = any (array[
    'pending_review','approved','rejected','needs_info','published','suspended'
  ]::text[]));
