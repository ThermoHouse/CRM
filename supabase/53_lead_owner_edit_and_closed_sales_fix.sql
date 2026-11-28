-- 53: arregla (1) que el dueño de un lead no pueda editarlo después de cambiar
-- de área y (2) ventas cerradas que no llegan a Cierres/Instalaciones.
-- Incluye lo esencial de la 51, así que es seguro correrla aunque la 51 no se
-- haya ejecutado. Se puede repetir sin problema. Ejecutar en SQL Editor.

-- 1) El dueño (asesor) o responsable de seguimiento puede ver y editar su lead
--    sin importar su rol actual; root siempre puede.
create or replace function public.can_access_lead(lead_asesor text, lead_followup uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.is_approved_user()
    and (
      public.current_user_role() in ('root','administrative','manager','sales')
      or public.sales_owns_lead(lead_asesor, lead_followup)
    );
$$;
revoke all on function public.can_access_lead(text, uuid) from public, anon;
grant execute on function public.can_access_lead(text, uuid) to authenticated;

create or replace function public.prevent_sales_lead_owner_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if coalesce(auth.role(), '') <> 'service_role'
    and public.current_user_role() <> 'root'
    and new.asesor is distinct from old.asesor then
    raise exception 'Solo Root puede cambiar al dueño original del lead.'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists preserve_lead_commission_owner on public.leads;
create trigger preserve_lead_commission_owner
  before update of asesor on public.leads
  for each row execute function public.prevent_sales_lead_owner_change();

drop policy if exists leads_update on public.leads;
create policy leads_update on public.leads
  for update to authenticated
  using (
    public.is_approved_user()
    and (public.is_root() or public.sales_owns_lead(asesor, followup_assigned_to))
  )
  with check (
    public.is_approved_user()
    and (public.is_root() or public.sales_owns_lead(asesor, followup_assigned_to))
  );

-- 2) Ventas cerradas sin cierre ni aplicación: crea el cierre pendiente para
--    que Administrativo pueda confirmarlo y agendar la instalación.
insert into public.cierres (lead_id, direccion)
select l.id, nullif(concat_ws(', ', nullif(trim(l.direccion), ''), nullif(trim(l.ciudad), '')), '')
from public.leads l
where l.status = 'cerrado'
  and not exists (select 1 from public.cierres c where c.lead_id = l.id and c.status <> 'cancelado')
  and not exists (select 1 from public.obras o where o.lead_id = l.id);

notify pgrst, 'reload schema';
