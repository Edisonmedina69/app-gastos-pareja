// UI + Auth/RPC reales del stack LOCAL. Crea y cobra una mensualidad sin usar producción.
// Uso: node qa/movil/mensualidades-e2e.mjs (requiere qa/movil/levantar_stack.sh).
import { execFileSync, spawn } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import process from 'node:process';
import { createServer } from 'node:net';
import assert from 'node:assert/strict';

const cli = process.env.ORCA_CLI_COMMAND;
assert.ok(cli, 'Se requiere la CLI Orca de esta sesión');
const local = JSON.parse(execFileSync('npx', ['--yes', 'supabase@3.4.0', 'status', '--workdir', '/tmp/movil-qa-stack', '--output', 'json'], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }));
assert.equal(new URL(local.API_URL).hostname, '127.0.0.1');
assert.equal(new URL(local.API_URL).port, '55621');
// Un origen distinto por ejecución evita reutilizar sesiones de usuarios QA ya eliminados.
const reserva = createServer();
await new Promise(resolve => reserva.listen(0, '127.0.0.1', resolve));
const puerto = reserva.address().port;
await new Promise(resolve => reserva.close(resolve));
const base = `http://127.0.0.1:${puerto}`;
const prefijo = `qa-mensual-${randomUUID()}`;
const password = `Qa-${randomUUID()}-123`;
const cliente = 'Cliente mensual de prueba';
const sql = q => execFileSync('docker', ['exec', '-i', 'supabase_db_movil-qa-stack', 'psql', '-U', 'postgres', '-At', '-v', 'ON_ERROR_STOP=1'], { input: q, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'] }).trim();
const orca = (args, input) => JSON.parse(execFileSync(cli, [...args, '--json'], { input, encoding: 'utf8', stdio: ['pipe', 'pipe', 'pipe'], timeout: 45000 })).result;
let page, servidor, espacioId, etapa = 'preparación local';
const pausa = ms => new Promise(r => setTimeout(r, ms));
async function api(ruta, body, jwt = local.SERVICE_ROLE_KEY) {
  const r = await fetch(`${local.API_URL}${ruta}`, { method: 'POST', headers: { apikey: local.ANON_KEY, authorization: `Bearer ${jwt}`, 'Content-Type': 'application/json', 'x-app-version': '2' }, body: JSON.stringify(body) });
  assert.ok(r.ok, `HTTP ${r.status}`);
  return r.json();
}
function ref(nombre, rol) {
  const snap = orca(['snapshot', '--page', page, '--interactive']);
  const entrada = Object.entries(snap.refs).find(([, x]) => x.name.toLocaleLowerCase() === nombre.toLocaleLowerCase() && x.role === rol);
  assert.ok(entrada, `Control ausente: ${nombre}`);
  return `@${entrada[0]}`;
}
const click = nombre => activar(nombre, 'button');
const activar = (nombre, rol) => {
  // Teclado usa el camino sin View Transitions, que no depende de cuadros en segundo plano.
  orca(['focus', '--page', page, '--element', ref(nombre, rol)]);
  return orca(['keypress', '--page', page, '--key', 'Enter']);
};
const llenar = (nombre, valor) => orca(['fill', '--page', page, '--element', ref(nombre, 'textbox'), '--value-stdin'], valor);
const esperar = texto => orca(['wait', '--page', page, '--text', texto]);
const evaluar = expression => orca(['eval', '--page', page, '--expression', expression]).result;
async function login(email) {
  esperar('Iniciar Sesión'); llenar('Usuario o Correo', email); llenar('Contraseña', password); click('Entrar');
  esperar('Inicio'); activar('Ingresos', 'button');
  esperar('Nueva cuenta por cobrar');
}

try {
  const admin = await api('/auth/v1/admin/users', { email: `${prefijo}-admin@example.invalid`, password, email_confirm: true });
  sql(`insert into public.org_piloto_usuarios(usuario_id) values('${admin.id}');`);
  const sesion = await api('/auth/v1/token?grant_type=password', { email: admin.email, password });
  espacioId = await api('/rest/v1/rpc/crear_organizacion', { p_nombre: prefijo, p_version: 2 }, sesion.access_token);
  await api('/rest/v1/rpc/seleccionar_espacio', { p_espacio_id: espacioId }, sesion.access_token);
  await api('/rest/v1/rpc/crear_caja_org', { p_espacio_id_esperado: espacioId, p_nombre: 'Caja principal', p_moneda: 'PYG', p_es_principal: true }, sesion.access_token);
  servidor = spawn(process.execPath, ['node_modules/vite/bin/vite.js', '--host', '127.0.0.1', '--port', String(puerto), '--strictPort'], { env: { ...process.env, VITE_SUPABASE_URL: local.API_URL, VITE_SUPABASE_ANON_KEY: local.ANON_KEY }, stdio: 'ignore' });
  for (let i = 0; i < 100; i++) { try { if ((await fetch(base)).ok) break; } catch { /* arranque */ } await pausa(100); }
  page = orca(['tab', 'create', '--headless', '--url', `${base}/ingresos`]).browserPageId;
  orca(['viewport', '--page', page, '--width', '390', '--height', '844', '--mobile']);
  etapa = 'login y creación desde Nueva cuenta por cobrar';
  await login(admin.email);
  etapa = 'abrir el formulario';
  click('Nueva cuenta por cobrar');
  etapa = 'completar mensualidad hasta cancelar';
  llenar('Concepto', 'Mantenimiento mensual'); llenar('Monto', '500000'); llenar('Nombre de persona o cliente', cliente);
  orca(['click', '--page', page, '--element', ref('Tipo de cobro', 'combobox')]);
  orca(['click', '--page', page, '--element', ref('Mensualidad hasta cancelar', 'option')]);
  click('Guardar');
  esperar('Mensualidad creada');
  activar('Ingresos mensuales', 'tab');
  esperar('Mensualidades de clientes');
  assert.ok(evaluar(`document.querySelector('section[aria-label="Mensualidades de clientes"]').innerText`).includes(cliente));
  assert.equal(sql(`select count(*) from public.org_operaciones where espacio_id='${espacioId}';`), '0');
  console.log('OK la mensualidad creada aparece en Ingresos mensuales sin acreditar dinero');

  etapa = 'cobro de la mensualidad desde Ingresos mensuales';
  click('Cobrar'); esperar('Confirmar cobro'); click('Confirmar cobro'); esperar('Cobro registrado');
  const estado = JSON.parse(sql(`select json_build_object('cobrados',count(*) filter(where estado='cobrado'),'pendientes',count(*) filter(where estado='pendiente')) from public.cuentas_por_cobrar where espacio_id='${espacioId}';`));
  assert.deepEqual(estado, { cobrados: 1, pendientes: 1 });
  const sumatoria = Number(sql(`select sum(importe_firmado) from public.org_apuntes where espacio_id='${espacioId}';`));
  assert.equal(sumatoria, 500000);
  const acreditaciones = sql(`select count(*) from public.org_ingreso_acreditaciones where espacio_id='${espacioId}';`);
  assert.equal(acreditaciones, '0');
  const filasMensuales = Number(evaluar(`document.querySelectorAll('section[aria-label="Mensualidades de clientes"] article').length`));
  assert.equal(filasMensuales, 1);
  console.log('OK cobra una sola cuenta, suma a caja y muestra el siguiente vencimiento; no usa la acreditación salarial');

  etapa = 'cancelación de la recurrencia sin perder pendientes';
  click('Cancelar mensualidad'); click('Confirmar cancelación'); esperar('Mensualidad cancelada');
  assert.equal(Number(evaluar(`document.querySelectorAll('section[aria-label="Mensualidades de clientes"] article').length`)), 0);
  activar('Por cobrar', 'tab');
  esperar('Mensualidad cancelada · pendiente cobrable');
  assert.equal(sql(`select count(*) from public.cuentas_por_cobrar where espacio_id='${espacioId}' and estado='pendiente';`), '1');
  console.log('OK cancelar retira la mensualidad activa y conserva el pendiente en Por cobrar');

  etapa = 'permisos de solo lectura';
  await api('/rest/v1/rpc/crear_plan_cobro_org', { p_espacio_id_esperado: espacioId, p_cliente_nombre: 'Cliente visible', p_concepto: 'Soporte', p_monto: 100000, p_fecha_vencimiento: sql('select public.hoy_py();'), p_tipo: 'mensual' }, sesion.access_token);
  const lector = await api('/auth/v1/admin/users', { email: `${prefijo}-lector@example.invalid`, password, email_confirm: true });
  const lectura = await api('/auth/v1/token?grant_type=password', { email: lector.email, password });
  const [invitacion] = await api('/rest/v1/rpc/crear_invitacion_org', { p_espacio_id_esperado: espacioId, p_rol: 'lectura', p_max_usos: 1 }, sesion.access_token);
  await api('/rest/v1/rpc/aceptar_invitacion_org', { p_token: invitacion.token, p_version: 2 }, lectura.access_token);
  // Desde móvil, el cierre está en el menú de perfil.
  orca(['viewport', '--page', page, '--width', '1440', '--height', '1000']);
  click('Cerrar sesión');
  esperar('Iniciar Sesión'); llenar('Usuario o Correo', lector.email); llenar('Contraseña', password); click('Entrar');
  esperar('Inicio'); activar('Ingresos', 'button');
  activar('Ingresos mensuales', 'tab');
  esperar('Cliente visible');
  assert.equal(Number(evaluar(`document.querySelectorAll('section[aria-label="Mensualidades de clientes"] button').length`)), 0);
  console.log('OK solo lectura ve la mensualidad y no recibe botones de cobro, edición o cancelación');
} catch (err) {
  console.error(`FALLO: ${etapa}`);
  try {
    const error = JSON.parse(err.stdout || '{}').error;
    console.error('Código:', error?.code || err.name);
    if (error?.message) console.error(error.message.replace(/https?:\/\/[^\s"]+/g, '[url]').replace(/[a-f\d]{48,}/gi, '[token]'));
  } catch { /* sin detalles de credenciales */ }
  if (page) { try { console.error(evaluar('document.body.innerText').slice(-1800)); } catch { /* diagnóstico opcional */ } }
  process.exitCode = 1;
} finally {
  if (page) { try { orca(['tab', 'close', '--page', page]); } catch { /* solo página propia */ } }
  servidor?.kill('SIGTERM');
  if (espacioId) sql(`begin;
    -- Exclusivamente este stack LOCAL y este espacio sintético: permite limpiar el libro inmutable de QA.
    set local session_replication_role=replica;
    do $limpiar$ declare t record; begin
      for t in select c.relname from pg_class c join pg_namespace n on n.oid=c.relnamespace join pg_attribute a on a.attrelid=c.oid
        where n.nspname='public' and c.relkind in ('r','p') and a.attname='espacio_id' and not a.attisdropped
      loop execute format('delete from public.%I where espacio_id = %L::uuid', t.relname, '${espacioId}'); end loop;
    end $limpiar$;
    set local session_replication_role=origin;
    delete from public.espacios where id='${espacioId}'; commit;`);
  sql(`delete from auth.users where email like '${prefijo}-%@example.invalid';`);
}
