-- NOVIO/A requires explicit opt-in for every pet.
alter table public.pets
  alter column match_enabled set default false;

-- Existing pets must not remain published without explicit owner consent.
update public.pets
set match_enabled = false
where match_enabled is distinct from false;

create or replace function public.sync_pet_match_public()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if tg_op = 'DELETE' then
    delete from public.pet_match_public where id = old.id;
    return old;
  end if;

  if coalesce(new.match_enabled, false) = false then
    delete from public.pet_match_public where id = new.id;
    return new;
  end if;

  insert into public.pet_match_public (
    id, owner_id, name, photo_url, species, breed, sex, birth_date,
    description, created_at, province, locality, has_pedigree,
    pedigree_info, vaccination_status, deworming_status, neutered, health_info
  ) values (
    new.id, new.owner_id, new.name, new.photo_url, new.species::text,
    new.breed, new.sex, new.birth_date, new.description, new.created_at,
    new.province, new.locality, coalesce(new.has_pedigree, new.pedigree),
    new.pedigree_info, new.vaccination_status, new.deworming_status,
    new.neutered, new.health_info
  )
  on conflict (id) do update set
    owner_id = excluded.owner_id,
    name = excluded.name,
    photo_url = excluded.photo_url,
    species = excluded.species,
    breed = excluded.breed,
    sex = excluded.sex,
    birth_date = excluded.birth_date,
    description = excluded.description,
    created_at = excluded.created_at,
    province = excluded.province,
    locality = excluded.locality,
    has_pedigree = excluded.has_pedigree,
    pedigree_info = excluded.pedigree_info,
    vaccination_status = excluded.vaccination_status,
    deworming_status = excluded.deworming_status,
    neutered = excluded.neutered,
    health_info = excluded.health_info;

  return new;
end;
$function$;
