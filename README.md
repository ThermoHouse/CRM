# Nexus Admin (CRM ThermoHouse)

Consulta [SISTEMA.md](./SISTEMA.md) para conocer los módulos, roles, datos, automatizaciones e integraciones del sistema.

1. Supabase: ejecuta `supabase/schema.sql` desde SQL Editor. Mantén deshabilitado el registro público y crea manualmente en Authentication → Users la cuenta que será root. El esquema base deja las tablas sin políticas de acceso hasta aplicar la migración de roles.
2. Si usas el blueprint, ejecuta `supabase/04_blueprint.sql`; después ejecuta siempre `supabase/05_access_requests.sql` para crear perfiles y habilitar solicitudes.
3. Ejecuta `supabase/06_roles_and_audit.sql` después de `05`. La migración configura permisos por rol, pero no asigna automáticamente el rol `root`.
4. Para habilitar al administrador inicial, reemplaza el correo objetivo de `supabase/07_promote_root.sql` por el correo exacto de la cuenta que creaste y ejecútalo después de `06`. El script verifica que exista exactamente una cuenta con ese correo; no crea usuarios ni modifica contraseñas. También puedes asignar otros roles desde **Usuarios** una vez que el primer root entre al panel.
5. Ejecuta `supabase/08_plazas.sql` después de `06`. Crea la plaza Morelos, agrega la columna de plaza a leads y sincroniza las opciones del inventario.
6. Ejecuta `supabase/09_lead_followups.sql` después de `08` para habilitar los nuevos estados del semáforo y las fechas de llamada.
7. Ejecuta `supabase/10_sales_directory.sql` para que filtros e informes muestren nombres de vendedores sin exponer sus correos.
8. Ejecuta `supabase/11_fix_lead_audit_trigger.sql` para que los cambios de estado de leads escriban su bitácora de forma segura.
9. Ejecuta `supabase/12_calendar_appointments.sql` para guardar citas de Google Calendar en los leads.
10. Ejecuta `supabase/13_dashboard_corrections.sql` para dejar activa únicamente la plaza Morelos (sin borrar las demás), agregar vendedor y revisitas, y habilitar precio máximo.
11. Ejecuta `supabase/14_user_profiles_and_gmail.sql` para habilitar perfiles editables, fotos privadas y conexiones Gmail.
12. Si ya hay varias cuentas y quieres asignar otro root manualmente, reemplaza el correo en SQL Editor. Ejecuta esta consulta con una cuenta administrativa de confianza:

```sql
update public.profiles
set role = 'root'
where email = 'root@empresa.com';
```

