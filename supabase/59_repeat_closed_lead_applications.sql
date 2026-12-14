-- 59: permite programar varias aplicaciones por venta cerrada y buscarla por nombre.
-- Ejecutar después de 58.

create or replace function public.search_closed_leads_for_application(p_search text)
returns table (
  id uuid,
  folio text,
  nombre text,
  whatsapp text,
  email text,
  sistema text,
  ciudad text,
  direccion text,
  area_m2 numeric,
  asesor text,
  plaza text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  search_term text := trim(coalesce(p_search, ''));
begin
  if public.current_user_role() not in ('root', 'administrative', 'operations', 'sales') then
    raise exception 'No tienes permiso para consultar ventas cerradas para aplicaciones.'
      using errcode = '42501';
  end if;
  if char_length(search_term) < 2 then
    raise exception 'Escribe al menos 2 letras para buscar un cliente.';
  end if;

  return query
  select lead.id, lead.folio, lead.nombre, lead.whatsapp, lead.email,
         coalesce(lead.sistema, lead.presentacion), lead.ciudad, lead.direccion,
         lead.area_m2, lead.asesor, lead.plaza
  from public.leads as lead
  where lead.status = 'cerrado'
    and lead.nombre ilike '%' || search_term || '%'
    and (public.current_user_role() <> 'sales'
         or public.sales_owns_lead(lead.asesor, lead.followup_assigned_to))
  order by case when lower(lead.nombre) = lower(search_term) then 0 else 1 end,
           lead.created_at desc
  limit 20;
end;
$$;

-- Mantiene disponibles los clientes cerrados para integraciones que usan la función anterior.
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
    and (public.current_user_role() <> 'sales'
         or public.sales_owns_lead(lead.asesor, lead.followup_assigned_to))
  order by lead.created_at desc;
end;
$$;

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

revoke all on function public.search_closed_leads_for_application(text) from public, anon;
grant execute on function public.search_closed_leads_for_application(text) to authenticated;

notify pgrst, 'reload schema';
