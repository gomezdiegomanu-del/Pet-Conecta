alter table public.commercial_subscriptions
  add column if not exists initial_payment_ars bigint;

alter table public.commercial_subscriptions
  drop constraint if exists commercial_subscriptions_initial_payment_ars_check;
alter table public.commercial_subscriptions
  add constraint commercial_subscriptions_initial_payment_ars_check
  check (initial_payment_ars is null or initial_payment_ars >= 0) not valid;
alter table public.commercial_subscriptions
  validate constraint commercial_subscriptions_initial_payment_ars_check;

create or replace function private.admin_activate_business_plan(p_business_id uuid, p_plan_code text)
returns uuid language plpgsql security definer set search_path = '' as $function$
declare v_amount bigint; v_initial_amount bigint; v_subscription_id uuid; v_now timestamptz := now();
begin
  if not private.is_admin() then raise exception 'not authorized' using errcode='42501'; end if;
  if not exists (select 1 from public.businesses where id=p_business_id and status='approved') then raise exception 'business must be approved first'; end if;
  v_amount := case p_plan_code
    when 'vet_presencia' then 0 when 'petshop_presencia' then 0 when 'service_presencia' then 0
    when 'vet_destacado' then 9900 when 'petshop_destacado' then 9900 when 'service_destacado' then 9900
    when 'vet_premium' then 19900 when 'petshop_premium' then 19900 when 'service_premium' then 19900
    when 'vet_multisucursal' then 34900 when 'petshop_multisucursal' then 34900 else null end;
  if v_amount is null then raise exception 'invalid plan code'; end if;
  v_initial_amount := greatest(10000,v_amount);
  insert into public.commercial_subscriptions
    (business_id,plan_code,amount_ars,initial_payment_ars,status,starts_at,due_on,last_paid_at,created_by)
  values
    (p_business_id,p_plan_code,v_amount,v_initial_amount,'active',v_now,private.commercial_next_due_on(v_now),
     case when v_amount=0 then v_now else null end,auth.uid())
  on conflict (business_id) where business_id is not null
  do update set plan_code=excluded.plan_code,amount_ars=excluded.amount_ars,
    initial_payment_ars=excluded.initial_payment_ars,status='active',starts_at=v_now,due_on=excluded.due_on,
    last_paid_at=case when excluded.amount_ars=0 then v_now else public.commercial_subscriptions.last_paid_at end,
    updated_at=v_now
  returning id into v_subscription_id;
  return v_subscription_id;
end;
$function$;

create or replace function private.admin_record_commercial_payment(
  p_subscription_id uuid,p_amount_ars bigint,p_provider text default 'manual',
  p_provider_payment_id text default null,p_metadata jsonb default '{}'::jsonb
)
returns uuid language plpgsql security definer set search_path = '' as $function$
declare
  v_sub public.commercial_subscriptions%rowtype; v_payment_id uuid; v_now timestamptz:=now();
  v_provider_payment_id text; v_required bigint; v_limit integer;
begin
  if not private.is_admin() then raise exception 'not authorized' using errcode='42501'; end if;
  if p_amount_ars<=0 then raise exception 'payment amount must be positive'; end if;
  if p_provider not in ('manual','mercado_pago') then raise exception 'unsupported payment provider'; end if;
  select * into v_sub from public.commercial_subscriptions where id=p_subscription_id for update;
  if not found then raise exception 'subscription not found'; end if;
  if v_sub.honorary_medal then raise exception 'honorary subscriptions do not require payment'; end if;
  v_required:=coalesce(v_sub.pending_amount_ars,v_sub.initial_payment_ars,v_sub.amount_ars);
  if v_required<=0 then raise exception 'free plans do not require payment'; end if;
  if p_amount_ars<v_required then raise exception 'payment amount is below the selected plan amount'; end if;
  v_provider_payment_id:=coalesce(p_provider_payment_id,case when p_provider='manual' then 'manual-'||gen_random_uuid()::text else null end);
  insert into public.commercial_payments(subscription_id,amount_ars,provider,provider_payment_id,status,paid_at,recorded_by,metadata)
  values(p_subscription_id,p_amount_ars,p_provider,v_provider_payment_id,'approved',v_now,auth.uid(),coalesce(p_metadata,'{}'::jsonb))
  on conflict(provider,provider_payment_id) do nothing returning id into v_payment_id;
  if v_payment_id is null then
    select id into v_payment_id from public.commercial_payments where provider=p_provider and provider_payment_id=v_provider_payment_id;
    return v_payment_id;
  end if;
  update public.commercial_subscriptions set plan_code=coalesce(pending_plan_code,plan_code),
    amount_ars=coalesce(pending_amount_ars,amount_ars),pending_plan_code=null,pending_amount_ars=null,
    initial_payment_ars=null,status='active',starts_at=coalesce(starts_at,v_now),
    due_on=private.commercial_next_due_on(v_now),last_paid_at=v_now,updated_at=v_now
  where id=p_subscription_id;
  select * into v_sub from public.commercial_subscriptions where id=p_subscription_id;
  v_limit:=case when v_sub.plan_code like '%_premium' or v_sub.plan_code like '%_multisucursal' then 10
    when v_sub.plan_code like '%_destacado' then 5 else 0 end;
  if v_sub.business_id is not null then
    if v_limit=0 then
      update public.business_promotions set status='awaiting_payment',updated_at=v_now
      where business_id in (select id from public.businesses where id=v_sub.business_id or parent_business_id=v_sub.business_id)
        and status in ('active','scheduled');
    else
      with ranked as (
        select id,row_number() over(order by created_at asc) as rn from public.business_promotions
        where business_id in (select id from public.businesses where id=v_sub.business_id or parent_business_id=v_sub.business_id)
          and status in ('active','scheduled','awaiting_payment') and ends_at>v_now
      )
      update public.business_promotions p set
        status=case when ranked.rn<=v_limit then (case when p.starts_at>v_now then 'scheduled' else 'active' end) else 'awaiting_payment' end,
        updated_at=v_now from ranked where p.id=ranked.id;
    end if;
  end if;
  update public.app_announcements set active=true,status='active'
  where advertising_request_id=v_sub.advertising_request_id and expires_at>v_now;
  return v_payment_id;
