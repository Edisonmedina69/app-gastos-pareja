import { calcularSaludFinanciera } from '../../dashboard/lib/saludFinanciera.js';
import { formatearNumero } from '../../../shared/lib/formatters.js';

/**
 * Adaptadores puros entre las filas de Supabase y la forma exacta que consumen
 * los componentes aprobados del prototipo (claves por nombre visible, estados en texto).
 */
/** Fecha local YYYY-MM-DD (toISOString usa UTC y adelanta el día desde las 21:00 en Paraguay). */
export function fechaLocal(d = new Date()) {
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
}
export const ROLES_EQUIPO = ['Admin', 'Cargar y ver', 'Solo ver'];
const PLANTILLA_A_ROL = { admin: 'Admin', miembro: 'Cargar y ver', contador: 'Cargar y ver', lectura: 'Solo ver' };
const ROL_A_PLANTILLA = { Admin: 'admin', 'Cargar y ver': 'miembro', 'Solo ver': 'lectura' };
export const rolDePlantilla = plantilla => PLANTILLA_A_ROL[plantilla] || 'Solo ver';
export function plantillaDeRol(rol) {
  const plantilla = ROL_A_PLANTILLA[rol];
  if (!plantilla) throw new Error('Permiso inválido.');
  return plantilla;
}
/** Rol del prototipo para los permisos de interfaz (datosHogar.rol). */
export const rolInterfaz = rol => rol === 'Admin' ? 'admin_hogar' : rol === 'Solo ver' ? 'lectura' : 'miembro';

/**
 * Equipo: cada integrante recibe una clave visible única (nombre, o nombre + apodo/sufijo si se repite).
 * Devuelve perfiles/roles indexados por esa clave y los mapas para volver a los IDs reales.
 */
export function adaptarEquipo(filas = []) {
  const activos = filas.filter(f => f.activo !== false);
  const usadas = new Map();
  const clavePorUsuario = {}, miembroPorClave = {}, usuarioPorClave = {}, perfiles = {}, roles = {};
  for (const f of activos) {
    const base = (f.nombre || 'Integrante').trim();
    let clave = base;
    if (usadas.has(clave)) {
      clave = f.apodo ? `${base} ${f.apodo}` : base;
      let n = 2;
      while (usadas.has(clave)) clave = `${base} (${n++})`;
    }
    usadas.set(clave, true);
    clavePorUsuario[f.usuario_id] = clave;
    miembroPorClave[clave] = f.id;
    usuarioPorClave[clave] = f.usuario_id;
    perfiles[clave] = { nombre: base, apodo: f.apodo || '', foto: f.foto_url || '' };
    roles[clave] = rolDePlantilla(f.rol_plantilla);
  }
  return { perfiles, roles, clavePorUsuario, miembroPorClave, usuarioPorClave };
}

const numero = v => Number(v) || 0;

/** Cajas desde org_saldos_cuentas: saldo en la unidad de la caja y responsable por clave visible. */
export function adaptarCajas(filas = [], clavePorUsuario = {}) {
  return filas.filter(f => f.activa !== false && f.tipo !== 'socio').map(f => ({
    id: f.id,
    nombre: f.nombre,
    responsable: clavePorUsuario[f.responsable_usuario_id] || f.responsable_nombre || '',
    responsable_id: f.responsable_usuario_id || null,
    responsable_miembro_id: f.responsable_id || null,
    principal: Boolean(f.es_principal),
    es_principal: Boolean(f.es_principal),
    moneda: f.moneda || 'PYG',
    tasa_base: f.moneda === 'PYG' ? 1 : numero(f.tasa_base) || 1,
    saldo: numero(f.saldo),
  }));
}

function tipoMovimiento(f) {
  if (f.tipo === 'cobro') return 'Ingreso';
  // Saldo de apertura de la migración (etapa 2): no es ingreso ni gasto, no entra en totales ni KPIs.
  if (f.tipo === 'ajuste') return 'Ajuste';
  if (f.tipo === 'transferencia') return /^Reposición/.test(f.concepto || '') ? 'Reposición' : 'Transferencia';
  return /^Reposición/.test(f.concepto || '') ? 'Reposición' : 'Egreso';
}

function pagosPorCuota(pagos = [], cuotas = [], movimientosPorId = new Map(), deudaId) {
  return new Map(cuotas.filter(c => c.deuda_id === deudaId).map(c => {
    const lista = (pagos || []).filter(p => p.cuota_id === c.id).flatMap(p => {
      const m = movimientosPorId.get(p.operacion_id);
      if (!m || m.anulado) return [];
      return [{ operacionId: m.id, fecha: m.fecha, caja: m.cajaNombre || m.caja || '', persona: m.persona || '', monto: numero(p.monto) || m.monto }];
    });
    return [c.id, lista];
  }));
}

/**
 * Movimientos desde org_movimientos_caja. Las reversiones no se listan: alimentan la auditoría.
 * Un original reemplazado por un ajuste se oculta y su reemplazo hereda el historial.
 */
