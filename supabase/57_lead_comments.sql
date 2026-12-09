-- 57: Comentarios internos por lead.
-- Operaciones y Administrativo pueden comentar cualquier lead.
-- Ventas puede comentar sus propios leads; Root puede comentar todos.

create table if not exists public.lead_comments (
  id uuid primary key default gen_random_uuid(),
  lead_id uuid not null references public.leads(id) on delete cascade,
  comentario text not null check (char_length(btrim(comentario)) > 0),
  autor text,
  created_by uuid default auth.uid() references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists lead_comments_lead_created_idx
  on public.lead_comments (lead_id, created_at desc);

alter table public.lead_comments enable row level security;
revoke all on public.lead_comments from public, anon, authenticated;
grant select, insert on public.lead_comments to authenticated;

drop policy if exists lead_comments_read on public.lead_comments;
create policy lead_comments_read on public.lead_comments
  for select to authenticated
  using (
    public.is_approved_user()
    and (
      public.current_user_role() in ('root','administrative','operations','manager')
      or exists (
        select 1
        from public.leads as lead
        where lead.id = lead_comments.lead_id
          and lead.followup_assigned_to = auth.uid()
      )
      or exists (
        select 1
        from public.leads as lead
        where lead.id = lead_comments.lead_id
          and public.sales_owns_lead(lead.asesor, lead.followup_assigned_to)
      )
    )
  );

drop policy if exists lead_comments_insert on public.lead_comments;
create policy lead_comments_insert on public.lead_comments
  for insert to authenticated
  with check (
    public.is_approved_user()
    and created_by = auth.uid()
    and public.current_user_role() in ('root','administrative','operations','sales')
    and exists (
      select 1
      from public.leads as lead
      where lead.id = lead_comments.lead_id
        and (
          public.current_user_role() in ('root','administrative','operations')
          or public.sales_owns_lead(lead.asesor, lead.followup_assigned_to)
        )
    )
  );

notify pgrst, 'reload schema';
