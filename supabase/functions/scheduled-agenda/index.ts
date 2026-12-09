import { createClient } from 'npm:@supabase/supabase-js@2.49.1';

const TIME_ZONE = 'America/Mexico_City';
const MAX_EVENTS_PER_TYPE = 500;
const MAX_MESSAGE_LENGTH = 3500;

type AgendaEvent = {
  id: string;
  tipo: string;
  cliente: string | null;
  fecha: string;
  hora: string | null;
  direccion: string | null;
  folio: string | null;
  sistema: string | null;
  area_m2: number | null;
  vendedor: string | null;
  tecnico: string | null;
  status: string | null;
  notas: string | null;
  intervalo_mantenimiento_anios: number | null;
  ultimo_mantenimiento: string | null;
  mensaje: string;
};

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      'Cache-Control': 'no-store',
      'Content-Type': 'application/json',
    },
  });
}

function dateKey(value: Date) {
  const parts = new Intl.DateTimeFormat('en', {
    timeZone: TIME_ZONE,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
  }).formatToParts(value);
  const part = (type: string) => parts.find(item => item.type === type)?.value;
  const year = part('year');
  const month = part('month');
  const day = part('day');
  if (!year || !month || !day) throw new Error('No se pudo determinar la fecha local.');
  return `${year}-${month}-${day}`;
}

function isValidDate(value: string) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
  const parsed = new Date(`${value}T00:00:00.000Z`);
  return !Number.isNaN(parsed.getTime()) && parsed.toISOString().slice(0, 10) === value;
}

function nextDate(value: string) {
  const parsed = new Date(`${value}T00:00:00.000Z`);
  parsed.setUTCDate(parsed.getUTCDate() + 1);
  return parsed.toISOString().slice(0, 10);
}

function localMidnightAsUtc(value: string) {
  const target = Date.parse(`${value}T00:00:00.000Z`);
  const parts = new Intl.DateTimeFormat('en', {
    timeZone: TIME_ZONE,
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
    hourCycle: 'h23',
  }).formatToParts(new Date(target));
  const part = (type: string) => Number(parts.find(item => item.type === type)?.value);
  const displayedAsUtc = Date.UTC(
    part('year'), part('month') - 1, part('day'),
    part('hour'), part('minute'), part('second'),
  );
  return new Date(target + target - displayedAsUtc).toISOString();
}

async function matchesSecret(provided: string, expected: string) {
  const encoder = new TextEncoder();
  const [left, right] = await Promise.all([
    crypto.subtle.digest('SHA-256', encoder.encode(provided)),
    crypto.subtle.digest('SHA-256', encoder.encode(expected)),
  ]);
  const actual = new Uint8Array(left);
  const wanted = new Uint8Array(right);
  let difference = 0;
  for (let index = 0; index < actual.length; index += 1) difference |= actual[index] ^ wanted[index];
  return difference === 0;
}

function text(value: unknown): string | null {
  return typeof value === 'string' && value.trim() ? value.trim() : null;
}

function relatedRecord(value: unknown): Record<string, unknown> {
  if (Array.isArray(value)) return (value[0] || {}) as Record<string, unknown>;
  return value && typeof value === 'object' ? value as Record<string, unknown> : {};
}

function formatDate(value: string) {
  return new Intl.DateTimeFormat('es-MX', {
    timeZone: TIME_ZONE,
    dateStyle: 'full',
  }).format(new Date(`${value}T12:00:00.000Z`));
}

function formatTime(value: string | null) {
  if (!value) return null;
  return new Intl.DateTimeFormat('en-GB', {
    timeZone: TIME_ZONE,
    hour: '2-digit',
    minute: '2-digit',
    hourCycle: 'h23',
  }).format(new Date(value));
}