export function adaptarMovimientos(filas = [], clavePorUsuario = {}, eventosPorNombre = {}) {
  const reversiones = new Map(filas.filter(f => f.tipo === 'reversion').map(f => [f.reversa_de, f]));
  const reemplazados = new Set(filas.filter(f => f.reemplaza_a).map(f => f.reemplaza_a));
  const porId = new Map(filas.map(f => [f.id, f]));
  const actor = f => clavePorUsuario[f.registrado_por] || f.persona_nombre || '';
  function historial(f) {
    const previo = f.reemplaza_a && porId.get(f.reemplaza_a) ? historial(porId.get(f.reemplaza_a)) : [];
    const propio = [];
    if (f.reemplaza_a) {
      const original = porId.get(f.reemplaza_a);
      propio.push({ accion: 'Ajustado', actor: actor(f), motivo: f.motivo || '', fecha: f.created_at, montoAnterior: original ? Math.abs(numero(original.importe_base_firmado)) : undefined, montoNuevo: Math.abs(numero(f.importe_base_firmado)) });
    }
    const reversion = reversiones.get(f.id);
    if (reversion && !reemplazados.has(f.id)) propio.push({ accion: 'Anulado', actor: actor(reversion), motivo: reversion.motivo || '', fecha: reversion.created_at });
    return [...previo, ...propio];
  }
  return filas.filter(f => f.tipo !== 'reversion' && !reemplazados.has(f.id)).map(f => {
    const fecha = String(f.fecha_efectiva || f.created_at || '').slice(0, 10);
    const [anio, mes] = fecha.split('-').map(Number);
    const auditoria = historial(f);
    return {
      id: f.id,
      operacionId: f.id,
      concepto: f.concepto || (f.tipo === 'transferencia' ? 'Transferencia entre cajas' : 'Movimiento'),
      persona: clavePorUsuario[f.persona_id || f.registrado_por] || f.persona_nombre || '',
      usuario_id: f.persona_id || f.registrado_por,
      caja: f.cuenta_id,
      monto: Math.abs(numero(f.importe_base_firmado)),
      importeCuenta: Math.abs(numero(f.importe_firmado)),
      entrada: numero(f.importe_firmado) > 0,
      cuentaDestinoId: f.cuenta_destino_id || undefined,
      importeDestino: f.cuenta_destino_id ? Math.abs(numero(f.importe_destino)) : undefined,
      moneda: 'PYG',
      tipo: tipoMovimiento(f),
      fecha,
      mes, anio,
      categoria: f.tipo === 'cobro' ? 'Ingresos' : 'Diarios',
      // Los cobros no son gastos: se agrupan como Ingresos y no como Gastos Diarios.
      evento: f.tipo === 'ajuste' ? '' : f.tipo === 'cobro' ? 'Ingresos' : f.tipo === 'transferencia' && f.motivo && eventosPorNombre[f.motivo] ? f.motivo : 'Gastos Diarios',
      medio: f.tipo === 'ajuste' ? '' : f.medio_codigo || 'transferencia',
      comprobante: f.comprobante_nro || '',
      pedirReposicion: Boolean(f.pedir_reposicion),
      anulado: Boolean(f.anulado),
      ajustado: Boolean(f.reemplaza_a),
      auditoria,
      normalizado: true,
    };
  });
}

const iniciales = nombre => String(nombre || '?').split(/\s+/).filter(Boolean).slice(0, 2).map(p => p[0]).join('').toUpperCase();

/** Cuentas por cobrar con el estado visible del prototipo (Pendiente | Vencido | Cobrado). */
export function adaptarCuentasPorCobrar(filas = [], hoy = fechaLocal()) {
  return filas.map(f => ({
    id: f.id,
    nombre: f.cliente_nombre,
    concepto: f.concepto,
    monto: numero(f.monto),
    moneda: f.moneda || 'PYG',
    vencimiento: f.fecha_vencimiento,
    frecuencia: f.frecuencia,
    planId: f.plan_id || null,
    tipoPlan: f.tipo_plan || null,
    numeroCuota: f.numero_cuota || null,
    totalCuotas: f.total_cuotas || null,
    planActivo: f.plan_activo !== false,
    estado: f.estado === 'cobrado' ? 'Cobrado' : f.fecha_vencimiento < hoy ? 'Vencido' : 'Pendiente',
    movimientoId: f.movimiento_id || null,
    iniciales: iniciales(f.cliente_nombre),
  }));
}

/** Cuentas mensuales pendientes como "Ingresos mensuales" (forma de PanelIngresosFijos). */
export function ingresosMensualesDesdeCuentas(clientes = []) {
  return clientes.filter(c => c.frecuencia === 'mensual' && c.estado !== 'Cobrado' && c.planActivo !== false).map(c => ({
    id: c.id, descripcion: `${c.nombre} · ${c.concepto}`, monto: c.monto, moneda: c.moneda || 'PYG',
    dia_recurrencia: Number(String(c.vencimiento).slice(8, 10)) || 1, solo_dias_habiles: false, ajuste_dia_habil: 'anterior',
    categoria: 'Clientes', usuario_id: null,
  }));
}

const ESTADOS_GASTO = { pendiente_ok: 'Pendiente de OK', transferido: 'Transferido', anulado: 'Anulado' };

