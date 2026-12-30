create unique index if not exists app_announcements_advertising_request_unique
  on public.app_announcements (advertising_request_id)
  where advertising_request_id is not null;

create or replace function private.guard_linked_ad_campaign_activation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_status text;
  v_due_on date;
  v_honorary boolean;
begin
  if new.advertising_request_id is null
     or (new.active = false and new.status <> 'active') then
    return new;
  end if;
  select status, due_on, honorary_medal
    into v_status, v_due_on, v_honorary
  from public.commercial_subscriptions
  where advertising_request_id = new.advertising_request_id;
  if coalesce(v_status, '') not in ('active', 'honorary') then
    raise exception 'La campaña no puede activarse: el plan del auspiciante no está pago ni tiene medalla honorífica.';
  end if;
  if tg_op = 'UPDATE' and new.active = true then
    if old.active = false or old.expires_at <= now() then
      new.starts_at := now();
    end if;
    if coalesce(v_honorary, false) or v_status = 'honorary' then
      new.expires_at := 'infinity'::timestamptz;
    elsif v_due_on is not null then
      new.expires_at := ((v_due_on + 1)::timestamp
        at time zone 'America/Argentina/Buenos_Aires');
    else
      raise exception 'La suscripción del auspiciante no tiene vencimiento configurado.';
    end if;
  end if;
  return new;
end;
$function$;

create or replace function public.enforce_announcement_activation()
returns trigger
language plpgsql
set search_path = ''
as $function$
declare
  configured_rate bigint;
  advertiser_amount bigint;
  advertiser_subscription_status text;
begin
  if new.display_seconds is null or new.display_seconds < 10
     or new.display_seconds > 120 or new.display_seconds % 10 <> 0 then
    raise exception 'La duración debe ser de 10 a 120 segundos, en bloques de 10.';
  end if;
  if new.advertising_request_id is not null then
    select amount_ars, status into advertiser_amount, advertiser_subscription_status
    from public.commercial_subscriptions
    where advertising_request_id = new.advertising_request_id;
    if new.status = 'active' then
      if coalesce(advertiser_subscription_status, '') not in ('active', 'honorary') then
        raise exception 'La campaña no puede publicarse sin pago confirmado o Medalla Honorífica.';
      end if;
      if char_length(coalesce(new.title, '')) < 3
         or char_length(coalesce(new.title, '')) > 80
         or coalesce(new.advertiser_name, '') = ''
         or (coalesce(new.image_url, '') = '' and coalesce(new.body, '') = '') then
        raise exception 'El anuncio necesita título, anunciante y contenido.';
      end if;
      if new.starts_at is null or new.expires_at is null
         or new.expires_at <= new.starts_at then
        raise exception 'Configurá fechas válidas para la campaña.';
      end if;
      if advertiser_amount is null then
        raise exception 'La suscripción del auspiciante no tiene importe configurado.';
      end if;
      new.active := true;
      new.price_per_10_seconds_ars := null;
      new.price_ars := advertiser_amount;
    else
      new.active := false;
    end if;
    return new;
  end if;
  if new.status = 'active' then
    select price_per_10_seconds_ars into configured_rate
    from public.announcement_pricing where id = 1;
    if configured_rate is null or configured_rate <= 0 then
      raise exception 'Configurá primero una tarifa mayor que cero por cada 10 segundos.';
    end if;
    if coalesce(new.title, '') = '' or coalesce(new.advertiser_name, '') = ''
       or (coalesce(new.image_url, '') = '' and coalesce(new.body, '') = '') then
      raise exception 'El anuncio necesita título, anunciante y contenido.';
    end if;
    if new.starts_at is null or new.expires_at is null or new.expires_at <= new.starts_at then
      raise exception 'Configurá fechas válidas para la campaña.';
    end if;
    new.active := true;
    new.price_per_10_seconds_ars := configured_rate;
    new.price_ars := ceil(new.display_seconds::numeric / 10)::bigint * configured_rate;
  else
    new.active := false;
  end if;
  return new;
end;
$function$;