function makeMessage(event: Omit<AgendaEvent, 'mensaje'>) {
  const fields = [
    `📌 ${event.tipo}`,
    `Cliente: ${event.cliente || 'Sin nombre'}`,
    `Fecha: ${formatDate(event.fecha)}`,
    `Hora: ${event.hora || 'No capturada (la base de datos solo guarda la fecha)'}`,
    event.direccion ? `Dirección: ${event.direccion}` : null,
    event.folio ? `Folio: ${event.folio}` : null,
    event.sistema ? `Sistema / detalle: ${event.sistema}` : null,
    event.area_m2 != null ? `Superficie: ${event.area_m2} m²` : null,
    event.vendedor ? `Vendedor: ${event.vendedor}` : null,
    event.tecnico ? `Técnico: ${event.tecnico}` : null,
    event.status ? `Estado: ${event.status}` : null,
    event.intervalo_mantenimiento_anios != null
      ? `Intervalo de mantenimiento: cada ${event.intervalo_mantenimiento_anios} años`
      : null,
    event.ultimo_mantenimiento ? `Último mantenimiento: ${event.ultimo_mantenimiento}` : null,
    event.notas ? `Detalles: ${event.notas}` : null,
  ];
  return fields.filter(Boolean).join('\n');
}

function splitMessages(events: AgendaEvent[]) {
  const messages: string[] = [];
  let current = '';
  for (const event of events) {
    if (event.mensaje.length > MAX_MESSAGE_LENGTH) {
      throw new Error('Un registro de agenda excede el tamaño permitido para enviarse por WhatsApp.');
    }
    const combined = current ? `${current}\n\n${event.mensaje}` : event.mensaje;
    if (combined.length > MAX_MESSAGE_LENGTH) {
      messages.push(current);
      current = event.mensaje;
    } else {
      current = combined;
    }
  }
  if (current) messages.push(current);
  return messages;
}