/** Eventos con involucrados y gastos en la forma de EventosOrganizacion. */
export function adaptarEventos(eventos = [], participantes = [], gastos = [], clavePorUsuario = {}) {
  const clave = id => clavePorUsuario[id] || 'Ex integrante';
  return eventos.map(e => ({
    id: e.id,
    nombre: e.nombre,
    tipo: e.tipo_codigo,
    fecha: e.fecha,
    involucrados: participantes.filter(p => p.evento_id === e.id).map(p => clave(p.usuario_id)),
    gastos: gastos.filter(g => g.evento_id === e.id).map(g => ({
      id: g.id,
      concepto: g.concepto,
      persona: clave(g.pagador_id),
      monto: numero(g.monto),
      moneda: g.moneda || 'PYG',
      tasa: numero(g.tasa) || 1,
      caja: g.caja_id,
      medio: g.medio_codigo,
      comprobante: g.comprobante_nro || '',
      url: g.comprobante_url || undefined,
      estado: g.estado === 'aprobado' ? `OK por ${clave(g.aprobado_por)}` : ESTADOS_GASTO[g.estado] || 'Pendiente de OK',
      movimientoId: g.movimiento_id || undefined,
      auditoria: (g.auditoria || []).map(a => ({ ...a, actor: clave(a.actor) })),
    })),
  }));
}

/** Reposiciones por débito automático: una tarjeta por deuda con caja distinta de la principal. */
export function adaptarReposiciones(deudas = [], cajas = [], movimientos = [], aPYG = (monto) => monto) {
  const principal = cajas.find(c => c.principal)?.id;
  const porId = new Map(movimientos.map(m => [m.id, m]));
  return deudas.filter(d => d.debito_automatico && d.debito_movimiento_id && d.caja_debito_id !== principal).map(d => {
    const caja = cajas.find(c => c.id === d.caja_debito_id);
    const debito = porId.get(d.debito_movimiento_id);
    return {
      id: d.id,
      titulo: d.titulo,
      monto: debito?.monto ?? aPYG(numero(d.monto), d.moneda) ?? 0,
      cajaId: d.caja_debito_id,
      caja: caja?.nombre || 'Caja',
      titular: caja?.responsable || '',
      fecha: debito?.fecha || d.fecha_vencimiento,
      comprobante: debito?.comprobante || '',
      estado: d.estado_reposicion,
    };
  });
}

/** Total pendiente de reponer (débitos automáticos aún no recibidos). */
export const totalPorReponer = reposiciones => reposiciones.filter(r => r.estado !== 'Recibido').reduce((s, r) => s + r.monto, 0);

/** Próximos vencimientos (deudas activas) en la forma [dia, MES, nombre, detalle, monto]. */
export function proximosVencimientos(deudas = [], cajas = [], limite = 2, aPYG = (monto) => monto) {
  return deudas.filter(d => d.activa).slice().sort((a, b) => a.fecha_vencimiento.localeCompare(b.fecha_vencimiento)).slice(0, limite).map(d => {
    const fecha = new Date(`${d.fecha_vencimiento}T12:00:00`);
    const mes = fecha.toLocaleDateString('es-PY', { month: 'short' }).replace('.', '').toUpperCase();
    const caja = cajas.find(c => c.id === d.caja_debito_id)?.nombre;
    const moneda = d.moneda || 'PYG';
    const original = moneda === 'PYG' ? '' : ` · ${formatearNumero(numero(d.monto), moneda)}`;
    // El importe de la fila siempre va en guaraníes; null = sin cotización (no se muestra el monto extranjero como Gs.).
    return [String(fecha.getDate()).padStart(2, '0'), mes, d.titulo, `${d.debito_automatico ? `Débito automático · ${caja || 'Caja'}` : 'Pago manual'}${original}`, aPYG(numero(d.monto), moneda)];
  });
}

const fechaCorta = iso => iso ? `${iso.slice(8, 10)}/${iso.slice(5, 7)}` : '';

/**
 * Vista completa de la organización a partir de las lecturas crudas de Supabase.
 * `usuarioId` es el usuario logueado (define actor y permisos de interfaz).
 */