13. Reinicia la sesión de la app. Root podrá asignar `sales`, `operations` o `administrative` desde la pestaña **Usuarios**.
14. Mantén el registro público deshabilitado hasta completar la migración `23_security_hardening.sql` y asignar el root inicial. Después, en Authentication → Providers → Email, puedes habilitar el registro para que el equipo solicite acceso y quede pendiente de aprobación.
15. Ejecuta `supabase/15_whatsapp_phase1.sql` para crear el esquema de conversaciones de WhatsApp y sus políticas de lectura por rol.
16. Ejecuta `supabase/16_whatsapp_bot_api.sql` para activar las operaciones transaccionales y el límite de solicitudes de la API de n8n.
17. Ejecuta `supabase/17_lead_contact_attempts.sql` para guardar llamadas, WhatsApp, correos y otros intentos de contacto con su fecha/hora.
18. Ejecuta `supabase/18_sales_directory_with_ids.sql` para agrupar el historial de llamadas por vendedor en el dashboard.
19. Ejecuta `supabase/19_lead_followup_assignment.sql` para permitir asignar el seguimiento a otro vendedor sin mover la comisión del dueño original.
20. Ejecuta `supabase/20_lead_client_type.sql` para asegurar la columna de clasificación residencial/empresarial.
21. Ejecuta `supabase/21_lead_price_adjustments.sql` para guardar precio base, ajuste por m², precio final y diferencia por cotización.
22. Ejecuta `supabase/22_quote_document_fields.sql` para guardar los datos editables del formato de cotización PDF.
23. Ejecuta `supabase/23_security_hardening.sql` después de aplicar las migraciones anteriores y antes de habilitar el registro público. En instalaciones existentes, aplícala cuanto antes después de `06`; elimina políticas permisivas heredadas sin borrar las políticas específicas por rol. Si la migración `06` aún no se había aplicado, aplícala primero para restablecer los permisos normales.
24. Ejecuta `supabase/42_lead_generator_cost.sql` para guardar por separado el costo de planta de luz de 220V e incluirlo en los totales de las cotizaciones.
25. En Supabase → Edge Functions → Secrets agrega `N8N_WEBHOOK_URL` y `N8N_WEBHOOK_SECRET` para que los vendedores puedan enviar WhatsApp desde el CRM.
26. Local: configura `VITE_SUPABASE_URL` y `VITE_SUPABASE_ANON_KEY`, luego ejecuta `npm install` y `npm run dev`. En Vercel configura las mismas variables para los entornos que publiques.
27. Para que la atribución histórica siga mostrando nombres cuando una persona cambia de puesto o se da de baja, ejecuta `supabase/49_historical_people_directory.sql` después de las migraciones previas (incluida `supabase/36_user_deactivation.sql`). Este directorio incluye todos los perfiles con puesto y perfiles desactivados; las nuevas asignaciones de seguimiento siguen limitadas a vendedores activos.
28. Para habilitar la papelera y la eliminación definitiva de usuarios, ejecuta `supabase/50_permanently_delete_deactivated_users.sql` después de las migraciones anteriores. Luego despliega `supabase/functions/permanently-delete-deactivated-user` con `supabase functions deploy permanently-delete-deactivated-user` y publica el frontend actualizado en Vercel. Solo root puede usar la papelera y la Edge Function requiere una sesión válida. La purga elimina la cuenta Auth, el perfil, el avatar, conexiones Gmail y atribuciones conocidas; conserva leads y registros operativos/contables anonimizados, pero elimina las solicitudes financieras creadas por la cuenta y las notas de intentos de contacto. Es irreversible. Supabase puede conservar copias de seguridad y registros internos según su política de retención.
29. Para que el dueño de un lead pueda editarlo aunque cambie de departamento, ejecuta `supabase/51_lead_owner_edit_any_role.sql` después de las migraciones anteriores. Root conserva acceso total; los demás solo pueden editar leads asociados a su correo o asignados a su usuario. Operaciones verá la pestaña **Leads**, pero únicamente sus leads propios/asignados.
30. Ejecuta `supabase/58_lead_photos.sql` en Supabase SQL Editor para habilitar la galería privada de fotos por cliente. Las personas aprobadas pueden subir y consultar fotos solo de los clientes que pueden ver; admite JPG, PNG y WebP de hasta 10 MB por imagen.
31. Después de `supabase/47_impermeabilizante_movimientos.sql`, ejecuta `supabase/61_impermeabilizante_colores.sql` para registrar por separado el inventario de cubetas blancas y rojas. Los movimientos antiguos conservan su total sin asignar a un color; en el primer movimiento captura las existencias iniciales de cada color.
32. Ejecuta `supabase/62_application_agenda_details.sql` después de la migración `54_sales_schedule_installations_and_visits.sql` para restaurar el RPC de aplicaciones con horario y mostrar color del impermeabilizante y observaciones en la agenda.

Los leads con estado **Contacto**, **No contestó** o **No interesado** siguen disponibles y editables desde **Leads**, pero no cuentan en dashboards, avisos de seguimiento compartido, alertas, **Hoy** ni en la agenda de seguimiento. Las ventas cerradas tampoco aparecen en la agenda de llamadas ni en **Hoy**.

## Alarmas push de llamadas y citas

Las alarmas push pueden llegar aunque el CRM esté cerrado. El sonido es el predeterminado de Windows/navegador y puede silenciarse con No molestar o con los ajustes de notificaciones. Cada usuario debe activar los avisos en cada navegador/dispositivo. La app también conserva sus alarmas con sonido mientras está abierta.

