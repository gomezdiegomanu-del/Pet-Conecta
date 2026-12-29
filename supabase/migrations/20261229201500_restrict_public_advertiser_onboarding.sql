-- Los anunciantes no se registran ni cargan importes desde el formulario público.
-- El administrador coordina las condiciones y crea/activa las campañas.
drop policy if exists "public can submit association applications" on public.association_applications;
drop policy if exists "public can submit veterinary and pet shop applications" on public.association_applications;
create policy "public can submit veterinary and pet shop applications"
  on public.association_applications for insert to anon, authenticated
  with check (
    status = 'pending_review'
    and category in ('veterinaria', 'pet_shop')
  );
