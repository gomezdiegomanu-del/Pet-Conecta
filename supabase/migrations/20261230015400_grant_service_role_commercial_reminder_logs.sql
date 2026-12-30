-- The reminder Edge Function uses the service role to update delivery attempts.
grant select, insert, update on public.commercial_reminder_logs to service_role;