Deno.serve(async request => {
  if (request.method !== 'GET') return json({ error: 'Método no permitido.' }, 405);

  const expectedSecret = Deno.env.get('SCHEDULED_AGENDA_API_KEY');
  if (!expectedSecret) return json({ error: 'Falta configurar la clave de acceso a la agenda.' }, 503);
  if (!await matchesSecret(request.headers.get('x-agenda-key') || '', expectedSecret)) {
    return json({ error: 'No autorizado.' }, 401);
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!supabaseUrl || !serviceRoleKey) {
    return json({ error: 'La función no está configurada.' }, 503);
  }

  const params = new URL(request.url).searchParams;
  const requestedDate = params.get('fecha') || dateKey(new Date());
  if (!isValidDate(requestedDate)) {
    return json({ error: 'fecha debe tener el formato YYYY-MM-DD y ser una fecha válida.' }, 400);
  }

  try {
    const admin = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const endDate = nextDate(requestedDate);
    const startTime = localMidnightAsUtc(requestedDate);
    const endTime = localMidnightAsUtc(endDate);
    const [worksResult, visitsResult, warrantiesResult] = await Promise.all([
      admin.from('obras')
        .select('id,folio,cliente,direccion,sistema,m2,vendedor,status,programacion')
        .eq('programacion', requestedDate)
        .limit(MAX_EVENTS_PER_TYPE + 1),
      admin.from('visitas')
        .select('id,lead_id,tipo,cliente,tecnico,ubicacion,programacion,status,notas,lead:leads(folio,direccion,ciudad,sistema,presentacion,area_m2)')
        .gte('programacion', startTime)
        .lt('programacion', endTime)
        .neq('status', 'cancelada')
        .order('programacion', { ascending: true })
        .limit(MAX_EVENTS_PER_TYPE + 1),
      admin.from('garantias')
        .select('id,obra_id,cliente,folio,sistema,proximo_mtto,status,intervalo_anios,ultimo_mtto,obra:obras(direccion,sistema,m2,vendedor)')
        .eq('proximo_mtto', requestedDate)
        .limit(MAX_EVENTS_PER_TYPE + 1),
    ]);

    if (worksResult.error || visitsResult.error || warrantiesResult.error) {
      console.error('scheduled-agenda query failed:', {
        works: worksResult.error?.message,
        visits: visitsResult.error?.message,
        warranties: warrantiesResult.error?.message,
      });
      return json({ error: 'No se pudo consultar la agenda. Verifica las migraciones de agenda aplicadas.' }, 500);
    }

    if (
      (worksResult.data?.length || 0) > MAX_EVENTS_PER_TYPE
      || (visitsResult.data?.length || 0) > MAX_EVENTS_PER_TYPE
      || (warrantiesResult.data?.length || 0) > MAX_EVENTS_PER_TYPE
    ) {
      return json({ error: 'La agenda de esta fecha excede el máximo de registros por categoría.' }, 422);
    }

    const events: AgendaEvent[] = [];
    for (const work of worksResult.data || []) {
      const event: Omit<AgendaEvent, 'mensaje'> = {
        id: work.id,
        tipo: 'Aplicación',
        cliente: text(work.cliente),
        fecha: work.programacion,
        hora: null,
        direccion: text(work.direccion),
        folio: text(work.folio),
        sistema: text(work.sistema),
        area_m2: work.m2 == null ? null : Number(work.m2),
        vendedor: text(work.vendedor),
        tecnico: null,
        status: text(work.status),
        notas: null,
        intervalo_mantenimiento_anios: null,
        ultimo_mantenimiento: null,
      };
      events.push({ ...event, mensaje: makeMessage(event) });
    }

    for (const visit of visitsResult.data || []) {
      const lead = relatedRecord(visit.lead);
      const event: Omit<AgendaEvent, 'mensaje'> = {
        id: visit.id,
        tipo: visit.tipo === 'garantia' ? 'Visita de garantía' : 'Visita técnica',
        cliente: text(visit.cliente),
        fecha: dateKey(new Date(visit.programacion)),
        hora: formatTime(visit.programacion),
        direccion: text(visit.ubicacion)
          || [text(lead.direccion), text(lead.ciudad)].filter(Boolean).join(', ')
          || null,
        folio: text(lead.folio),
        sistema: text(lead.sistema) || text(lead.presentacion),
        area_m2: lead.area_m2 == null ? null : Number(lead.area_m2),
        vendedor: null,
        tecnico: text(visit.tecnico),
        status: text(visit.status),
        notas: text(visit.notas),
        intervalo_mantenimiento_anios: null,
        ultimo_mantenimiento: null,
      };
      events.push({ ...event, mensaje: makeMessage(event) });
    }

    for (const warranty of warrantiesResult.data || []) {
      const work = relatedRecord(warranty.obra);
      const event: Omit<AgendaEvent, 'mensaje'> = {
        id: warranty.id,
        tipo: 'Mantenimiento de garantía',
        cliente: text(warranty.cliente),
        fecha: warranty.proximo_mtto,
        hora: null,
        direccion: text(work.direccion),
        folio: text(warranty.folio),
        sistema: text(warranty.sistema) || text(work.sistema),
        area_m2: work.m2 == null ? null : Number(work.m2),
        vendedor: text(work.vendedor),
        tecnico: null,
        status: text(warranty.status),
        notas: null,
        intervalo_mantenimiento_anios: warranty.intervalo_anios == null ? null : Number(warranty.intervalo_anios),
        ultimo_mantenimiento: text(warranty.ultimo_mtto),
      };
      events.push({ ...event, mensaje: makeMessage(event) });
    }

    events.sort((left, right) => {
      const leftTime = left.hora ? Date.parse(`${left.fecha}T${left.hora}`) : Date.parse(`${left.fecha}T00:00`);
      const rightTime = right.hora ? Date.parse(`${right.fecha}T${right.hora}`) : Date.parse(`${right.fecha}T00:00`);
      return leftTime - rightTime;
    });

    const messages = splitMessages(events);
    return json({
      fecha: requestedDate,
      zona_horaria: TIME_ZONE,
      total: events.length,
      eventos: events,
      mensajes: messages.length ? messages : [`Agenda CRM · ${formatDate(requestedDate)}\nNo hay eventos programados.`],
    });
  } catch (error) {
    console.error('scheduled-agenda failed:', error);
    return json({ error: 'No se pudo generar la agenda.' }, 500);
  }
});