1. Ejecuta `supabase/43_web_push_reminders.sql` en Supabase SQL Editor.
2. Genera un par de claves VAPID con `npx web-push generate-vapid-keys`. Configura `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `VAPID_SUBJECT` (por ejemplo, `mailto:admin@tu-dominio.com`) y un secreto aleatorio de al menos 32 bytes para `REMINDER_CRON_SECRET` en Supabase → Edge Functions → Secrets. No publiques la clave privada ni el secreto del cron. `SUPABASE_URL` y `SUPABASE_SERVICE_ROLE_KEY` los proporciona Supabase al runtime.
3. Agrega la clave pública VAPID como `VITE_WEB_PUSH_PUBLIC_KEY` en `.env.local` y en las variables de entorno de Vercel. Reinicia `npm run dev` o vuelve a desplegar Vercel para que se incorpore al frontend.
4. Despliega `supabase/functions/reminder-push` y `supabase/functions/dispatch-reminders` con `supabase functions deploy reminder-push` y `supabase functions deploy dispatch-reminders --no-verify-jwt`. La segunda función valida `REMINDER_CRON_SECRET` en cada solicitud.
5. En SQL Editor, guarda la URL del proyecto y el mismo secreto del cron en Supabase Vault:

```sql
select vault.create_secret('https://<project-ref>.supabase.co', 'reminder_project_url');
select vault.create_secret('<el mismo valor de REMINDER_CRON_SECRET>', 'reminder_cron_secret');
```

6. Ejecuta `supabase/44_schedule_web_push.sql`. Programa la revisión cada minuto; los minutos de anticipación elegidos en la campana se aplican también a las notificaciones push.
7. Abre el CRM, pulsa la campana y elige **Activar avisos con CRM cerrado**. Acepta el permiso del navegador. La suscripción se guarda por cuenta y navegador; las llamadas se envían al vendedor asignado al seguimiento o, si no hay uno, al dueño del lead. Las citas se envían al dueño y al vendedor asignado.

Se requiere HTTPS (localhost sirve para desarrollo), conexión a internet y permiso de notificaciones. Si el navegador tiene una opción para continuar ejecutándose en segundo plano, debe estar habilitada para recibir avisos con todas las ventanas cerradas. Windows, el navegador o el modo No molestar pueden silenciar el sonido del sistema. Los avisos push no reproducen un sonido personalizado de la página y no pueden garantizar audio si el sistema operativo silencia las notificaciones. Limita el acceso a la base de datos: `pg_net` conserva temporalmente las cabeceras HTTP en su cola de solicitudes.

En Leads, **Dueño de comisión** conserva el asesor original (`leads.asesor`); **Seguimiento a cargo de** es la persona que dará seguimiento (`leads.followup_assigned_to`). El banner del Dashboard y Leads avisa al dueño original cuando otro vendedor atiende su cliente. La agenda de hoy se agrupa por quien tiene asignado el seguimiento.

En Leads, **Tipo de cliente** usa `leads.tipo_aplicacion`: `Residencial` o `Empresarial`. Los datos importados conservan su valor; los registros sin clasificación se pueden actualizar desde la fila y filtrar como **Sin clasificar**.

En las cotizaciones, **Sistema / presentación** usa una sola selección. El ajuste por m² se guarda en cada lead junto con el precio base, precio final y diferencia total calculada después del mínimo; el reporte muestra al cliente solo el precio final. Las especificaciones y observaciones del servicio se pueden editar, se guardan en el cliente y aparecen en el PDF.

## Permisos
- `root`: todos los módulos, aprobación de usuarios y auditoría.
- `sales`: dashboard comercial, todos los leads e Inbox; consulta mantenimiento y reportes técnicos de garantía, y puede crear/editar reportes que haya creado. Puede consultar precios. Solo puede editar/eliminar leads propios o asignados para seguimiento.
- `operations`: visitas, instalaciones e inventario operativo.
- `administrative`: lectura de todos los módulos; puede crear leads y editar tarifas, productos, inventario, visitas, instalaciones, cierres, finanzas y caja chica. También puede eliminar movimientos del libro de ingresos/egresos, pero no de caja chica. No edita ni elimina leads existentes.
- `manager` (gerente): consulta y reportes; puede crear leads, pero no editar ni eliminar registros existentes.
- Gerente, Administrativo y Ventas pueden consultar y generar/abrir PDFs de reportes de garantía. Ventas crea y edita los que registró; Administrativo y root pueden crear y editar todos.

Los cambios de filas se registran en `public.security_events`, visible solo para root. Los intentos de inicio de sesión fallidos se consultan en Supabase Auth Logs. Los rechazos de políticas RLS y eventos de infraestructura requieren un Log Drain para centralizarlos; no se pueden registrar de forma confiable desde el navegador. La bitácora de la app guarda metadatos, no el contenido completo de los registros.

## Perfil y conexión Gmail
1. En Google Cloud configura un OAuth Client ID tipo Web y agrega como URI de redirección autorizada `https://<project-ref>.supabase.co/functions/v1/gmail-connect`.
2. Habilita la pantalla de consentimiento OAuth y agrega como usuarios de prueba a quienes conectarán su correo. La integración solicita `gmail.readonly` y `gmail.send`; Google puede requerir verificación para publicar estos permisos.
3. En Supabase → Edge Functions → Secrets configura `GMAIL_OAUTH_CLIENT_ID`, `GMAIL_OAUTH_CLIENT_SECRET`, `GMAIL_OAUTH_STATE_SECRET`, `GMAIL_TOKEN_ENCRYPTION_KEY` y `APP_URL`. `APP_URL` debe ser el origen exacto del CRM. La clave de cifrado debe ser 32 bytes codificados en Base64; genera y conserva los secretos fuera del cliente.
4. Despliega con `supabase functions deploy gmail-connect --no-verify-jwt`. El callback OAuth llega sin JWT; la función verifica por sí misma la sesión para acciones de usuario y firma/valida el estado del callback.

