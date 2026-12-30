-- Suscripciones comerciales, pagos, vencimientos y medalla honorifica PET CONECTA.
-- Periodo mensual: hasta el dia 10 inclusive, hora Argentina.
create extension if not exists pg_cron;

alter table public.advertising_requests
  add column if not exists honorary_medal boolean not null default false,
  add column if not exists honorary_medal_awarded_at timestamptz,
  add column if not exists honorary_medal_awarded_by uuid references auth.users(id);

alter table public.app_announcements
  add column if not exists advertising_request_id uuid references public.advertising_requests(id) on delete set null;

create table if not exists public.commercial_subscriptions (
  id uuid primary key default gen_random_uuid(),
  business_id uuid references public.businesses(id) on delete cascade,
  advertising_request_id uuid references public.advertising_requests(id) on delete cascade,
  plan_code text not null,
  amount_ars bigint not null default 0 check (amount_ars >= 0),
  status text not null default 'pending_payment'
    check (status in ('pending_payment','active','blocked','honorary','cancelled')),
  starts_at timestamptz,
  due_on date,
  last_paid_at timestamptz,
  pending_plan_code text,
  pending_amount_ars bigint check (pending_amount_ars is null or pending_amount_ars >= 0),
  honorary_medal boolean not null default false,
  honorary_medal_label text,
  honorary_medal_awarded_at timestamptz,
  honorary_medal_awarded_by uuid references auth.users(id),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint commercial_subscription_one_subject check (
    (business_id is not null and advertising_request_id is null)
    or (business_id is null and advertising_request_id is not null)
  )
);
create unique index if not exists commercial_subscriptions_business_uidx
  on public.commercial_subscriptions(business_id) where business_id is not null;
create unique index if not exists commercial_subscriptions_advertiser_uidx
  on public.commercial_subscriptions(advertising_request_id) where advertising_request_id is not null;
create index if not exists commercial_subscriptions_due_idx
  on public.commercial_subscriptions(status, due_on);

create table if not exists public.commercial_payments (
  id uuid primary key default gen_random_uuid(),
  subscription_id uuid not null references public.commercial_subscriptions(id) on delete restrict,
  amount_ars bigint not null check (amount_ars > 0),
  provider text not null default 'manual' check (provider in ('manual','mercado_pago')),
  provider_payment_id text,
  status text not null default 'approved' check (status in ('pending','approved','rejected','refunded')),
  paid_at timestamptz,
  recorded_by uuid references auth.users(id),
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  unique(provider, provider_payment_id)
);
create index if not exists commercial_payments_subscription_idx
  on public.commercial_payments(subscription_id, paid_at desc);

alter table public.commercial_subscriptions enable row level security;
alter table public.commercial_payments enable row level security;
drop policy if exists commercial_subscriptions_admin_read on public.commercial_subscriptions;
create policy commercial_subscriptions_admin_read on public.commercial_subscriptions
  for select to authenticated using (private.is_admin());
drop policy if exists commercial_subscriptions_owner_read on public.commercial_subscriptions;
create policy commercial_subscriptions_owner_read on public.commercial_subscriptions
  for select to authenticated using (
    business_id is not null and exists (
      select 1 from public.businesses b
      where b.id = commercial_subscriptions.business_id and b.owner_id = (select auth.uid())
    )
  );
drop policy if exists commercial_payments_admin_read on public.commercial_payments;
create policy commercial_payments_admin_read on public.commercial_payments
  for select to authenticated using (private.is_admin());
revoke all on public.commercial_subscriptions from anon, authenticated;
revoke all on public.commercial_payments from anon, authenticated;
grant select on public.commercial_subscriptions, public.commercial_payments to authenticated;

create or replace function private.commercial_next_due_on(p_from timestamptz)
returns date language plpgsql immutable set search_path = '' as $$
declare
  v_day date := (p_from at time zone 'America/Argentina/Cordoba')::date;
  v_due date;
begin
  v_due := make_date(extract(year from v_day)::int, extract(month from v_day)::int, 10);
  if v_due <= v_day then v_due := (v_due + interval '1 month')::date; end if;
  return v_due;
end; $$;

