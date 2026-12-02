// Navegador Orca + Auth/RPC locales reales. No usa producción ni envía correos.
// Requiere el stack de qa/movil/levantar_stack.sh. Uso: node qa/movil/invitacion-perfil-e2e.mjs
import { execFileSync, spawn } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import process from 'node:process';
import assert from 'node:assert/strict';
import { crearHandler } from '../../supabase/functions/invitar-organizacion/handler.ts';

const cli = process.env.ORCA_CLI_COMMAND;
assert.ok(cli, 'Se requiere la CLI Orca de esta sesión');
const local = JSON.parse(execFileSync('npx', ['--yes', 'supabase@3.4.0', 'status', '--workdir', '/tmp/movil-qa-stack', '--output', 'json'], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }));
assert.equal(new URL(local.API_URL).hostname, '127.0.0.1');
assert.equal(new URL(local.API_URL).port, '55621');
const base = 'http://127.0.0.1:5191';
const prefijo = `qa-perfil-${randomUUID()}`;
const password = `Qa-${randomUUID()}-123`;
const email = `${prefijo}-nuevo@example.invalid`;
const pausa = ms => new Promise(r => setTimeout(r, ms));
const sql = q => execFileSync('docker', ['exec', '-i', 'supabase_db_movil-qa-stack', 'psql', '-U', 'postgres', '-At', '-v', 'ON_ERROR_STOP=1'], { input: q, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'] }).trim();
const orca = (args, input) => JSON.parse(execFileSync(cli, [...args, '--json'], { input, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'], timeout: 45000 })).result;
let page, servidor, etapa = 'preparar datos locales';
const espacios = [];
async function api(ruta, body, jwt = local.SERVICE_ROLE_KEY) {
  const r = await fetch(`${local.API_URL}${ruta}`, { method: 'POST', headers: { apikey: local.ANON_KEY, authorization: `Bearer ${jwt}`, 'Content-Type': 'application/json', 'x-app-version': '2' }, body: JSON.stringify(body) });
  assert.ok(r.ok, `HTTP ${r.status}`);
  return r.json();
}
function referencia(nombre, rol) {
  const snap = orca(['snapshot', '--page', page, '--interactive']);
  const ref = Object.entries(snap.refs).find(([, x]) => x.name.toLocaleLowerCase() === nombre.toLocaleLowerCase() && (!rol || x.role === rol));
  assert.ok(ref, `Control ausente: ${nombre}`);
  return `@${ref[0]}`;
}
const click = nombre => orca(['click', '--page', page, '--element', referencia(nombre, 'button')]);
const llenar = (nombre, valor) => orca(['fill', '--page', page, '--element', referencia(nombre, 'textbox'), '--value-stdin'], valor);
const esperar = texto => orca(['wait', '--page', page, '--text', texto]);
const navegar = url => orca(['goto', '--page', page, '--url', url]);
function capturar(nombre) {
  if (process.env.PERFIL_CAPTURAS !== '1') return;
  try { console.log(`Captura ${nombre}:`, orca(['full-screenshot', '--page', page]).path); }
  catch { console.log(`Captura ${nombre} no disponible: el host no dibujó un cuadro; continúa la prueba funcional.`); }
}

try {
  const admin = await api('/auth/v1/admin/users', { email: `${prefijo}-admin@example.invalid`, password, email_confirm: true });
  sql(`insert into public.org_piloto_usuarios(usuario_id) values('${admin.id}');`);
  const sesion = await api('/auth/v1/token?grant_type=password', { email: admin.email, password });
  for (const sufijo of ['Origen', 'Segunda']) espacios.push(await api('/rest/v1/rpc/crear_organizacion', { p_nombre: `${prefijo} ${sufijo}`, p_version: 2 }, sesion.access_token));
  let correo;
  async function invitar(id) {
    await api('/rest/v1/rpc/seleccionar_espacio', { p_espacio_id: id }, sesion.access_token);
    const handler = crearHandler({ base: local.API_URL, anon: local.ANON_KEY, service: local.SERVICE_ROLE_KEY, app: base }, async c => { correo = c; });
    const r = await handler(new Request(`${base}/invitar`, { method: 'POST', headers: { authorization: `Bearer ${sesion.access_token}` }, body: JSON.stringify({ espacioId: id, rol: 'lectura', correo: email }) }));
    assert.equal((await r.json()).enviado, true);
    return correo.content.match(/http:\/\/127\.0\.0\.1:5191\/\S+/)[0];
  }
  const enlace = await invitar(espacios[0]);
  servidor = spawn(process.execPath, ['node_modules/vite/bin/vite.js', '--host', '127.0.0.1', '--port', '5191', '--strictPort'], { env: { ...process.env, VITE_SUPABASE_URL: local.API_URL, VITE_SUPABASE_ANON_KEY: local.ANON_KEY }, stdio: 'ignore' });
  for (let i = 0; i < 100; i++) {
    try { if ((await fetch(base)).ok) break; } catch { /* arranque */ }
    await pausa(100);
  }
  etapa = 'abrir el correo y elegir contraseña';
  // El host sin ventana evita la suspensión de cuadros de pestañas Electron en segundo plano.
  page = orca(['tab', 'create', '--headless', '--url', enlace]).browserPageId;
  orca(['viewport', '--page', page, '--width', '390', '--height', '844', '--mobile']);
  esperar('Verificar mi correo');
  click('Verificar mi correo');
  esperar('Guardar y completar perfil');
  llenar('Contraseña nueva', password);
  llenar('Repetí la contraseña', password);
  click('Guardar y completar perfil');

  etapa = 'perfil inicial sin selector de organización ni código';
  orca(['wait', '--page', page, '--selector', 'input[name="nombre"]']);
  let snap = orca(['snapshot', '--page', page]);
  assert.ok(snap.snapshot.includes('Completá tu perfil'));
  assert.ok(!snap.snapshot.includes('Código de invitación'));
  assert.ok(!snap.snapshot.includes('Elegí tu espacio'));
  llenar('Nombre', 'Ana Invitada');
  llenar('Apodo', 'Ani');
  capturar('móvil');
  etapa = 'subir foto de perfil';
  orca(['upload', '--page', page, '--element', referencia('Elegir foto', 'button'), '--files', new URL('../../docs/qa/issue39/invitacion-390.png', import.meta.url).pathname]);
  etapa = 'mostrar vista previa de la foto';
  orca(['wait', '--page', page, '--selector', 'img[alt="Tu foto de perfil"]']);
  click('Guardar perfil y entrar');
  esperar(`${prefijo} Origen`);
  const datos = JSON.parse(sql(`select json_build_object('nombre',nombre,'apodo',apodo,'id',id,'foto',foto_url like 'data:image/jpeg;%') from public.perfiles where id=(select id from auth.users where email='${email}');`));
  assert.equal(datos.nombre, 'Ana Invitada');
  assert.equal(datos.apodo, 'Ani');
  assert.equal(datos.foto, true);
  assert.equal(sql(`select count(*) from public.sesiones_espacio where usuario_id='${datos.id}' and espacio_id='${espacios[0]}';`), '1');
  console.log('OK alta nueva: contraseña → perfil → organización de la invitación, sin código ni elección');

  etapa = 'cuenta existente con otro espacio activo';
  const segunda = await invitar(espacios[1]);
  navegar(segunda);
  orca(['wait', '--page', page, '--selector', 'input[name="nombre"]']);
  orca(['viewport', '--page', page, '--width', '1440', '--height', '1000']);
  snap = orca(['snapshot', '--page', page]);
  assert.ok(!snap.snapshot.includes('Elegí tu espacio'));
  capturar('escritorio');
  click('Guardar perfil y entrar');
  esperar(`${prefijo} Segunda`);
  assert.equal(sql(`select count(*) from public.sesiones_espacio where usuario_id='${datos.id}' and espacio_id='${espacios[1]}';`), '1');
  console.log('OK cuenta existente: la invitación prevalece sobre el espacio previamente activo');

  etapa = 'invitación conservada durante login';
  click('Cerrar sesión');
  esperar('Iniciar Sesión');
  navegar(segunda);
  esperar('Iniciar Sesión');
  llenar('Usuario o Correo', email);
  llenar('Contraseña', password);
  click('Entrar');
  orca(['wait', '--page', page, '--selector', 'input[name="nombre"]']);
  click('Guardar perfil y entrar');
  esperar(`${prefijo} Segunda`);
  console.log('OK cuenta sin sesión: login conserva la invitación y no muestra códigos ni espacios');

  etapa = 'volver a abrir un correo después de elegir contraseña';
  navegar(enlace);
  esperar('Ya elegí mi contraseña');
  click('Ya elegí mi contraseña');
  orca(['wait', '--page', page, '--selector', 'input[name="nombre"]']);
  click('Guardar perfil y entrar');
  esperar(`${prefijo} Origen`);
  console.log('OK correo ya verificado: permite continuar al perfil sin reutilizar la verificación');
} catch (err) {
  console.error(`FALLO: ${etapa}`);
  try {
    const error = JSON.parse(err.stdout || '{}').error;
    console.error('Código:', error?.code || err.name);
    if (error?.message) console.error(error.message.replace(/https?:\/\/[^\s"]+/g, '[url]').replace(/[a-f\d]{48,}/gi, '[token]'));
  } catch { console.error('Código:', err.name); }
  if (page) {
    try { console.error(orca(['eval', '--page', page, '--expression', 'document.body.innerText']).result.slice(-1800)); } catch { /* diagnóstico sin tokens ni contraseñas */ }
  }
  process.exitCode = 1;
} finally {
  if (page) { try { orca(['tab', 'close', '--page', page]); } catch { /* cerrar solo página propia */ } }
  servidor?.kill('SIGTERM');
  for (const id of espacios) sql(`begin; delete from public.miembro_permisos where espacio_id='${id}'; delete from public.org_invitaciones where espacio_id='${id}'; delete from public.org_auditoria where espacio_id='${id}'; delete from public.espacios where id='${id}'; commit;`);
  sql(`delete from auth.users where email like '${prefijo}-%@example.invalid';`);
}