end;
$function$;

create or replace function private.process_commercial_payment_webhook(
  p_subscription_id uuid,p_amount_ars bigint,p_provider_payment_id text,p_metadata jsonb default '{}'::jsonb
)
returns uuid language plpgsql security definer set search_path = '' as $function$
declare
  v_sub public.commercial_subscriptions%rowtype; v_payment_id uuid; v_now timestamptz:=now();
  v_required bigint; v_claims jsonb; v_role text; v_limit integer;
begin
  v_claims:=coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb;
  v_role:=coalesce(v_claims->>'role',current_setting('request.jwt.claim.role',true),'');
  if v_role<>'service_role' then raise exception 'service role required' using errcode='42501'; end if;
  if p_provider_payment_id is null or length(trim(p_provider_payment_id))=0 then raise exception 'payment id is required'; end if;
  select * into v_sub from public.commercial_subscriptions where id=p_subscription_id for update;
  if not found then raise exception 'subscription not found'; end if;
  if v_sub.honorary_medal then raise exception 'honorary subscription does not require payment'; end if;
  v_required:=coalesce(v_sub.pending_amount_ars,v_sub.initial_payment_ars,v_sub.amount_ars);
  if v_required<=0 then raise exception 'free plans do not require payment'; end if;
  if p_amount_ars<v_required then raise exception 'payment amount below plan amount'; end if;
  insert into public.commercial_payments(subscription_id,amount_ars,provider,provider_payment_id,status,paid_at,metadata)
  values(p_subscription_id,p_amount_ars,'mercado_pago',p_provider_payment_id,'approved',v_now,coalesce(p_metadata,'{}'::jsonb))
  on conflict(provider,provider_payment_id) do nothing returning id into v_payment_id;
  if v_payment_id is null then
    select id into v_payment_id from public.commercial_payments where provider='mercado_pago' and provider_payment_id=p_provider_payment_id;
    return v_payment_id;
  end if;
  update public.commercial_subscriptions set plan_code=coalesce(pending_plan_code,plan_code),
    amount_ars=coalesce(pending_amount_ars,amount_ars),pending_plan_code=null,pending_amount_ars=null,
    initial_payment_ars=null,status='active',starts_at=coalesce(starts_at,v_now),
    due_on=private.commercial_next_due_on(v_now),last_paid_at=v_now,updated_at=v_now
  where id=p_subscription_id;
  select * into v_sub from public.commercial_subscriptions where id=p_subscription_id;
  v_limit:=case when v_sub.plan_code like '%_premium' or v_sub.plan_code like '%_multisucursal' then 10
    when v_sub.plan_code like '%_destacado' then 5 else 0 end;
  if v_sub.business_id is not null then
    if v_limit=0 then
      update public.business_promotions set status='awaiting_payment',updated_at=v_now
      where business_id in (select id from public.businesses where id=v_sub.business_id or parent_business_id=v_sub.business_id)
        and status in ('active','scheduled');
    else
      with ranked as (
        select id,row_number() over(order by created_at asc) as rn from public.business_promotions
        where business_id in (select id from public.businesses where id=v_sub.business_id or parent_business_id=v_sub.business_id)
          and status in ('active','scheduled','awaiting_payment') and ends_at>v_now
      )
      update public.business_promotions p set
        status=case when ranked.rn<=v_limit then (case when p.starts_at>v_now then 'scheduled' else 'active' end) else 'awaiting_payment' end,
        updated_at=v_now from ranked where p.id=ranked.id;
    end if;
  end if;
  update public.app_announcements set active=true,status='active'
  where advertising_request_id=v_sub.advertising_request_id and expires_at>v_now;
  return v_payment_id;
end;
$function$;

create or replace function private.expire_commercial_subscriptions()
returns integer language plpgsql security definer set search_path = '' as $function$
declare v_count integer; v_today date:=(now() at time zone 'America/Argentina/Cordoba')::date;
begin
  update public.commercial_subscriptions set status='blocked',updated_at=now()
  where status='active' and honorary_medal=false and due_on is not null and due_on<v_today
    and (amount_ars>0 or coalesce(initial_payment_ars,0)>0);
  get diagnostics v_count=row_count;
  update public.app_announcements a set active=false,status='blocked'
  from public.commercial_subscriptions s
  where s.advertising_request_id=a.advertising_request_id and s.status='blocked'
    and s.honorary_medal=false and a.status='active';
  update public.advertising_requests r set status='suspended'
  from public.commercial_subscriptions s
  where s.advertising_request_id=r.id and s.status='blocked'
    and s.honorary_medal=false and r.status='published';
  update public.business_promotions p set status='awaiting_payment',updated_at=now()
  from public.commercial_subscriptions s
  where p.business_id in (select id from public.businesses where id=s.business_id or parent_business_id=s.business_id)
    and s.status='blocked' and p.status in ('active','scheduled');
  return v_count;
end;
$function$;
