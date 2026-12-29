-- Make the sanitized review view SECURITY INVOKER so caller RLS is honored.
-- Keep reviewer_id unavailable to API roles at the column privilege level.
revoke select on table public.business_reviews from anon, authenticated;
grant select (id, business_id, rating, comment, created_at)
on table public.business_reviews to anon, authenticated;

drop policy if exists "public reads approved business reviews" on public.business_reviews;
create policy "public reads approved business reviews"
on public.business_reviews
for select
to anon, authenticated
using (
  exists (
    select 1 from public.businesses b
    where b.id = business_reviews.business_id
      and b.status = 'approved'
  )
);

create or replace view public.business_reviews_public
with (security_invoker = true, security_barrier = true)
as
select id, business_id, rating, comment, created_at
from public.business_reviews;

grant select on public.business_reviews_public to anon, authenticated;
