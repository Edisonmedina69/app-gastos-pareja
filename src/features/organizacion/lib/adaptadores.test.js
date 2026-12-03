import test from 'node:test';
import assert from 'node:assert/strict';
import { fechaLocal, construirVistaOrganizacion, adaptarEquipo, adaptarCajas, adaptarMovimientos, adaptarCuentasPorCobrar, adaptarEventos, adaptarReposiciones, totalPorReponer, plantillaDeRol, rolDePlantilla, rolInterfaz, ingresosMensualesDesdeCuentas, proximosVencimientos } from './adaptadores.js';
import { obtenerCajaUsuario } from '../../../shared/lib/cajas.js';

const equipoFilas = [
  { id: 'm1', usuario_id: 'u1', nombre: 'Fernando', apodo: '@fer', foto_url: 'https://x/f.png', rol_plantilla: 'admin', activo: true },
  { id: 'm2', usuario_id: 'u2', nombre: 'Edison', apodo: '@edi', foto_url: null, rol_plantilla: 'miembro', activo: true },
  { id: 'm3', usuario_id: 'u3', nombre: 'Edison', apodo: null, rol_plantilla: 'lectura', activo: true },
  { id: 'm4', usuario_id: 'u4', nombre: 'Baja', rol_plantilla: 'miembro', activo: false },
];

test('permisos en 1 clic: plantillas ↔ Admin | Cargar y ver | Solo ver', () => {
  assert.equal(rolDePlantilla('admin'), 'Admin');
  assert.equal(rolDePlantilla('contador'), 'Cargar y ver');
  assert.equal(rolDePlantilla('lectura'), 'Solo ver');
  assert.equal(plantillaDeRol('Cargar y ver'), 'miembro');
  assert.equal(plantillaDeRol('Solo ver'), 'lectura');
  assert.throws(() => plantillaDeRol('Dueño'), /Permiso inválido/);
  assert.equal(rolInterfaz('Admin'), 'admin_hogar');
  assert.equal(rolInterfaz('Solo ver'), 'lectura');
});

test('equipo: claves visibles únicas, apodo/foto y fuera los inactivos', () => {
  const e = adaptarEquipo(equipoFilas);
  assert.deepEqual(Object.keys(e.roles), ['Fernando', 'Edison', 'Edison (2)']);
  assert.deepEqual(e.perfiles.Fernando, { nombre: 'Fernando', apodo: '@fer', foto: 'https://x/f.png' });
  assert.equal(e.perfiles['Edison (2)'].nombre, 'Edison');
  assert.equal(e.miembroPorClave['Edison (2)'], 'm3');
  assert.equal(e.clavePorUsuario.u2, 'Edison');
  assert.equal(e.roles['Edison (2)'], 'Solo ver');
  assert.equal(e.clavePorUsuario.u4, undefined);
});

test('cajas: principal, responsable por clave y caja por defecto del usuario logueado', () => {
  const { clavePorUsuario } = adaptarEquipo(equipoFilas);
  const cajas = adaptarCajas([
    { id: 'c1', nombre: 'Caja Principal', es_principal: true, responsable_usuario_id: 'u1', responsable_id: 'm1', moneda: 'PYG', tasa_base: 1, saldo: '6000000.000000', activa: true },
    { id: 'c2', nombre: 'Caja de Edison', es_principal: false, responsable_usuario_id: 'u2', moneda: 'USD', tasa_base: '7500', saldo: '120.5', activa: true },
    { id: 'c3', nombre: 'Custodia', tipo: 'socio', activa: true },
    { id: 'c4', nombre: 'Vieja', activa: false },
  ], clavePorUsuario);
  assert.equal(cajas.length, 2);
  assert.deepEqual([cajas[0].principal, cajas[0].responsable, cajas[0].saldo], [true, 'Fernando', 6000000]);
  assert.deepEqual([cajas[1].moneda, cajas[1].tasa_base, cajas[1].saldo], ['USD', 7500, 120.5]);
  assert.equal(obtenerCajaUsuario(cajas, { id: 'u2', nombre: 'Edison' }), 'c2');
  assert.equal(obtenerCajaUsuario(cajas, { id: 'u9', nombre: 'Cristian' }), 'c1');
});