create or replace function private.admin_activate_business_plan(p_business_id uuid, p_plan_code text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_amount bigint;
  v_id uuid;
  v_now timestamptz := now();
begin
  if not private.is_admin() then raise exception 'not authorized' using errcode = '42501'; end if;
  if not exists (select 1 from public.businesses where id = p_business_id and status = 'approved') then
    raise exception 'business must be approved first';
  end if;
  v_amount := case p_plan_code
    when 'vet_presencia' then 0 when 'petshop_presencia' then 0 when 'service_presencia' then 0
    when 'vet_destacado' then 9900 when 'petshop_destacado' then 9900 when 'service_destacado' then 9900
    when 'vet_premium' then 19900 when 'petshop_premium' then 19900 when 'service_premium' then 19900
    when 'vet_multisucursal' then 34900 when 'petshop_multisucursal' then 34900 else null end;
  if v_amount is null then raise exception 'invalid plan code'; end if;
  insert into public.commercial_subscriptions
    (business_id,plan_code,amount_ars,status,starts_at,due_on,last_paid_at,created_by)
  values (p_business_id,p_plan_code,v_amount,'active',v_now,private.commercial_next_due_on(v_now),
    case when v_amount=0 then v_now else null end,auth.uid())
  on conflict (business_id) where business_id is not null
  do update set plan_code=excluded.plan_code,amount_ars=excluded.amount_ars,status='active',
    starts_at=v_now,due_on=excluded.due_on,
    last_paid_at=case when excluded.amount_ars=0 then v_now else public.commercial_subscriptions.last_paid_at end,
    pending_plan_code=null,pending_amount_ars=null,updated_at=v_now
  returning id into v_id;
  return v_id;
end; $$;

create or replace function private.admin_approve_advertising_request(p_request_id uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_req public.advertising_requests%rowtype;
  v_id uuid;
  v_code text;
  v_amount bigint;
  v_now timestamptz := now();
begin
  if not private.is_admin() then raise exception 'not authorized' using errcode = '42501'; end if;
  select * into v_req from public.advertising_requests where id=p_request_id for update;
  if not found then raise exception 'advertising request not found'; end if;
  v_code := 'ad_' || v_req.package_type;
  v_amount := case v_req.package_type when 'local' then 49000 when 'regional' then 99000 when 'national' then 199000 else null end;
  if v_amount is null then raise exception 'invalid advertiser package'; end if;
  update public.advertising_requests set status='approved' where id=p_request_id;
  insert into public.commercial_subscriptions
    (advertising_request_id,plan_code,amount_ars,status,starts_at,due_on,last_paid_at,
     honorary_medal,honorary_medal_label,honorary_medal_awarded_at,honorary_medal_awarded_by,created_by)
  values (p_request_id,v_code,v_amount,
    case when v_req.honorary_medal then 'honorary' else 'pending_payment' end,
    case when v_req.honorary_medal then v_now else null end,
    case when v_req.honorary_medal then private.commercial_next_due_on(v_now) else null end,
    case when v_req.honorary_medal then v_now else null end,
    v_req.honorary_medal,
    case when v_req.honorary_medal then 'Medalla Honorífica PET CONECTA' else null end,
    v_req.honorary_medal_awarded_at,v_req.honorary_medal_awarded_by,auth.uid())
  on conflict (advertising_request_id) where advertising_request_id is not null
  do update set plan_code=excluded.plan_code,amount_ars=excluded.amount_ars,
    status=case when public.commercial_subscriptions.honorary_medal then 'honorary' else 'pending_payment' end,
    starts_at=case when public.commercial_subscriptions.honorary_medal then v_now else null end,
    due_on=case when public.commercial_subscriptions.honorary_medal then private.commercial_next_due_on(v_now) else null end,
    updated_at=v_now
  returning id into v_id;
  return v_id;
end; $$;

create or replace function private.admin_set_advertiser_honorary_medal(p_request_id uuid,p_awarded boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_now timestamptz := now();
  v_sub public.commercial_subscriptions%rowtype;
begin
  if not private.is_admin() then raise exception 'not authorized' using errcode = '42501'; end if;
  update public.advertising_requests set honorary_medal=p_awarded,
    honorary_medal_awarded_at=case when p_awarded then v_now else null end,
    honorary_medal_awarded_by=case when p_awarded then auth.uid() else null end
    where id=p_request_id;
  if not found then raise exception 'advertising request not found'; end if;
  select * into v_sub from public.commercial_subscriptions where advertising_request_id=p_request_id for update;
  if not found then
    perform private.admin_approve_advertising_request(p_request_id);
    select * into v_sub from public.commercial_subscriptions where advertising_request_id=p_request_id;
  end if;
  update public.commercial_subscriptions set
    honorary_medal=p_awarded,
    honorary_medal_label=case when p_awarded then 'Medalla Honorífica PET CONECTA' else null end,
    honorary_medal_awarded_at=case when p_awarded then v_now else null end,
    honorary_medal_awarded_by=case when p_awarded then auth.uid() else null end,
    status=case when p_awarded then 'honorary'
      when due_on is not null and due_on >= (v_now at time zone 'America/Argentina/Cordoba')::date and last_paid_at is not null then 'active'
      else 'blocked' end,
    starts_at=case when p_awarded then coalesce(starts_at,v_now) else starts_at end,
    due_on=case when p_awarded then private.commercial_next_due_on(v_now) else due_on end,
    updated_at=v_now
  where id=v_sub.id;
  update public.app_announcements a set
    active=(s.status in ('active','honorary')) and a.expires_at>v_now,
    status=case when s.status in ('active','honorary') and a.expires_at>v_now then 'active' else 'blocked' end
  from public.commercial_subscriptions s
  where s.id=v_sub.id and a.advertising_request_id=p_request_id;
end; $$;

create or replace function private.admin_record_commercial_payment(
  p_subscription_id uuid,p_amount_ars bigint,p_provider text default 'manual',
  p_provider_payment_id text default null,p_metadata jsonb default '{}'::jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_sub public.commercial_subscriptions%rowtype;
  v_id uuid;
  v_now timestamptz := now();
  v_external_id text;
begin
  if not private.is_admin() then raise exception 'not authorized' using errcode = '42501'; end if;
  if p_amount_ars<=0 then raise exception 'payment amount must be positive'; end if;
  if p_provider not in ('manual','mercado_pago') then raise exception 'unsupported payment provider'; end if;
  select * into v_sub from public.commercial_subscriptions where id=p_subscription_id for update;
  if not found then raise exception 'subscription not found'; end if;
  if v_sub.honorary_medal then raise exception 'honorary subscriptions do not require payment'; end if;
  if p_amount_ars<coalesce(v_sub.pending_amount_ars,v_sub.amount_ars) then raise exception 'payment amount is below the selected plan amount'; end if;
  v_external_id:=coalesce(p_provider_payment_id,case when p_provider='manual' then 'manual-'||gen_random_uuid()::text else null end);
  insert into public.commercial_payments(subscription_id,amount_ars,provider,provider_payment_id,status,paid_at,recorded_by,metadata)
  values(p_subscription_id,p_amount_ars,p_provider,v_external_id,'approved',v_now,auth.uid(),coalesce(p_metadata,'{}'::jsonb))
  on conflict(provider,provider_payment_id) do nothing returning id into v_id;
  if v_id is null then
    select id into v_id from public.commercial_payments where provider=p_provider and provider_payment_id=v_external_id;
    return v_id;
  end if;
  update public.commercial_subscriptions set
    plan_code=coalesce(pending_plan_code,plan_code),
    amount_ars=coalesce(pending_amount_ars,amount_ars),
    pending_plan_code=null,pending_amount_ars=null,status='active',
    starts_at=coalesce(starts_at,v_now),due_on=private.commercial_next_due_on(v_now),
    last_paid_at=v_now,updated_at=v_now
  where id=p_subscription_id;
  update public.app_announcements set active=true,status='active'
    where advertising_request_id=v_sub.advertising_request_id and expires_at>v_now;
  return v_id;
end; $$;

create or replace function private.request_business_plan_change(p_business_id uuid,p_plan_code text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_business public.businesses%rowtype;
  v_amount bigint;
  v_id uuid;
  v_now timestamptz:=now();
begin
  select * into v_business from public.businesses where id=p_business_id;
  if not found or v_business.owner_id<>auth.uid() then raise exception 'not authorized' using errcode='42501'; end if;
  v_amount:=case p_plan_code
    when 'vet_presencia' then 0 when 'petshop_presencia' then 0 when 'service_presencia' then 0
    when 'vet_destacado' then 9900 when 'petshop_destacado' then 9900 when 'service_destacado' then 9900
    when 'vet_premium' then 19900 when 'petshop_premium' then 19900 when 'service_premium' then 19900
    when 'vet_multisucursal' then 34900 when 'petshop_multisucursal' then 34900 else null end;
  if v_amount is null then raise exception 'invalid plan code'; end if;
  if v_amount=0 then
    insert into public.commercial_subscriptions(business_id,plan_code,amount_ars,status,starts_at,due_on,last_paid_at,created_by)
    values(p_business_id,p_plan_code,0,'active',v_now,private.commercial_next_due_on(v_now),v_now,auth.uid())
    on conflict(business_id) where business_id is not null
    do update set plan_code=excluded.plan_code,amount_ars=0,status='active',
      pending_plan_code=null,pending_amount_ars=null,starts_at=v_now,due_on=excluded.due_on,last_paid_at=v_now,updated_at=v_now
    returning id into v_id;
  else
    insert into public.commercial_subscriptions(business_id,plan_code,amount_ars,status,pending_plan_code,pending_amount_ars,created_by)
    values(p_business_id,p_plan_code,v_amount,'pending_payment',p_plan_code,v_amount,auth.uid())
    on conflict(business_id) where business_id is not null
    do update set pending_plan_code=excluded.pending_plan_code,pending_amount_ars=excluded.pending_amount_ars,
      status=case when public.commercial_subscriptions.status='active' then 'active' else 'blocked' end,updated_at=v_now
    returning id into v_id;
  end if;
  return v_id;
end; $$;

create or replace function private.expire_commercial_subscriptions()
returns integer language plpgsql security definer set search_path = '' as $$
declare
  v_count integer;
  v_today date:=(now() at time zone 'America/Argentina/Cordoba')::date;
begin
  update public.commercial_subscriptions set status='blocked',updated_at=now()
    where status='active' and honorary_medal=false and amount_ars>0 and due_on is not null and due_on<v_today;
  get diagnostics v_count=row_count;
  update public.app_announcements a set active=false,status='blocked'
    from public.commercial_subscriptions s
    where s.advertising_request_id=a.advertising_request_id and s.status='blocked'
      and s.honorary_medal=false and a.status='active';
  return v_count;
end; $$;

create or replace function private.guard_linked_ad_campaign_activation()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_status text;
  v_duration integer;
  v_unit text;
begin
  if new.advertising_request_id is null or (new.active=false and new.status<>'active') then return new; end if;
  select status into v_status from public.commercial_subscriptions
    where advertising_request_id=new.advertising_request_id;
  if v_status not in ('active','honorary') then
    raise exception 'La campaña no puede activarse: el plan del auspiciante no está pago ni tiene medalla honorífica.';
  end if;
  if tg_op='UPDATE' and new.active=true and old.active=false then
    v_duration:=greatest(coalesce(new.duration_value,7),1);
    v_unit:=coalesce(new.duration_unit,'days');
    new.starts_at:=now();
    new.expires_at:=case v_unit
      when 'hours' then now()+make_interval(hours=>v_duration)
      when 'weeks' then now()+make_interval(days=>v_duration*7)
      when 'months' then now()+make_interval(days=>v_duration*30)
      else now()+make_interval(days=>v_duration) end;
  end if;
  return new;
end; $$;
drop trigger if exists guard_linked_ad_campaign_activation on public.app_announcements;
create trigger guard_linked_ad_campaign_activation
before insert or update of active,status,advertising_request_id on public.app_announcements
for each row execute function private.guard_linked_ad_campaign_activation();

create or replace function public.admin_activate_business_plan(p_business_id uuid,p_plan_code text)
returns uuid language sql security definer set search_path = '' as $$ select private.admin_activate_business_plan(p_business_id,p_plan_code); $$;
create or replace function public.admin_approve_advertising_request(p_request_id uuid)
returns uuid language sql security definer set search_path = '' as $$ select private.admin_approve_advertising_request(p_request_id); $$;
create or replace function public.admin_set_advertiser_honorary_medal(p_request_id uuid,p_awarded boolean)
returns void language sql security definer set search_path = '' as $$ select private.admin_set_advertiser_honorary_medal(p_request_id,p_awarded); $$;
create or replace function public.admin_record_commercial_payment(p_subscription_id uuid,p_amount_ars bigint,p_provider text default 'manual',p_provider_payment_id text default null,p_metadata jsonb default '{}'::jsonb)
returns uuid language sql security definer set search_path = '' as $$ select private.admin_record_commercial_payment(p_subscription_id,p_amount_ars,p_provider,p_provider_payment_id,p_metadata); $$;
create or replace function public.request_business_plan_change(p_business_id uuid,p_plan_code text)
returns uuid language sql security definer set search_path = '' as $$ select private.request_business_plan_change(p_business_id,p_plan_code); $$;
create or replace function public.expire_commercial_subscriptions()
returns integer language sql security definer set search_path = '' as $$ select private.expire_commercial_subscriptions(); $$;

revoke all on function public.admin_activate_business_plan(uuid,text) from public,anon;
revoke all on function public.admin_approve_advertising_request(uuid) from public,anon;
revoke all on function public.admin_set_advertiser_honorary_medal(uuid,boolean) from public,anon;
revoke all on function public.admin_record_commercial_payment(uuid,bigint,text,text,jsonb) from public,anon;
revoke all on function public.request_business_plan_change(uuid,text) from public,anon;
revoke all on function public.expire_commercial_subscriptions() from public,anon,authenticated;
grant execute on function public.admin_activate_business_plan(uuid,text) to authenticated;
grant execute on function public.admin_approve_advertising_request(uuid) to authenticated;
grant execute on function public.admin_set_advertiser_honorary_medal(uuid,boolean) to authenticated;
grant execute on function public.admin_record_commercial_payment(uuid,bigint,text,text,jsonb) to authenticated;
grant execute on function public.request_business_plan_change(uuid,text) to authenticated;
grant execute on function public.expire_commercial_subscriptions() to service_role;

do $$
begin
  if not exists(select 1 from cron.job where jobname='pet-conecta-expire-commercial-subscriptions') then
    perform cron.schedule('pet-conecta-expire-commercial-subscriptions','15 3 * * *','select public.expire_commercial_subscriptions();');
  end if;
end; $$;
