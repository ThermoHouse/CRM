-- 62: Restore the time-of-day RPC and store color/observations on applications.
-- Run after 54. Replaces 60's wrappers if needed and refreshes the PostgREST schema cache.

alter table public.obras
  add column if not exists horario text,
  add column if not exists tono_acrilico text,
  add column if not exists observaciones text;

alter table public.obras
  drop constraint if exists obras_horario_check;
alter table public.obras
  add constraint obras_horario_check
  check (horario is null or horario in ('manana', 'tarde'));

update public.obras as work
set tono_acrilico = coalesce(work.tono_acrilico, lead.tono_acrilico),
    observaciones = coalesce(work.observaciones, lead.notas)
from public.leads as lead
where work.lead_id = lead.id
  and (work.tono_acrilico is null or work.observaciones is null);

create or replace function public.create_application_from_closed_lead_with_time_of_day(
  p_lead_id uuid,
  p_programacion date,
  p_direccion text,
  p_intervalo_mtto_anios integer,
  p_horario text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  new_work_id uuid;
begin
  if p_horario is null or p_horario not in ('manana', 'tarde') then
    raise exception 'Selecciona si la aplicación será por la mañana o por la tarde.';
  end if;

  new_work_id := public.create_application_from_closed_lead(
    p_lead_id, p_programacion, p_direccion, p_intervalo_mtto_anios
  );
  update public.obras as work
  set horario = p_horario,
      tono_acrilico = lead.tono_acrilico,
      observaciones = lead.notas
  from public.leads as lead
  where work.id = new_work_id and lead.id = p_lead_id;
  if not found then
    raise exception 'No se encontró la aplicación que se acaba de crear.';
  end if;

  return new_work_id;
end;
$$;

create or replace function public.create_manual_application_with_time_of_day(
  p_cliente text,
  p_whatsapp text,
  p_email text,
  p_sistema text,
  p_vendedor text,
  p_programacion date,
  p_direccion text,
  p_m2 numeric,
  p_intervalo_mtto_anios integer,
  p_horario text,
  p_tono_acrilico text,
  p_observaciones text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  new_work_id uuid;
begin
  if p_horario is null or p_horario not in ('manana', 'tarde') then
    raise exception 'Selecciona si la aplicación será por la mañana o por la tarde.';
  end if;

  new_work_id := public.create_manual_application(
    p_cliente, p_whatsapp, p_email, p_sistema, p_vendedor,
    p_programacion, p_direccion, p_m2, p_intervalo_mtto_anios
  );
  update public.obras
  set horario = p_horario,
      tono_acrilico = nullif(trim(coalesce(p_tono_acrilico, '')), ''),
      observaciones = nullif(trim(coalesce(p_observaciones, '')), '')
  where id = new_work_id;
  if not found then
    raise exception 'No se encontró la aplicación que se acaba de crear.';
  end if;

  return new_work_id;
end;
$$;

-- Keep clients deployed before this migration working until they refresh.
create or replace function public.create_manual_application_with_time_of_day(
  p_cliente text,
  p_whatsapp text,
  p_email text,
  p_sistema text,
  p_vendedor text,
  p_programacion date,
  p_direccion text,
  p_m2 numeric,
  p_intervalo_mtto_anios integer,
  p_horario text
)
returns uuid
language sql
security definer
set search_path = ''
as $$
  select public.create_manual_application_with_time_of_day(
    p_cliente, p_whatsapp, p_email, p_sistema, p_vendedor,
    p_programacion, p_direccion, p_m2, p_intervalo_mtto_anios, p_horario,
    null, null
  );
$$;

revoke all on function public.create_application_from_closed_lead_with_time_of_day(uuid, date, text, integer, text) from public, anon;
revoke all on function public.create_manual_application_with_time_of_day(text, text, text, text, text, date, text, numeric, integer, text) from public, anon;
revoke all on function public.create_manual_application_with_time_of_day(text, text, text, text, text, date, text, numeric, integer, text, text, text) from public, anon;
grant execute on function public.create_application_from_closed_lead_with_time_of_day(uuid, date, text, integer, text) to authenticated;
grant execute on function public.create_manual_application_with_time_of_day(text, text, text, text, text, date, text, numeric, integer, text) to authenticated;
grant execute on function public.create_manual_application_with_time_of_day(text, text, text, text, text, date, text, numeric, integer, text, text, text) to authenticated;

notify pgrst, 'reload schema';
