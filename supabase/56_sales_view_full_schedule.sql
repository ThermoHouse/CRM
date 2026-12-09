-- 56: Ventas puede consultar toda la agenda comercial.
-- Continúa con permisos separados para crear y modificar: Ventas solo gestiona
-- las aplicaciones y visitas propias o de sus leads asignados.

drop policy if exists visitas_read on public.visitas;
create policy visitas_read on public.visitas
  for select to authenticated
  using (public.can_read_table('visitas'));

drop policy if exists obras_read on public.obras;
create policy obras_read on public.obras
  for select to authenticated
  using (public.can_read_table('obras'));

-- Operaciones/Instalaciones puede consultar todos los leads y sus cotizaciones,
-- pero conserva permisos de solo lectura sobre estos registros.
create or replace function public.can_access_lead(lead_asesor text, lead_followup uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.is_approved_user()
    and (
      public.current_user_role() in ('root','administrative','manager','operations','sales')
      or public.sales_owns_lead(lead_asesor, lead_followup)
    );
$$;

revoke all on function public.can_access_lead(text, uuid) from public, anon;
grant execute on function public.can_access_lead(text, uuid) to authenticated;

notify pgrst, 'reload schema';
