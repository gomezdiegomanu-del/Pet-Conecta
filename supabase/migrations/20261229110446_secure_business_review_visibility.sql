-- Do not expose reviewer UUIDs through the base table.
drop policy if exists "reviews public read" on public.business_reviews;
grant select on public.business_reviews to authenticated;
revoke select on public.business_reviews from anon;

drop policy if exists "reviewers and business owners read reviews" on public.business_reviews;
create policy "reviewers and business owners read reviews"
on public.business_reviews
for select
to authenticated
using (
  reviewer_id = (select auth.uid())
  or exists (
    select 1 from public.businesses b
    where b.id = business_reviews.business_id
      and b.owner_id = (select auth.uid())
  )
  or (select public.is_admin())
);

create or replace view public.business_reviews_public
with (security_barrier = true)
as
select r.id, r.business_id, r.rating, r.comment, r.created_at
from public.business_reviews r
join public.businesses b on b.id = r.business_id
where b.status = 'approved';

grant select on public.business_reviews_public to anon, authenticated;
