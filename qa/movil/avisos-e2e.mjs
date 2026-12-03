// Avisos por correo de punta a punta en el stack local (qa/movil/levantar_stack.sh): pg_cron → pg_net →
// función avisos-correo → SMTP → Mailpit. Datos inventados; nunca usa producción.
//   bash qa/movil/levantar_stack.sh ; node qa/movil/avisos-e2e.mjs <carpeta-capturas> [--sin-cron]
import { execFileSync } from 'node:child_process';
import fs from 'node:fs/promises';
import path from 'node:path';

const { chromium, devices } = await import(process.env.PLAYWRIGHT_MODULE || 'file:///tmp/gastos-playwright/node_modules/playwright/index.mjs');
const MAILPIT = 'http://127.0.0.1:55624';
const out = path.resolve(process.argv[2] || 'docs/qa/movil');
await fs.mkdir(out, { recursive: true });
const sql = q => execFileSync('docker', ['exec', '-i', 'supabase_db_movil-qa-stack', 'psql', '-U', 'postgres', '-At', '-v', 'ON_ERROR_STOP=1'], { input: q, encoding: 'utf8' }).trim();
const esperar = ms => new Promise(r => setTimeout(r, ms));
const resultados = [];
async function paso(nombre, fn) {
  try { await fn(); resultados.push(['OK', nombre]); console.log(`OK ${nombre}`); }
  catch (e) { resultados.push(['FALLO', nombre]); console.log(`FALLO ${nombre}: ${String(e.message).split('\n')[0]}`); }
}
const verificar = (c, m) => { if (!c) throw new Error(m); };
const correos = async () => (await fetch(`${MAILPIT}/api/v1/messages?limit=200`).then(r => r.json())).messages || [];
const para = (lista, n) => lista.filter(m => m.To.some(t => t.Address === `qa-movil-${n}@example.invalid`));
async function disparar() {
  const id = sql('select public.disparar_avisos_correo();');
  for (let i = 0; i < 60; i++) {
    const r = sql(`select status_code || '|' || coalesce(content::text, error_msg, '') from net._http_response where id = ${id};`);
    if (r) return r;
    await esperar(1000);
  }
  throw new Error('la función no respondió');
}

// Lo anterior ya se avisó: arranca limpio.
await disparar();
await fetch(`${MAILPIT}/api/v1/messages`, { method: 'DELETE' });

// Escenario: deudas, cobros e ingresos en la organización de la semilla y otra organización solo de Edison.
sql(`
create function pg_temp.como(i integer) returns void language plpgsql as $f$ begin
  insert into auth.sessions(id,user_id,created_at,updated_at) values (('7d000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid, ('7d000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid, now(), now()) on conflict do nothing;
  perform set_config('role','none',false);
  perform set_config('request.jwt.claims', jsonb_build_object('sub',('7d000000-0000-4000-8000-'||lpad(i::text,12,'0')),'session_id',('7d000000-0000-4000-8000-'||lpad(i::text,12,'0')),'role','authenticated')::text,false);
  perform set_config('request.headers','{"x-app-version":"2"}',false); perform set_config('role','authenticated',false); end $f$;
grant execute on function pg_temp.como(integer) to authenticated;
select pg_temp.como(1);
select id as org from public.espacios where nombre_familia = 'QA CaninDevs Móvil' \\gset
select public.seleccionar_espacio(:'org');
select id as caja from public.org_cuentas where espacio_id = :'org' and es_principal \\gset
select public.guardar_cuenta_por_cobrar_org(:'org',null,'QA Cliente Delta','Mantenimiento web',650000,public.hoy_py() + 1);
select public.guardar_cuenta_por_cobrar_org(:'org',null,'QA Cliente Omega','Hosting anual',900000,public.hoy_py() + 1) as cxcm \\gset
select public.guardar_deuda_org(:'org',null,'QA Alquiler oficina',1800000,public.hoy_py() + 1) as fijom \\gset
select public.guardar_ingreso_programado_org(:'org',null,'QA Sueldo Bianca',3500000,extract(day from public.hoy_py() + 1)::integer,:'caja','7d000000-0000-4000-8000-000000000004','Sueldo',false);
select public.crear_organizacion('QA Otra Org Móvil',2) as otra \\gset
select public.seleccionar_espacio(:'otra');
select public.guardar_deuda_org(:'otra',null,'QA Internet casa',180000,public.hoy_py() + 1);
reset role;
update public.cuentas_por_cobrar set fecha_vencimiento = public.hoy_py() - 4 where id = :'cxcm';
update public.org_deudas set fecha_vencimiento = public.hoy_py() - 2 where id = :'fijom';
delete from auth.sessions where id::text like '7d000000-0000-4000-8000-00000000000_' and not exists (select 1 from auth.refresh_tokens r where r.session_id = auth.sessions.id);
`);

