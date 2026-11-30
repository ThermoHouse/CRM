-- 54: Ventas puede agendar instalaciones, visitas técnicas y visitas de garantía
-- de SUS clientes (leads propios o asignados). Ver solo lo suyo, sin borrar
-- aplicaciones ni marcar visitas como hechas. Administrativo sigue confirmando
-- el anticipo en Cierres. Ejecutar después de 53. Es seguro repetirlo.

alter table public.visitas add column if not exists creado_por uuid;
alter table public.obras add column if not exists creado_por uuid;
alter table public.visitas alter column creado_por set default auth.uid();
alter table public.obras alter column creado_por set default auth.uid();

-- ¿Ventas puede gestionar este registro? (lead propio o creado por él)
create or replace function public.sales_can_manage_schedule(p_lead_id uuid, p_creado_por uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select public.current_user_role() = 'sales'
    and (
      (p_creado_por is not null and p_creado_por = (select auth.uid()))
      or exists (
        select 1 from public.leads as lead
        where lead.id = p_lead_id
          and public.sales_owns_lead(lead.asesor, lead.followup_assigned_to)
      )
    );
$$;
revoke all on function public.sales_can_manage_schedule(uuid, uuid) from public, anon;
grant execute on function public.sales_can_manage_schedule(uuid, uuid) to authenticated;

-- Lectura: Ventas ve lo de sus leads y lo que él mismo agendó.
drop policy if exists visitas_read on public.visitas;
create policy visitas_read on public.visitas
  for select to authenticated
  using (
    public.can_read_table('visitas')
    and (public.current_user_role() <> 'sales' or public.sales_can_manage_schedule(lead_id, creado_por))
  );

drop policy if exists obras_read on public.obras;
create policy obras_read on public.obras
  for select to authenticated
  using (
    public.can_read_table('obras')
    and (public.current_user_role() <> 'sales' or public.sales_can_manage_schedule(lead_id, creado_por))
  );

-- Visitas: Ventas crea, edita y cancela las suyas.
drop policy if exists visitas_sales_insert on public.visitas;
create policy visitas_sales_insert on public.visitas
  for insert to authenticated
  with check (
    public.current_user_role() = 'sales'
    and (creado_por is null or creado_por = (select auth.uid()))
    and (
      lead_id is null
      or exists (select 1 from public.leads as lead where lead.id = lead_id
                 and public.sales_owns_lead(lead.asesor, lead.followup_assigned_to))
    )
  );
drop policy if exists visitas_sales_update on public.visitas;
create policy visitas_sales_update on public.visitas
  for update to authenticated
  using (public.sales_can_manage_schedule(lead_id, creado_por))
  with check (public.sales_can_manage_schedule(lead_id, creado_por));
drop policy if exists visitas_sales_delete on public.visitas;
create policy visitas_sales_delete on public.visitas
  for delete to authenticated
  using (public.sales_can_manage_schedule(lead_id, creado_por));

-- Aplicaciones: Ventas edita las suyas (crear pasa por las funciones de abajo; no borra).
drop policy if exists obras_sales_update on public.obras;
create policy obras_sales_update on public.obras
  for update to authenticated
  using (public.sales_can_manage_schedule(lead_id, creado_por))
  with check (public.sales_can_manage_schedule(lead_id, creado_por));

-- Ventas cerradas disponibles para agendar: Ventas solo ve las suyas.
create or replace function public.available_closed_leads_for_application()
returns table (
  id uuid, folio text, nombre text, whatsapp text, email text, sistema text,
  ciudad text, direccion text, area_m2 numeric, asesor text, plaza text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if public.current_user_role() not in ('root', 'administrative', 'operations', 'sales') then
    raise exception 'No tienes permiso para consultar leads disponibles para aplicaciones.'
      using errcode = '42501';
  end if;

  return query
  select lead.id, lead.folio, lead.nombre, lead.whatsapp, lead.email,
         coalesce(lead.sistema, lead.presentacion), lead.ciudad, lead.direccion,
         lead.area_m2, lead.asesor, lead.plaza
  from public.leads as lead
  where lead.status = 'cerrado'
    and not exists (select 1 from public.obras as work where work.lead_id = lead.id)
    and (public.current_user_role() <> 'sales'
         or public.sales_owns_lead(lead.asesor, lead.followup_assigned_to))
  order by lead.created_at desc;
end;
$$;

-- Agendar la instalación de una venta cerrada. Si lo hace Ventas, el cierre
-- queda pendiente para que Administrativo confirme el anticipo.
create or replace function public.create_application_from_closed_lead(
  p_lead_id uuid,
  p_programacion date,
  p_direccion text,
  p_intervalo_mtto_anios integer
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  lead public.leads;
  seller text;
  new_work_id uuid;
  caller_role text := public.current_user_role();
begin
  if caller_role not in ('root', 'administrative', 'operations', 'sales') then
    raise exception 'No tienes permiso para crear aplicaciones.'
      using errcode = '42501';
  end if;
  if p_programacion is null then
    raise exception 'Indica la fecha de aplicación.';
  end if;
  if p_intervalo_mtto_anios is null or p_intervalo_mtto_anios not in (2, 3, 4) then
    raise exception 'El mantenimiento debe programarse cada 2, 3 o 4 años.';
  end if;

  select * into lead from public.leads where id = p_lead_id for update;
  if not found or lead.status <> 'cerrado' then
    raise exception 'Solo se pueden usar leads con venta cerrada.';
  end if;
  if caller_role = 'sales' and not public.sales_owns_lead(lead.asesor, lead.followup_assigned_to) then
    raise exception 'Solo puedes agendar ventas cerradas propias.' using errcode = '42501';
  end if;
  if exists (select 1 from public.obras where lead_id = lead.id) then
    raise exception 'Este lead ya está registrado como aplicación.';
  end if;

  seller := coalesce(
    (select nullif(trim(profile.full_name), '')
     from public.profiles as profile
     where lower(profile.email) = lower(lead.asesor)
     limit 1),
    nullif(trim(lead.asesor), '')
  );

  insert into public.obras
    (lead_id, folio, cliente, vendedor, programacion, direccion, m2, status,
     whatsapp, email, sistema, intervalo_mtto_anios, creado_por)
  values
    (lead.id, lead.folio, lead.nombre, seller, p_programacion,
     coalesce(nullif(trim(p_direccion), ''), lead.direccion),
     lead.area_m2, 'por_iniciar', lead.whatsapp, lead.email,
     coalesce(lead.sistema, lead.presentacion), p_intervalo_mtto_anios, auth.uid())
  returning id into new_work_id;

  -- Administrativo/Operaciones cierran el trámite; Ventas lo deja pendiente
  -- para que se confirme el anticipo en Cierres.
  if caller_role <> 'sales' then
    update public.cierres
    set status = 'cancelado',
        notas = concat_ws(E'\n', nullif(trim(notas), ''),
          'Aplicación registrada desde Instalaciones.')
    where lead_id = lead.id and status = 'pendiente';
  end if;

  return new_work_id;
end;
$$;

-- Aplicación de un cliente nuevo: Ventas puede crearla (queda a su nombre).
create or replace function public.create_manual_application(
  p_cliente text,
  p_whatsapp text,
  p_email text,
  p_sistema text,
  p_vendedor text,
  p_programacion date,
  p_direccion text,
  p_m2 numeric,
  p_intervalo_mtto_anios integer
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  new_work_id uuid;
begin
  if public.current_user_role() not in ('root', 'administrative', 'operations', 'sales') then
    raise exception 'No tienes permiso para crear aplicaciones.'
      using errcode = '42501';
  end if;
  if nullif(trim(coalesce(p_cliente, '')), '') is null then
    raise exception 'El nombre del cliente es obligatorio.';
  end if;
  if p_programacion is null then
    raise exception 'Indica la fecha de aplicación.';
  end if;
  if coalesce(p_m2, 0) < 0 then
    raise exception 'Los metros cuadrados no pueden ser negativos.';
  end if;
  if p_intervalo_mtto_anios is null or p_intervalo_mtto_anios not in (2, 3, 4) then
    raise exception 'El mantenimiento debe programarse cada 2, 3 o 4 años.';
  end if;

  insert into public.obras
    (folio, cliente, whatsapp, email, sistema, vendedor, programacion,
     direccion, m2, status, intervalo_mtto_anios, creado_por)
  values
    ('APP-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8)),
     trim(p_cliente), nullif(trim(coalesce(p_whatsapp, '')), ''),
     nullif(trim(coalesce(p_email, '')), ''),
     nullif(trim(coalesce(p_sistema, '')), ''),
     nullif(trim(coalesce(p_vendedor, '')), ''),
     p_programacion, nullif(trim(coalesce(p_direccion, '')), ''),
     coalesce(p_m2, 0), 'por_iniciar', p_intervalo_mtto_anios, auth.uid())
  returning id into new_work_id;

  return new_work_id;
end;
$$;

-- Administrativo confirma el cierre; si Ventas ya agendó la aplicación, la reutiliza.
create or replace function public.confirm_closing(
  p_cierre_id uuid,
  p_anticipo_status text,
  p_anticipo_monto numeric,
  p_anticipo_motivo text,
  p_metodo_pago text,
  p_fecha_instalacion date,
  p_direccion text,
  p_notas text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  c public.cierres;
  l public.leads;
  new_obra uuid;
  seller text;
  cat uuid;
begin
  if public.current_user_role() not in ('root','administrative') then
    raise exception 'Solo Administrativo puede confirmar cierres.' using errcode = '42501';
  end if;

  select * into c from public.cierres where id = p_cierre_id for update;
  if not found then
    raise exception 'Cierre no encontrado.' using errcode = 'P0002';
  end if;
  if c.status <> 'pendiente' then
    raise exception 'Este cierre ya está %.', c.status;
  end if;
  if p_anticipo_status not in ('pendiente','recibido','perdonado') then
    raise exception 'Estado de anticipo no válido.';
  end if;
  if p_anticipo_status = 'recibido' and coalesce(p_anticipo_monto, 0) <= 0 then
    raise exception 'Captura el monto del anticipo recibido.';
  end if;
  if p_anticipo_status = 'perdonado' and nullif(trim(coalesce(p_anticipo_motivo, '')), '') is null then
    raise exception 'Indica el motivo por el que se perdona el anticipo.';
  end if;
  if p_fecha_instalacion is null then
    raise exception 'Confirma la fecha de la agenda.';
  end if;

  select * into l from public.leads where id = c.lead_id;
  seller := coalesce(
    (select nullif(trim(p.full_name), '') from public.profiles p where lower(p.email) = lower(l.asesor) limit 1),
    nullif(trim(l.asesor), '')
  );

  -- Si Ventas ya agendó la instalación, se reutiliza esa aplicación (sin duplicarla).
  select id into new_obra from public.obras where lead_id = l.id order by programacion limit 1;
  if new_obra is not null then
    update public.obras
    set programacion = p_fecha_instalacion,
        direccion = coalesce(nullif(trim(p_direccion), ''), c.direccion, direccion)
    where id = new_obra;
  else
    insert into public.obras (lead_id, folio, cliente, programacion, direccion, m2, status, vendedor)
    values (l.id, l.folio, l.nombre, p_fecha_instalacion,
            coalesce(nullif(trim(p_direccion), ''), c.direccion), l.area_m2, 'por_iniciar', seller)
    returning id into new_obra;
  end if;

  update public.cierres
  set status = 'confirmado',
      anticipo_status = p_anticipo_status,
      anticipo_monto = case when p_anticipo_status = 'recibido' then p_anticipo_monto else null end,
      anticipo_motivo = case when p_anticipo_status = 'perdonado' then trim(p_anticipo_motivo) else null end,
      metodo_pago = nullif(trim(coalesce(p_metodo_pago, '')), ''),
      fecha_instalacion = p_fecha_instalacion,
      direccion = coalesce(nullif(trim(p_direccion), ''), c.direccion),
      notas = nullif(trim(coalesce(p_notas, '')), ''),
      obra_id = new_obra,
      confirmado_por = auth.uid(),
      confirmado_at = now()
  where id = c.id;

  if p_anticipo_status = 'recibido' then
    select id into cat from public.finanzas_categorias where lower(nombre) = 'anticipo de cliente' limit 1;
    insert into public.movimientos_financieros
      (fecha, tipo, categoria_id, monto, concepto, plaza, metodo_pago, lead_id, obra_id, origen, origen_id)
    values (current_date, 'ingreso', cat, p_anticipo_monto, 'Anticipo · ' || coalesce(l.nombre, 'cliente'),
            coalesce(l.plaza, 'Morelos'),
            case when p_metodo_pago in ('efectivo','transferencia','tarjeta','cheque','otro') then p_metodo_pago else null end,
            l.id, new_obra, 'anticipo', c.id);
  end if;

  return new_obra;
end;
$$;

revoke all on function public.confirm_closing(uuid, text, numeric, text, text, date, text, text) from public, anon;
grant execute on function public.confirm_closing(uuid, text, numeric, text, text, date, text, text) to authenticated;
revoke all on function public.available_closed_leads_for_application() from public, anon;
revoke all on function public.create_application_from_closed_lead(uuid, date, text, integer) from public, anon;
revoke all on function public.create_manual_application(text, text, text, text, text, date, text, numeric, integer) from public, anon;
grant execute on function public.available_closed_leads_for_application() to authenticated;
grant execute on function public.create_application_from_closed_lead(uuid, date, text, integer) to authenticated;
grant execute on function public.create_manual_application(text, text, text, text, text, date, text, numeric, integer) to authenticated;

notify pgrst, 'reload schema';
