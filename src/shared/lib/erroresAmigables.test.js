import { test } from 'node:test';
import assert from 'node:assert/strict';
import { formatearErrorAmigable } from './erroresAmigables.js';

test('oculta detalles técnicos y valores sensibles incluso en errores desconocidos', () => {
  for (const error of [null, undefined, 'SQL SELECT token_secreto', new Error('SQL constraint usuarios_email_key'), { details: 'token_secreto' }]) {
    assert.equal(formatearErrorAmigable(error), 'No se pudo completar. Revisá los datos e intentá de nuevo.');
  }
});
test('traduce restricciones, permisos, sesión y red sin revelar el mensaje original', () => {
  assert.match(formatearErrorAmigable({ code: '23505', message: 'secret' }), /ya existe/);
  assert.match(formatearErrorAmigable({ code: '23503' }), /en uso/);
  assert.match(formatearErrorAmigable({ code: '42501' }), /permiso/);
  assert.match(formatearErrorAmigable({ status: 403 }), /permiso/);
  assert.match(formatearErrorAmigable({ code: 'PGRST301' }), /sesión/);
  assert.match(formatearErrorAmigable(new TypeError('Failed to fetch secret_url')), /conexión/);
  assert.match(formatearErrorAmigable({ status: 429 }), /Esperá/);
});

test('muestra las validaciones propias de las RPC, pulidas para el usuario', async () => {
  const { formatearErrorAmigable } = await import('./erroresAmigables.js');
  assert.equal(formatearErrorAmigable({ code: '22023', message: 'Las cuotas fijas se pagan por el monto exacto de la cuota' }), 'Las cuotas fijas se pagan por el monto exacto de la cuota.');
  assert.equal(formatearErrorAmigable({ code: '22023', message: 'Pagá primero la cuota más antigua' }), 'Pagá primero la cuota más antigua.');
  assert.equal(formatearErrorAmigable({ code: '23505', message: 'Ya existe una previsión con ese nombre' }), 'Ya existe una previsión con ese nombre.');
  assert.equal(formatearErrorAmigable({ code: '23514', message: 'Medio de pago no disponible' }), 'Medio de pago no disponible.');
  assert.equal(formatearErrorAmigable({ code: '22023', message: 'Confirmá una tasa manual real en PYG por 1 USD (prohibido usar 1 como fallback)' }), 'Confirmá una tasa manual real en PYG por 1 USD.');
  assert.equal(formatearErrorAmigable({ code: '22023', message: 'Préstamo inexistente' }), 'Ese registro ya no existe. Actualizá la pantalla e intentá de nuevo.');
  assert.equal(formatearErrorAmigable({ code: '22023', message: 'El ciclo de este pago ya cerró; deshacé el cierre antes de ajustarlo' }), 'El ciclo de este pago ya cerró; deshacé el cierre antes de ajustarlo.');
  assert.equal(formatearErrorAmigable({ code: '22023', message: 'select * from perfiles; drop table x' }), 'No se pudo completar. Revisá los datos e intentá de nuevo.');
});
test('las validaciones con rastro técnico o de otros códigos siguen ocultas', async () => {
  const { formatearErrorAmigable } = await import('./erroresAmigables.js');
  const generico = 'No se pudo completar. Revisá los datos e intentá de nuevo.';
  assert.equal(formatearErrorAmigable({ code: '22023', message: 'Falta clave de idempotencia' }), generico);
  assert.equal(formatearErrorAmigable({ code: '22023', message: 'invalid parameter value for org_cuentas' }), generico);
  assert.match(formatearErrorAmigable({ code: '23505', message: 'duplicate key value violates unique constraint "org_avisos_clave_key"' }), /ya existe/);
  assert.equal(formatearErrorAmigable({ code: 'XX000', message: 'Las cuotas fijas se pagan por el monto exacto' }), generico);
  assert.match(formatearErrorAmigable({ code: '42501', message: 'No tenés permiso para pagar' }), /No tenés permiso para esta acción/);
});
