-- Approving a business also activates the plan it selected in the association form.
create or replace function private.admin_set_business_status(p_business_id uuid, p_status text)
returns void
language plpgsql
security definer
set search_path = pg_catalog
as $function$
declare
  v_business public.businesses%rowtype;
  v_application public.association_applications%rowtype;
  v_plan_code text;
  v_owner_email text;
begin
  if not private.is_admin() then
    raise exception 'not authorized' using errcode = '42501';
  end if;

  if p_status not in ('pending', 'approved', 'rejected', 'suspended') then
    raise exception 'invalid business status';
  end if;

  update public.businesses
  set status = p_status::public.business_status,
      reviewed_by = auth.uid(),
      reviewed_at = pg_catalog.now(),
      rejection_reason = case when p_status = 'rejected' then rejection_reason else null end,
      updated_at = pg_catalog.now()
  where id = p_business_id
  returning * into v_business;

  if not found then
    raise exception 'business not found';
  end if;

  if p_status <> 'approved' then
    return;
  end if;

  -- Link a matching web association request when it has the same owner email and business name.
  select u.email into v_owner_email from auth.users u where u.id = v_business.owner_id;
  select a.* into v_application
  from public.association_applications a
  where a.business_id = p_business_id
     or (
       a.business_id is null
       and lower(btrim(a.business_name)) = lower(btrim(v_business.name))
       and lower(btrim(a.contact_email)) = lower(btrim(coalesce(v_business.email, v_owner_email, '')))
       and (
         (v_business.category = 'veterinary' and a.category = 'veterinaria')
         or (v_business.category = 'pet_shop' and a.category = 'pet_shop')
       )
     )
  order by a.created_at desc
  limit 1
  for update;

  if v_application.id is not null then
    update public.association_applications
      set business_id = p_business_id
      where id = v_application.id and business_id is null;
    v_plan_code := v_application.plan_code;
  end if;

  -- Direct registrations without a linked web request start on the free Presencia plan.
  if v_plan_code is null then
    v_plan_code := case v_business.category
      when 'veterinary' then 'vet_presencia'
      when 'pet_shop' then 'petshop_presencia'
      when 'service' then 'service_presencia'
      when 'services' then 'service_presencia'
      else null
    end;
  end if;

  -- Never reset an existing paid period or unblock an overdue subscription on re-approval.
  if v_plan_code is not null and not exists (
    select 1 from public.commercial_subscriptions s where s.business_id = p_business_id
  ) then
    perform private.admin_activate_business_plan(p_business_id, v_plan_code);
  end if;
end;
$function$;
