-- No public review UI currently consumes this table. Keep reviews limited
-- to the reviewer, the business owner, and administrators until a reviewed
-- public projection is deliberately implemented.
drop view if exists public.business_reviews_public;
drop policy if exists "public reads approved business reviews" on public.business_reviews;
revoke all privileges on table public.business_reviews from anon;
revoke select on table public.business_reviews from authenticated;
grant select (id, business_id, rating, comment, created_at)
on table public.business_reviews to authenticated;
