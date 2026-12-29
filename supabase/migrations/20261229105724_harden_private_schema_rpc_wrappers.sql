-- Restrict internal implementation details in the private schema.
-- Public API wrappers run as their owner and delegate to private functions that
-- perform their own authorization checks using auth.uid().

create or replace function public.admin_dashboard_counts()
returns jsonb language sql security definer set search_path = ''
as $function$ select private.admin_dashboard_counts(); $function$;

create or replace function public.admin_set_business_status(p_business_id uuid, p_status text)
returns void language sql security definer set search_path = ''
as $function$ select private.admin_set_business_status(p_business_id, p_status); $function$;

create or replace function public.block_content_owner(p_type text, p_id uuid)
returns void language sql security definer set search_path = ''
as $function$ select private.block_content_owner(p_type, p_id); $function$;

create or replace function public.delete_my_account()
returns void language sql security definer set search_path = ''
as $function$ select private.delete_my_account(); $function$;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = ''
as $function$ select private.is_admin(); $function$;

create or replace function public.track_announcement_event(p_announcement_id uuid, p_event_type text, p_session_id uuid)
returns boolean language sql security definer set search_path = ''
as $function$ select private.track_announcement_event(p_announcement_id, p_event_type, p_session_id); $function$;

revoke usage on schema private from public, anon, authenticated;
revoke execute on all functions in schema private from public, anon, authenticated;

revoke all on function public.admin_dashboard_counts() from public, anon, authenticated;
revoke all on function public.admin_set_business_status(uuid, text) from public, anon, authenticated;
revoke all on function public.block_content_owner(text, uuid) from public, anon, authenticated;
revoke all on function public.delete_my_account() from public, anon, authenticated;
revoke all on function public.is_admin() from public, anon, authenticated;
revoke all on function public.track_announcement_event(uuid, text, uuid) from public, anon, authenticated;

grant execute on function public.admin_dashboard_counts() to authenticated;
grant execute on function public.admin_set_business_status(uuid, text) to authenticated;
grant execute on function public.block_content_owner(text, uuid) to authenticated;
grant execute on function public.delete_my_account() to authenticated;
grant execute on function public.is_admin() to anon, authenticated;
grant execute on function public.track_announcement_event(uuid, text, uuid) to anon, authenticated;
