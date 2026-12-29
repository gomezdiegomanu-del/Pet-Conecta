-- Índices para las claves foráneas añadidas/consultadas en la gestión de anuncios.
begin;
create index if not exists app_announcements_created_by_idx
  on public.app_announcements(created_by);
create index if not exists announcement_events_actor_id_idx
  on public.announcement_events(actor_id);
commit;