let lista = [];
await paso('E1 la función genera y envía los avisos nuevos', async () => {
  const r = await disparar();
  verificar(r.startsWith('200|'), `respuesta ${r}`);
  for (let i = 0; i < 20 && (lista = await correos()).length < 5; i++) await esperar(500);
  verificar(lista.length === 5, `se esperaban 5 correos, llegaron ${lista.length}`);
});
await paso('E2 Edison recibe un correo por cada organización, sin mezclarlas', async () => {
  const e = para(lista, 1).map(m => m.Subject).sort();
  verificar(e.length === 2, `Edison recibió ${e.length}`);
  verificar(e.some(s => s.endsWith('· QA CaninDevs Móvil')) && e.some(s => s === 'Gasto fijo mañana · QA Otra Org Móvil'), e.join(' / '));
});
await paso('E3 los demás integrantes reciben solo su organización', async () => {
  for (const n of [2, 3, 4]) {
    const s = para(lista, n).map(m => m.Subject);
    verificar(s.length === 1 && s[0].endsWith('· QA CaninDevs Móvil'), `qa-movil-${n}: ${s.join(' / ')}`);
  }
});
async function cuerpo(n) {
  const m = para(lista, n).find(x => x.Subject.endsWith('· QA CaninDevs Móvil'));
  return fetch(`${MAILPIT}/api/v1/message/${m.ID}`).then(r => r.json());
}
await paso('E4 el correo trae cada tipo de aviso con cliente, concepto y monto', async () => {
  const m = await cuerpo(1);
  for (const t of ['Cobro mañana', 'QA Cliente Delta', 'Cobro vencido', 'QA Cliente Omega no pagó Hosting anual', 'Gasto fijo vencido', 'QA Alquiler oficina', 'Gs. 650.000']) {
    verificar(m.HTML.includes(t) || m.Text.includes(t), `falta "${t}"`);
  }
  verificar(m.Text.includes('Abrir ÑandeFinanza: http://127.0.0.1:5177'), 'falta la versión de texto con el enlace');
  verificar(m.HTML.indexOf('Cobro vencido') < m.HTML.indexOf('Cobro mañana'), 'lo vencido debería ir primero');
});
await paso('E5 el ingreso personal de Bianca le llega solo a ella', async () => {
  verificar((await cuerpo(4)).HTML.includes('QA Sueldo Bianca'), 'a Bianca no le llegó su ingreso');
  verificar(!(await cuerpo(2)).HTML.includes('QA Sueldo Bianca'), 'a Cristian le llegó el ingreso de Bianca');
  verificar(!(await cuerpo(1)).HTML.includes('QA Sueldo Bianca'), 'a Edison le llegó el ingreso de Bianca');
});
await paso('E6 el remitente es ÑandeFinanza', async () => {
  const m = await cuerpo(1);
  verificar(m.From.Name === 'ÑandeFinanza', `remitente ${JSON.stringify(m.From)}`);
});
await paso('E7 volver a correr no repite ningún correo', async () => {
  const r = await disparar();
  verificar(r.includes('"correos":0'), r);
  verificar((await correos()).length === 5, 'llegaron correos repetidos');
});

// Vista del correo en un celular.
await paso('E8 el correo se ve bien en el celular', async () => {
  const m = await cuerpo(1);
  const b = await chromium.launch();
  const p = await (await b.newContext({ ...devices['iPhone 13'] })).newPage();
  await p.setContent(m.HTML);
  await p.screenshot({ path: path.join(out, 'aviso-correo-celular.png'), fullPage: true });
  const ancho = await p.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
  await b.close();
  verificar(ancho <= 1, `desborde horizontal de ${ancho}px`);
});

