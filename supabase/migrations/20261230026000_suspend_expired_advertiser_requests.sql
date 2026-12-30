create or replace function private.expire_commercial_subscriptions()
returns integer
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_count integer;
  v_today date := (now() at time zone 'America/Argentina/Cordoba')::date;
begin
  update public.commercial_subscriptions
  set status = 'blocked', updated_at = now()
  where status = 'active'
    and honorary_medal = false
    and amount_ars > 0
    and due_on is not null
    and due_on < v_today;
  get diagnostics v_count = row_count;

  update public.app_announcements a
  set active = false, status = 'blocked'
  from public.commercial_subscriptions s
  where s.advertising_request_id = a.advertising_request_id
    and s.status = 'blocked'
    and s.honorary_medal = false
    and a.status = 'active';

  update public.advertising_requests r
  set status = 'suspended'
  from public.commercial_subscriptions s
  where s.advertising_request_id = r.id
    and s.status = 'blocked'
    and s.honorary_medal = false
    and r.status = 'published';

  update public.business_promotions p
  set status = 'awaiting_payment', updated_at = now()
  from public.commercial_subscriptions s
  where p.business_id in (
      select id from public.businesses
      where id = s.business_id or parent_business_id = s.business_id
    )
    and s.status = 'blocked'
    and p.status in ('active', 'scheduled');

  return v_count;
end;
$function$;