test('movimientos: reversiones como auditoría, ajustes heredan historial y transferencias con destino', () => {
  const { clavePorUsuario } = adaptarEquipo(equipoFilas);
  const filas = [
    { id: 'o1', tipo: 'pago', concepto: 'Insumos', cuenta_id: 'c2', importe_firmado: '-85000', importe_base_firmado: '-85000', persona_id: 'u2', registrado_por: 'u2', fecha_efectiva: '2026-11-27', medio_codigo: 'efectivo', comprobante_nro: '84930', anulado: true },
    { id: 'r1', tipo: 'reversion', reversa_de: 'o1', motivo: 'Ticket corregido', registrado_por: 'u1', created_at: '2026-11-28T10:00:00Z' },
    { id: 'o2', tipo: 'pago', concepto: 'Insumos', cuenta_id: 'c2', importe_firmado: '-90000', importe_base_firmado: '-90000', persona_id: 'u2', registrado_por: 'u1', reemplaza_a: 'o1', motivo: 'Ticket corregido', fecha_efectiva: '2026-11-27', anulado: false },
    { id: 'o3', tipo: 'transferencia', concepto: 'Reposición · Combustible', cuenta_id: 'c1', importe_firmado: '-250000', importe_base_firmado: '-250000', cuenta_destino_id: 'c2', importe_destino: '250000', persona_id: 'u2', registrado_por: 'u1', motivo: 'Viaje CDE', fecha_efectiva: '2026-11-28', anulado: false },
    { id: 'o4', tipo: 'cobro', concepto: 'Comercial del Este · Portal', cuenta_id: 'c1', importe_firmado: '2400000', importe_base_firmado: '2400000', registrado_por: 'u1', fecha_efectiva: '2026-11-28', anulado: false },
  ];
  const ms = adaptarMovimientos(filas, clavePorUsuario, { 'Viaje CDE': true });
  assert.deepEqual(ms.map(m => m.id), ['o2', 'o3', 'o4']);
  const ajuste = ms[0];
  assert.deepEqual([ajuste.tipo, ajuste.monto, ajuste.persona, ajuste.ajustado, ajuste.anulado], ['Egreso', 90000, 'Edison', true, false]);
  assert.deepEqual(ajuste.auditoria.map(a => [a.accion, a.actor, a.motivo, a.montoAnterior, a.montoNuevo]), [['Ajustado', 'Fernando', 'Ticket corregido', 85000, 90000]]);
  assert.deepEqual([ms[1].tipo, ms[1].cuentaDestinoId, ms[1].importeDestino, ms[1].evento], ['Reposición', 'c2', 250000, 'Viaje CDE']);
  assert.deepEqual([ms[2].tipo, ms[2].mes, ms[2].anio, ms[2].persona], ['Ingreso', 11, 2026, 'Fernando']);
  const anulada = adaptarMovimientos([{ ...filas[0] }, filas[1]], clavePorUsuario);
  assert.deepEqual(anulada[0].auditoria.map(a => [a.accion, a.actor]), [['Anulado', 'Fernando']]);
  assert.equal(anulada[0].anulado, true);
});

test('cuentas por cobrar: vencido derivado, iniciales y mensuales como ingresos programados', () => {
  const cs = adaptarCuentasPorCobrar([
    { id: 'a', cliente_nombre: 'Comercial del Este', concepto: 'Portal', monto: '2400000', fecha_vencimiento: '2026-11-30', frecuencia: 'mensual', estado: 'pendiente' },
    { id: 'b', cliente_nombre: 'Estudio Norte', concepto: 'Web', monto: '850000', fecha_vencimiento: '2026-11-25', frecuencia: 'unica', estado: 'pendiente' },
    { id: 'c', cliente_nombre: 'Clínica', concepto: 'Turnos', monto: '1600000', fecha_vencimiento: '2026-11-20', frecuencia: 'unica', estado: 'cobrado', movimiento_id: 'o4' },
  ], '2026-11-27');
  assert.deepEqual(cs.map(c => c.estado), ['Pendiente', 'Vencido', 'Cobrado']);
  assert.equal(cs[0].iniciales, 'CD');
  assert.equal(cs[2].movimientoId, 'o4');
  const mensuales = ingresosMensualesDesdeCuentas(cs);
  assert.deepEqual(mensuales.map(m => [m.descripcion, m.dia_recurrencia, m.monto]), [['Comercial del Este · Portal', 30, 2400000]]);
});

test('eventos: involucrados por clave y estados del check OK', () => {
  const { clavePorUsuario } = adaptarEquipo(equipoFilas);
  const [ev] = adaptarEventos(
    [{ id: 'e1', nombre: 'Viaje CDE', tipo_codigo: 'viaje', fecha: '2026-11-25' }],
    [{ evento_id: 'e1', usuario_id: 'u2' }, { evento_id: 'e1', usuario_id: 'u4' }],
    [
      { id: 'g1', evento_id: 'e1', concepto: 'Combustible', pagador_id: 'u2', monto: '250000', estado: 'pendiente_ok', medio_codigo: 'transferencia' },
      { id: 'g2', evento_id: 'e1', concepto: 'Hospedaje', pagador_id: 'u2', monto: '280000', estado: 'aprobado', aprobado_por: 'u1', medio_codigo: 'transferencia', auditoria: [{ accion: 'OK', actor: 'u1' }] },
      { id: 'g3', evento_id: 'e1', concepto: 'Peaje', pagador_id: 'u2', monto: '30000', estado: 'transferido', movimiento_id: 'o9' },
    ], clavePorUsuario);
  assert.deepEqual(ev.involucrados, ['Edison', 'Ex integrante']);
  assert.deepEqual(ev.gastos.map(g => g.estado), ['Pendiente de OK', 'OK por Fernando', 'Transferido']);
  assert.equal(ev.gastos[1].auditoria[0].actor, 'Fernando');
  assert.equal(ev.gastos[2].movimientoId, 'o9');
  assert.equal(ev.tipo, 'viaje');
});

test('reposiciones: solo débitos fuera de la principal, con su total pendiente y vencimientos', () => {
  const cajas = [{ id: 'c1', nombre: 'Caja Principal', principal: true }, { id: 'c2', nombre: 'Caja de Edison', responsable: 'Edison' }];
  const deudas = [
    { id: 'd1', titulo: 'Servidor Cloud / Hosting', monto: '320000', debito_automatico: true, caja_debito_id: 'c2', debito_movimiento_id: 'o5', estado_reposicion: 'Enviado', fecha_vencimiento: '2026-12-15', activa: true },
    { id: 'd2', titulo: 'Internet', monto: '220000', debito_automatico: true, caja_debito_id: 'c1', debito_movimiento_id: 'o6', estado_reposicion: 'Pendiente', fecha_vencimiento: '2026-11-30', activa: true },
    { id: 'd3', titulo: 'Sin débito aún', monto: '1', debito_automatico: true, caja_debito_id: 'c2', estado_reposicion: 'Pendiente', fecha_vencimiento: '2026-12-01', activa: true },
  ];
  const reps = adaptarReposiciones(deudas, cajas, [{ id: 'o5', monto: 320000, fecha: '2026-11-15', comprobante: '84921' }]);
  assert.deepEqual(reps.map(r => [r.titulo, r.caja, r.titular, r.estado, r.fecha, r.comprobante]), [['Servidor Cloud / Hosting', 'Caja de Edison', 'Edison', 'Enviado', '2026-11-15', '84921']]);
  assert.equal(totalPorReponer(reps), 320000);
  assert.equal(totalPorReponer([{ ...reps[0], estado: 'Recibido' }]), 0);
  const prox = proximosVencimientos(deudas, cajas);
  assert.deepEqual(prox.map(p => [p[0], p[2], p[3], p[4]]), [['30', 'Internet', 'Débito automático · Caja Principal', 220000], ['01', 'Sin débito aún', 'Débito automático · Caja de Edison', 1]]);
});

