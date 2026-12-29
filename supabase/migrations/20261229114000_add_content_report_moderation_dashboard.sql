-- Include pending user content reports in the protected admin dashboard summary.
-- The public RPC wrapper continues to enforce authenticated access; this private
-- implementation also verifies the caller is an administrator.

create or replace function private.admin_dashboard_counts()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if not private.is_admin() then
    raise exception 'not authorized' using errcode = '42501';
  end if;

  return jsonb_build_object(
    'profiles', (select count(*) from public.profiles),
    'pets', (select count(*) from public.pets),
    'adoptions', (select count(*) from public.adoptions),
    'lost_found_reports', (select count(*) from public.lost_found_reports),
    'community_posts', (select count(*) from public.community_posts),
    'businesses', (select count(*) from public.businesses),
    'content_reports_pending', (
      select count(*) from public.content_reports where status = 'pending'
    )
  );
end
$function$;
