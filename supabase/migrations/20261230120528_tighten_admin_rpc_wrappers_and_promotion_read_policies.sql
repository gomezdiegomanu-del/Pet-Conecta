drop policy if exists "business owners read own promotions" on public.business_promotions;
drop policy if exists business_promotions_public_active_read on public.business_promotions;

create policy business_promotions_authenticated_read
on public.business_promotions for select to authenticated
using (
  (
    status='active' and starts_at<=now() and ends_at>now()
    and exists (select 1 from public.businesses b where b.id=business_promotions.business_id and b.status='approved')
  )
  or requested_by=(select auth.uid())
  or exists (select 1 from public.businesses b where b.id=business_promotions.business_id and b.owner_id=(select auth.uid()))
  or private.is_admin()
);

create policy business_promotions_anon_active_read
on public.business_promotions for select to anon
using (
  status='active' and starts_at<=now() and ends_at>now()
  and exists (select 1 from public.businesses b where b.id=business_promotions.business_id and b.status='approved')
);

create or replace function private.admin_add_admin_by_email(p_email text)
returns void language plpgsql security definer set search_path = '' as $$
declare target_id uuid;
begin
  if not private.is_super_admin() then raise exception 'Solo el administrador principal puede agregar administradores.'; end if;
  if lower(trim(coalesce(p_email,'')))='' or lower(trim(p_email))='dgmnlgmz@gmail.com' then raise exception 'Ingresá el correo de otro usuario registrado.'; end if;
  select u.id into target_id from auth.users u where lower(u.email)=lower(trim(p_email));
  if target_id is null then raise exception 'No existe una cuenta registrada con ese correo. El usuario debe crear su cuenta primero.'; end if;
  if not exists(select 1 from public.profiles p where p.id=target_id) then raise exception 'La cuenta todavía no tiene perfil en PET CONECTA.'; end if;
  insert into public.admin_users(user_id,role) values(target_id,'admin')
  on conflict(user_id) do update set role='admin' where public.admin_users.role<>'super_admin';
end;
$$;

create or replace function private.admin_remove_admin_by_email(p_email text)
returns void language plpgsql security definer set search_path = '' as $$
declare target_id uuid;
begin
  if not private.is_super_admin() then raise exception 'Solo el administrador principal puede eliminar administradores.'; end if;
  if lower(trim(coalesce(p_email,'')))='dgmnlgmz@gmail.com' then raise exception 'No se puede eliminar al administrador principal.'; end if;
  select u.id into target_id from auth.users u where lower(u.email)=lower(trim(p_email));
  if target_id is null then raise exception 'No se encontró ese usuario.'; end if;
  delete from public.admin_users where user_id=target_id and role='admin';
  if not found then raise exception 'El usuario no es un administrador operativo.'; end if;
end;
$$;

create or replace function private.admin_list_admins()
returns table(user_id uuid,email text,role text,created_at timestamptz)
language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_super_admin() then raise exception 'Solo el administrador principal puede administrar usuarios.'; end if;
  return query select a.user_id,u.email::text,a.role,a.created_at
    from public.admin_users a join auth.users u on u.id=a.user_id
    order by case when a.role='super_admin' then 0 else 1 end,a.created_at;
end;
$$;

revoke all on function private.admin_add_admin_by_email(text) from public,anon,authenticated;
revoke all on function private.admin_remove_admin_by_email(text) from public,anon,authenticated;
revoke all on function private.admin_list_admins() from public,anon,authenticated;
grant execute on function private.admin_add_admin_by_email(text) to authenticated;
grant execute on function private.admin_remove_admin_by_email(text) to authenticated;
grant execute on function private.admin_list_admins() to authenticated;

create or replace function public.admin_add_admin_by_email(p_email text)
returns void language sql security invoker set search_path = '' as $$ select private.admin_add_admin_by_email(p_email); $$;
create or replace function public.admin_remove_admin_by_email(p_email text)
returns void language sql security invoker set search_path = '' as $$ select private.admin_remove_admin_by_email(p_email); $$;
create or replace function public.admin_list_admins()
returns table(user_id uuid,email text,role text,created_at timestamptz)
language sql security invoker set search_path = '' as $$ select * from private.admin_list_admins(); $$;
