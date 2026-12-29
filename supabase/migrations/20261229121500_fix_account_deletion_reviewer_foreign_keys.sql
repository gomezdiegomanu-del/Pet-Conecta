alter table public.adoption_verified_publishers
  alter column verified_by drop not null;

create or replace function private.delete_my_account()
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_id uuid := auth.uid();
begin
  if v_id is null then
    raise exception 'not authorized';
  end if;

  if exists (
    select 1
    from public.admin_users
    where user_id = v_id
  ) then
    raise exception 'admin_account';
  end if;

  -- Preserve moderation and verification records without retaining
  -- a foreign-key reference to the account being deleted.
  update public.adoption_verification_requests
  set reviewed_by = null
  where reviewed_by = v_id;

  update public.adoption_verified_publishers
  set verified_by = null
  where verified_by = v_id;

  update public.businesses
  set reviewed_by = null
  where reviewed_by = v_id;

  delete from public.business_documents
  where uploaded_by = v_id;

  delete from auth.users
  where id = v_id;
end;
$function$;
