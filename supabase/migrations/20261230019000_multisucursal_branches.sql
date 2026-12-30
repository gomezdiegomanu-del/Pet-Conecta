-- Plan Multisucursal: una casa central puede administrar hasta tres sucursales.
alter table public.businesses
  add column if not exists parent_business_id uuid references public.businesses(id) on delete cascade;
create index if not exists businesses_parent_business_id_idx
  on public.businesses(parent_business_id) where parent_business_id is not null;

create or replace function private.create_business_branch(
  p_parent_business_id uuid,p_branch_name text,p_address text default null,
  p_locality text default null,p_city text default null,p_province text default null,
  p_phone text default null,p_whatsapp text default null,p_email text default null,
  p_website text default null
)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_parent public.businesses%rowtype;
  v_sub public.commercial_subscriptions%rowtype;
  v_count integer;
  v_id uuid;
  v_today date:=(now() at time zone 'America/Argentina/Cordoba')::date;
begin
  select * into v_parent from public.businesses where id=p_parent_business_id;
  if not found or v_parent.owner_id<>auth.uid() or v_parent.parent_business_id is not null then
    raise exception 'No tenés permiso para administrar esta casa central.' using errcode='42501';
  end if;
  select * into v_sub from public.commercial_subscriptions where business_id=p_parent_business_id;
  if not found or v_sub.status<>'active' or v_sub.plan_code not like '%_multisucursal'
     or (v_sub.due_on is not null and v_sub.due_on<v_today) then
    raise exception 'La gestión de sucursales requiere un plan Multisucursal activo y al día.';
  end if;
  select count(*) into v_count from public.businesses
    where parent_business_id=p_parent_business_id and status<>'rejected';
  if v_count>=3 then raise exception 'El plan permite hasta 3 sucursales adicionales.'; end if;
  if char_length(btrim(coalesce(p_branch_name,'')))<3 then raise exception 'Ingresá el nombre de la sucursal.'; end if;
  insert into public.businesses
    (owner_id,name,category,address,locality,city,province,phone,whatsapp,email,website,status,parent_business_id)
  values
    (v_parent.owner_id,btrim(p_branch_name),v_parent.category,p_address,p_locality,
     coalesce(p_city,v_parent.city),coalesce(p_province,v_parent.province),
     p_phone,p_whatsapp,p_email,p_website,'pending',p_parent_business_id)
  returning id into v_id;
  return v_id;
end; $$;

create or replace function public.create_business_branch(
  p_parent_business_id uuid,p_branch_name text,p_address text default null,
  p_locality text default null,p_city text default null,p_province text default null,
  p_phone text default null,p_whatsapp text default null,p_email text default null,
  p_website text default null
)
returns uuid language sql security definer set search_path = ''
as $$ select private.create_business_branch(p_parent_business_id,p_branch_name,p_address,p_locality,p_city,p_province,p_phone,p_whatsapp,p_email,p_website); $$;
revoke all on function public.create_business_branch(uuid,text,text,text,text,text,text,text,text,text) from public,anon;
grant execute on function public.create_business_branch(uuid,text,text,text,text,text,text,text,text,text) to authenticated;

create or replace function private.request_business_plan_change(p_business_id uuid,p_plan_code text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_business public.businesses%rowtype;
  v_amount bigint;
  v_id uuid;
  v_now timestamptz:=now();
begin
  select * into v_business from public.businesses where id=p_business_id;
  if not found or v_business.owner_id<>auth.uid() or v_business.parent_business_id is not null then
    raise exception 'not authorized' using errcode='42501';
  end if;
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
    do update set plan_code=excluded.plan_code,amount_ars=0,status='active',pending_plan_code=null,pending_amount_ars=null,
      starts_at=v_now,due_on=excluded.due_on,last_paid_at=v_now,updated_at=v_now
    returning id into v_id;
    update public.business_promotions set status='awaiting_payment',updated_at=v_now
      where business_id in (select id from public.businesses where id=p_business_id or parent_business_id=p_business_id)
        and status in ('active','scheduled');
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

create or replace function public.request_business_plan_change(p_business_id uuid,p_plan_code text)
returns uuid language sql security definer set search_path = ''
as $$ select private.request_business_plan_change(p_business_id,p_plan_code); $$;
revoke all on function public.request_business_plan_change(uuid,text) from public,anon;
grant execute on function public.request_business_plan_change(uuid,text) to authenticated;
