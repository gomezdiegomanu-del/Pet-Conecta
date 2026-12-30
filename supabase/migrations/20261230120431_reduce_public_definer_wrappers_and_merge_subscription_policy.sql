alter function public.admin_activate_business_plan(uuid,text) security invoker;
alter function public.admin_approve_advertising_request(uuid) security invoker;
alter function public.admin_dashboard_counts() security invoker;
alter function public.admin_record_commercial_payment(uuid,bigint,text,text,jsonb) security invoker;
alter function public.admin_set_advertiser_honorary_medal(uuid,boolean) security invoker;
alter function public.admin_set_business_status(uuid,text) security invoker;
alter function public.block_content_owner(text,uuid) security invoker;
alter function public.business_analytics_summary(uuid) security invoker;
alter function public.create_business_branch(uuid,text,text,text,text,text,text,text,text,text) security invoker;
alter function public.delete_business_promotion(uuid) security invoker;
alter function public.delete_my_account() security invoker;
alter function public.is_admin() security invoker;
alter function public.is_super_admin() security invoker;
alter function public.record_business_analytics_events(uuid[],text) security invoker;
alter function public.request_business_plan_change(uuid,text) security invoker;
alter function public.save_business_promotion(uuid,text,text,text,timestamptz,timestamptz,boolean,uuid) security invoker;

drop policy if exists commercial_subscriptions_admin_read on public.commercial_subscriptions;
drop policy if exists commercial_subscriptions_owner_read on public.commercial_subscriptions;
create policy commercial_subscriptions_admin_or_owner_read
on public.commercial_subscriptions for select to authenticated
using (
  private.is_admin()
  or (business_id is not null and exists (
    select 1 from public.businesses b
    where b.id=commercial_subscriptions.business_id and b.owner_id=(select auth.uid())
  ))
);
