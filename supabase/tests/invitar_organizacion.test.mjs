import test from 'node:test';
import assert from 'node:assert/strict';
import { crearHandler } from '../functions/invitar-organizacion/handler.ts';

const espacioId = '11111111-1111-4111-8111-111111111111';
const invitacion = { id: 'i1', token: 'a'.repeat(48), vence_at: '2026-12-09T12:00:00Z' };
const config = { base: 'https://base.invalid', anon: 'anon-prueba', service: 'service-prueba', app: 'https://app.invalid' };
const pedido = (body = {}, authorization = 'Bearer sesion-prueba') => new Request('https://funcion.invalid', {
  method: 'POST', headers: { ...(authorization ? { authorization } : {}), 'Content-Type': 'application/json' },
  body: JSON.stringify({ espacioId, rol: 'miembro', correo: 'persona@example.invalid', ...body }),
});
const respuesta = (body, status = 200) => new Response(JSON.stringify(body), { status });

test('SMTP sin configurar: no crea invitaciones ni cuentas de Auth', async () => {
  const prohibido = async () => assert.fail('No debe crear datos ni enviar sin configuración');
  const handler = crearHandler({ ...config, correoDisponible: false }, prohibido, prohibido);
  const r = await handler(pedido());
  assert.equal(r.status, 503);
  assert.match((await r.json()).error, /sin completar el correo/);
});

test('sin sesión o con entrada inválida no crea cuentas ni envía correos', async () => {
  const prohibido = async () => { assert.fail('No debería consultar la red ni enviar'); };
  const handler = crearHandler(config, prohibido, prohibido);
  assert.equal((await handler(pedido({}, ''))).status, 401);
  for (const cambio of [{ rol: 'admin' }, { espacioId: 'otro' }, { correo: 'x@example.invalid\r\nBcc:y@z.com' }, { correo: 'a@b.com,c@d.com' }]) {
    assert.equal((await handler(pedido(cambio))).status, 400);
  }
});

test('permiso revocado o contexto incorrecto: no usa privilegios de servicio para crear', async () => {
  let llamadas = 0;
  const handler = crearHandler(config, async () => assert.fail('Sin envío'), async (url, opciones) => {
    llamadas++;
    assert.match(url, /rpc\/crear_invitacion_org$/);
    assert.equal(opciones.headers.authorization, 'Bearer sesion-prueba');
    assert.equal(opciones.headers.apikey, config.anon);
    assert.deepEqual(JSON.parse(opciones.body), { p_espacio_id_esperado: espacioId, p_rol: 'miembro', p_max_usos: 1 });
    return respuesta({ message: 'Sin permiso' }, 403);
  });
  assert.equal((await handler(pedido())).status, 403);
  assert.equal(llamadas, 1);
});

test('persona nueva: el correo lleva verificación en fragmento y la respuesta nunca incluye el token de Auth', async () => {
  let correo;
  const handler = crearHandler(config, async c => { correo = c; }, async (url, opciones) => {
    if (url.includes('/rpc/')) return respuesta([invitacion]);
    assert.match(url, /auth\/v1\/admin\/generate_link$/);
    assert.equal(opciones.headers.authorization, `Bearer ${config.service}`);
    assert.equal(JSON.parse(opciones.body).type, 'invite');
    return respuesta({ hashed_token: 'hash-auth-prueba' });
  });
  const r = await handler(pedido());
  const cuerpo = await r.json();
  assert.equal(cuerpo.enviado, true);
  assert.equal(JSON.stringify(cuerpo).includes('hash-auth-prueba'), false);
  assert.match(correo.content, /\/activar-invitacion#token=/);
  assert.match(correo.content, /verificacion=hash-auth-prueba/);
  assert.equal(correo.to, 'persona@example.invalid');
});

test('cuenta existente: recibe la invitación sin reemplazar ni recuperar su contraseña', async () => {
  let correo;
  const handler = crearHandler(config, async c => { correo = c; }, async url => url.includes('/rpc/')
    ? respuesta([invitacion]) : respuesta({ code: 'email_exists' }, 422));
  assert.equal((await (await handler(pedido({ rol: 'lectura' }))).json()).enviado, true);
  assert.match(correo.content, /\/invitacion#token=/);
  assert.doesNotMatch(correo.content, /verificacion=/);
  assert.match(correo.content, /Solo ver/);
});

test('fallo SMTP o Auth: conserva la invitación y reporta que el correo no salió, sin filtrar el error', async () => {
  for (const authFalla of [false, true]) {
    const handler = crearHandler(config, async () => { throw new Error('credencial privada'); }, async url => url.includes('/rpc/')
      ? respuesta([invitacion]) : authFalla ? respuesta({ code: 'unexpected_failure' }, 500) : respuesta({ hashed_token: 'hash' }));
    assert.deepEqual(await (await handler(pedido())).json(), { ...invitacion, enviado: false });
  }
});

test('CORS, métodos y configuración no confiable', async () => {
  const prohibido = async () => assert.fail('No debe consultar red');
  const handler = crearHandler({ ...config, app: 'https://app.invalid' }, prohibido, prohibido);
  assert.equal((await handler(new Request('https://funcion.invalid', { method: 'OPTIONS' }))).headers.get('Access-Control-Allow-Methods'), 'POST, OPTIONS');
  assert.equal((await handler(new Request('https://funcion.invalid'))).status, 405);
  const inseguro = crearHandler({ ...config, app: 'http://externo.invalid' }, prohibido, prohibido);
  assert.equal((await inseguro(pedido())).status, 500);
});
