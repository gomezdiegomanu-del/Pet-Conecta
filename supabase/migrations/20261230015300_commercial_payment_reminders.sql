-- Recordatorios automáticos de cuotas comerciales por correo electrónico.
create extension if not exists pg_net with schema extensions;

create table if not exists public.commercial_reminder_logs (
  id uuid primary key default gen_random_uuid(),
  subscription_id uuid not null references public.commercial_subscriptions(id) on delete cascade,
  reminder_type text not null check (reminder_type in ('three_days_before','due_today','blocked')),
  due_on date not null,
  recipient_email text not null,
  status text not null default 'sending' check (status in ('sending','sent','failed')),
  attempts integer not null default 1,
  provider_message_id text,
  last_error text,
  created_at timestamptz not null default now(),
  sent_at timestamptz,
  updated_at timestamptz not null default now(),
  unique(subscription_id,reminder_type,due_on)
);
alter table public.commercial_reminder_logs enable row level security;
revoke all on public.commercial_reminder_logs from anon,authenticated;

create or replace function public.claim_commercial_reminder(
  p_subscription_id uuid,p_reminder_type text,p_due_on date,p_recipient_email text
)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if coalesce(current_setting('request.jwt.claim.role',true),'') <> 'service_role'
     and coalesce((nullif(current_setting('request.jwt.claims',true),'')::jsonb)->>'role','') <> 'service_role' then
    raise exception 'service role required' using errcode='42501';
  end if;
  insert into public.commercial_reminder_logs(subscription_id,reminder_type,due_on,recipient_email,status,attempts)
  values(p_subscription_id,p_reminder_type,p_due_on,p_recipient_email,'sending',1)
  on conflict(subscription_id,reminder_type,due_on) do update
    set recipient_email=excluded.recipient_email,status='sending',
        attempts=public.commercial_reminder_logs.attempts+1,last_error=null,updated_at=now()
    where public.commercial_reminder_logs.status='failed'
  returning id into v_id;
  return v_id;
end; $$;
revoke all on function public.claim_commercial_reminder(uuid,text,date,text) from public,anon,authenticated;
grant execute on function public.claim_commercial_reminder(uuid,text,date,text) to service_role;

create or replace function public.get_commercial_reminder_cron_secret()
returns text language plpgsql security definer set search_path = '' as $$
declare v_secret text;
begin
  if coalesce(current_setting('request.jwt.claim.role',true),'') <> 'service_role'
     and coalesce((nullif(current_setting('request.jwt.claims',true),'')::jsonb)->>'role','') <> 'service_role' then
    raise exception 'service role required' using errcode='42501';
  end if;
  select decrypted_secret into v_secret from vault.decrypted_secrets
    where name='pet_conecta_reminder_cron_secret' limit 1;
  return v_secret;
end; $$;
revoke all on function public.get_commercial_reminder_cron_secret() from public,anon,authenticated;
grant execute on function public.get_commercial_reminder_cron_secret() to service_role;

-- The cron shared secret is generated inside Postgres and kept only in Vault.
select vault.create_secret(encode(gen_random_bytes(32),'hex'),'pet_conecta_reminder_cron_secret','Authenticates the scheduled PET CONECTA commercial reminder function');
select vault.create_secret('sb_publishable_HuHjkQ37yRQ0xiiCxTXTPw_8yldDZBE','pet_conecta_reminder_publishable_key','Public API key used by pg_net to invoke the reminder Edge Function');

-- Daily at 09:00 Argentina (12:00 UTC). The expiry job runs earlier at 00:15 Argentina.
select cron.schedule(
  'pet-conecta-commercial-payment-reminders',
  '0 12 * * *',
  $job$
  select net.http_post(
    url:='https://uzpzzetvfxxeodvxjxaj.supabase.co/functions/v1/commercial-payment-reminders',
    headers:=jsonb_build_object(
      'Content-Type','application/json',
      'apikey',(select decrypted_secret from vault.decrypted_secrets where name='pet_conecta_reminder_publishable_key'),
      'x-cron-secret',(select decrypted_secret from vault.decrypted_secrets where name='pet_conecta_reminder_cron_secret')
    ),
    body:='{}'::jsonb,
    timeout_milliseconds:=15000
  );
  $job$
);

-- is_admin is only an authorization helper; anonymous users must not call it.
revoke execute on function public.is_admin() from anon;