Las fotos se guardan en un bucket privado, y cada usuario solo puede cambiar sus propios datos. Los refresh tokens Gmail se cifran en servidor y nunca se devuelven al navegador.

## WhatsApp con n8n · Fase 2
La API vive en Supabase Edge Functions: `https://<project-ref>.supabase.co/functions/v1/bot-api`. Configura `CRM_API_KEY` en Supabase → Edge Functions → Secrets. Supabase proporciona `SUPABASE_URL` y `SUPABASE_SERVICE_ROLE_KEY` al runtime de la función; no las agregues al frontend ni al repositorio. `N8N_WEBHOOK_URL` y `N8N_WEBHOOK_SECRET` se usarán en la Fase 3 para mensajes iniciados por vendedores.

Despliega después de aplicar `supabase/15_whatsapp_phase1.sql` y `supabase/16_whatsapp_bot_api.sql`:

```sh
supabase functions deploy bot-api
```

La API limita a 120 solicitudes por minuto y por IP. Ejemplos para Bash o Git Bash:

Para consultar aplicaciones, visitas técnicas, visitas de garantía y mantenimientos agendados, consulta [GUIA_N8N_AGENDA_WHATSAPP.md](./GUIA_N8N_AGENDA_WHATSAPP.md). Esta integración usa una clave separada y envía datos de clientes solo al grupo interno autorizado configurado en n8n.

```sh
export SUPABASE_URL="https://<project-ref>.supabase.co"
export CRM_API_KEY="<CRM_API_KEY>"

# Ingresar un mensaje. Repite exactamente esta petición para probar que el wa_message_id no duplica.
curl -X POST "$SUPABASE_URL/functions/v1/bot-api/messages" \
	-H "x-api-key: $CRM_API_KEY" -H "Content-Type: application/json" \
	-d '{"phone":"+5215551234567","name":"Cliente de prueba","wa_message_id":"wamid.test-001","direction":"in","sender":"cliente","type":"text","body":"Hola","is_test":true}'

# Registrar handoff.
curl -X POST "$SUPABASE_URL/functions/v1/bot-api/events" \
	-H "x-api-key: $CRM_API_KEY" -H "Content-Type: application/json" \
	-d '{"phone":"+5215551234567","type":"handoff","payload":{"origen":"n8n"}}'

# Consultar si n8n debe responder. El signo + debe ir codificado como %2B.
curl --path-as-is "$SUPABASE_URL/functions/v1/bot-api/conversations/%2B5215551234567/state" \
	-H "x-api-key: $CRM_API_KEY"

# API key incorrecta: debe responder 401.
curl -i "$SUPABASE_URL/functions/v1/bot-api/conversations/%2B5215551234567/state" \
	-H "x-api-key: incorrecta"
```

