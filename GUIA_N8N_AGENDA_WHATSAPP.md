# Agenda del CRM por WhatsApp: Supabase + n8n

Este flujo consulta la agenda de una fecha en el CRM y envía al grupo autorizado los datos registrados de aplicaciones, visitas técnicas, visitas de garantía y mantenimientos:

```text
n8n (Schedule Trigger) → Supabase Edge Function scheduled-agenda → WhatsApp/OpenWha
```

La respuesta contiene nombres, domicilios y detalles operativos de clientes. Usa una clave exclusiva para esta función, guárdala solo en Supabase y en las credenciales protegidas de n8n, y configura el envío únicamente al grupo interno autorizado. No uses `SUPABASE_SERVICE_ROLE_KEY` en n8n, OpenWha o el frontend.

## 1. Requisitos de la base de datos y despliegue

La agenda usa `obras`, `visitas` y `garantias`. Confirma que las migraciones aplicables estén ejecutadas, en particular:

- `supabase/26_visits_closings_and_installations.sql`
- `supabase/32_applications_calendar_and_maintenance.sql`
- `supabase/52_visit_types_calendar.sql`

Desde PowerShell en la raíz del proyecto:

```powershell
supabase login
supabase link --project-ref <PROJECT_REF>
node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"
```

Genera una clave nueva, consérvala en un gestor de contraseñas y configúrala como secreto de Edge Function:

```powershell
supabase secrets set SCHEDULED_AGENDA_API_KEY="<CLAVE_ALEATORIA>"
supabase functions deploy scheduled-agenda
```

La URL queda así:

```text
https://<PROJECT_REF>.supabase.co/functions/v1/scheduled-agenda
```

La función requiere `x-agenda-key`. La clave no debe incluirse en el workflow exportado sin protección, en el repositorio ni en variables de Vercel. Supabase proporciona `SUPABASE_URL` y `SUPABASE_SERVICE_ROLE_KEY` al runtime de la función.

## 2. Probar una fecha desde PowerShell

Usa una credencial protegida o una variable local temporal para la clave. No la pegues en chats ni capturas:

```powershell
$headers = @{
  "x-agenda-key" = "<SCHEDULED_AGENDA_API_KEY>"
}
Invoke-RestMethod `
  -Method Get `
  -Uri "https://<PROJECT_REF>.supabase.co/functions/v1/scheduled-agenda?fecha=2026-12-02" `
  -Headers $headers
```

`fecha` es opcional; si se omite, la función consulta el día actual de `America/Mexico_City`. La respuesta contiene:

- `eventos`: campos estructurados de cada registro.
- `mensajes`: textos listos para enviar, divididos para que cada mensaje no supere 3500 caracteres.
- `total`, `fecha` y `zona_horaria`.

Los registros de visitas se devuelven con la hora almacenada. Las aplicaciones y los mantenimientos solo guardan fecha, no hora; el mensaje lo indica explícitamente en vez de inventar un horario.

## 3. Workflow de n8n

1. Crea un workflow con `Schedule Trigger`, `HTTP Request` y el nodo de envío de WhatsApp/OpenWha de tu instancia.
2. Programa el horario deseado y establece `America/Mexico_City` como zona horaria del workflow.
3. En `HTTP Request`, configura:
   - **Method:** `GET`
   - **URL:** `https://<PROJECT_REF>.supabase.co/functions/v1/scheduled-agenda`
   - **Header:** `x-agenda-key` con una credencial protegida que tenga el valor de `SCHEDULED_AGENDA_API_KEY`.
   - **Query parameter opcional:** `fecha` con la fecha de consulta en formato `YYYY-MM-DD`. Si no se incluye, se consulta hoy en hora de Ciudad de México.
4. Divide la salida `mensajes` en elementos individuales (por ejemplo, con **Split Out**) y conecta cada elemento al nodo de envío. Usa el texto de cada elemento como cuerpo del mensaje; en una salida dividida de n8n normalmente se referencia como `{{$json.mensajes}}`.
5. En el campo de destinatario configura el **identificador del grupo interno autorizado** según el formato requerido por tu nodo/proveedor. No uses un número personal ni un grupo público. La API solo entrega los datos; n8n/OpenWha determina el destinatario.
6. Prueba primero en un grupo interno pequeño con datos reales autorizados. Revisa el resultado y las ejecuciones en n8n antes de activar la programación.

Los nombres de campos y el formato del ID de grupo varían entre nodos/versiones de OpenWha. Usa el selector de destinatario o la documentación de la instancia; no inventes un endpoint HTTP de proveedor.

## Privacidad y diagnóstico

- La clave `SCHEDULED_AGENDA_API_KEY` autoriza la lectura de nombres y domicilios de la agenda. Limita quién puede consultarla y rota la clave si se expone.
- No copies la clave de servicio de Supabase a n8n. La Edge Function consulta la BD desde el servidor.
- La respuesta no incluye teléfono ni correo del cliente, porque no son necesarios para mostrar la agenda.
- Si una instalación no tiene hora capturada, la API informa que la BD solo guarda la fecha; no hay forma de extraer una hora que nunca fue registrada.
- `401`: revisa que `x-agenda-key` coincida con el secreto de Supabase.
- `503`: falta configurar el secreto o las variables gestionadas por Supabase.
- `500`: revisa los logs de `scheduled-agenda` y confirma que se aplicaron las migraciones de agenda.
- `422`: hay más de 500 eventos de una misma categoría para la fecha; se rechaza la respuesta para evitar enviar una agenda incompleta.
