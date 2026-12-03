import test from 'node:test';
import assert from 'node:assert/strict';
import { esDelMes, leerHistorialCompleto } from './historicos.js';
import { adaptarPrevisiones } from './adaptadores.js';

test('KPIs usan fecha real, año y mes locales, sin convertir el día a UTC', () => {
  const diciembre = new Date(2026, 11, 3);
  assert.equal(esDelMes('2026-10-20', diciembre), false);
  assert.equal(esDelMes('2025-12-03', diciembre), false);
  assert.equal(esDelMes('2026-12-01', diciembre), true);
  assert.equal(esDelMes(null, diciembre), false);
});

test('historial de 1201 filas incluye antiguos y no pierde empates ni inserciones nuevas', async () => {
  const filas = Array.from({ length: 1201 }, (_, i) => ({ id: String(1201 - i).padStart(5, '0'), created_at: '2026-12-03T12:00:00+00:00', fecha_efectiva: i > 1000 ? '2026-09-10' : '2026-12-03' }));
  let peticiones = 0;
  const resultado = await leerHistorialCompleto(async cursor => {
    peticiones++;
    if (cursor && peticiones === 2) filas.unshift({ id: '99999', created_at: filas[0].created_at });
    return { data: filas.filter(f => !cursor || f.id < cursor.id).slice(0, 500), error: null };
  });
  assert.equal(resultado.error, null);
  assert.equal(resultado.data.length, 1201);
  assert.equal(new Set(resultado.data.map(f => f.id)).size, 1201);
  assert.equal(resultado.data.filter(f => f.fecha_efectiva === '2026-09-10').length, 200);
  assert.equal(peticiones, 4);
});

test('una página fallida no permite exportar un historial parcial', async () => {
  const error = new Error('Sin conexión');
  const resultado = await leerHistorialCompleto(async cursor => cursor ? { error } : { data: [{ id: '1' }] });
  assert.deepEqual(resultado, { data: null, error });
});

test('gastos anteriores consumen la previsión de su mes y las anulaciones no consumen', () => {
  const [prevision] = adaptarPrevisiones([{ id: 'p', monto: 100000 }], [
    { operacion_id: 'oct', prevision_id: 'p' }, { operacion_id: 'dic', prevision_id: 'p' }, { operacion_id: 'anulado', prevision_id: 'p' },
  ], [
    { id: 'oct', tipo: 'Egreso', fecha: '2026-10-20', monto: 20000 },
    { id: 'dic', tipo: 'Egreso', fecha: '2026-12-03', monto: 5000 },
    { id: 'anulado', tipo: 'Egreso', fecha: '2026-10-20', monto: 8000, anulado: true },
  ], {}, '2026-12');
  assert.equal(prevision.consumido, 5000);
  assert.deepEqual(prevision.consumidoPorMes, { '2026-10': 20000, '2026-12': 5000 });
});
