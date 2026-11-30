-- 55: el dueño de un lead (o su responsable de seguimiento) puede registrar
-- intentos de contacto aunque ya no sea de Ventas (ej. pasó a Administrativo).
-- Ventas sigue limitado a sus leads; los demás roles conservan lo que ya tenían.
-- Requiere la función sales_owns_lead (ya existe). Se puede repetir sin problema.

drop policy if exists lead_contact_attempts_insert on public.lead_contact_attempts;
create policy lead_contact_attempts_insert on public.lead_contact_attempts
  for insert to authenticated
  with check (
    public.is_approved_user()
    and exists (
      select 1
      from public.leads as lead
      where lead.id = lead_contact_attempts.lead_id
        and (
          public.sales_owns_lead(lead.asesor, lead.followup_assigned_to)
          or (public.can_write_table('leads') and public.current_user_role() <> 'sales')
        )
    )
  );

notify pgrst, 'reload schema';