export function construirVistaOrganizacion(raw, usuarioId, hoy = fechaLocal()) {
  const equipo = adaptarEquipo(raw.equipo);
  // Deudas en otra moneda: se convierten a PYG con la cotización vigente (raw.cotizaciones[moneda].tasa); sin cotización, null.
  const aPYG = (monto, moneda = 'PYG') => {
    if (!moneda || moneda === 'PYG') return monto;
    const tasa = Number(raw.cotizaciones?.[moneda]?.tasa);
    return tasa > 1 ? Math.round(Number((monto * tasa).toFixed(6))) : null; // toFixed evita 17,49 × 6.350 = 111061,4999…
  };
  const cajas = adaptarCajas(raw.cajas, equipo.clavePorUsuario);
  const eventos = adaptarEventos(raw.eventos, raw.participantes, raw.gastosEventos, equipo.clavePorUsuario);
  const pagosTarjeta = new Set((raw.pagosDeudas || []).filter(p => raw.deudas.some(d => d.id === p.deuda_id && d.tipo === 'tarjeta')).map(p => p.operacion_id));
  const deudaPorId = new Map((raw.deudas || []).map(d => [d.id, d]));
  const debitoPorOperacion = new Map((raw.deudaDebitos || []).map(d => [d.operacion_id, d]));
  const cuotaPorId = new Map((raw.cuotasDeudas || []).map(c => [c.id, c]));
  const etiquetaPorOp = new Map();
  const comprobantePorOp = new Map((raw.comprobantesOperaciones || []).map(o => [o.id, o]));
  for (const p of raw.pagosDeudas || []) {
    const d = deudaPorId.get(p.deuda_id);
    const c = cuotaPorId.get(p.cuota_id);
    if (d && c) etiquetaPorOp.set(p.operacion_id, `Cuota ${c.numero} · ${d.titulo}`);
  }
  const movimientos = [
    ...adaptarMovimientos(raw.movimientos, equipo.clavePorUsuario, Object.fromEntries(eventos.map(e => [e.nombre, true])))
      // Pagar la tarjeta salda una deuda: no es un egreso nuevo (el consumo ya figura en sus compras).
      .map(m => ({ ...m, tipo: pagosTarjeta.has(m.id) ? 'Transferencia' : m.tipo, cajaNombre: cajas.find(c => c.id === m.caja)?.nombre || '', ...(comprobantePorOp.has(m.id) ? { comprobanteId: comprobantePorOp.get(m.id).comprobante_id || undefined, comprobanteUrl: comprobantePorOp.get(m.id).comprobante_url || undefined, comprobante: comprobantePorOp.get(m.id).comprobante_nro || m.comprobante } : {}), ...(etiquetaPorOp.has(m.id) ? { etiquetaCuota: etiquetaPorOp.get(m.id) } : {}) })),
    ...movimientosDeCompras(raw.comprasTarjeta, raw.deudas, equipo.clavePorUsuario, raw.cuotasDeudas),
  ].sort((a, b) => b.fecha.localeCompare(a.fecha));
  const movimientosPorId = new Map(movimientos.map(m => [m.id, m]));
  const tarjetas = adaptarTarjetas(raw.deudas, raw.cuotasDeudas, usuarioId, raw.pagosDeudas, movimientosPorId);
  const todosPrestamos = adaptarPrestamos(raw.deudas, raw.cuotasDeudas, usuarioId, raw.pagosDeudas, hoy, movimientosPorId);
  const prestamos = todosPrestamos.filter(d => !d.finalizado);
  const clientes = adaptarCuentasPorCobrar(raw.cuentasPorCobrar, hoy);
  const actor = equipo.clavePorUsuario[usuarioId] || '';
  const reposiciones = adaptarReposiciones(raw.deudas, cajas, movimientos, aPYG).map(r => ({
    ...r,
    fechaTexto: fechaCorta(r.fecha),
    detalle: 'Débito automático',
    puedeRecibir: cajas.find(c => c.id === r.cajaId)?.responsable_id === usuarioId,
    puedeReponer: raw.puedeReponer === true && cajas.some(c => c.principal),
  }));
  const mes = hoy.slice(0, 7);
  // Gastos fijos: deudas sin tipo financiero (las tarjetas y los préstamos tienen su propia tarjeta).
  const deudasActivas = raw.deudas.filter(d => d.activa && (d.tipo || 'fijo') === 'fijo');
  const pagosPrestamo = new Set((raw.pagosDeudas || []).filter(p => todosPrestamos.some(d => d.id === p.deuda_id)).map(p => p.operacion_id));
  // Pagado este mes: pagos de cuotas (préstamos y tarjetas, aunque el de tarjeta se muestre como transferencia) y débitos/pagos de fijos.
  const opsDeudas = new Set((raw.pagosDeudas || []).map(p => p.operacion_id));
  const pagadoMes = movimientos.filter(m => !m.anulado && m.fecha.startsWith(mes) && (opsDeudas.has(m.id) || pagosPrestamo.has(m.id) || raw.deudas.some(d => d.debito_movimiento_id === m.id)));
  const enSieteDias = new Date(`${hoy}T12:00:00`); enSieteDias.setDate(enSieteDias.getDate() + 7);
  const limiteProximas = fechaLocal(enSieteDias);
  // Próximas: gastos fijos y cuotas de préstamo que vencen en 7 días (las atrasadas también se deben).
  const proximas = [
    ...deudasActivas.filter(d => d.fecha_vencimiento <= limiteProximas).map(d => aPYG(numero(d.monto), d.moneda)),
    ...prestamos.flatMap(d => d.cuotas_detalle.filter(c => c.estado === 'pendiente' && c.fecha_vencimiento <= limiteProximas).map(c => c.monto_cuota - c.monto_abonado)),
  ];
  const porReponer = totalPorReponer(reposiciones);
  const vencidas = clientes.filter(c => c.estado === 'Vencido').length;
  const ingresosProgramados = adaptarIngresosProgramados(raw.ingresosProgramados, raw.acreditaciones, raw.historialSalarios, movimientos, cajas, equipo.clavePorUsuario, hoy);
  return {
    ...equipo, actor, cajas, movimientos, clientes, eventos, reposiciones, porReponer, puedeReponer: raw.puedeReponer === true,
    reposicionPorCaja: Object.fromEntries(reposiciones.filter(r => r.estado !== 'Recibido').map(r => [r.cajaId, r.estado])),
    // En tarjetas vence el saldo del ciclo abierto (no la línea); sin saldo no hay vencimiento.
    vencimientos: proximosVencimientos(raw.deudas.flatMap(d => {
      if (d.tipo === 'prestamo_fijo' || d.tipo === 'prestamo_flexible') {
        const cuota = prestamos.find(x => x.id === d.id)?.cuotaActual;
        return cuota ? [{ ...d, fecha_vencimiento: cuota.fecha_vencimiento, monto: cuota.monto_cuota - cuota.monto_abonado }] : [];
      }
      if (d.tipo !== 'tarjeta') return [d];
      const t = tarjetas.find(x => x.id === d.id);
      const saldo = t ? t.linea_credito_total - t.linea_credito_disponible : 0;
      return saldo > 0 ? [{ ...d, monto: saldo }] : [];
    }), cajas, 2, aPYG),
    tarjetas,
    prestamos,
    avisos: adaptarAvisos(raw.avisos, raw.lecturasAvisos),
    invitaciones: invitacionesVigentes(raw.invitaciones, hoy),
    previsiones: adaptarPrevisiones(raw.previsiones, raw.gastosPrevision, movimientos, equipo.clavePorUsuario, mes),
    reposicionDestacada: reposiciones.find(r => r.estado !== 'Recibido') ? { titulo: reposiciones.find(r => r.estado !== 'Recibido').titulo, detalle: `${reposiciones.find(r => r.estado !== 'Recibido').caja} · Débito realizado` } : null,
    kpisDeudas: {
      proximas: proximas.reduce((s, m) => s + (m ?? 0), 0), detalleProximas: (() => { const atrasadas = prestamos.reduce((n, d) => n + (d.mora?.cuotas || 0), 0); const enSemana = proximas.length - atrasadas; const sinTasa = proximas.filter(m => m == null).length; return `${enSemana} ${enSemana === 1 ? 'vence' : 'vencen'} en 7 días${atrasadas ? ` · ${atrasadas} ${atrasadas === 1 ? 'atrasada' : 'atrasadas'}` : ''}${sinTasa ? ` · ${sinTasa} sin cotización` : ''}`; })(),
      porReponer, detallePorReponer: reposiciones.filter(r => r.estado !== 'Recibido').map(r => r.caja).join(' · ') || 'Sin reposiciones',
      pagado: pagadoMes.reduce((s, m) => s + m.monto, 0), detallePagado: `${pagadoMes.length} ${pagadoMes.length === 1 ? 'compromiso' : 'compromisos'} al día`,
    },
    fijos: deudasActivas.map(d => {
      const debito = debitoPorOperacion.get(d.debito_movimiento_id);
      const pagadoEsteMes = Boolean(d.debito_movimiento_id) && d.fecha_vencimiento.slice(0, 7) > mes;
      const debitoVencido = Boolean(d.debito_automatico) && !pagadoEsteMes && d.fecha_vencimiento < hoy;
      return { id: d.id, concepto: d.titulo, categoria: d.debito_automatico ? 'Débito automático del banco · confirmar en la app' : 'Fijo', dia_recurrencia: Number(d.fecha_vencimiento.slice(8, 10)), para_quien: cajas.find(c => c.id === d.caja_debito_id)?.nombre || 'Equipo', ...medioDePago(d), monto: numero(d.monto), moneda: d.moneda || 'PYG', debito_automatico: d.debito_automatico, debitoVencido, vencimiento: d.fecha_vencimiento, caja_debito_id: d.caja_debito_id, comprobanteUrl: d.comprobante_url || null, montoPYG: aPYG(numero(d.monto), d.moneda || 'PYG'), cotizacionReferencia: (d.moneda || 'PYG') !== 'PYG' ? raw.cotizaciones?.[d.moneda] || null : null, cotizacionDebito: debito && debito.moneda !== 'PYG' ? { importe: numero(debito.importe), moneda: debito.moneda, tasa: numero(debito.tasa_base), fecha: fechaCorta(debito.fecha_tasa), fuente: debito.fuente_tasa, actualizada: debito.cotizacion_actualizada ? new Date(debito.cotizacion_actualizada).toLocaleString('es-PY', { timeZone: 'America/Asuncion', dateStyle: 'short', timeStyle: 'short' }) : null } : null, pagadoEsteMes };
    }),
    archivadas: [
      ...raw.deudas.filter(d => !d.activa).map(d => ({ id: d.id, titulo: d.titulo, monto: numero(d.monto), moneda: d.moneda || 'PYG', detalle: `Finalizado · ${fechaCorta(d.fecha_vencimiento)}` })),
      ...todosPrestamos.filter(d => d.finalizado).map(d => ({ id: d.id, titulo: d.titulo, monto: d.totalPagado, detalle: `${d.cuotas_detalle.length} de ${d.cuotas_detalle.length} cuotas · Finalizado el ${fechaCorta(d.cuotas_detalle.at(-1)?.fecha_vencimiento)}` })),
    ],
    // Sueldos e ingresos programados reales (etapa 1e) con su acreditación del mes.
    ...ingresosProgramados,
    // Salud financiera con las deudas, ingresos y cajas reales (etapa 1f).
    salud: saludOrganizacion({ usuarioId, movimientos, cajas, deudas: [...tarjetas, ...prestamos],
      programados: ingresosProgramados.programados,
      acreditaciones: raw.acreditaciones, integrantes: Object.keys(equipo.clavePorUsuario).length }, hoy),
    detalleVencidas: vencidas === 1 ? '1 mensualidad vencida' : `${vencidas} mensualidades vencidas`,
    fotoEspacio: raw.fotoEspacio || '',
  };
}