test('vista completa: actor logueado, reposición pendiente por caja y KPIs reales', () => {
  const raw = {
    equipo: equipoFilas,
    cajas: [
      { id: 'c1', nombre: 'Caja Principal', es_principal: true, responsable_usuario_id: 'u1', moneda: 'PYG', saldo: 5680000, activa: true },
      { id: 'c2', nombre: 'Caja de Edison', responsable_usuario_id: 'u2', moneda: 'PYG', saldo: 880000, activa: true },
    ],
    movimientos: [{ id: 'o5', tipo: 'pago', concepto: 'Servidor Cloud / Hosting', cuenta_id: 'c2', importe_firmado: -320000, importe_base_firmado: -320000, registrado_por: 'u2', fecha_efectiva: '2026-11-15', comprobante_nro: '84921' }],
    cuentasPorCobrar: [{ id: 'a', cliente_nombre: 'Estudio Norte', concepto: 'Web', monto: 850000, fecha_vencimiento: '2026-11-25', frecuencia: 'unica', estado: 'pendiente' }],
    deudas: [{ id: 'd1', titulo: 'Servidor Cloud / Hosting', monto: 320000, debito_automatico: true, caja_debito_id: 'c2', debito_movimiento_id: 'o5', estado_reposicion: 'Pendiente', fecha_vencimiento: '2026-12-15', activa: true }],
    eventos: [], participantes: [], gastosEventos: [], fotoEspacio: 'https://x/org.png',
  };
  const v = construirVistaOrganizacion(raw, 'u2', '2026-11-27');
  assert.equal(v.actor, 'Edison');
  assert.deepEqual(v.reposicionPorCaja, { c2: 'Pendiente' });
  assert.equal(v.porReponer, 320000);
  assert.deepEqual([v.reposiciones[0].fechaTexto, v.reposiciones[0].puedeRecibir], ['15/11', true]);
  assert.equal(construirVistaOrganizacion(raw, 'u1', '2026-11-27').reposiciones[0].puedeRecibir, false);
  assert.deepEqual(v.reposicionDestacada, { titulo: 'Servidor Cloud / Hosting', detalle: 'Caja de Edison · Débito realizado' });
  assert.equal(v.kpisDeudas.detallePorReponer, 'Caja de Edison');
  assert.equal(v.detalleVencidas, '1 mensualidad vencida');
  assert.equal(v.fijos[0].dia_recurrencia, 15);
  assert.equal(v.fotoEspacio, 'https://x/org.png');
  assert.equal(v.movimientos[0].cajaNombre, 'Caja de Edison');
});

test('fecha local: a las 22:00 de Paraguay sigue siendo el mismo día', () => {
  assert.equal(fechaLocal(new Date(2026, 10, 28, 22, 30)), '2026-11-28');
  assert.equal(fechaLocal(new Date(2026, 0, 5, 0, 1)), '2026-01-05');
});

