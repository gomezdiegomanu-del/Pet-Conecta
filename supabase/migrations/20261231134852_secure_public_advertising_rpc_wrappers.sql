-- Keep the public RPC endpoints invoker-safe while delegating only the
-- narrowly scoped privileged reads/writes to private SECURITY DEFINER helpers.

create or replace function private.public_business_plan_status(p_business_ids uuid[])
returns table(business_id uuid, plan_code text, status text, amount_ars bigint)
language sql
stable
security definer
set search_path = ''
as $function$
  select b.id, s.plan_code, s.status, s.amount_ars
  from public.businesses b
  join public.commercial_subscriptions s
    on s.business_id = coalesce(b.parent_business_id, b.id)
  where b.id = any(coalesce(p_business_ids, '{}'::uuid[]))
    and s.status = 'active'
    and s.amount_ars > 0;
$function$;

revoke all on function private.public_business_plan_status(uuid[]) from public;
grant usage on schema private to anon, authenticated;
grant execute on function private.public_business_plan_status(uuid[]) to anon, authenticated;

create or replace function public.public_business_plan_status(p_business_ids uuid[])
returns table(business_id uuid, plan_code text, status text, amount_ars bigint)
language sql
stable
security invoker
set search_path = ''
as $function$
  select * from private.public_business_plan_status(p_business_ids);
$function$;

revoke all on function public.public_business_plan_status(uuid[]) from public;
grant execute on function public.public_business_plan_status(uuid[]) to anon, authenticated;

create or replace function public.track_announcement_event(
  p_announcement_id uuid,
  p_event_type text,
  p_session_id uuid
)
returns boolean
language sql
security invoker
set search_path = ''
as $function$
  select private.track_announcement_event(p_announcement_id, p_event_type, p_session_id);
$function$;

revoke all on function private.track_announcement_event(uuid, text, uuid) from public;
grant execute on function private.track_announcement_event(uuid, text, uuid) to anon, authenticated;

revoke all on function public.track_announcement_event(uuid, text, uuid) from public;
grant execute on function public.track_announcement_event(uuid, text, uuid) to anon, authenticated;
