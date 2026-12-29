-- PET CONECTA - Migración 004
-- PET MATCH, Comunidad y acceso inicial al panel administrativo.
-- Ejecutar una sola vez en Supabase > SQL Editor, luego de 001-003.

begin;

create table if not exists public.pet_match_likes (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references public.profiles(id) on delete cascade,
  pet_id uuid not null references public.pets(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique(sender_id, pet_id)
);
create index if not exists pet_match_likes_pet_idx on public.pet_match_likes(pet_id);
-- No abrir la tabla completa de mascotas: PET MATCH debe consultar la
-- proyección pública limitada (pet_match_public), nunca todas las columnas.
grant select on public.pets to authenticated;
drop policy if exists "authenticated users browse pets for match" on public.pets;
alter table public.pet_match_likes enable row level security;
grant select, insert on public.pet_match_likes to authenticated;
drop policy if exists "users read own match likes" on public.pet_match_likes;
create policy "users read own match likes" on public.pet_match_likes
  for select to authenticated using (sender_id = auth.uid());
drop policy if exists "users send own match likes" on public.pet_match_likes;
create policy "users send own match likes" on public.pet_match_likes
  for insert to authenticated with check (sender_id = auth.uid());

create table if not exists public.community_posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(body) between 5 and 1000),
  is_visible boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists community_posts_visible_created_idx
  on public.community_posts(is_visible, created_at desc);
alter table public.community_posts enable row level security;
grant select on public.community_posts to anon, authenticated;
grant insert, update, delete on public.community_posts to authenticated;
drop policy if exists "community reads visible posts" on public.community_posts;
create policy "community reads visible posts" on public.community_posts
  for select to anon, authenticated using (is_visible or author_id = auth.uid());
drop policy if exists "users publish own community posts" on public.community_posts;
create policy "users publish own community posts" on public.community_posts
  for insert to authenticated with check (author_id = auth.uid() and is_visible = true);
drop policy if exists "authors update own community posts" on public.community_posts;
create policy "authors update own community posts" on public.community_posts
  for update to authenticated using (author_id = auth.uid())
  with check (author_id = auth.uid());
drop policy if exists "authors delete own community posts" on public.community_posts;
create policy "authors delete own community posts" on public.community_posts
  for delete to authenticated using (author_id = auth.uid());

-- Autorización administrativa. El alta de administradores se realiza
-- manualmente por SQL usando el UUID de auth.users.
create schema if not exists private;

create table if not exists public.admin_users (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.admin_users enable row level security;
revoke all on public.admin_users from anon, authenticated;
grant select on public.admin_users to authenticated;

create or replace function private.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1 from public.admin_users a
    where a.user_id = (select auth.uid())
  );
$function$;
revoke all on function private.is_admin() from public;
grant usage on schema private to authenticated;
grant execute on function private.is_admin() to authenticated;

create or replace function public.is_admin()
returns boolean
language sql
stable
security invoker
set search_path = ''
as $function$
  select private.is_admin();
$function$;
revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to authenticated;

drop policy if exists "admin list admins" on public.admin_users;
create policy "admin list admins" on public.admin_users
  for select to authenticated using ((select public.is_admin()));

-- Lectura administrativa adicional; no se otorgan permisos de escritura
-- sobre perfiles, mascotas o publicaciones a través de estas políticas.
drop policy if exists "platform admins read profiles" on public.profiles;
drop policy if exists "admin users read profiles" on public.profiles;
create policy "admin users read profiles" on public.profiles
  for select to authenticated using ((select public.is_admin()));

drop policy if exists "platform admins read pets" on public.pets;
drop policy if exists "admin users read pets" on public.pets;
create policy "admin users read pets" on public.pets
  for select to authenticated using ((select public.is_admin()));

drop policy if exists "platform admins read adoptions" on public.adoptions;
drop policy if exists "admin users read adoptions" on public.adoptions;
create policy "admin users read adoptions" on public.adoptions
  for select to authenticated using ((select public.is_admin()));

drop policy if exists "platform admins read lost found" on public.lost_found_reports;
drop policy if exists "admin users read lost found" on public.lost_found_reports;
create policy "admin users read lost found" on public.lost_found_reports
  for select to authenticated using ((select public.is_admin()));

drop policy if exists "platform admins read community posts" on public.community_posts;
drop policy if exists "admin users read community posts" on public.community_posts;
create policy "admin users read community posts" on public.community_posts
  for select to authenticated using ((select public.is_admin()));
commit;

-- Para habilitar el panel, ejecutar por separado reemplazando el UUID:
-- insert into public.platform_admins(user_id) values ('UUID-DEL-USUARIO');
