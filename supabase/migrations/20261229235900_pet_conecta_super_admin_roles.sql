-- PET CONECTA: administrador principal y gestión exclusiva de administradores.
begin;

alter table public.admin_users
  add column if not exists role text not null default 'admin';
alter table public.admin_users
  drop constraint if exists admin_users_role_check;
alter table public.admin_users
  add constraint admin_users_role_check check (role in ('admin','super_admin'));
create unique index if not exists admin_users_single_super_admin_idx
  on public.admin_users (role) where role = 'super_admin';

create or replace function private.is_super_admin()
returns boolean language sql stable security definer set search_path = ''
as $$
  select lower(coalesce(auth.jwt() ->> 'email','')) = 'dgmnlgmz@gmail.com';
$$;
revoke all on function private.is_super_admin() from public;
grant usage on schema private to authenticated;
grant execute on function private.is_super_admin() to authenticated;

create or replace function private.is_admin()
returns boolean language sql stable security definer set search_path = ''
as $$
  select private.is_super_admin()
     or exists (select 1 from public.admin_users a where a.user_id = auth.uid());
$$;
revoke all on function private.is_admin() from public;
grant execute on function private.is_admin() to authenticated;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = ''
as $$ select private.is_admin(); $$;
revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to authenticated;

create or replace function public.is_super_admin()
returns boolean language sql stable security definer set search_path = ''
as $$ select private.is_super_admin(); $$;
revoke all on function public.is_super_admin() from public;
grant execute on function public.is_super_admin() to authenticated;

do $$
declare principal_id uuid;
begin
  select id into principal_id from auth.users
    where lower(email) = 'dgmnlgmz@gmail.com';
  if principal_id is null then
    raise exception 'No existe la cuenta dgmnlgmz@gmail.com en Auth.';
  end if;
  if not exists (select 1 from public.profiles where id = principal_id) then
    raise exception 'La cuenta principal todavía no tiene perfil en PET CONECTA.';
  end if;
  insert into public.admin_users(user_id, role)
    values (principal_id, 'super_admin')
    on conflict (user_id) do update set role = 'super_admin';
end;
$$;

revoke insert, update, delete on public.admin_users from anon, authenticated;
grant select on public.admin_users to authenticated;

create or replace function public.admin_list_admins()
returns table(user_id uuid, email text, role text, created_at timestamptz)
language plpgsql security definer set search_path = ''
as $$
begin
  if not private.is_super_admin() then
    raise exception 'Solo el administrador principal puede administrar usuarios.';
  end if;
  return query
    select a.user_id, u.email::text, a.role, a.created_at
    from public.admin_users a
    join auth.users u on u.id = a.user_id
    order by case when a.role = 'super_admin' then 0 else 1 end, a.created_at;
end;
$$;
revoke all on function public.admin_list_admins() from public;
grant execute on function public.admin_list_admins() to authenticated;

create or replace function public.admin_add_admin_by_email(p_email text)
returns void language plpgsql security definer set search_path = ''
as $$
declare target_id uuid;
begin
  if not private.is_super_admin() then
    raise exception 'Solo el administrador principal puede agregar administradores.';
  end if;
  if lower(trim(coalesce(p_email,''))) = '' or lower(trim(p_email)) = 'dgmnlgmz@gmail.com' then
    raise exception 'Ingresá el correo de otro usuario registrado.';
  end if;
  select u.id into target_id from auth.users u
    where lower(u.email) = lower(trim(p_email));
  if target_id is null then
    raise exception 'No existe una cuenta registrada con ese correo. El usuario debe crear su cuenta primero.';
  end if;
  if not exists (select 1 from public.profiles p where p.id = target_id) then
    raise exception 'La cuenta todavía no tiene perfil en PET CONECTA.';
  end if;
  insert into public.admin_users(user_id, role)
    values (target_id, 'admin')
    on conflict (user_id) do update set role = 'admin'
      where public.admin_users.role <> 'super_admin';
end;
$$;
revoke all on function public.admin_add_admin_by_email(text) from public;
grant execute on function public.admin_add_admin_by_email(text) to authenticated;

create or replace function public.admin_remove_admin_by_email(p_email text)
returns void language plpgsql security definer set search_path = ''
as $$
declare target_id uuid;
begin
  if not private.is_super_admin() then
    raise exception 'Solo el administrador principal puede eliminar administradores.';
  end if;
  if lower(trim(coalesce(p_email,''))) = 'dgmnlgmz@gmail.com' then
    raise exception 'No se puede eliminar al administrador principal.';
  end if;
  select u.id into target_id from auth.users u
    where lower(u.email) = lower(trim(p_email));
  if target_id is null then
    raise exception 'No se encontró ese usuario.';
  end if;
  delete from public.admin_users
    where user_id = target_id and role = 'admin';
  if not found then
    raise exception 'El usuario no es un administrador operativo.';
  end if;
end;
$$;
revoke all on function public.admin_remove_admin_by_email(text) from public;
grant execute on function public.admin_remove_admin_by_email(text) to authenticated;

commit;
