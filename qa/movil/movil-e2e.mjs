// Pruebas en celular (iPhone 13, 390×844, táctil) contra el stack local de qa/movil/levantar_stack.sh.
// Datos inventados; nunca usa producción. Uso:
//   bash qa/movil/levantar_stack.sh
//   (cd qa/movil && VITE en 5177 apuntando al stack) ; node qa/movil/movil-e2e.mjs <carpeta-capturas>
// Cada paso registra OK/FALLO y la prueba sigue; al final imprime el resumen y sale con 1 si hubo fallos.
import { execFileSync } from 'node:child_process';
import fs from 'node:fs/promises';
import path from 'node:path';

const { chromium, devices } = await import(process.env.PLAYWRIGHT_MODULE || 'file:///tmp/gastos-playwright/node_modules/playwright/index.mjs');
const URL_APP = process.env.QA_URL || 'http://127.0.0.1:5177';
const CONTENEDOR = 'supabase_db_movil-qa-stack';
const out = path.resolve(process.argv[2] || 'docs/qa/movil');
await fs.mkdir(out, { recursive: true });
const png = path.join(out, 'comprobante-qa.png');
// PNG de 1×1 válido como comprobante inventado.
await fs.writeFile(png, Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkaPhfDwAEhgGAzP7mGgAAAABJRU5ErkJggg==', 'base64'));

const sql = q => execFileSync('docker', ['exec', '-i', CONTENEDOR, 'psql', '-U', 'postgres', '-At', '-v', 'ON_ERROR_STOP=1'], { input: q, encoding: 'utf8' }).trim();
const resultados = [];
const hallazgos = [];
async function paso(nombre, fn) {
  try { await fn(); resultados.push(['OK', nombre]); console.log(`OK ${nombre}`); }
  catch (e) { resultados.push(['FALLO', nombre]); console.log(`FALLO ${nombre}: ${String(e.message).split('\n')[0]}`); }
}
const verificar = (cond, msg) => { if (!cond) throw new Error(msg); };

const browser = await chromium.launch();
async function sesion(n) {
  const ctx = await browser.newContext({ ...devices['iPhone 13'], locale: 'es-PY', timezoneId: 'America/Asuncion', reducedMotion: 'reduce' });
  const page = await ctx.newPage();
  page.errores = [];
  page.on('pageerror', e => page.errores.push(e.message));
  await page.goto(URL_APP);
  await page.locator('#login-usuario').fill(`qa-movil-${n}@example.invalid`);
  await page.locator('#login-password').fill('clave-qa-123');
  await page.getByRole('button', { name: /ENTRAR/i }).click();
  await page.getByRole('heading', { name: 'Inicio' }).waitFor({ timeout: 30000 });
  return { ctx, page };
}
const pestaña = async (page, t) => { await page.getByRole('navigation').getByText(t, { exact: true }).last().click(); await page.waitForTimeout(1200); };
const toast = page => page.locator('[role=status], [role=alert], [data-sonner-toast], div[class*="toast"]').allInnerTexts().then(t => t.join(' · '));

// Sin desborde horizontal y objetivos táctiles de al menos 44 px en lo visible.
async function revisarPantalla(page, nombre) {
  await page.screenshot({ path: path.join(out, `${nombre}.png`), fullPage: true });
  const r = await page.evaluate(() => {
    const ancho = document.documentElement.clientWidth;
    const desborde = document.documentElement.scrollWidth - ancho;
    const chicos = [...document.querySelectorAll('button, a, input, select, [role=button]')].filter(e => {
      const b = e.getBoundingClientRect(); const s = getComputedStyle(e);
      return b.width > 0 && b.height > 0 && s.visibility !== 'hidden' && e.type !== 'hidden' && e.type !== 'file' && (b.height < 44 || b.width < 44) && b.height < 44;
    }).map(e => `${(e.getAttribute('aria-label') || e.innerText || e.name || e.tagName).trim().slice(0, 30)} (${Math.round(e.getBoundingClientRect().height)}px)`);
    return { desborde, chicos: [...new Set(chicos)] };
  });
  if (r.chicos.length) hallazgos.push(`${nombre}: objetivos táctiles < 44 px → ${r.chicos.slice(0, 8).join(', ')}`);
  verificar(r.desborde <= 1, `desborde horizontal de ${r.desborde}px`);
}
const contar = q => Number(sql(q));
const org = sql("select id from public.espacios where nombre_familia='QA CaninDevs Móvil'");

// ===== Edison (admin) =====
const { page: ed } = await sesion(1);
for (const t of ['Inicio', 'Movim.', 'Ingresos', 'Deudas', 'Eventos', 'Equipo']) {
  await paso(`M0 ${t}: sin desborde horizontal en 390 px`, async () => { await pestaña(ed, t); await revisarPantalla(ed, `movil-${t.replace('.', '')}`); });
}

async function abrirGastoRapido(page, concepto, monto) {
  await pestaña(page, 'Inicio');
  await page.getByRole('button', { name: 'Gasto rápido' }).click();
  await page.locator('input[name=concepto]').fill(concepto);
  await page.locator('input[name=monto]').fill(String(monto));
  await page.locator('select[name=medio]').selectOption('efectivo');
}
const gastos = c => contar(`select count(*) from public.org_operaciones where espacio_id='${org}' and concepto='${c}'`);

await paso('M0b el aviso de bienvenida aparece una sola vez y se cierra solo', async () => {
  await ed.waitForTimeout(6000);
  verificar(await ed.getByText('¡Bienvenido de vuelta!').count() === 0, 'el aviso de bienvenida sigue en pantalla');
});
await paso('M1 gasto rápido desde el celular', async () => {
  await abrirGastoRapido(ed, 'QA móvil almuerzo', 85000);
  await ed.screenshot({ path: path.join(out, 'movil-form-gasto.png') });
  await ed.getByRole('button', { name: 'Guardar' }).click();
  await ed.waitForTimeout(2500);
  verificar(gastos('QA móvil almuerzo') === 1, `se esperaba 1 gasto, hay ${gastos('QA móvil almuerzo')}`);
});
await paso('M2 doble toque en Guardar no duplica', async () => {
  await abrirGastoRapido(ed, 'QA móvil doble toque', 12000);
  const b = ed.getByRole('button', { name: 'Guardar' });
  await Promise.all([b.tap({ force: true }), b.tap({ force: true }).catch(() => {})]);
  await ed.waitForTimeout(2500);
  verificar(gastos('QA móvil doble toque') === 1, `se esperaba 1 gasto, hay ${gastos('QA móvil doble toque')}`);
});
await paso('M3 sin red: avisa, no guarda y conserva lo cargado; al volver la red guarda una sola vez', async () => {
  await abrirGastoRapido(ed, 'QA móvil sin red', 33000);
  await ed.context().setOffline(true);
  await ed.getByRole('button', { name: 'Guardar' }).click();
  await ed.waitForTimeout(3000);
  const aviso = await toast(ed);
  await ed.screenshot({ path: path.join(out, 'movil-sin-red.png') });
  const sigue = await ed.locator('input[name=concepto]').inputValue().catch(() => '');
  await ed.context().setOffline(false);
  verificar(gastos('QA móvil sin red') === 0, 'se guardó sin red');
  if (sigue !== 'QA móvil sin red') {
    hallazgos.push(`M3: al fallar sin red el formulario se cerró o perdió lo escrito (aviso: "${aviso.slice(0, 120)}")`);
    await abrirGastoRapido(ed, 'QA móvil sin red', 33000);
  }
  await ed.getByRole('button', { name: 'Guardar' }).click();
  await ed.waitForTimeout(3000);
  verificar(gastos('QA móvil sin red') === 1, `tras volver la red se esperaba 1 gasto, hay ${gastos('QA móvil sin red')}`);
});

await paso('M4 cobrar a un cliente con comprobante adjunto', async () => {
  await pestaña(ed, 'Ingresos');
  const antes = contar(`select count(*) from public.org_operaciones where espacio_id='${org}' and tipo='cobro' and comprobante_url is not null`);
  await ed.getByRole('button', { name: 'Cobrar', exact: true }).first().click();
  await ed.locator('[role=dialog] input[type=file], form input[type=file]').first().setInputFiles(png);
  await ed.locator('input[name=comprobante]').fill('TRX-QA-MOVIL');
  await ed.getByRole('button', { name: 'Confirmar cobro' }).click();
  await ed.waitForTimeout(3500);
  await ed.screenshot({ path: path.join(out, 'movil-cobro.png') });
  const despues = contar(`select count(*) from public.org_operaciones where espacio_id='${org}' and tipo='cobro' and comprobante_url is not null`);
  verificar(despues === antes + 1, `cobro con comprobante: antes ${antes}, después ${despues}`);
});
await paso('M5 pagar la cuota 2 del préstamo bancario', async () => {
  await pestaña(ed, 'Deudas');
  await ed.locator('article, section, div').filter({ hasText: /^QA Préstamo banco/ }).getByRole('button', { name: 'ABONAR' }).first().click().catch(async () => {
    await ed.getByRole('button', { name: 'ABONAR' }).last().click();
  });
  await ed.getByRole('button', { name: 'PAGAR' }).click();
  await ed.waitForTimeout(3000);
  const pagada = sql(`select c.estado from public.org_deuda_cuotas c join public.org_deudas d on d.id=c.deuda_id where d.titulo='QA Préstamo banco' and c.numero=2`);
  verificar(pagada === 'pagada', `cuota 2 en estado ${pagada}`);
});
await paso('M6 cargar una compra con la tarjeta', async () => {
  await pestaña(ed, 'Deudas');
  await ed.getByRole('button', { name: 'CARGAR COMPRA' }).first().click();
  const textos = ed.locator('form input[type=text]:visible, [role=dialog] input[type=text]:visible');
  await textos.nth(0).fill('QA móvil supermercado');
  await textos.nth(1).fill('150000');
  await ed.getByRole('button', { name: 'REGISTRAR' }).click();
  await ed.waitForTimeout(3000);
  verificar(contar(`select count(*) from public.org_deuda_compras where concepto='QA móvil supermercado'`) === 1, 'compra no registrada');
});
await paso('M7 pagar una deuda fija (Internet)', async () => {
  await pestaña(ed, 'Deudas');
  const antes = sql(`select fecha_vencimiento from public.org_deudas where titulo='QA Internet oficina'`);
  await ed.getByRole('button', { name: 'PAGAR / REGISTRAR' }).last().click();
  await ed.getByRole('button', { name: 'CONFIRMAR PAGO' }).click();
  await ed.waitForTimeout(3000);
  const despues = sql(`select fecha_vencimiento from public.org_deudas where titulo='QA Internet oficina'`);
  verificar(despues > antes, `vencimiento no avanzó (${antes} → ${despues})`);
});

// ===== Cristian (miembro, viaja): gasto del viaje con foto =====
const { page: cr } = await sesion(2);
await paso('M8 Cristian carga un gasto del viaje con foto desde el celular', async () => {
  await abrirGastoRapido(cr, 'QA móvil hotel', 280000);
  await cr.locator('select[name=evento]').selectOption({ label: 'QA Viaje a Ciudad del Este' });
  await cr.locator('input[type=file]').first().setInputFiles(png);
  await cr.getByRole('button', { name: 'Guardar' }).click();
  await cr.waitForTimeout(4000);
  const fila = sql(`select coalesce(comprobante_url,'') from public.org_evento_gastos where concepto='QA móvil hotel'`);
  verificar(fila.includes('/eventos/'), `gasto del evento sin comprobante privado (${fila || 'no existe'})`);
});

await paso('M8b eliminar un gasto del viaje deja rastro (queda anulado, no se borra)', async () => {
  await abrirGastoRapido(cr, 'QA móvil peaje duplicado', 15000);
  await cr.locator('select[name=evento]').selectOption({ label: 'QA Viaje a Ciudad del Este' });
  await cr.getByRole('button', { name: 'Guardar' }).click();
  await cr.waitForTimeout(3000);
  await pestaña(ed, 'Inicio');
  await pestaña(ed, 'Eventos');
  await ed.waitForTimeout(2500);
  await ed.getByRole('button', { name: 'Ver detalles' }).first().click();
  await ed.waitForTimeout(1200);
  verificar(await ed.locator('article').filter({ hasText: 'QA móvil peaje duplicado' }).count() === 1, 'Edison no ve el gasto que Cristian acaba de cargar sin recargar la página');
  await ed.locator('article').filter({ hasText: 'QA móvil peaje duplicado' }).getByRole('button', { name: 'Eliminar', exact: true }).click();
  await ed.getByRole('dialog').getByRole('button', { name: /Eliminar/ }).last().click();
  await ed.waitForTimeout(3000);
  await ed.screenshot({ path: path.join(out, 'movil-gasto-anulado.png'), fullPage: true });
  const fila = sql(`select estado || '|' || (auditoria->-1->>'accion') from public.org_evento_gastos where concepto='QA móvil peaje duplicado'`);
  verificar(fila === 'anulado|Eliminado', `estado tras eliminar: ${fila || 'borrado sin rastro'}`);
  verificar(/Anulado/.test(await ed.locator('main').innerText()), 'la pantalla no muestra el gasto anulado');
});

// ===== Nelson (miembro, no viaja): OK, transferencia y ver comprobante =====
const { page: ne } = await sesion(3);
let botonesEvento = '';
await paso('M9 Nelson revisa el viaje: ve el comprobante, da OK y transfiere', async () => {
  await pestaña(ne, 'Eventos');
  await ne.getByRole('button', { name: 'Ver detalles' }).first().click();
  await ne.waitForTimeout(1500);
  botonesEvento = await ne.locator('main button:visible').evaluateAll(els => els.map(e => (e.getAttribute('aria-label') || e.innerText).trim()).join(' | '));
  await ne.getByRole('button', { name: /Ver documento adjunto/ }).first().click();
  await ne.locator('img[alt^="Documento de"]').waitFor({ timeout: 10000 });
  await ne.screenshot({ path: path.join(out, 'movil-comprobante-evento.png') });
  await ne.keyboard.press('Escape');
  await ne.getByText('Seleccionar todo').click();
  await ne.getByRole('button', { name: 'Dar OK a seleccionados' }).click();
  await ne.waitForTimeout(2500);
  verificar(contar(`select count(*) from public.org_evento_gastos where estado='aprobado'`) >= 2, 'no quedaron aprobados');
  await ne.getByText('Seleccionar todo').click();
  await ne.getByRole('button', { name: 'Transferir desde Caja Principal' }).click();
  await ne.waitForTimeout(3000);
  await ne.screenshot({ path: path.join(out, 'movil-evento-transferido.png'), fullPage: true });
  verificar(contar(`select count(*) from public.org_evento_gastos where estado='transferido'`) >= 2, 'no se transfirieron');
  const repuesto = contar(`select coalesce(sum(a.importe_firmado),0) from public.org_apuntes a join public.org_cuentas c on c.id=a.cuenta_id where c.nombre='Caja de Cristian' and a.operacion_id in (select movimiento_id from public.org_evento_gastos)`);
  verificar(repuesto === 630000, `la Caja de Cristian recibió ${repuesto} en lugar de 630.000 (combustible + hotel)`);
});

// ===== Bianca (solo ver) =====
const { page: bi } = await sesion(4);
const ACCIONES = /^(Gasto IA|Gasto rápido|Transferir \/ Cambiar moneda|Nueva caja|Editar|Anular|Eliminar|\+ Registrar ingreso|Programar ingreso|Nueva cuenta por cobrar|Cobrar|Cancelar mensualidad|Nueva deuda|CARGAR COMPRA|ABONAR|PAGAR|Ajustar pago|\+ Recargar Plantilla|Nuevo evento|Invitar integrante)/;
const visiblesSoloVer = [];
await paso('M10 Solo ver: la interfaz no ofrece acciones que el servidor le va a rechazar', async () => {
  for (const t of ['Inicio', 'Movim.', 'Ingresos', 'Deudas', 'Eventos', 'Equipo']) {
    await pestaña(bi, t);
    const etiquetas = await bi.locator('main button:visible, main a:visible').evaluateAll(els => els.map(e => (e.getAttribute('aria-label') || e.innerText || '').trim().replace(/\s+/g, ' ')));
    const acciones = [...new Set(etiquetas.filter(x => ACCIONES.test(x)))];
    if (acciones.length) visiblesSoloVer.push(`${t}: ${acciones.join(', ')}`);
  }
  await revisarPantalla(bi, 'movil-solo-ver-deudas');
  verificar(visiblesSoloVer.length === 0, `ve ${visiblesSoloVer.length} pantallas con acciones de escritura`);
});
await paso('M10b Solo ver: no tiene Gasto rápido ni Gasto IA', async () => {
  await pestaña(bi, 'Inicio');
  verificar(await bi.getByRole('button', { name: /Gasto rápido|Gasto IA/ }).count() === 0, 've botones de carga');
});
await paso('M10c Solo ver: puede abrir el comprobante del viaje y no cambia permisos del equipo', async () => {
  await pestaña(bi, 'Eventos');
  await bi.getByRole('button', { name: 'Ver detalles' }).first().click();
  await bi.waitForTimeout(1200);
  await bi.getByRole('button', { name: /Ver documento adjunto/ }).first().click();
  await bi.locator('img[alt^="Documento de"]').waitFor({ timeout: 10000 });
  await bi.keyboard.press('Escape');
  verificar(await bi.locator('main input[type=checkbox]:enabled').count() === 0, 'Solo ver puede seleccionar gastos para OK');
  await pestaña(bi, 'Equipo');
  const habilitados = await bi.locator('main select:enabled').count();
  verificar(habilitados === 0, `${habilitados} selectores de permiso habilitados`);
});
await paso('M11 el viaje no sugiere como revisora a quien solo puede ver', async () => {
  await pestaña(ed, 'Eventos');
  const volver = ed.getByRole('button', { name: 'Volver a eventos' });
  if (await volver.isVisible().catch(() => false)) await volver.click();
  await ed.getByRole('button', { name: 'Ver detalles' }).first().click();
  await ed.waitForTimeout(1200);
  const texto = await ed.locator('main').innerText();
  verificar(!/Revisa[^\n]*Bianca/.test(texto), 'sugiere a Bianca (Solo ver) como revisora');
});

for (const [n, p] of [['Edison', ed], ['Cristian', cr], ['Nelson', ne], ['Bianca', bi]]) {
  if (p.errores.length) hallazgos.push(`${n}: errores de JavaScript → ${p.errores.slice(0, 3).join(' / ')}`);
}
await browser.close();
const fallos = resultados.filter(r => r[0] === 'FALLO').length;
console.log(`\nBotones del evento (Nelson): ${botonesEvento}`);
console.log(`\nAcciones visibles para Solo ver:\n- ${visiblesSoloVer.join('\n- ') || 'ninguna'}`);
console.log(`\nHallazgos:\n- ${hallazgos.join('\n- ') || 'ninguno'}`);
console.log(`\nResultado: ${resultados.length - fallos} OK · ${fallos} FALLO`);
await fs.writeFile(path.join(out, 'movil-resultados.json'), JSON.stringify({ resultados, hallazgos }, null, 2));
process.exit(fallos ? 1 : 0);