const ESTADO_CICLO = { pendiente: 'pendiente', cerrada: 'pagado', pagada: 'pagado' };

/**
 * Tarjetas de organización en la forma que usa TarjetaDeuda (aprobada en el prototipo):
 * cada ciclo es una cuota; el disponible se calcula con el saldo del ciclo abierto.
 */
export function adaptarTarjetas(deudas = [], cuotas = [], usuarioId = null, pagos = [], movimientosPorId = new Map()) {
  return deudas.filter(d => d.tipo === 'tarjeta' && d.activa).map(d => {
    const ciclos = cuotas.filter(c => c.deuda_id === d.id).sort((a, b) => a.numero - b.numero);
    const abierto = ciclos.filter(c => c.estado === 'pendiente').at(-1);
    const saldo = abierto ? numero(abierto.saldo_inicial) + numero(abierto.compras) - numero(abierto.abonado) : 0;
    const pagosMapa = pagosPorCuota(pagos, cuotas, movimientosPorId, d.id);
    return {
      id: d.id, titulo: d.titulo, tipo: 'tarjeta_credito', estado: 'activa', alcance: null, moneda: d.moneda || 'PYG',
      operaciones: operacionesDeDeuda(pagos, d.id),
      creador_id: d.creado_por || usuarioId, ...medioDePago(d), permite_pago_parcial: true,
      linea_credito_total: numero(d.linea_credito), linea_credito_disponible: numero(d.linea_credito) - saldo,
      fecha_cierre_tarjeta: d.dia_cierre, tasa_interes: numero(d.tasa_interes), nro_tarjeta: d.nro_tarjeta || '',
      cuotas_detalle: ciclos.map(c => {
        const total = numero(c.saldo_inicial) + numero(c.compras);
        const listaPagos = pagosMapa.get(c.id) || [];
        return {
          id: c.id, deuda_maestra_id: d.id, numero_cuota: c.numero, monto_cuota: total, monto_abonado: numero(c.abonado),
          pago_minimo: Math.round(total * 0.1), cargos: 0, interes: numero(c.interes),
          fecha_vencimiento: c.fecha_vencimiento, fecha_cierre: c.fecha_cierre, estado: ESTADO_CICLO[c.estado] || 'pendiente',
          ...(listaPagos.length ? { pagos: listaPagos } : {}),
        };
      }),
    };
  });
}