test('tarjetas: ciclos como cuotas, disponible calculado, compras como egreso y pago como transferencia', async () => {
  const { adaptarTarjetas, movimientosDeCompras } = await import('./adaptadores.js');
  const deudas = [{ id: 't1', tipo: 'tarjeta', activa: true, titulo: 'Visa Oro', moneda: 'PYG', linea_credito: '5000000', dia_cierre: 25, dia_vencimiento: 5, tasa_interes: '36', nro_tarjeta: '4321', creado_por: 'u1', fecha_vencimiento: '2026-12-07', monto: 5000000, debito_automatico: false }];
  const cuotas = [
    { id: 'c1', deuda_id: 't1', numero: 1, saldo_inicial: '800000', compras: '1000000', abonado: '300000', interes: '45000', estado: 'cerrada', fecha_vencimiento: '2026-11-05' },
    { id: 'c2', deuda_id: 't1', numero: 2, saldo_inicial: '1545000', compras: '55000', abonado: '0', interes: '0', estado: 'pendiente', fecha_vencimiento: '2026-12-07', fecha_cierre: '2026-11-25' },
  ];
  const [t] = adaptarTarjetas(deudas, cuotas);
  assert.equal(t.tipo, 'tarjeta_credito');
  assert.equal(t.linea_credito_disponible, 3400000);
  assert.deepEqual(t.cuotas_detalle.map(c => [c.numero_cuota, c.monto_cuota, c.estado, c.pago_minimo]), [[1, 1800000, 'pagado', 180000], [2, 1600000, 'pendiente', 160000]]);
  const [m] = movimientosDeCompras([{ id: 'k1', deuda_id: 't1', cuota_id: 'c2', concepto: 'Farmacia', monto: '55000', fecha: '2026-11-20', persona_id: 'u2', anulada: false }, { id: 'k2', deuda_id: 't1', cuota_id: 'c2', concepto: 'Anulada', monto: '1', fecha: '2026-11-20', anulada: true }], deudas, { u2: 'Edison' }, cuotas);
  assert.deepEqual([m.tipo, m.monto, m.cajaNombre, m.persona, m.compraId, m.cicloAbierto], ['Egreso', 55000, 'Visa Oro', 'Edison', 'k1', true]);
  const v = construirVistaOrganizacion({
    equipo: [{ id: 'm1', usuario_id: 'u1', nombre: 'Fernando', rol_plantilla: 'admin', activo: true }],
    cajas: [{ id: 'cp', nombre: 'Caja Principal', es_principal: true, moneda: 'PYG', saldo: 0, activa: true }],
    movimientos: [{ id: 'op1', tipo: 'pago', concepto: 'Pago tarjeta · Visa Oro', cuenta_id: 'cp', importe_firmado: -300000, importe_base_firmado: -300000, registrado_por: 'u1', fecha_efectiva: '2026-11-10' }],
    cuentasPorCobrar: [], deudas, eventos: [], participantes: [], gastosEventos: [], cuotasDeudas: cuotas,
    comprasTarjeta: [{ id: 'k1', deuda_id: 't1', cuota_id: 'c2', concepto: 'Farmacia', monto: 55000, fecha: '2026-11-20', persona_id: 'u1' }],
    pagosDeudas: [{ deuda_id: 't1', cuota_id: 'c1', operacion_id: 'op1', monto: 300000 }],
  }, 'u1', '2026-11-27');
  assert.deepEqual(v.movimientos.map(x => [x.concepto, x.tipo]), [['Farmacia', 'Egreso'], ['Pago tarjeta · Visa Oro', 'Transferencia']]);
  assert.equal(v.tarjetas.length, 1);
  assert.equal(v.fijos.length, 0);
  assert.deepEqual(v.vencimientos.map(x => [x[2], x[4]]), [['Visa Oro', 1600000]]);
});

test('préstamos: cuotas en la forma de TarjetaDeuda, mora, finalizados, vencimientos y KPIs', async () => {
  const { adaptarPrestamos, primerVencimientoPrestamo } = await import('./adaptadores.js');
  const deudas = [
    { id: 'p1', tipo: 'prestamo_fijo', activa: true, titulo: 'Vehículo', moneda: 'PYG', tasa_interes: '24', monto: 1000000, fecha_vencimiento: '2026-11-10', creado_por: 'u1', debito_automatico: false },
    { id: 'p2', tipo: 'prestamo_flexible', activa: true, titulo: 'Juan', moneda: 'PYG', tasa_interes: '0', monto: 500000, fecha_vencimiento: '2026-10-10', creado_por: 'u1', debito_automatico: false },
  ];
  const cuotas = [
    { id: 'a1', deuda_id: 'p1', numero: 1, saldo_inicial: '1000000', compras: '0', abonado: '1000000', cargos: '4500', estado: 'pagada', fecha_vencimiento: '2026-10-12' },
    { id: 'a2', deuda_id: 'p1', numero: 2, saldo_inicial: '1000000', compras: '0', abonado: '0', cargos: '4500', estado: 'pendiente', fecha_vencimiento: '2026-11-10' },
    { id: 'a3', deuda_id: 'p1', numero: 3, saldo_inicial: '1000000', compras: '0', abonado: '0', cargos: '4500', estado: 'pendiente', fecha_vencimiento: '2026-12-10' },
    { id: 'b1', deuda_id: 'p2', numero: 1, saldo_inicial: '500000', compras: '0', abonado: '500000', cargos: '0', estado: 'pagada', fecha_vencimiento: '2026-10-10' },
  ];
  const pagos = [{ deuda_id: 'p1', cuota_id: 'a1', operacion_id: 'op1', monto: 1000000 }, { deuda_id: 'p2', cuota_id: 'b1', operacion_id: 'op2', monto: 500000 }];
  const [fijo, flexible] = adaptarPrestamos(deudas, cuotas, 'u1', pagos, '2026-11-27');
  assert.deepEqual([fijo.tipo, fijo.alcance, fijo.tasa_interes, fijo.permite_pago_parcial, fijo.operaciones], ['fija', null, 24, false, ['op1']]);
  assert.deepEqual(fijo.cuotas_detalle.map(c => [c.numero_cuota, c.monto_cuota, c.monto_abonado, c.cargos, c.estado]), [[1, 1000000, 1000000, 4500, 'pagado'], [2, 1000000, 0, 4500, 'pendiente'], [3, 1000000, 0, 4500, 'pendiente']]);
  assert.deepEqual(fijo.mora, { cuotas: 1, monto: 1000000, desde: '2026-11-10' });
  assert.equal(fijo.cuotaActual.id, 'a2');
  assert.deepEqual([flexible.tipo, flexible.finalizado, flexible.totalPagado], ['flexible', true, 500000]);

  // Sin fecha: próximo día de cobro (este mes si no pasó) menos las cuotas ya pagadas; día 31 recortado.
  assert.equal(primerVencimientoPrestamo({ fechaInicio: '2026-12-05', diaVencimiento: 10 }, '2026-11-27'), '2026-12-05');
  assert.equal(primerVencimientoPrestamo({ diaVencimiento: 30 }, '2026-11-27'), '2026-11-30');
  assert.equal(primerVencimientoPrestamo({ diaVencimiento: 5 }, '2026-11-27'), '2026-12-05');
  assert.equal(primerVencimientoPrestamo({ diaVencimiento: 31, cuotasPagadas: 9 }, '2026-11-27'), '2026-02-28');

  const v = construirVistaOrganizacion({
    equipo: [{ id: 'm1', usuario_id: 'u1', nombre: 'Fernando', rol_plantilla: 'admin', activo: true }],
    cajas: [{ id: 'cp', nombre: 'Caja Principal', es_principal: true, moneda: 'PYG', saldo: 0, activa: true }],
    movimientos: [{ id: 'op1', tipo: 'pago', concepto: 'Pago cuota 1 · Vehículo', cuenta_id: 'cp', importe_firmado: -1000000, importe_base_firmado: -1000000, registrado_por: 'u1', fecha_efectiva: '2026-11-05' }],
    cuentasPorCobrar: [], deudas, eventos: [], participantes: [], gastosEventos: [], cuotasDeudas: cuotas, comprasTarjeta: [], pagosDeudas: pagos,
  }, 'u1', '2026-11-27');
  assert.deepEqual(v.prestamos.map(p => p.id), ['p1']);
  assert.equal(v.fijos.length, 0);
  assert.deepEqual(v.archivadas.map(a => [a.titulo, a.monto, a.detalle]), [['Juan', 500000, '1 de 1 cuotas · Finalizado el 10/10']]);
  assert.deepEqual(v.vencimientos.map(x => [x[2], x[4]]), [['Vehículo', 1000000]]);
  assert.deepEqual([v.kpisDeudas.proximas, v.kpisDeudas.pagado], [1000000, 1000000]);
  assert.equal(v.movimientos[0].tipo, 'Egreso');
});

