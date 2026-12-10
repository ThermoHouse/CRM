-- Fotos privadas asociadas a clientes. Ejecutar después de las migraciones de roles.

create table if not exists public.lead_photos (
  id uuid primary key default gen_random_uuid(),
  lead_id uuid not null references public.leads(id) on delete cascade,
  storage_path text not null unique,
  file_name text not null check (char_length(file_name) <= 255),
  uploaded_by uuid not null default auth.uid() references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create index if not exists lead_photos_lead_created_idx
  on public.lead_photos (lead_id, created_at desc);

alter table public.lead_photos enable row level security;
revoke all on public.lead_photos from public, anon, authenticated;
grant select, insert on public.lead_photos to authenticated;

drop policy if exists lead_photos_read on public.lead_photos;
create policy lead_photos_read on public.lead_photos
  for select to authenticated
  using (
    public.is_approved_user()
    and exists (
      select 1
      from public.leads as lead
      where lead.id = lead_photos.lead_id
    )
  );

drop policy if exists lead_photos_insert on public.lead_photos;
create policy lead_photos_insert on public.lead_photos
  for insert to authenticated
  with check (
    public.is_approved_user()
    and uploaded_by = (select auth.uid())
    and exists (
      select 1
      from public.leads as lead
      where lead.id = lead_photos.lead_id
    )
  );

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'lead-photos',
  'lead-photos',
  false,
  10485760,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update
set public = false,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists lead_photos_storage_read on storage.objects;
create policy lead_photos_storage_read on storage.objects
  for select to authenticated
  using (
    bucket_id = 'lead-photos'
    and public.is_approved_user()
    and exists (
      select 1
      from public.leads as lead
      where lead.id::text = (storage.foldername(name))[1]
    )
  );

drop policy if exists lead_photos_storage_insert on storage.objects;
create policy lead_photos_storage_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'lead-photos'
    and public.is_approved_user()
    and (storage.foldername(name))[2] = (select auth.uid())::text
    and exists (
      select 1
      from public.leads as lead
      where lead.id::text = (storage.foldername(name))[1]
    )
  );

drop policy if exists lead_photos_storage_delete on storage.objects;
create policy lead_photos_storage_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'lead-photos'
    and (storage.foldername(name))[2] = (select auth.uid())::text
  );

notify pgrst, 'reload schema';