/** Compras con tarjeta como movimientos de egreso (consumo real); no tocan saldo de caja. */
export function movimientosDeCompras(compras = [], deudas = [], clavePorUsuario = {}, cuotas = []) {
  return compras.filter(k => !k.anulada).map(k => {
    const tarjeta = deudas.find(d => d.id === k.deuda_id);
    const fecha = String(k.fecha).slice(0, 10);
    const [anio, mes] = fecha.split('-').map(Number);
    return {
      id: `compra:${k.id}`, compraId: k.id, concepto: k.concepto, persona: clavePorUsuario[k.persona_id] || '', usuario_id: k.persona_id,
      caja: `tarjeta:${k.deuda_id}`, cajaNombre: tarjeta?.titulo || 'Tarjeta', monto: numero(k.monto), importeCuenta: numero(k.monto),
      moneda: 'PYG', tipo: 'Egreso', fecha, mes, anio, categoria: 'Tarjeta', evento: 'Gastos Diarios', medio: 'tarjeta_credito', comprobante: '',
      cicloAbierto: cuotas.find(c => c.id === k.cuota_id)?.estado === 'pendiente',
      anulado: false, ajustado: (k.auditoria || []).some(a => a.accion === 'Ajustado'),
      auditoria: (k.auditoria || []).map(a => ({ ...a, actor: clavePorUsuario[a.actor] || a.actor })), normalizado: true,
    };
  });
}

/** Medio de pago habitual y datos de cuenta de una deuda, con los nombres que usan los componentes del prototipo. */
export const medioDePago = d => ({
  medio_pago: d.medio_codigo || 'transferencia', tipo_cuenta: d.tipo_cuenta || null, alias_cuenta: d.alias_cuenta || null,
  nro_cuenta: d.nro_cuenta || null, nombre_titular: d.nombre_titular || null, ci_titular: d.ci_titular || null,
});

// Operaciones de pago de una deuda (para abrir "Ajustar pago" sobre el movimiento real).
const operacionesDeDeuda = (pagos = [], deudaId) => (pagos || []).filter(p => p.deuda_id === deudaId).map(p => p.operacion_id);

/**
 * Préstamos de organización en la forma que usa TarjetaDeuda (tipo 'fija' | 'flexible').
 * Mora: cuotas pendientes con vencimiento anterior a hoy. Finalizado: sin cuotas pendientes.
 */
export function adaptarPrestamos(deudas = [], cuotas = [], usuarioId = null, pagos = [], hoy = fechaLocal(), movimientosPorId = new Map()) {
  return deudas.filter(d => (d.tipo === 'prestamo_fijo' || d.tipo === 'prestamo_flexible') && d.activa).map(d => {
    const pagosMapa = pagosPorCuota(pagos, cuotas, movimientosPorId, d.id);
    const detalle = cuotas.filter(c => c.deuda_id === d.id).sort((a, b) => a.numero - b.numero).map(c => {
      const listaPagos = pagosMapa.get(c.id) || [];
      return {
        id: c.id, deuda_maestra_id: d.id, numero_cuota: c.numero, monto_cuota: numero(c.saldo_inicial) + numero(c.compras),
        monto_abonado: numero(c.abonado), cargos: numero(c.cargos), pago_minimo: 0,
        fecha_vencimiento: c.fecha_vencimiento, estado: c.estado === 'pagada' ? 'pagado' : 'pendiente',
        ...(listaPagos.length ? { pagos: listaPagos } : {}),
      };
    });
    const pendientes = detalle.filter(c => c.estado === 'pendiente');
    const enMora = pendientes.filter(c => c.fecha_vencimiento < hoy);
    return {
      id: d.id, titulo: d.titulo, tipo: d.tipo === 'prestamo_fijo' ? 'fija' : 'flexible', estado: pendientes.length ? 'activa' : 'cerrada',
      alcance: null, moneda: d.moneda || 'PYG', creador_id: d.creado_por || usuarioId, ...medioDePago(d),
      permite_pago_parcial: d.tipo === 'prestamo_flexible', tasa_interes: numero(d.tasa_interes),
      operaciones: operacionesDeDeuda(pagos, d.id), cuotas_detalle: detalle, cuotaActual: pendientes[0] || null,
      finalizado: pendientes.length === 0, totalPagado: detalle.reduce((s, c) => s + c.monto_abonado, 0),
      mora: { cuotas: enMora.length, monto: enMora.reduce((s, c) => s + c.monto_cuota - c.monto_abonado, 0), desde: enMora[0]?.fecha_vencimiento || null },
    };
  });
}