test('medio de pago: fijos, tarjetas y préstamos exponen el medio habitual y los datos de cuenta', async () => {
  const { medioDePago } = await import('./adaptadores.js');
  assert.deepEqual(medioDePago({}), { medio_pago: 'transferencia', tipo_cuenta: null, alias_cuenta: null, nro_cuenta: null, nombre_titular: null, ci_titular: null });
  const v = construirVistaOrganizacion({
    equipo: [{ id: 'm1', usuario_id: 'u1', nombre: 'Fernando', rol_plantilla: 'admin', activo: true }],
    cajas: [{ id: 'cp', nombre: 'Caja Principal', es_principal: true, moneda: 'PYG', saldo: 0, activa: true }],
    movimientos: [], cuentasPorCobrar: [], eventos: [], participantes: [], gastosEventos: [], cuotasDeudas: [], comprasTarjeta: [], pagosDeudas: [],
    deudas: [{ id: 'f1', tipo: 'fijo', activa: true, titulo: 'Internet', moneda: 'PYG', monto: 220000, fecha_vencimiento: '2026-12-05', debito_automatico: false,
      medio_codigo: 'transferencia', tipo_cuenta: 'nro_cuenta', nro_cuenta: '001-1', nombre_titular: 'Tigo S.A.', ci_titular: '800' }],
  }, 'u1', '2026-11-27');
  const [f] = v.fijos;
  assert.deepEqual([f.medio_pago, f.tipo_cuenta, f.nro_cuenta, f.nombre_titular, f.ci_titular], ['transferencia', 'nro_cuenta', '001-1', 'Tigo S.A.', '800']);
});

test('previsiones: consumo del mes con gastos vinculados no anulados y destinatario por clave', async () => {
  const { adaptarPrevisiones } = await import('./adaptadores.js');
  const previsiones = [{ id: 'pv1', nombre: 'Oficina', monto: '1000000', responsable_usuario_id: null }, { id: 'pv2', nombre: 'Viáticos', monto: 300000, responsable_usuario_id: 'u2' }];
  const vinculos = [{ operacion_id: 'g1', prevision_id: 'pv1' }, { operacion_id: 'g2', prevision_id: 'pv1' }, { operacion_id: 'g3', prevision_id: 'pv1' }, { operacion_id: 'g4', prevision_id: 'pv2' }];
  const movimientos = [
    { id: 'g1', tipo: 'Egreso', monto: 600000, fecha: '2026-11-03', anulado: false },
    { id: 'g2', tipo: 'Egreso', monto: 500000, fecha: '2026-11-20', anulado: true },
    { id: 'g3', tipo: 'Egreso', monto: 900000, fecha: '2026-10-30', anulado: false },
    { id: 'g4', tipo: 'Egreso', monto: 120000, fecha: '2026-11-05', anulado: false },
    { id: 'x', tipo: 'Egreso', monto: 50000, fecha: '2026-11-05', anulado: false },
  ];
  const r = adaptarPrevisiones(previsiones, vinculos, movimientos, { u2: 'Edison' }, '2026-11');
  assert.deepEqual(r.map(p => [p.nombre, p.concepto, p.monto, p.para_quien, p.consumido]), [['Oficina', 'Oficina', 1000000, 'Ambos', 600000], ['Viáticos', 'Viáticos', 300000, 'Edison', 120000]]);
});

