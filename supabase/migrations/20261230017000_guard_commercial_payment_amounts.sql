-- Los planes gratuitos y las suscripciones honorificas no generan cobros.
-- Las renovaciones pagas se registran una sola vez por ID de Mercado Pago.
create or replace function private.admin_record_commercial_payment(
  p_subscription_id uuid,p_amount_ars bigint,p_provider text default 'manual',
  p_provider_payment_id text default null,p_metadata jsonb default '{}'::jsonb
)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_sub public.commercial_subscriptions%rowtype;
  v_payment_id uuid;
  v_now timestamptz:=now();
  v_provider_payment_id text;
  v_required bigint;
begin
  if not private.is_admin() then raise exception 'not authorized' using errcode='42501'; end if;
  if p_amount_ars<=0 then raise exception 'payment amount must be positive'; end if;
  if p_provider not in ('manual','mercado_pago') then raise exception 'unsupported payment provider'; end if;
  select * into v_sub from public.commercial_subscriptions where id=p_subscription_id for update;
  if not found then raise exception 'subscription not found'; end if;
  if v_sub.honorary_medal then raise exception 'honorary subscriptions do not require payment'; end if;
  v_required:=coalesce(v_sub.pending_amount_ars,v_sub.amount_ars);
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
    status='active',starts_at=coalesce(starts_at,v_now),due_on=private.commercial_next_due_on(v_now),
    last_paid_at=v_now,updated_at=v_now where id=p_subscription_id;
  update public.app_announcements set active=true,status='active'
    where advertising_request_id=v_sub.advertising_request_id and expires_at>v_now;
  return v_payment_id;
end; $$;

create or replace function private.process_commercial_payment_webhook(
  p_subscription_id uuid,p_amount_ars bigint,p_provider_payment_id text,p_metadata jsonb default '{}'::jsonb
)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_sub public.commercial_subscriptions%rowtype;
  v_payment_id uuid;
  v_now timestamptz:=now();
  v_required bigint;
  v_claims jsonb;
  v_role text;
begin
  v_claims:=coalesce(nullif(current_setting('request.jwt.claims',true),''),'{}')::jsonb;
  v_role:=coalesce(v_claims->>'role',current_setting('request.jwt.claim.role',true),'');
  if v_role<>'service_role' then raise exception 'service role required' using errcode='42501'; end if;
  if p_provider_payment_id is null or length(trim(p_provider_payment_id))=0 then raise exception 'payment id is required'; end if;
  select * into v_sub from public.commercial_subscriptions where id=p_subscription_id for update;
  if not found then raise exception 'subscription not found'; end if;
  if v_sub.honorary_medal then raise exception 'honorary subscription does not require payment'; end if;
  v_required:=coalesce(v_sub.pending_amount_ars,v_sub.amount_ars);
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
    status='active',starts_at=coalesce(starts_at,v_now),due_on=private.commercial_next_due_on(v_now),
    last_paid_at=v_now,updated_at=v_now where id=p_subscription_id;
  update public.app_announcements set active=true,status='active'
    where advertising_request_id=v_sub.advertising_request_id and expires_at>v_now;
  return v_payment_id;
end; $$;
