export const DASHBOARD_EXCLUDED_LEAD_STATUSES = ['contactado', 'sin_respuesta', 'no'];

export const DASHBOARD_EXCLUSION_NOTICE = 'Contacto, No contestó y No interesado siguen disponibles en Leads, pero no cuentan en dashboards ni avisos de seguimiento.';

export const isDashboardCountableLead = lead => !DASHBOARD_EXCLUDED_LEAD_STATUSES.includes(lead?.status);
