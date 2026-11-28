import { db } from './store';
import { deudaInicial, movimientosIniciales, programadosIniciales } from '../src/prototypes/datos';

/** Adaptador exclusivo de QA: los controladores reales siguen usando sus servicios reales, interceptados por Vite. */
export function iniciarControladores(restaurar = false) {
  if(restaurar && Array.isArray(db.deudas))return structuredClone(db);
  db.deudas = [structuredClone(deudaInicial), {
    id: 'tarjeta-equipo', titulo: 'Tarjeta de empresa', tipo: 'tarjeta_credito', estado: 'activa', alcance: 'familiar', moneda: 'PYG', creador_id: 'Fernando', linea_credito_total: 10000000, linea_credito_disponible: 8500000, fecha_cierre_tarjeta: 25, dia_vencimiento: 5, tasa_interes: 18, permite_pago_parcial: true, medio_pago: 'transferencia', tipo_cuenta: 'alias', alias_cuenta: 'equipo',
    cuotas_detalle: [{ id: 'tarjeta-cuota', deuda_maestra_id: 'tarjeta-equipo', numero_cuota: 1, monto_cuota: 1500000, pago_minimo: 150000, monto_abonado: 0, estado: 'pendiente', fecha_vencimiento: '2026-12-05' }],
  }, { ...structuredClone(deudaInicial), id: 'flexible', titulo: 'Crédito operativo', tipo: 'flexible', creador_id: 'Fernando', alcance: 'familiar', cuotas_detalle: [{ id: 'flex-cuota', deuda_maestra_id: 'flexible', numero_cuota: 1, monto_cuota: 500000, monto_abonado: 100000, estado: 'pendiente', fecha_vencimiento: '2026-12-10' }] }];
  db.deudas[0].cuotas_detalle.forEach(c => { c.deuda_maestra_id = db.deudas[0].id; });
  db.gastos = movimientosIniciales.filter(m => m.tipo === 'Egreso').map(m => ({ ...m, usuario_id: m.persona, pagador_id: m.persona, para_quien: 'Ambos', espacio_id: 'qa-hogar' }));
  db.ingresos = movimientosIniciales.filter(m => m.tipo === 'Ingreso').map(m => ({ ...m, concepto: m.concepto.startsWith('Sueldo') ? `[FIJO] ${m.concepto}` : m.concepto, espacio_id: 'qa-hogar' }));
  db.programados = [{ id: 'fijo-internet', concepto: 'Internet de oficina', monto: 220000, moneda: 'PYG', dia_recurrencia: 30, categoria: 'Casa', para_quien: 'Ambos', usuario_id: 'Fernando' }, { id: 'presupuesto-oficina', concepto: '[PRESUPUESTO] Oficina', monto: 300000, moneda: 'PYG', para_quien: 'Ambos', usuario_id: 'Fernando' }];
  db.salarios = programadosIniciales.map(p => ({ ...p, espacio_id: 'qa-hogar' }));
  db.historial = [{ id: 'ajuste-inicial', usuario_id: 'Edison', motivo: 'Aumento salarial', monto_anterior: 4000000, monto_nuevo: 4500000, moneda: 'PYG', created_at: '2026-10-01' }];
  sessionStorage.setItem('qa-data', JSON.stringify(db));
  return structuredClone(db);
}
export function leerControladores() { return structuredClone(db); }
export function guardarContextoDeuda(id, contexto) { Object.assign(db.deudas.find(d => d.id === id), contexto); sessionStorage.setItem('qa-data', JSON.stringify(db)); }

export function guardarContextoIngreso(contexto) {
  const lista = contexto.tipoRegistro === 'variable' || contexto.tipoRegistro === 'acreditacion' ? db.ingresos : db.salarios;
  const fila = [...lista].reverse().find(i => (i.concepto || i.descripcion) === contexto.concepto);
  if (fila) Object.assign(fila, { caja: contexto.caja, deuda_vinculada_id: contexto.deuda_vinculada_id, tasa_cambio:contexto.tasa_cambio ?? fila.tasa_cambio });
  if (contexto.tipoRegistro === 'acreditacion') {
    const programa = db.salarios.find(p => `[FIJO] ${p.descripcion}` === contexto.concepto);
    const retencion = programa?.monto_descuento > 0 && [...db.gastos].reverse().find(g => g.concepto === `[Pago Automático] ${programa.concepto_descuento || 'Retención / Descuento'}` && g.usuario_id === programa.usuario_id);
    if (retencion) retencion.caja = contexto.caja;
  }
  sessionStorage.setItem('qa-data', JSON.stringify(db));
}

export function anotarCajaMovimiento(id, contexto) {
  const fila=[...db.gastos,...db.ingresos].find(m=>m.id===id);
  if(fila && contexto.auditoria?.length && fila.cuotaId) {
    const deuda=db.deudas.find(d=>d.id===fila.deudaId);
    const cuota=deuda?.cuotas_detalle.find(c=>c.id===fila.cuotaId);
    const previo=Number(fila.aporteDeuda||fila.montoOriginal||fila.monto);
    const nuevo=contexto.anulado?0:Number(contexto.monto)/(Number(fila.tasa)||1);
    if(cuota){cuota.monto_abonado=Math.max(0,Number(cuota.monto_abonado)+nuevo-previo);cuota.estado=cuota.monto_abonado>=cuota.monto_cuota?'pagado':'pendiente';deuda.estado=deuda.cuotas_detalle.every(c=>c.estado==='pagado')?'cerrada':'activa';if(deuda.tipo==='tarjeta_credito')deuda.linea_credito_disponible=Number(deuda.linea_credito_disponible)+nuevo-previo;}
    contexto={...contexto,aporteDeuda:nuevo};
  }
  if(fila)Object.assign(fila,contexto);
  sessionStorage.setItem('qa-data',JSON.stringify(db));
}
