import test from 'node:test';
import assert from 'node:assert/strict';
import { campoDelProblema, leerEnlaceRecuperacion, mensajeErrorAcceso, normalizarUsuario, tieneCorreoReal, validarNuevaContrasena } from './contrasena.js';

test('normalizarUsuario: correo, alias del superadmin y usuario interno', () => {
  assert.equal(normalizarUsuario('  Ana@Correo.com '), 'ana@correo.com');
  assert.equal(normalizarUsuario('Edison'), 'edisonmedina415@gmail.com');
  assert.equal(normalizarUsuario('fernando'), 'fernando@nandefinanza.com');
});

test('tieneCorreoReal: los usuarios internos no reciben correos', () => {
  assert.equal(tieneCorreoReal('ana@gmail.com'), true);
  assert.equal(tieneCorreoReal('fernando@nandefinanza.com'), false);
  assert.equal(tieneCorreoReal(''), false);
});

test('validarNuevaContrasena: largo, letras y números, distinta de la actual y confirmada', () => {
  assert.match(validarNuevaContrasena('', ''), /Escribí/);
  assert.match(validarNuevaContrasena('abc12', 'abc12'), /al menos 8/);
  assert.match(validarNuevaContrasena('abcdefgh', 'abcdefgh'), /letras y números/);
  assert.match(validarNuevaContrasena('12345678', '12345678'), /letras y números/);
  assert.match(validarNuevaContrasena('a1'.repeat(40), 'a1'.repeat(40)), /máximo 72/);
  assert.match(validarNuevaContrasena('clave2026', 'clave2026', 'clave2026'), /distinta/);
  assert.match(validarNuevaContrasena('clave2026', 'clave2027'), /no coinciden/);
  assert.equal(validarNuevaContrasena('Tereré2026', 'Tereré2026', 'vieja123'), '');
});

test('leerEnlaceRecuperacion: enlace válido, código PKCE y enlace vencido', () => {
  assert.deepEqual(leerEnlaceRecuperacion('#access_token=x&type=recovery'), { recuperacion: true, error: '' });
  assert.deepEqual(leerEnlaceRecuperacion('', '?code=abc'), { recuperacion: true, error: '' });
  assert.deepEqual(leerEnlaceRecuperacion('', ''), { recuperacion: false, error: '' });
  const vencido = leerEnlaceRecuperacion('#error=access_denied&error_code=otp_expired&error_description=Email+link+is+invalid+or+has+expired');
  assert.equal(vencido.recuperacion, false);
  assert.match(vencido.error, /venció/);
});

test('mensajeErrorAcceso: errores de Supabase Auth con mensaje claro', () => {
  assert.match(mensajeErrorAcceso({ code: 'same_password' }, 'x'), /distinta/);
  assert.match(mensajeErrorAcceso({ code: 'weak_password' }, 'x'), /fácil de adivinar/);
  assert.match(mensajeErrorAcceso({ code: 'over_email_send_rate_limit', status: 429 }, 'x'), /Esperá unos minutos/);
  assert.match(mensajeErrorAcceso({ message: 'Failed to fetch' }, 'x'), /conexión/);
  assert.equal(mensajeErrorAcceso({ message: 'otro' }, 'alternativo'), 'alternativo');
});

test('campoDelProblema: la confirmación solo cuando no coinciden', () => {
  assert.equal(campoDelProblema('Las contraseñas no coinciden.'), 'confirmacion');
  assert.equal(campoDelProblema('Usá al menos 8 caracteres.'), 'nueva');
});