test('sueldos programados: cobrado del mes con cobro vigente, beneficiario por clave e historial con descripción', async () => {
  const { adaptarIngresosProgramados } = await import('./adaptadores.js');
  const programados = [
    { id: 's1', descripcion: 'Sueldo Edison', monto: '4000000', moneda: 'PYG', dia_recurrencia: 1, solo_dias_habiles: false, ajuste_dia_habil: 'anterior', categoria: 'Sueldo', caja_id: 'c2', beneficiario_usuario_id: 'u2', monto_descuento: '350000', concepto_descuento: 'Cuota préstamo' },
    { id: 's2', descripcion: 'Alquiler cochera', monto: 500000, moneda: 'PYG', dia_recurrencia: 10, caja_id: 'cp', beneficiario_usuario_id: null, monto_descuento: 0 },
    { id: 's3', descripcion: 'Honorarios', monto: 900000, dia_recurrencia: 5, caja_id: 'cp' },
  ];
  const acreditaciones = [
    { ingreso_programado_id: 's1', periodo: '2026-11-01', operacion_id: 'op1' },
    { ingreso_programado_id: 's2', periodo: '2026-11-01', operacion_id: 'op2' },
    { ingreso_programado_id: 's3', periodo: '2026-10-01', operacion_id: 'op3' },
  ];
  const movimientos = [{ id: 'op1', anulado: false }, { id: 'op2', anulado: true }, { id: 'op3', anulado: false }];
  const cajas = [{ id: 'c2', nombre: 'Caja de Edison' }, { id: 'cp', nombre: 'Caja Principal' }];
  const historial = [{ id: 'h1', ingreso_programado_id: 's1', monto_anterior: 3500000, monto_nuevo: '4000000', moneda: 'PYG', motivo: 'Aumento Salarial', created_at: '2026-11-02T10:00:00Z' }];
  const r = adaptarIngresosProgramados(programados, acreditaciones, historial, movimientos, cajas, { u2: 'Edison' }, '2026-11-27');
  assert.deepEqual(r.programados.map(p => [p.id, p.cobradoEsteMes, p.caja, p.beneficiario, p.monto_descuento]), [['s1', true, 'de Edison', 'Edison', 350000], ['s2', false, 'Principal', '', 0], ['s3', false, 'Principal', '', 0]]);
  assert.deepEqual(r.historialSalarios.map(h => [h.motivo, h.monto_anterior, h.monto_nuevo]), [['Aumento Salarial · Sueldo Edison', 3500000, 4000000]]);
});

test('salud financiera de organización: deudas reales repartidas entre integrantes e ingresos propios por beneficiario o caja', async () => {
  const { saludOrganizacion } = await import('./adaptadores.js');
  const cajas = [{ id: 'cp', responsable_id: 'u1', moneda: 'PYG', tasa_base: 1 }, { id: 'c2', responsable_id: 'u2', moneda: 'PYG', tasa_base: 1 }];
  const movimientos = [
    { id: 'op1', tipo: 'Ingreso', monto: 4000000, caja: 'cp', fecha: '2026-11-05', mes: 11, anio: 2026, anulado: false }, // sueldo de u2 acreditado en la caja de u1
    { id: 'op2', tipo: 'Ingreso', monto: 2000000, caja: 'cp', fecha: '2026-11-10', mes: 11, anio: 2026, anulado: false }, // cobro en caja de u1
    { id: 'op3', tipo: 'Ingreso', monto: 9000000, caja: 'cp', fecha: '2026-11-11', mes: 11, anio: 2026, anulado: true },
    { id: 'op4', tipo: 'Ingreso', monto: 1000000, caja: 'c2', fecha: '2026-10-30', mes: 10, anio: 2026, anulado: false }, // otro mes
    { id: 'g1', tipo: 'Egreso', monto: 500000, caja: 'cp', fecha: '2026-11-01', mes: 11, anio: 2026, anulado: false },
  ];
  const deudas = [
    { id: 'p1', tipo: 'fija', moneda: 'PYG', estado: 'activa', cuotas_detalle: [{ estado: 'pagado', monto_cuota: 1000000, monto_abonado: 1000000 }, { estado: 'pendiente', monto_cuota: 1000000, monto_abonado: 200000 }] },
    { id: 't1', tipo: 'tarjeta_credito', moneda: 'PYG', estado: 'activa', cuotas_detalle: [{ estado: 'pendiente', monto_cuota: 2000000, monto_abonado: 0, pago_minimo: 200000 }] },
  ];
  const programados = [{ id: 's1', usuario_id: 'u2', dia_recurrencia: 5 }];
  const acreditaciones = [{ ingreso_programado_id: 's1', periodo: '2026-11-01', operacion_id: 'op1' }];
  const datos = { movimientos, cajas, deudas, programados, acreditaciones, integrantes: 2 };
  // Carga total: 800.000 (resto de la cuota) + 200.000 (pago mínimo) = 1.000.000; ingresos del mes: 6.000.000.
  const u1 = saludOrganizacion({ ...datos, usuarioId: 'u1' }, '2026-11-27');
  assert.deepEqual([u1.familiar.carga, u1.familiar.ingresos, Math.round(u1.familiar.indice * 100) / 100], [1000000, 6000000, 16.67]);
  assert.deepEqual([u1.individual.carga, u1.individual.ingresos, u1.individual.indice], [500000, 2000000, 25]);
  const u2 = saludOrganizacion({ ...datos, usuarioId: 'u2' }, '2026-11-27');
  assert.deepEqual([u2.individual.carga, u2.individual.ingresos, Math.round(u2.individual.indice * 100) / 100], [500000, 4000000, 12.5]);
  assert.equal(u1.balanceHogar, 6000000 - 500000 - 1000000);
});