/**
 * Primer vencimiento de un préstamo nuevo (misma regla que la parte familiar): con fecha elegida, esa;
 * sin fecha, el próximo día de cobro (este mes si todavía no pasó) retrocedido tantos meses como cuotas ya pagadas.
 */
export function primerVencimientoPrestamo({ fechaInicio, diaVencimiento, cuotasPagadas = 0 }, hoy = fechaLocal()) {
  if (fechaInicio) return fechaInicio;
  const [anio, mes, dia] = hoy.split('-').map(Number);
  const diaCobro = Math.min(Math.max(parseInt(diaVencimiento, 10) || 1, 1), 31);
  const indice = mes - 1 + (diaCobro < dia ? 1 : 0) - (parseInt(cuotasPagadas, 10) || 0);
  const base = new Date(Date.UTC(anio, indice, 1));
  const ultimo = new Date(Date.UTC(base.getUTCFullYear(), base.getUTCMonth() + 1, 0)).getUTCDate();
  base.setUTCDate(Math.min(diaCobro, ultimo));
  return base.toISOString().slice(0, 10);
}

/**
 * Previsiones en la forma de ListaPrevisiones y del gasto rápido: consumo del mes = gastos vinculados no anulados
 * (un gasto ajustado ya viene con su monto nuevo). Sin destinatario es del equipo ("Compartido").
 */
export function adaptarPrevisiones(previsiones = [], vinculos = [], movimientos = [], clavePorUsuario = {}, mes = fechaLocal().slice(0, 7)) {
  const porPrevision = new Map();
  for (const v of vinculos || []) porPrevision.set(v.operacion_id, v.prevision_id);
  const consumo = new Map();
  const consumoPorMes = new Map();
  for (const m of movimientos) {
    const prevision = porPrevision.get(m.id);
    if (!prevision || m.anulado || m.tipo !== 'Egreso') continue;
    const meses = consumoPorMes.get(prevision) || {};
    const periodo = m.fecha.slice(0, 7);
    meses[periodo] = (meses[periodo] || 0) + m.monto;
    consumoPorMes.set(prevision, meses);
    if (!m.fecha.startsWith(mes)) continue;
    consumo.set(prevision, (consumo.get(prevision) || 0) + m.monto);
  }
  return (previsiones || []).map(p => ({
    id: p.id, nombre: p.nombre, concepto: p.nombre, monto: numero(p.monto), moneda: 'PYG',
    responsable_usuario_id: p.responsable_usuario_id || null,
    para_quien: p.responsable_usuario_id ? clavePorUsuario[p.responsable_usuario_id] || 'Ex integrante' : 'Ambos',
    consumido: consumo.get(p.id) || 0,
    consumidoPorMes: consumoPorMes.get(p.id) || {},
  }));
}

/**
 * Sueldos e ingresos programados en la forma de PanelIngresosFijos y PanelHistorialSalarial.
 * Cobrado este mes: acreditación del mes cuyo cobro sigue vigente (no anulado). Pendiente: día de cobro alcanzado y sin cobro.
 */
export function adaptarIngresosProgramados(programados = [], acreditaciones = [], historial = [], movimientos = [], cajas = [], clavePorUsuario = {}, hoy = fechaLocal()) {
  const periodo = `${hoy.slice(0, 7)}-01`;
  const vigentes = new Set(movimientos.filter(m => !m.anulado).map(m => m.id));
  const lista = (programados || []).map(p => {
    const acreditacion = (acreditaciones || []).find(a => a.ingreso_programado_id === p.id && String(a.periodo).slice(0, 10) === periodo);
    const cobradoEsteMes = Boolean(acreditacion && vigentes.has(acreditacion.operacion_id));
    return {
      id: p.id, descripcion: p.descripcion, monto: numero(p.monto), moneda: p.moneda || 'PYG', dia_recurrencia: Number(p.dia_recurrencia),
      solo_dias_habiles: p.solo_dias_habiles !== false, ajuste_dia_habil: p.ajuste_dia_habil || 'anterior', categoria: p.categoria || 'Sueldo',
      caja_id: p.caja_id, caja: (cajas.find(c => c.id === p.caja_id)?.nombre || '').replace(/^Caja\s+/i, '') || 'asignada',
      usuario_id: p.beneficiario_usuario_id || null, beneficiario: p.beneficiario_usuario_id ? clavePorUsuario[p.beneficiario_usuario_id] || 'Ex integrante' : '',
      monto_descuento: numero(p.monto_descuento), concepto_descuento: p.concepto_descuento || '', cobradoEsteMes,
    };
  });
  const programadoPorId = Object.fromEntries(lista.map(p => [p.id, p]));
  return {
    programados: lista,
    historialSalarios: (historial || []).map(h => ({
      id: h.id, created_at: h.created_at, monto_anterior: numero(h.monto_anterior), monto_nuevo: numero(h.monto_nuevo), moneda: h.moneda || 'PYG',
      motivo: programadoPorId[h.ingreso_programado_id] ? `${h.motivo} · ${programadoPorId[h.ingreso_programado_id].descripcion}` : h.motivo,
    })),
  };
}