## Conversaciones para vendedores · Fase 3
Despliega la API autenticada con `supabase functions deploy crm-conversations`. Todas las rutas requieren la sesión de Supabase del usuario. La URL base es `https://<project-ref>.supabase.co/functions/v1/crm-conversations`:

- `GET /conversations`: filtros `status`, `assigned_to`, `desde`, `hasta` y `q`; Ventas solo recibe sus conversaciones asignadas. Los chats de prueba se excluyen por defecto; usa `?test=true` solo para consultarlos.
- `GET /conversations/{id}`: mensajes, eventos y datos del lead.
- `PATCH /conversations/{id}/lead`: edita `lead` y opcionalmente `assigned_to`.
- `POST /conversations/{id}/status`: acepta `bot`, `humano` o `cerrada` y registra pausa/reanudación.
- `POST /conversations/{id}/send`: acepta `{ "text": "..." }`, reenvía por `N8N_WEBHOOK_URL` con `x-secret` y devuelve `409` si ya pasó la ventana de 24 horas. n8n debe devolver `wa_message_id` en su JSON de respuesta para conservar el mismo ID en el historial.

## Google Calendar y avisos
1. Habilita **Google Calendar API** en el proyecto de Google Cloud. Si `gcloud services enable` responde `429 RESOURCE_EXHAUSTED`, revisa primero si Calendar API ya aparece habilitada y vuelve a intentar una sola vez cuando se libere el límite de solicitudes.
2. Configura la pantalla OAuth como **Externa**, agrega el correo del jefe como usuario de prueba y crea un OAuth Client ID tipo Web. Agrega `https://developers.google.com/oauthplayground` como URI de redirección autorizada.
3. En OAuth Playground → ⚙, activa **Use your own OAuth credentials** y pega el Client ID/Secret. Autoriza `https://www.googleapis.com/auth/calendar.events` usando la cuenta del jefe y canjea el código por tokens. Conserva el **Refresh Token** en secreto. En modo Testing, los refresh tokens con permisos de Calendar expiran a los 7 días; para uso continuo configura la publicación/verificación OAuth de Google.
4. Obtén el Calendar ID del calendario del jefe (puede ser `primary`) y verifica un remitente en Resend.
5. En Supabase → Edge Functions → Secrets configura `GOOGLE_OAUTH_CLIENT_ID`, `GOOGLE_OAUTH_CLIENT_SECRET`, `GOOGLE_OAUTH_REFRESH_TOKEN`, `GOOGLE_CALENDAR_ID`, `BOSS_EMAIL`, `RESEND_API_KEY` y `NOTIFICATION_FROM_EMAIL`. Nunca guardes estos valores en React ni los compartas por chat.
6. Despliega desde la raíz del proyecto: `supabase functions deploy schedule-confirmed-lead`. Supabase proporciona `SUPABASE_URL`, `SUPABASE_ANON_KEY` y `SUPABASE_SERVICE_ROLE_KEY` a la función.

Al cambiar un lead a **Confirmado**, el CRM pide fecha, duración y lugar. Luego crea o actualiza el evento de Google Calendar y notifica al jefe y al vendedor asignado. Los errores del correo dejan la cita guardada y permiten reintentar sin duplicar el evento.


## Cierres, finanzas, aplicaciones, mantenimiento e inventario químico (migraciones 24–33)
Ejecuta en orden, después de `23_security_hardening.sql` y revisando antes cuáles ya están aplicadas:

