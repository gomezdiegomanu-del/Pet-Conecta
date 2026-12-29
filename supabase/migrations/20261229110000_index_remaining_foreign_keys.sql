create index if not exists content_reports_reporter_id_idx on public.content_reports (reporter_id);
create index if not exists user_blocks_blocked_id_idx on public.user_blocks (blocked_id);
create index if not exists announcement_pricing_updated_by_idx on public.announcement_pricing (updated_by);
