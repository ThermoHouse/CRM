import {useEffect, useMemo, useState} from 'react';
import {sb} from './supabase';
import {ConfirmDialog} from './ui';

const todayInput = () => {
  const d = new Date();
  const pad = n => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
};

const num = v => {
  const n = Number(v);
  return Number.isFinite(n) ? n : 0;
};
const fmt = v => Number(v || 0).toLocaleString('es-MX', {maximumFractionDigits: 2});
const showDate = v => (v ? String(v).slice(0, 10) : '—');
const COLORS = [
  {key: 'blanco', label: 'Blanca', initial: 'inventario_inicial_blanco', entry: 'entrada_blanco', exit: 'salida_blanco', final: 'inventario_final_blanco'},
  {key: 'rojo', label: 'Roja', initial: 'inventario_inicial_rojo', entry: 'entrada_rojo', exit: 'salida_rojo', final: 'inventario_final_rojo'},
];

const emptyForm = (nextNumero, initialWhite = 0, initialRed = 0) => ({
  colorTracking: true,
  numero: nextNumero || 1,
  fecha: todayInput(),
  inventario_inicial: 0,
  entrada_cubetas: 0,
  salida_cubetas: 0,
  inventario_final: 0,
  inventario_inicial_blanco: initialWhite,
  entrada_blanco: 0,
  salida_blanco: 0,
  inventario_final_blanco: initialWhite,
  inventario_inicial_rojo: initialRed,
  entrada_rojo: 0,
  salida_rojo: 0,
  inventario_final_rojo: initialRed,
  comentario: '',
});