test('asistente: contexto compacto de 60 días sin anulados y resumen de compromisos', async () => {
  const { contextoAsistente } = await import('./adaptadores.js');
  const vista = {
    movimientos: [
      { id: 'a', tipo: 'Egreso', concepto: 'Insumos', monto: 85000, fecha: '2026-11-20', cajaNombre: 'Caja de Edison', anulado: false, auditoria: [{ x: 1 }] },
      { id: 'b', tipo: 'Egreso', concepto: 'Viejo', monto: 1, fecha: '2026-08-01', anulado: false },
      { id: 'c', tipo: 'Egreso', concepto: 'Anulado', monto: 1, fecha: '2026-11-21', anulado: true },
      { id: 'd', tipo: 'Ingreso', concepto: 'Cobro', monto: 2400000, fecha: '2026-11-27', anulado: false },
    ],
    prestamos: [{ titulo: 'Vehículo', tipo: 'fija', moneda: 'PYG', mora: { cuotas: 1 }, cuotas_detalle: [{ estado: 'pendiente', monto_cuota: 1000000, monto_abonado: 200000, fecha_vencimiento: '2026-11-10' }] }],
    tarjetas: [],
  };
  const c = contextoAsistente(vista, '2026-11-27');
  assert.deepEqual(c.gastos, [{ concepto: 'Insumos', monto: 85000, fecha: '2026-11-20', caja: 'Caja de Edison' }]);
  assert.deepEqual(c.ingresos.map(i => i.concepto), ['Cobro']);
  assert.deepEqual(c.compromisos, [{ titulo: 'Vehículo', tipo: 'fija', moneda: 'PYG', cuota_pendiente: 800000, vence: '2026-11-10', cuotas_atrasadas: 1 }]);
});

test('avisos: leído según las lecturas propias', async () => {
  const { adaptarAvisos } = await import('./adaptadores.js');
  const r = adaptarAvisos([{ id: 'a1', tipo: 'alerta', titulo: 'Vencimiento', mensaje: 'X', created_at: '2026-11-30T10:00:00Z' }, { id: 'a2', tipo: 'exito', titulo: 'Ingreso acreditado', mensaje: 'Y', created_at: '2026-11-29T10:00:00Z' }], [{ aviso_id: 'a2' }]);
  assert.deepEqual(r.map(a => [a.id, a.leido]), [['a1', false], ['a2', true]]);
});

test('invitaciones: solo las vigentes (sin revocar, sin vencer y con usos)', async () => {
  const { invitacionesVigentes } = await import('./adaptadores.js');
  const r = invitacionesVigentes([
    { id: 'i1', rol: 'miembro', vence_at: '2026-12-05T10:00:00Z', max_usos: 2, usos: 1, revocada_at: null },
    { id: 'i2', rol: 'lectura', vence_at: '2026-12-05T10:00:00Z', max_usos: 1, usos: 1, revocada_at: null },
    { id: 'i3', rol: 'admin', vence_at: '2026-11-20T10:00:00Z', max_usos: 1, usos: 0, revocada_at: null },
    { id: 'i4', rol: 'miembro', vence_at: '2026-12-05T10:00:00Z', max_usos: 1, usos: 0, revocada_at: '2026-11-29T10:00:00Z' },
  ], '2026-11-30');
  assert.deepEqual(r, [{ id: 'i1', rol: 'Cargar y ver', usos: 1, maxUsos: 2, vence: '2026-12-05' }]);
});

test('saldo de apertura (ajuste): tipo propio con su signo, sin medio ni evento; no cuenta como ingreso ni egreso', () => {
  const [salida, entrada] = adaptarMovimientos([
    { id: 'a1', tipo: 'ajuste', concepto: 'Saldo de apertura', cuenta_id: 'c1', importe_firmado: -4850000, importe_base_firmado: -4850000, registrado_por: 'u1', fecha_efectiva: '2026-12-01' },
    { id: 'a2', tipo: 'ajuste', concepto: 'Saldo de apertura', cuenta_id: 'c2', importe_firmado: 270000, importe_base_firmado: 270000, registrado_por: 'u1', fecha_efectiva: '2026-12-01' },
  ], {}, {});
  assert.deepEqual([salida.tipo, salida.entrada, salida.monto, salida.medio, salida.evento, entrada.tipo, entrada.entrada], ['Ajuste', false, 4850000, '', '', 'Ajuste', true]);
});

