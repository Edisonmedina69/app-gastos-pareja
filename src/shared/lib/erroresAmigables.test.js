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
