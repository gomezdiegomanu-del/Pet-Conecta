-- Beneficios de planes comerciales: promociones y métricas de ficha.
alter table public.business_promotions
  add column if not exists description text not null default '',
  add column if not exists image_url text;

create index if not exists business_promotions_business_active_idx
  on public.business_promotions(business_id,status,ends_at);

drop policy if exists business_promotions_public_active_read on public.business_promotions;
create policy business_promotions_public_active_read on public.business_promotions
for select to anon,authenticated using (
  status='active' and starts_at<=now() and ends_at>now()
  and exists(select 1 from public.businesses b where b.id=business_promotions.business_id and b.status='approved')
);

create table if not exists public.business_analytics_events (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  event_type text not null check (event_type in ('impression','whatsapp_click','website_click','phone_click','directions')),
  actor_id uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  metadata jsonb not null default '{}'::jsonb
);
create index if not exists business_analytics_business_date_idx
  on public.business_analytics_events(business_id,created_at desc,event_type);
alter table public.business_analytics_events enable row level security;
revoke all on public.business_analytics_events from anon,authenticated;

create or replace function private.save_business_promotion(
  p_business_id uuid,p_title text,p_description text default '',
  p_image_url text default null,p_starts_at timestamptz default now(),
  p_ends_at timestamptz default null,p_active boolean default true,
  p_promotion_id uuid default null
)
returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_business public.businesses%rowtype;
  v_sub public.commercial_subscriptions%rowtype;
  v_plan_business_id uuid;
  v_limit integer;
  v_count integer;
  v_id uuid;
  v_status text;
  v_today date:=(now() at time zone 'America/Argentina/Cordoba')::date;
begin
  select * into v_business from public.businesses where id=p_business_id;
  if not found then raise exception 'business not found'; end if;
  if v_business.owner_id<>auth.uid() and not private.is_admin() then raise exception 'not authorized' using errcode='42501'; end if;
  v_plan_business_id:=coalesce(v_business.parent_business_id,v_business.id);
  select * into v_sub from public.commercial_subscriptions where business_id=v_plan_business_id;
  if not found or v_sub.status<>'active' then raise exception 'El plan comercial está bloqueado o no está activo.'; end if;
  if v_sub.amount_ars>0 and v_sub.due_on<v_today then raise exception 'El plan venció. Registrá el pago para volver a publicar promociones.'; end if;
  v_limit:=case when v_sub.plan_code like '%_premium' or v_sub.plan_code like '%_multisucursal' then 10
    when v_sub.plan_code like '%_destacado' then 5 else 0 end;
  if v_limit=0 then raise exception 'El plan actual no incluye promociones.'; end if;
  if p_ends_at is null or p_ends_at<=coalesce(p_starts_at,now()) then raise exception 'La fecha de vencimiento debe ser posterior al inicio.'; end if;
  if p_active then
    select count(*) into v_count from public.business_promotions
    where business_id in (select id from public.businesses where id=v_plan_business_id or parent_business_id=v_plan_business_id)
      and status in ('active','scheduled','awaiting_payment') and ends_at>now()
      and (p_promotion_id is null or id<>p_promotion_id);
    if v_count>=v_limit then raise exception 'El plan permite hasta % promociones activas o programadas entre todas las sucursales.',v_limit; end if;
  end if;
  v_status:=case when not p_active then 'draft' when coalesce(p_starts_at,now())>now() then 'scheduled' else 'active' end;
  if p_promotion_id is null then
    insert into public.business_promotions
      (business_id,requested_by,promotion_type,status,title,description,image_url,starts_at,ends_at,price_ars)
    values(p_business_id,v_business.owner_id,'campaign',v_status,btrim(p_title),coalesce(p_description,''),p_image_url,
      coalesce(p_starts_at,now()),p_ends_at,0)
    returning id into v_id;
  else
    update public.business_promotions set title=btrim(p_title),description=coalesce(p_description,''),
      image_url=p_image_url,starts_at=coalesce(p_starts_at,now()),ends_at=p_ends_at,status=v_status,updated_at=now()
    where id=p_promotion_id and business_id=p_business_id returning id into v_id;
    if v_id is null then raise exception 'promotion not found'; end if;
  end if;
  return v_id;
