// Auth y RPC reales del stack LOCAL existente; no envía correos externos ni reinicia el stack.
// Uso: node qa/movil/invitaciones-integracion.mjs
import { execFileSync } from 'node:child_process';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { crearHandler } from '../../supabase/functions/invitar-organizacion/handler.ts';

const estado = JSON.parse(execFileSync('npx', ['--yes', 'supabase@3.4.0', 'status', '--workdir', '/tmp/movil-qa-stack', '--output', 'json'], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }));
assert.equal(new URL(estado.API_URL).hostname, '127.0.0.1', 'Solo se permite el stack local');
assert.equal(new URL(estado.API_URL).port, '55621');
const prefijo = `qa-invitacion-${randomUUID()}`;
const password = `Qa-${randomUUID()}-123`;
const sql = q => execFileSync('docker', ['exec', '-i', 'supabase_db_movil-qa-stack', 'psql', '-U', 'postgres', '-At', '-v', 'ON_ERROR_STOP=1'], { input: q, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'] }).trim();
async function api(ruta, body, jwt = estado.SERVICE_ROLE_KEY) {
  const r = await fetch(`${estado.API_URL}${ruta}`, { method: 'POST', headers: { apikey: estado.ANON_KEY, authorization: `Bearer ${jwt}`, 'Content-Type': 'application/json', 'x-app-version': '2' }, body: JSON.stringify(body) });
  assert.equal(r.ok, true, `Falló ${ruta}: HTTP ${r.status}`);
  return r.json();
}
let espacioId;
try {
  const owner = await api('/auth/v1/admin/users', { email: `${prefijo}-admin@example.invalid`, password, email_confirm: true });
  sql(`insert into public.org_piloto_usuarios(usuario_id) values('${owner.id}');`);
  const sesion = await api('/auth/v1/token?grant_type=password', { email: owner.email, password });
  espacioId = await api('/rest/v1/rpc/crear_organizacion', { p_nombre: prefijo, p_version: 2 }, sesion.access_token);
  await api('/rest/v1/rpc/seleccionar_espacio', { p_espacio_id: espacioId }, sesion.access_token);
  let correo;
  const handler = crearHandler({ base: estado.API_URL, anon: estado.ANON_KEY, service: estado.SERVICE_ROLE_KEY, app: 'http://localhost:5187' }, async c => { correo = c; });
  const invitar = async (email, jwt = sesion.access_token) => {
    const r = await handler(new Request('http://localhost/invitar', { method: 'POST', headers: { authorization: `Bearer ${jwt}` }, body: JSON.stringify({ espacioId, rol: 'lectura', correo: email }) }));
    assert.equal(r.status, 200);
    const d = await r.json();
    assert.equal(d.enviado, true, 'Auth debe generar un acceso o reconocer la cuenta existente');
    return d;
  };
  const email = `${prefijo}-nuevo@example.invalid`;
  const d = await invitar(email);
  const url = new URL(correo.content.match(/http:\/\/localhost:5187\/\S+/)[0]);
  assert.equal(url.pathname, '/activar-invitacion');
  const hash = new URLSearchParams(url.hash.slice(1));
  const alta = await api('/auth/v1/verify', { type: 'invite', token_hash: hash.get('verificacion') });
  const cambio = await fetch(`${estado.API_URL}/auth/v1/user`, { method: 'PUT', headers: { apikey: estado.ANON_KEY, authorization: `Bearer ${alta.access_token}`, 'Content-Type': 'application/json' }, body: JSON.stringify({ password }) });
  assert.equal(cambio.ok, true);
  const aceptada = await api('/rest/v1/rpc/aceptar_invitacion_org', { p_token: d.token, p_version: 2 }, alta.access_token);
  assert.equal(aceptada.espacio_id, espacioId);
  console.log('OK persona nueva: verificar correo → elegir contraseña → aceptar organización');
  await invitar(email);
  assert.match(correo.content, /\/invitacion#token=/);
  assert.doesNotMatch(correo.content, /verificacion=/);
  console.log('OK cuenta existente: enlace de organización sin cambiar credenciales');
  const prohibido = await handler(new Request('http://localhost/invitar', { method: 'POST', headers: { authorization: `Bearer ${alta.access_token}` }, body: JSON.stringify({ espacioId, rol: 'lectura', correo: `${prefijo}-otro@example.invalid` }) }));
  assert.equal(prohibido.status, 403);
  console.log('OK integrante de lectura: invitación rechazada por la RPC real');
  const reintentoEmail = `${prefijo}-reintento@example.invalid`;
  const smtpCaido = crearHandler({ base: estado.API_URL, anon: estado.ANON_KEY, service: estado.SERVICE_ROLE_KEY, app: 'http://localhost:5187' }, async () => { throw new Error('Fallo SMTP simulado'); });
  const fallo = await smtpCaido(new Request('http://localhost/invitar', { method: 'POST', headers: { authorization: `Bearer ${sesion.access_token}` }, body: JSON.stringify({ espacioId, rol: 'lectura', correo: reintentoEmail }) }));
  assert.equal((await fallo.json()).enviado, false);
  await invitar(reintentoEmail);
  assert.match(correo.content, /\/activar-invitacion#token=/, 'El reintento debe permitir activar la cuenta que todavía no tiene contraseña');
  console.log('OK fallo SMTP: otra invitación permite activar el alta pendiente');
} finally {
  // Solo la organización y las cuentas sintéticas de esta ejecución.
  if (espacioId) sql(`begin;
    delete from public.miembro_permisos where espacio_id='${espacioId}';
    delete from public.org_invitaciones where espacio_id='${espacioId}';
    delete from public.org_auditoria where espacio_id='${espacioId}';
    delete from public.espacios where id='${espacioId}';
    commit;`);
  sql(`delete from auth.users where email like '${prefijo}-%@example.invalid';`);
}