24. `24_manager_role_and_sales_scope.sql`: rol `manager` y permisos base de lectura/escritura por perfil; Ventas inicialmente ve leads, visitas, obras e historial de contacto propios. Ventas deja de leer garantías.
25. `25_finance_ledger.sql`: categorías libres (fijo/variable), libro de ingresos y egresos y bucket privado `comprobantes` (comprobante opcional).
26. `26_visits_closings_and_installations.sql`: al pasar un lead a **Visita** se crea la visita; al pasar a **Venta cerrada** se crea un cierre pendiente. Administrativo confirma agenda y anticipo (recibido, perdonado con motivo o pendiente) y **hasta entonces** se crea la obra en Instalaciones. Un anticipo recibido se registra solo como ingreso. Incluye recuperación de leads que ya estaban en esos estados. Administrativo también puede editar Visitas e Instalaciones.
27. `27_petty_cash.sql`: caja chica y viáticos. Los viáticos y gastos generan solos un egreso en el libro; reposición y devolución no cuentan como gasto.
28. `28_barrel_level_measurements.sql`: el técnico captura la altura medida con regla (cm) y el sistema calcula litros con la capacidad y altura de cada barril (por defecto 200 L y 100 cm; editables por barril). Mínimos de isocianato y poliol en `stock_minimos` (0 = sin aviso).
29. `29_supplies_inventory.sql`: EPP, herramientas y consumibles con cantidad y mínimo.
30. `30_finance_reports.sql`: vista mensual para Reportes y exportación a CSV para el contador.
31. `31_manager_admin_lead_creation.sql`: permite a Gerente y Administrativo crear leads; no habilita la edición ni eliminación de leads existentes.
32. `32_applications_calendar_and_maintenance.sql`: calendario de aplicaciones y mantenimientos recurrentes cada 2, 3 o 4 años. Permite registrar una aplicación desde un lead con venta cerrada o capturar un nuevo cliente.
33. `33_chemical_consumption_by_height.sql`: formulario de salidas de isocianato y resina por centímetros consumidos, historial y actualización automática de litros restantes y gráfica de mínimos de compra.
34. `34_service_breakdowns.sql`: tabla `service_breakdowns` para guardar los "Desgloses de servicios profesionales" (pestaña **Desglose**, roles `root`, `sales`, `administrative` y `manager`). Es opcional: el formulario y el PDF funcionan sin ella; solo habilita Guardar y la lista de guardados. Ventas ve solo los suyos; root, administrativo y gerente ven todos.
39. `39_warranty_report_workflow.sql`: historial de reportes técnicos de garantía, bucket privado para PDFs/fotografías y permisos de consulta para Ventas/Gerente; inicialmente solo Administrativo y root podían guardar o modificar reportes. Ejecutar después de las migraciones `24`–`38`.
40. `40_sales_all_leads_read.sql`: permite a Ventas consultar todos los leads sin ampliar permisos para editarlos/eliminarlos, registrar intentos de contacto ni consultar visitas/obras de leads ajenos.
41. `41_sales_warranty_admin_finance_delete.sql`: permite a Ventas crear/editar sus propios reportes técnicos y adjuntos; permite a Administrativo eliminar movimientos del libro y sus comprobantes. Si se usa el flujo de solicitudes, la migración `45` reemplaza la eliminación directa de Administrativo.
45. `45_finance_change_requests.sql`: ejecutar después de las migraciones `25`, `27`, `30` y `41`. Administrativo puede solicitar cambios o eliminación de movimientos del libro y caja chica; Gerente y Root pueden revisar, editar la propuesta antes de aprobar, aceptar o rechazar, también en bloque. Las solicitudes pendientes se excluyen temporalmente de los saldos, resúmenes y exportaciones; las aprobaciones conservan el movimiento como anulado y dejan historial de la decisión.
46. `46_lead_quote_sent.sql`: agrega el indicador persistente **Cotizacion enviada** a la tabla de Leads.

Para dar el rol de gerente, root lo asigna desde **Usuarios** (Gerente · consulta y reportes). No requiere cambios en las Edge Functions ni nuevos secretos.
