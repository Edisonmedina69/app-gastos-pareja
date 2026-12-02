import test from 'node:test';
import assert from 'node:assert/strict';
import { adaptarCuentasPorCobrar } from './adaptadores.js';
import { mensualidadesPorCobrar } from './mensualidades.js';

test('la mensualidad hasta cancelar y su próximo período aparecen con los datos originales de cobro', () => {
  const cuentas = adaptarCuentasPorCobrar([
    { id: 'diciembre', plan_id: 'plan-1', tipo_plan: 'mensual', plan_activo: true, frecuencia: 'mensual', cliente_nombre: 'Cliente Alfa', concepto: 'Mantenimiento', monto: '120', moneda: 'USD', fecha_vencimiento: '2026-12-05', estado: 'cobrado' },
    { id: 'enero', plan_id: 'plan-1', tipo_plan: 'mensual', plan_activo: true, frecuencia: 'mensual', cliente_nombre: 'Cliente Alfa', concepto: 'Mantenimiento', monto: '120', moneda: 'USD', fecha_vencimiento: '2027-01-05', estado: 'pendiente' },
  ], '2026-12-06');
  const [mensualidad] = mensualidadesPorCobrar(cuentas);
  assert.equal(mensualidad, cuentas[1]);
  assert.equal(mensualidad.id, 'enero');
  assert.equal(mensualidad.moneda, 'USD');
  assert.equal(mensualidad.monto, 120);
});

test('incluye mensualidades vencidas y legadas, sin mezclar cuotas de proyectos ni cobros únicos', () => {
  const vencida = { id: 'vencida', tipoPlan: 'mensual', estado: 'Vencido', planActivo: true };
  const legado = { id: 'legado', frecuencia: 'mensual', estado: 'Pendiente' };
  assert.deepEqual(mensualidadesPorCobrar([
    vencida, legado,
    { id: 'cuota', tipoPlan: 'cuotas', frecuencia: 'mensual', estado: 'Pendiente' },
    { id: 'unica', frecuencia: 'unica', estado: 'Pendiente' },
  ]), [vencida, legado]);
});

test('el próximo vencimiento pasa de Pendiente a Vencido al avanzar el día y sigue cobrable', () => {
  const filas = [{
    id: 'proximo-mes', plan_id: 'plan-1', tipo_plan: 'mensual', plan_activo: true,
    frecuencia: 'mensual', cliente_nombre: 'Cliente Alfa', concepto: 'Mantenimiento',
    monto: '120', moneda: 'USD', fecha_vencimiento: '2027-01-05', estado: 'pendiente',
  }];

  const elDiaDelVencimiento = adaptarCuentasPorCobrar(filas, '2027-01-05');
  assert.equal(elDiaDelVencimiento[0].estado, 'Pendiente');
  assert.deepEqual(mensualidadesPorCobrar(elDiaDelVencimiento).map(c => c.id), ['proximo-mes']);

  const alDiaSiguiente = adaptarCuentasPorCobrar(filas, '2027-01-06');
  assert.equal(alDiaSiguiente[0].estado, 'Vencido');
  assert.deepEqual(mensualidadesPorCobrar(alDiaSiguiente).map(c => c.id), ['proximo-mes']);
});

test('cancelar retira la recurrencia de Ingresos mensuales y conserva la deuda en Por cobrar', () => {
  const cancelada = { id: 'cancelada', tipoPlan: 'mensual', planActivo: false, estado: 'Vencido' };
  const cuentas = [cancelada, { id: 'pagada', tipoPlan: 'mensual', planActivo: true, estado: 'Cobrado' }];
  assert.deepEqual(mensualidadesPorCobrar(cuentas), []);
  assert.equal(cuentas[0], cancelada);
  assert.equal(cuentas[0].estado, 'Vencido');
});