/**
 * Salud financiera de la organización con datos reales (etapa 1f), con la misma fórmula que la parte familiar:
 * carga = lo que falta pagar de la cuota vigente de préstamos y tarjetas (pago mínimo); índice = carga / ingresos.
 * - Organización: toda la carga sobre todos los ingresos del mes.
 * - Yo: las deudas son del equipo y se reparten entre los integrantes; mis ingresos son los sueldos acreditados
 *   donde soy beneficiario y los demás cobros que entran a cajas que administro.
 */
export function saludOrganizacion({ usuarioId, movimientos = [], cajas = [], deudas = [], programados = [], acreditaciones = [], integrantes = 1 }, hoy = fechaLocal()) {
  const responsablePorCaja = Object.fromEntries(cajas.map(c => [c.id, c.responsable_id]));
  const beneficiarioPorOperacion = new Map();
  for (const a of acreditaciones || []) {
    const programado = programados.find(p => p.id === a.ingreso_programado_id);
    if (programado) beneficiarioPorOperacion.set(a.operacion_id, programado.usuario_id || null);
  }
  const conMediodia = f => `${f}T12:00:00`;
  const ingresos = movimientos.filter(m => m.tipo === 'Ingreso' && !m.anulado).map(m => ({
    ...m, fecha_efectiva: conMediodia(m.fecha), tasa_cambio: 1,
    usuario_id: beneficiarioPorOperacion.has(m.id) ? beneficiarioPorOperacion.get(m.id) : responsablePorCaja[m.caja] || null,
  }));
  const gastos = movimientos.filter(m => m.tipo === 'Egreso' && !m.anulado).map(m => ({ ...m, fecha: conMediodia(m.fecha), tasa_cambio: 1 }));
  const tasaPorMoneda = Object.fromEntries(cajas.map(c => [c.moneda, c.tasa_base || 1]));
  const compartidas = deudas.map(d => ({ ...d, alcance: 'familiar', tasa_cambio: d.moneda === 'PYG' ? 1 : tasaPorMoneda[d.moneda] || 1 }));
  const sueldoPropio = programados.filter(p => p.usuario_id === usuarioId).slice(0, 1);
  return calcularSaludFinanciera({ usuarioActual: { id: usuarioId }, deudas: compartidas, ingresos, gastos, gastosProgramados: sueldoPropio, participantes: integrantes }, new Date(conMediodia(hoy)));
}

/**
 * Contexto compacto para el asistente (etapa 1g): últimos 60 días de movimientos vigentes con solo concepto, monto,
 * fecha y tipo, más un resumen de préstamos y tarjetas. La versión familiar envía las listas completas.
 */
export function contextoAsistente(vista, hoy = fechaLocal()) {
  const desde = new Date(`${hoy}T12:00:00`); desde.setDate(desde.getDate() - 60);
  const limite = fechaLocal(desde);
  const recorte = m => ({ concepto: m.concepto, monto: m.monto, fecha: m.fecha, caja: m.cajaNombre || '' });
  const recientes = (vista.movimientos || []).filter(m => !m.anulado && m.fecha >= limite);
  return {
    gastos: recientes.filter(m => m.tipo === 'Egreso').slice(0, 80).map(recorte),
    ingresos: recientes.filter(m => m.tipo === 'Ingreso').slice(0, 40).map(recorte),
    compromisos: [...(vista.prestamos || []), ...(vista.tarjetas || [])].map(d => {
      const cuota = d.cuotas_detalle?.find(c => c.estado === 'pendiente');
      return { titulo: d.titulo, tipo: d.tipo, moneda: d.moneda, cuota_pendiente: cuota ? Math.max(0, cuota.monto_cuota - cuota.monto_abonado) : 0,
        vence: cuota?.fecha_vencimiento || null, cuotas_atrasadas: d.mora?.cuotas || 0 };
    }),
  };
}

/** Avisos persistentes con su estado de leído para quien mira (las lecturas ya vienen filtradas por persona). */
export function adaptarAvisos(avisos = [], lecturas = []) {
  const leidos = new Set((lecturas || []).map(l => l.aviso_id));
  return (avisos || []).map(a => ({ id: a.id, tipo: a.tipo, titulo: a.titulo, mensaje: a.mensaje, fecha: a.created_at, leido: leidos.has(a.id) }));
}

/** Invitaciones que todavía permiten unirse (sin revocar, sin vencer y con usos disponibles). Solo admins las reciben. */
export function invitacionesVigentes(invitaciones = [], hoy = fechaLocal()) {
  const ahora = new Date(`${hoy}T12:00:00`);
  return (invitaciones || []).filter(i => !i.revocada_at && new Date(i.vence_at) > ahora && Number(i.usos) < Number(i.max_usos))
    .map(i => ({ id: i.id, rol: rolDePlantilla(i.rol), usos: Number(i.usos), maxUsos: Number(i.max_usos), vence: String(i.vence_at).slice(0, 10) }));
}
