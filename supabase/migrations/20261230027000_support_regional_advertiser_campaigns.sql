alter table public.app_announcements
  drop constraint if exists app_announcements_advertiser_type_check;
alter table public.app_announcements
  add constraint app_announcements_advertiser_type_check
  check (advertiser_type = any (array['local','regional','national']::text[]));