test('pagos de cuotas y KPIs de deudas: Pagado este mes incluye tarjetas/préstamos, separa atrasadas y etiqueta cuotas', () => {
  const deudas = [
    { id: 't1', tipo: 'tarjeta', activa: true, titulo: 'Visa Oro', moneda: 'PYG', linea_credito: 5000000, dia_cierre: 25, dia_vencimiento: 5, tasa_interes: 0, fecha_vencimiento: '2026-12-05', monto: 5000000, debito_automatico: false },
    { id: 'p1', tipo: 'prestamo_fijo', activa: true, titulo: 'Vehículo', moneda: 'PYG', tasa_interes: 0, monto: 1000000, fecha_vencimiento: '2026-11-10', debito_automatico: false },
  ];
  const cuotas = [
    { id: 'ct1', deuda_id: 't1', numero: 1, saldo_inicial: 1000000, compras: 0, abonado: 400000, estado: 'pendiente', fecha_vencimiento: '2026-12-05' },
    { id: 'cp1', deuda_id: 'p1', numero: 1, saldo_inicial: 1000000, compras: 0, abonado: 1000000, estado: 'pagada', fecha_vencimiento: '2026-10-10' },
    { id: 'cp2', deuda_id: 'p1', numero: 2, saldo_inicial: 1000000, compras: 0, abonado: 0, estado: 'pendiente', fecha_vencimiento: '2026-11-10' },
    { id: 'cp3', deuda_id: 'p1', numero: 3, saldo_inicial: 1000000, compras: 0, abonado: 0, estado: 'pendiente', fecha_vencimiento: '2026-11-30' },
  ];
  const movimientos = [
    { id: 'op-t1', tipo: 'pago', concepto: 'Abono Visa', cuenta_id: 'cp', importe_firmado: -400000, importe_base_firmado: -400000, registrado_por: 'u1', fecha_efectiva: '2026-11-12' },
    { id: 'op-p1', tipo: 'pago', concepto: 'Cuota 1 Vehículo', cuenta_id: 'cp', importe_firmado: -1000000, importe_base_firmado: -1000000, registrado_por: 'u1', fecha_efectiva: '2026-11-05' },
  ];
  const pagosDeudas = [
    { deuda_id: 't1', cuota_id: 'ct1', operacion_id: 'op-t1', monto: 400000 },
    { deuda_id: 'p1', cuota_id: 'cp1', operacion_id: 'op-p1', monto: 1000000 },
  ];
  const v = construirVistaOrganizacion({
    equipo: [{ id: 'm1', usuario_id: 'u1', nombre: 'Fernando', rol_plantilla: 'admin', activo: true }],
    cajas: [{ id: 'cp', nombre: 'Caja Principal', es_principal: true, moneda: 'PYG', saldo: 0, activa: true }],
    movimientos, cuentasPorCobrar: [], deudas, eventos: [], participantes: [], gastosEventos: [],
    cuotasDeudas: cuotas, comprasTarjeta: [], pagosDeudas,
  }, 'u1', '2026-11-27');
  assert.equal(v.kpisDeudas.pagado, 1400000);
  assert.equal(v.kpisDeudas.detalleProximas, '1 vence en 7 días · 1 atrasada');
  assert.equal(v.movimientos.find(m => m.id === 'op-t1').etiquetaCuota, 'Cuota 1 · Visa Oro');
  assert.equal(v.movimientos.find(m => m.id === 'op-p1').etiquetaCuota, 'Cuota 1 · Vehículo');
  assert.deepEqual(v.tarjetas[0].cuotas_detalle[0].pagos, [{ operacionId: 'op-t1', fecha: '2026-11-12', caja: 'Caja Principal', persona: 'Fernando', monto: 400000 }]);
  assert.deepEqual(v.prestamos[0].cuotas_detalle[0].pagos, [{ operacionId: 'op-p1', fecha: '2026-11-05', caja: 'Caja Principal', persona: 'Fernando', monto: 1000000 }]);
});

test('deuda fija en USD: próximas cuotas y vencimientos se muestran en Gs. con la cotización, nunca 17 Gs.', () => {
  const base = {
    equipo: equipoFilas, cajas: [{ id: 'c1', nombre: 'Caja Principal', es_principal: true, responsable_usuario_id: 'u1', moneda: 'PYG', tasa_base: 1, saldo: '1000000', activa: true }],
    movimientos: [], cuentasPorCobrar: [], eventos: [], participantes: [], gastosEventos: [],
    deudas: [{ id: 'dx', titulo: 'Servidor contabo', monto: '17.49', moneda: 'USD', tipo: 'fijo', debito_automatico: true, caja_debito_id: 'c1', estado_reposicion: 'Pendiente', fecha_vencimiento: '2026-12-01', activa: true }],
  };
  const v = construirVistaOrganizacion({ ...base, cotizaciones: { USD: { tasa: 6350, fuente: 'MaxiCambios', actualizada: '2026-12-02 18:00:42' } } }, 'u1', '2026-12-02');
  assert.equal(v.kpisDeudas.proximas, 111062); // 17,49 × 6.350 = 111.061,5 → 111.062
  assert.equal(v.vencimientos[0][4], 111062);
  assert.match(v.vencimientos[0][3], /USD 17,49/);
  assert.equal(v.fijos[0].montoPYG, 111062);
  assert.equal(v.fijos[0].cotizacionReferencia.fuente, 'MaxiCambios');

  const sin = construirVistaOrganizacion(base, 'u1', '2026-12-02');
  assert.equal(sin.kpisDeudas.proximas, 0);
  assert.match(sin.kpisDeudas.detalleProximas, /1 sin cotización/);
  assert.equal(sin.vencimientos[0][4], null);
  assert.equal(sin.fijos[0].montoPYG, null);
});

test('débito automático: queda pendiente hasta confirmarlo y figura vencido después del vencimiento', () => {
  const base = {
    equipo: equipoFilas, cajas: [{ id: 'c1', nombre: 'Caja Principal', es_principal: true, responsable_usuario_id: 'u1', moneda: 'PYG', tasa_base: 1, saldo: '1000000', activa: true }],
    movimientos: [], cuentasPorCobrar: [], eventos: [], participantes: [], gastosEventos: [],
    deudas: [{ id: 'dx', titulo: 'Servidor', monto: '150000', moneda: 'PYG', tipo: 'fijo', debito_automatico: true, caja_debito_id: 'c1', estado_reposicion: 'Pendiente', fecha_vencimiento: '2026-12-01', activa: true }],
  };
  assert.equal(construirVistaOrganizacion(base, 'u1', '2026-11-30').fijos[0].debitoVencido, false);
  const vencida = construirVistaOrganizacion(base, 'u1', '2026-12-02').fijos[0];
  assert.equal(vencida.debitoVencido, true);
  assert.equal(vencida.pagadoEsteMes, false);
  // Confirmado: el vencimiento avanzó al mes siguiente y ya no figura pendiente.
  const confirmada = construirVistaOrganizacion({ ...base, deudas: [{ ...base.deudas[0], debito_movimiento_id: 'o1', fecha_vencimiento: '2027-01-01' }] }, 'u1', '2026-12-02').fijos[0];
  assert.deepEqual([confirmada.pagadoEsteMes, confirmada.debitoVencido], [true, false]);
});
