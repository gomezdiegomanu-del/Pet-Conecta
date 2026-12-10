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
-- Los usuarios autenticados pueden descubrir fichas de mascotas para PET MATCH.
grant select on public.pets to authenticated;
drop policy if exists "authenticated users browse pets for match" on public.pets;
create policy "authenticated users browse pets for match" on public.pets
  for select to authenticated using (true);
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

-- Tabla de autorización. No se habilita el alta desde la app: el administrador
-- inicial se agrega manualmente desde SQL Editor usando su UUID de auth.users.
create table if not exists public.platform_admins (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.platform_admins enable row level security;
grant select on public.platform_admins to authenticated;
drop policy if exists "admins can see own authorization" on public.platform_admins;
create policy "admins can see own authorization" on public.platform_admins
  for select to authenticated using (user_id = auth.uid());

-- Lectura administrativa adicional; la app no recibe permisos de escritura
-- sobre perfiles, mascotas o publicaciones de adopción.
drop policy if exists "platform admins read profiles" on public.profiles;
create policy "platform admins read profiles" on public.profiles
  for select to authenticated using (exists (
    select 1 from public.platform_admins a where a.user_id = auth.uid()
  ));
drop policy if exists "platform admins read pets" on public.pets;
create policy "platform admins read pets" on public.pets
  for select to authenticated using (exists (
    select 1 from public.platform_admins a where a.user_id = auth.uid()
  ));
drop policy if exists "platform admins read adoptions" on public.adoptions;
create policy "platform admins read adoptions" on public.adoptions
  for select to authenticated using (exists (
    select 1 from public.platform_admins a where a.user_id = auth.uid()
  ));
drop policy if exists "platform admins read lost found" on public.lost_found_reports;
create policy "platform admins read lost found" on public.lost_found_reports
  for select to authenticated using (exists (
    select 1 from public.platform_admins a where a.user_id = auth.uid()
  ));
drop policy if exists "platform admins read community posts" on public.community_posts;
create policy "platform admins read community posts" on public.community_posts
  for select to authenticated using (exists (
    select 1 from public.platform_admins a where a.user_id = auth.uid()
  ));

commit;

-- Para habilitar el panel, ejecutar por separado reemplazando el UUID:
-- insert into public.platform_admins(user_id) values ('UUID-DEL-USUARIO');