await paso('E10 un movimiento de dinero llega por correo a todos los integrantes', async () => {
  sql(`
create function pg_temp.como(i integer) returns void language plpgsql as $f$ begin
  insert into auth.sessions(id,user_id,created_at,updated_at) values (('7d000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid, ('7d000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid, now(), now()) on conflict do nothing;
  perform set_config('role','none',false);
  perform set_config('request.jwt.claims', jsonb_build_object('sub',('7d000000-0000-4000-8000-'||lpad(i::text,12,'0')),'session_id',('7d000000-0000-4000-8000-'||lpad(i::text,12,'0')),'role','authenticated')::text,false);
  perform set_config('request.headers','{"x-app-version":"2"}',false); perform set_config('role','authenticated',false); end $f$;
grant execute on function pg_temp.como(integer) to authenticated;
select id as org from public.espacios where nombre_familia = 'QA CaninDevs Móvil' \\gset
select id as caja from public.org_cuentas where espacio_id = :'org' and es_principal \\gset
select pg_temp.como(1);
select public.seleccionar_espacio(:'org');
select public.registrar_movimiento_caja_org(:'org',gen_random_uuid(),'pago',:'caja',75000,'QA Almuerzo con cliente','efectivo');
reset role;`);
  const antes = (await correos()).length;
  await disparar();
  let nuevos = [];
  for (let i = 0; i < 20 && (nuevos = (await correos()).slice(0, (await correos()).length - antes)).length < 4; i++) await esperar(500);
  const asuntos = nuevos.map(m => m.Subject);
  verificar(nuevos.length === 4 && asuntos.every(x => x === 'Pago registrado · QA CaninDevs Móvil'), asuntos.join(' / ') || 'no llegaron');
  const m = await fetch(`${MAILPIT}/api/v1/message/${nuevos[0].ID}`).then(r => r.json());
  verificar(m.Text.includes('QA Almuerzo con cliente · Gs. 75.000'), 'el correo no trae concepto y monto');
});
await paso('E11 el modo prueba envía un solo correo sin registrar nada', async () => {
  const clave = sql("select decrypted_secret from vault.decrypted_secrets where name = 'avisos_correo_clave';");
  const avisosAntes = sql('select count(*) from public.org_avisos;');
  const r = await fetch('http://127.0.0.1:55621/functions/v1/avisos-correo', { method: 'POST', headers: { 'Content-Type': 'application/json', 'x-avisos-clave': clave }, body: JSON.stringify({ prueba: 'verificacion@example.invalid' }) }).then(x => x.json());
  verificar(r.prueba === 'enviado', JSON.stringify(r));
  await esperar(1000);
  verificar((await correos()).some(m => m.To[0].Address === 'verificacion@example.invalid' && m.Subject === 'Prueba de avisos · ÑandeFinanza'), 'no llegó el correo de prueba');
  verificar(sql('select count(*) from public.org_avisos;') === avisosAntes, 'el modo prueba creó avisos');
  const sin = await fetch('http://127.0.0.1:55621/functions/v1/avisos-correo', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ prueba: 'x@example.invalid' }) });
  verificar(sin.status === 401, `sin clave respondió ${sin.status}`);
});

// La tarea programada (cada 5 minutos) dispara sola, sin intervención.
if (!process.argv.includes('--sin-cron')) {
  await paso('E9 la tarea programada envía sola un aviso nuevo (espera hasta 6 minutos)', async () => {
    sql(`
create function pg_temp.como(i integer) returns void language plpgsql as $f$ begin
  insert into auth.sessions(id,user_id,created_at,updated_at) values (('7d000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid, ('7d000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid, now(), now()) on conflict do nothing;
  perform set_config('role','none',false);
  perform set_config('request.jwt.claims', jsonb_build_object('sub',('7d000000-0000-4000-8000-'||lpad(i::text,12,'0')),'session_id',('7d000000-0000-4000-8000-'||lpad(i::text,12,'0')),'role','authenticated')::text,false);
  perform set_config('request.headers','{"x-app-version":"2"}',false); perform set_config('role','authenticated',false); end $f$;
grant execute on function pg_temp.como(integer) to authenticated;
select id as otra from public.espacios where nombre_familia = 'QA Otra Org Móvil' \\gset
select pg_temp.como(1);
select public.seleccionar_espacio(:'otra');
select public.guardar_cuenta_por_cobrar_org(:'otra',null,'QA Cliente Cron','Prueba programada',100000,public.hoy_py() + 1);
reset role;`);
    const inicio = Date.now();
    while (Date.now() - inicio < 6 * 60 * 1000) {
      if ((await correos()).some(m => m.Subject === 'Cobro mañana · QA Otra Org Móvil' || m.Subject.includes('· QA Otra Org Móvil') && m.Subject.startsWith('2 avisos'))) return;
      await esperar(5000);
    }
    throw new Error('la tarea programada no envió el aviso en 6 minutos');
  });
}

const fallos = resultados.filter(r => r[0] === 'FALLO').length;
console.log(`\nResultado: ${resultados.length - fallos} OK · ${fallos} FALLO`);
process.exit(fallos ? 1 : 0);
