-- Diagnóstico de solo lectura (no modifica nada). Ejecutar en SQL Editor.
-- 1) Políticas actuales de edición de leads. Debe verse sales_owns_lead y NO can_write_table.
select policyname, cmd, qual from pg_policies where schemaname='public' and tablename='leads' and cmd in ('UPDATE','ALL');
-- 2) Ventas cerradas y dónde están.
select
  count(*) filter (where l.status='cerrado') as leads_cerrados,
  count(*) filter (where l.status='cerrado' and exists (select 1 from public.obras o where o.lead_id=l.id)) as ya_con_aplicacion,
  count(*) filter (where l.status='cerrado' and exists (select 1 from public.cierres c where c.lead_id=l.id and c.status='pendiente')) as con_cierre_pendiente,
  count(*) filter (where l.status='cerrado' and not exists (select 1 from public.obras o where o.lead_id=l.id) and not exists (select 1 from public.cierres c where c.lead_id=l.id and c.status<>'cancelado')) as sin_cierre_ni_aplicacion
from public.leads l;
-- 3) Rol actual de cada usuario (para confirmar el cambio a administrativo).
select email, role from public.profiles order by role, email;