end; $$;

create or replace function private.delete_business_promotion(p_promotion_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  delete from public.business_promotions p using public.businesses b
  where p.id=p_promotion_id and b.id=p.business_id
    and (b.owner_id=auth.uid() or private.is_admin());
  if not found then raise exception 'promotion not found or not authorized'; end if;
end; $$;

create or replace function private.record_business_analytics_events(p_business_ids uuid[],p_event_type text)
returns integer language plpgsql security definer set search_path = '' as $$
declare v_count integer;
begin
  if auth.uid() is null then raise exception 'authentication required' using errcode='42501'; end if;
  if p_event_type not in ('impression','whatsapp_click','website_click','phone_click','directions') then raise exception 'invalid analytics event'; end if;
  insert into public.business_analytics_events(business_id,event_type,actor_id)
  select b.id,p_event_type,auth.uid() from public.businesses b
  where b.id=any(coalesce(p_business_ids,'{}'::uuid[])) and b.status='approved' and b.owner_id<>auth.uid();
  get diagnostics v_count=row_count;
  return v_count;
end; $$;

create or replace function private.business_analytics_summary(p_business_id uuid)
returns table(event_type text,total bigint)
language plpgsql security definer set search_path = '' as $$
begin
  if not exists(select 1 from public.businesses b where b.id=p_business_id and (b.owner_id=auth.uid() or private.is_admin())) then
    raise exception 'not authorized' using errcode='42501';
  end if;
  return query select e.event_type,count(*)::bigint from public.business_analytics_events e
    where e.business_id=p_business_id and e.created_at>=now()-interval '30 days'
    group by e.event_type order by e.event_type;
end; $$;

create or replace function public.save_business_promotion(
  p_business_id uuid,p_title text,p_description text default '',
  p_image_url text default null,p_starts_at timestamptz default now(),
  p_ends_at timestamptz default null,p_active boolean default true,
  p_promotion_id uuid default null
)
returns uuid language sql security definer set search_path = ''
as $$ select private.save_business_promotion(p_business_id,p_title,p_description,p_image_url,p_starts_at,p_ends_at,p_active,p_promotion_id); $$;
create or replace function public.delete_business_promotion(p_promotion_id uuid)
returns void language sql security definer set search_path = ''
as $$ select private.delete_business_promotion(p_promotion_id); $$;
create or replace function public.record_business_analytics_events(p_business_ids uuid[],p_event_type text)
returns integer language sql security definer set search_path = ''
as $$ select private.record_business_analytics_events(p_business_ids,p_event_type); $$;
create or replace function public.business_analytics_summary(p_business_id uuid)
returns table(event_type text,total bigint) language sql security definer set search_path = ''
as $$ select * from private.business_analytics_summary(p_business_id); $$;

create or replace function public.public_business_plan_status(p_business_ids uuid[])
returns table(business_id uuid,plan_code text,status text,amount_ars bigint)
language sql stable security definer set search_path = ''
as $$
  select b.id,s.plan_code,s.status,s.amount_ars
  from public.businesses b
  join public.commercial_subscriptions s on s.business_id=coalesce(b.parent_business_id,b.id)
  where b.id=any(coalesce(p_business_ids,'{}'::uuid[]))
    and s.status='active' and s.amount_ars>0;
$$;

revoke all on function public.save_business_promotion(uuid,text,text,text,timestamptz,timestamptz,boolean,uuid) from public,anon;
revoke all on function public.delete_business_promotion(uuid) from public,anon;
revoke all on function public.record_business_analytics_events(uuid[],text) from public,anon;
revoke all on function public.business_analytics_summary(uuid) from public,anon;
revoke all on function public.public_business_plan_status(uuid[]) from public;
grant execute on function public.save_business_promotion(uuid,text,text,text,timestamptz,timestamptz,boolean,uuid) to authenticated;
grant execute on function public.delete_business_promotion(uuid) to authenticated;
grant execute on function public.record_business_analytics_events(uuid[],text) to authenticated;
grant execute on function public.business_analytics_summary(uuid) to authenticated;
grant execute on function public.public_business_plan_status(uuid[]) to anon,authenticated;