export default function ImpermeabilizanteControl({canEdit = false, isRoot = false}) {
  const [rows, setRows] = useState([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [missingTable, setMissingTable] = useState(false);
  const [missingColorColumns, setMissingColorColumns] = useState(false);
  const [form, setForm] = useState(null);
  const [busy, setBusy] = useState(false);
  const [pendingDelete, setPendingDelete] = useState(null);

  const load = async () => {
    setLoading(true);
    setError('');
    const {data, error: loadError} = await sb
      .from('impermeabilizante_movimientos')
      .select('*, inventario_inicial_blanco, entrada_blanco, salida_blanco, inventario_final_blanco, inventario_inicial_rojo, entrada_rojo, salida_rojo, inventario_final_rojo')
      .order('fecha', {ascending: false})
      .order('numero', {ascending: false})
      .order('created_at', {ascending: false});
    if (loadError) {
      const msg = loadError.message || 'No se pudieron cargar los movimientos.';
      const missing = loadError.code === '42P01' || /relation .* does not exist/i.test(msg) || /impermeabilizante_movimientos/i.test(msg) && /schema cache|not find|does not exist/i.test(msg);
      const missingColors = !missing && COLORS.some(color => msg.includes(color.initial) || msg.includes(color.entry) || msg.includes(color.exit) || msg.includes(color.final));
      setMissingTable(missing);
      setMissingColorColumns(missingColors);
      setError(missing || missingColors ? '' : msg);
      setRows([]);
    } else {
      setMissingTable(false);
      setMissingColorColumns(false);
      setRows(data || []);
    }
    setLoading(false);
  };

  useEffect(() => {
    load();
  }, []);

  const nextNumero = useMemo(() => (rows.reduce((m, r) => Math.max(m, Number(r.numero) || 0), 0) || 0) + 1, [rows]);
  const resumen = useMemo(() => {
    const ultimo = rows.find(row => COLORS.some(color => row[color.final] != null));
    const entradas = COLORS.reduce((sum, color) => sum + rows.reduce((total, row) => total + num(row[color.entry]), 0), 0);
    const salidas = COLORS.reduce((sum, color) => sum + rows.reduce((total, row) => total + num(row[color.exit]), 0), 0);
    return {
      entradas,
      salidas,
      movimientos: rows.length,
      blanco: ultimo ? num(ultimo.inventario_final_blanco) : 0,
      rojo: ultimo ? num(ultimo.inventario_final_rojo) : 0,
      anteriorSinClasificar: !ultimo && rows.length ? num(rows[0].inventario_final) : null,
    };
  }, [rows]);

  const openNew = () => {
    setError('');
    const ultimo = rows.find(row => COLORS.some(color => row[color.final] != null));
    setForm(emptyForm(nextNumero, num(ultimo?.inventario_final_blanco), num(ultimo?.inventario_final_rojo)));
  };
  const openEdit = row => {
    setError('');
    setForm({
      id: row.id,
      colorTracking: COLORS.some(color => row[color.final] != null),
      numero: row.numero ?? '',
      fecha: row.fecha || todayInput(),
      inventario_inicial: row.inventario_inicial ?? 0,
      entrada_cubetas: row.entrada_cubetas ?? 0,
      salida_cubetas: row.salida_cubetas ?? 0,
      inventario_final: row.inventario_final ?? 0,
      inventario_inicial_blanco: row.inventario_inicial_blanco ?? 0,
      entrada_blanco: row.entrada_blanco ?? 0,
      salida_blanco: row.salida_blanco ?? 0,
      inventario_final_blanco: row.inventario_final_blanco ?? 0,
      inventario_inicial_rojo: row.inventario_inicial_rojo ?? 0,
      entrada_rojo: row.entrada_rojo ?? 0,
      salida_rojo: row.salida_rojo ?? 0,
      inventario_final_rojo: row.inventario_final_rojo ?? 0,
      comentario: row.comentario || '',
    });
  };

  const set = key => event => {
    const value = event.target.value;
    setForm(current => {
      const next = {...current, [key]: value};
      if (['inventario_inicial', 'entrada_cubetas', 'salida_cubetas'].includes(key)) {
        const inicial = num(key === 'inventario_inicial' ? value : next.inventario_inicial);
        const entrada = num(key === 'entrada_cubetas' ? value : next.entrada_cubetas);
        const salida = num(key === 'salida_cubetas' ? value : next.salida_cubetas);
        next.inventario_final = Number((inicial + entrada - salida).toFixed(2));
      }
      const color = COLORS.find(item => [item.initial, item.entry, item.exit].includes(key));
      if (color) {
        next.colorTracking = true;
        const inicial = num(key === color.initial ? value : next[color.initial]);
        const entrada = num(key === color.entry ? value : next[color.entry]);
        const salida = num(key === color.exit ? value : next[color.exit]);
        next[color.final] = Number((inicial + entrada - salida).toFixed(2));
      }
      return next;
    });
  };

  const save = async event => {
    event.preventDefault();
    if (!form) return;
    const insufficientStock = COLORS.find(color => num(form[color.final]) < 0);
    if (insufficientStock) {
      setError(`Las salidas de cubetas ${insufficientStock.label.toLowerCase()} no pueden superar las existencias.`);
      return;
    }
    setBusy(true);
    setError('');
    try {
      const payload = {
        numero: Math.max(1, parseInt(form.numero, 10) || 1),
        fecha: form.fecha || todayInput(),
        inventario_inicial: form.colorTracking ? num(form.inventario_inicial_blanco) + num(form.inventario_inicial_rojo) : num(form.inventario_inicial),
        entrada_cubetas: form.colorTracking ? num(form.entrada_blanco) + num(form.entrada_rojo) : num(form.entrada_cubetas),
        salida_cubetas: form.colorTracking ? num(form.salida_blanco) + num(form.salida_rojo) : num(form.salida_cubetas),
        inventario_final: form.colorTracking ? num(form.inventario_final_blanco) + num(form.inventario_final_rojo) : num(form.inventario_final),
        inventario_inicial_blanco: form.colorTracking ? num(form.inventario_inicial_blanco) : null,
        entrada_blanco: form.colorTracking ? num(form.entrada_blanco) : null,
        salida_blanco: form.colorTracking ? num(form.salida_blanco) : null,
        inventario_final_blanco: form.colorTracking ? num(form.inventario_final_blanco) : null,
        inventario_inicial_rojo: form.colorTracking ? num(form.inventario_inicial_rojo) : null,
        entrada_rojo: form.colorTracking ? num(form.entrada_rojo) : null,
        salida_rojo: form.colorTracking ? num(form.salida_rojo) : null,
        inventario_final_rojo: form.colorTracking ? num(form.inventario_final_rojo) : null,
        comentario: (form.comentario || '').trim() || null,
      };
      const {error: saveError} = form.id
        ? await sb.from('impermeabilizante_movimientos').update(payload).eq('id', form.id)
        : await sb.from('impermeabilizante_movimientos').insert(payload);
      if (saveError) throw saveError;
      setForm(null);
      await load();
    } catch (err) {
      setError(err.message || 'No se pudo guardar el movimiento.');
    } finally {
      setBusy(false);
    }
  };

  const confirmRemove = async () => {
    if (!pendingDelete) return;
    setBusy(true);
    setError('');
    try {
      const {error: delError} = await sb.from('impermeabilizante_movimientos').delete().eq('id', pendingDelete.id);
      if (delError) throw delError;
      setPendingDelete(null);
      await load();
    } catch (err) {
      setError(err.message || 'No se pudo eliminar el movimiento.');
    } finally {
      setBusy(false);
    }
  };

  return (
    <div className="card tbl imper-control">
      <div className="row imper-header">
        <div style={{flex: 1, minWidth: 220}}>
          <span className="lbl">Inventario</span>
          <h3 style={{margin: '4px 0 0'}}>Impermeabilizante · control de entradas y salidas</h3>
          <p className="mut" style={{margin: '6px 0 0'}}>Registro en cubetas: inventario inicial, entradas, salidas e inventario final/resumido por movimiento.</p>
        </div>
        {canEdit && !missingTable && (
          <button type="button" className="btn" onClick={openNew}>+ Movimiento</button>
        )}
      </div>

      {!loading && !missingTable && !missingColorColumns && (
        <div className="imper-summary" aria-label="Resumen de cubetas de impermeabilizante">
          <div className="imper-metric">
            <span className="mut">Cubetas blancas disponibles</span>
            <strong>{fmt(resumen.blanco)}</strong>
            <small className="mut">Inventario final blanco</small>
          </div>
          <div className="imper-metric">
            <span className="mut">Cubetas rojas disponibles</span>
            <strong>{fmt(resumen.rojo)}</strong>
            <small className="mut">Inventario final rojo</small>
          </div>
          <div className="imper-metric is-in">
            <span className="mut">Entradas registradas</span>
            <strong>+{fmt(resumen.entradas)}</strong>
            <small className="mut">Total de cubetas que entran</small>
          </div>
          <div className="imper-metric is-out">
            <span className="mut">Salidas registradas</span>
            <strong>-{fmt(resumen.salidas)}</strong>
            <small className="mut">Total de cubetas que salen</small>
          </div>
          <div className="imper-metric">
            <span className="mut">Movimientos</span>
            <strong>{resumen.movimientos}</strong>
            <small className="mut">Registros en el control</small>
          </div>
        </div>
      )}
      {!loading && !missingTable && !missingColorColumns && resumen.anteriorSinClasificar !== null && (
        <p className="migration-hint" role="status">
          Los movimientos anteriores registran {fmt(resumen.anteriorSinClasificar)} cubetas sin distinguir color. En el primer movimiento con colores, captura cuántas hay blancas y cuántas rojas como inventario inicial.
        </p>
      )}

      {loading && <p className="mut">Cargando movimientos…</p>}
      {missingTable && isRoot && (
        <p className="migration-hint" role="status">
          Para habilitar este control ejecuta <code>supabase/47_impermeabilizante_movimientos.sql</code> en Supabase.
        </p>
      )}
      {missingTable && !isRoot && !loading && (
        <p className="mut">El control de impermeabilizante no está disponible en este momento.</p>
      )}
      {missingColorColumns && isRoot && (
        <p className="migration-hint" role="status">Ejecuta <code>supabase/61_impermeabilizante_colores.sql</code> en Supabase para habilitar el inventario separado por color.</p>
      )}
      {missingColorColumns && !isRoot && !loading && (
        <p className="mut">El inventario por color no está disponible todavía. Solicita a root que aplique la migración correspondiente.</p>
      )}
      {error && <p className="data-alert" role="alert">{error}</p>}
      {!loading && !missingTable && !missingColorColumns && rows.length === 0 && <p className="mut">No hay movimientos registrados.</p>}
      {!missingTable && !missingColorColumns && rows.length > 0 && (
        <div className="tbl-wrap imper-table-wrap">
        <table>
          <thead>
            <tr>
              <th>Número</th>
              <th>Fecha</th>
              {COLORS.map(color => <th key={`${color.key}-initial`}>Inicial {color.label}</th>)}
              {COLORS.map(color => <th key={`${color.key}-entry`}>Entrada {color.label}</th>)}
              {COLORS.map(color => <th key={`${color.key}-exit`}>Salida {color.label}</th>)}
              {COLORS.map(color => <th key={`${color.key}-final`}>Final {color.label}</th>)}
              <th>Total cubetas</th>
              <th>Comentario</th>
              {canEdit && <th>Acciones</th>}
            </tr>
          </thead>
          <tbody>
            {rows.map(row => (
              <tr key={row.id}>
                <td>{row.numero}</td>
                <td>{showDate(row.fecha)}</td>
                {COLORS.map(color => <td key={`${color.key}-initial`}>{row[color.initial] == null ? '—' : fmt(row[color.initial])}</td>)}
                {COLORS.map(color => <td key={`${color.key}-entry`} className="amount-in">{row[color.entry] == null ? '—' : `+${fmt(row[color.entry])}`}</td>)}
                {COLORS.map(color => <td key={`${color.key}-exit`} className="amount-out">{row[color.exit] == null ? '—' : `-${fmt(row[color.exit])}`}</td>)}
                {COLORS.map(color => <td key={`${color.key}-final`}><strong>{row[color.final] == null ? '—' : fmt(row[color.final])}</strong></td>)}
                <td>{fmt(row.inventario_final)}</td>
                <td>{row.comentario || '—'}</td>
                {canEdit && (
                  <td>
                    <button type="button" className="btn ghost" disabled={busy} onClick={() => openEdit(row)}>Editar</button>{' '}
                    <button type="button" className="btn red" disabled={busy} onClick={() => setPendingDelete(row)}>Eliminar</button>
                  </td>
                )}
              </tr>
            ))}
          </tbody>
        </table>
        </div>
      )}

      {form && !missingColorColumns && (
        <div className="modal">
          <form className="card appointment-form" onSubmit={save}>
            <div className="row">
              <h3 style={{flex: 1}}>{form.id ? 'Editar movimiento' : 'Nuevo movimiento de impermeabilizante'}</h3>
              <button type="button" className="btn ghost" disabled={busy} onClick={() => setForm(null)}>✕</button>
            </div>
            {form.id && !form.colorTracking && <p className="migration-hint">Este movimiento es anterior al registro por color. Si no capturas cantidades por color, se conservará el total histórico sin clasificar.</p>}
            <label htmlFor="imp-numero">Número</label>
            <input id="imp-numero" type="number" min="1" step="1" required value={form.numero} onChange={set('numero')} />
            <label htmlFor="imp-fecha">Fecha</label>
            <input id="imp-fecha" type="date" required value={form.fecha} onChange={set('fecha')} />
            <div className="imper-color-fields">
              {COLORS.map(color => (
                <fieldset className="imper-color-card" key={color.key}>
                  <legend>{color.label}</legend>
                  <label htmlFor={`imp-${color.key}-initial`}>Inventario inicial (cubetas)</label>
                  <input id={`imp-${color.key}-initial`} type="number" min="0" step="0.01" required value={form[color.initial]} onChange={set(color.initial)} />
                  <label htmlFor={`imp-${color.key}-entry`}>Entrada (cubetas)</label>
                  <input id={`imp-${color.key}-entry`} type="number" min="0" step="0.01" required value={form[color.entry]} onChange={set(color.entry)} />
                  <label htmlFor={`imp-${color.key}-exit`}>Salida (cubetas)</label>
                  <input id={`imp-${color.key}-exit`} type="number" min="0" step="0.01" required value={form[color.exit]} onChange={set(color.exit)} />
                  <label htmlFor={`imp-${color.key}-final`}>Inventario final (cubetas)</label>
                  <input id={`imp-${color.key}-final`} type="number" min="0" step="0.01" required value={form[color.final]} readOnly />
                  <small className="field-hint">Inicial + entradas − salidas.</small>
                </fieldset>
              ))}
            </div>
            <label htmlFor="imp-comentario">Comentario</label>
            <textarea id="imp-comentario" maxLength={500} value={form.comentario} onChange={set('comentario')} />
            <div className="row">
              <button className="btn" type="submit" disabled={busy}>{busy ? 'Guardando…' : 'Guardar'}</button>
              <button className="btn ghost" type="button" disabled={busy} onClick={() => setForm(null)}>Cancelar</button>
            </div>
          </form>
        </div>
      )}

      <ConfirmDialog
        open={Boolean(pendingDelete)}
        title="Eliminar movimiento"
        message={pendingDelete ? `¿Eliminar el movimiento #${pendingDelete.numero} del ${showDate(pendingDelete.fecha)}?` : ''}
        confirmLabel="Eliminar"
        tone="danger"
        busy={busy}
        onConfirm={confirmRemove}
        onCancel={() => { if (!busy) setPendingDelete(null); }}
      />
    </div>
  );
}
