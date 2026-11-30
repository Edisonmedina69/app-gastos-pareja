import { verificarCorreccionesUX } from './issue39-ux-check.mjs';
import { seleccionar, valorControl } from './selectores.mjs';
import { verificarCatalogos } from './issue40-check.mjs';
import { verificarLogicaCompleta } from './issue39-rich-check.mjs';
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
let playwright;
try { playwright = await import(process.env.PLAYWRIGHT_MODULE || 'playwright'); }
catch (error) {
  if (process.env.PLAYWRIGHT_MODULE) throw error;
  playwright = await import('file:///tmp/gastos-playwright/node_modules/playwright/index.mjs');
}
const { chromium } = playwright;
const base = process.env.QA_URL || 'http://127.0.0.1:5175';
const out = new URL('../docs/qa/issue39/', import.meta.url);
await fs.mkdir(out, { recursive: true });
const browser = await chromium.launch({ executablePath: process.env.CHROMIUM_EXECUTABLE, headless: true, args: ['--no-sandbox'] });
const resultados = [];
let capturas = 0;
try {
  const context = await browser.newContext({ locale: 'es-PY', timezoneId: 'America/Asuncion', reducedMotion: 'reduce' });
  const page = await context.newPage();
  const errores = [], externos = [];
  page.on('pageerror', error => errores.push(error.message));
  page.on('console', message => { if (message.type() === 'error') errores.push(message.text()); });
  page.on('request', request => { if (/^https?:/.test(request.url()) && !request.url().startsWith(base)) externos.push(request.url()); });
  async function navegar(nombre) {
    await page.getByRole('navigation', { name: page.viewportSize().width >= 1024 ? 'Pantallas' : 'Pantallas móvil', exact: true }).getByRole('button', { name: nombre, exact: true }).click();
    await page.getByRole('heading', { name: nombre, exact: true, level: 1 }).waitFor();
    await page.getByRole('status').filter({ hasText: /^Cargando/ }).waitFor({ state: 'hidden' });
  }
  async function captura(nombre, width) {
    await page.getByRole('status').filter({ hasText: /^Cargando/ }).waitFor({ state: 'hidden' });
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true, `${nombre} desborda a ${width}`);
    const dialogo = await page.getByRole('dialog').count();
    await page.screenshot({ path: new URL(`${nombre}-${width}.png`, out).pathname, fullPage: !dialogo, animations: 'disabled' });
    capturas++;
  }
  for (const width of [390, 768, 1440]) {
    await page.setViewportSize({ width, height: 1000 });
    await page.goto(`${base}/qa/prototipos.html?reiniciar=1`);
    for (const pantalla of ['Inicio', 'Movimientos', 'Ingresos', 'Deudas', 'Eventos', 'Equipo']) {
      await navegar(pantalla);
      if (pantalla === 'Movimientos') {
        if (width >= 1101) {
          const tabla = page.locator('main table:visible');
          assert.equal(await tabla.locator('tbody').evaluate(el => getComputedStyle(el).display), 'table-row-group');
          const columnas = await tabla.evaluate(el => {
            const encabezados = [...el.querySelectorAll('thead th')];
            return [...el.querySelectorAll('tbody tr')].every(fila => [...fila.cells].every((celda, i) => Math.abs(celda.getBoundingClientRect().x - encabezados[i].getBoundingClientRect().x) <= 1));
          });
          assert.equal(columnas, true, 'Las columnas deben alinearse con sus encabezados');
        } else {
          const tarjetas = page.locator('main article:visible');
          assert(await tarjetas.count() > 1, 'Debe haber varios movimientos para verificar su separación');
          assert.equal(await tarjetas.evaluateAll(elementos => elementos.every((el, i) => {
            const estilo = getComputedStyle(el);
            return parseFloat(estilo.borderTopWidth) >= 1 && (i === 0 || el.getBoundingClientRect().top - elementos[i - 1].getBoundingClientRect().bottom >= 10);
          })), true, 'Cada movimiento debe tener borde y espacio respecto del anterior');
        }
        resultados.push(`Movimientos: ${width}px con divisiones y columnas conservadas`);
      }
      assert.equal(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true, `${pantalla} desborda a ${width}`);
      assert.equal(await page.locator('button').evaluateAll(botones => botones.filter(b => b.getClientRects().length).every(b => b.getBoundingClientRect().height >= 44)), true);
      await captura(pantalla.toLowerCase(), width);
      resultados.push(`${pantalla}: ${width}px sin desborde y objetivos de 44px`);
    }
    await navegar('Inicio');
    await page.getByRole('button', { name: 'Nueva caja', exact: true }).click();
    await page.getByRole('dialog').waitFor();
    await captura('nueva-caja', width);
    await page.keyboard.press('Escape');
    await page.getByRole('button', { name: 'Gasto rápido', exact: true }).click();
    await page.getByLabel('Concepto', { exact: true }).fill('Insumos para oficina');
    await page.getByLabel('Monto', { exact: true }).fill('85000');
    await captura('gasto-rapido', width);
    await page.keyboard.press('Escape');
    await page.getByRole('button', { name: 'Gasto IA (Voz/Foto)', exact: true }).click();
    await page.getByLabel('Describí el gasto').fill('Almuerzo del equipo 85 mil');
    await captura('gasto-ia', width);
    await page.getByRole('button', { name: 'Cerrar Gasto IA' }).click();
    await navegar('Movimientos');
    await page.getByRole('tab', { name: 'Resumido', exact: true }).click();
    await captura('movimientos-resumido', width);
    await page.getByRole('tab', { name: 'Detallado', exact: true }).click();
    await page.getByRole('button', { name: /Ver comprobante/ }).first().click();
    await captura('comprobante', width);
    await page.keyboard.press('Escape');
    await navegar('Ingresos');
    await page.getByRole('button', { name: /^Cobrar/ }).first().click();
    assert.equal(await valorControl(page.getByLabel('Medio de pago', { exact: true })), 'transferencia');
    await captura('cobro', width);
    await page.keyboard.press('Escape');
    await page.getByRole('tab', { name: 'Ingresos mensuales', exact: true }).click();
    await captura('ingresos-automaticos', width);
    await navegar('Deudas');
    await page.getByRole('button', { name: 'Pagar / Reponer' }).click();
    await captura('reposicion', width);
    await page.keyboard.press('Escape');
    await page.getByRole('button', { name: 'Nueva deuda / fijo' }).click();
    await captura('nueva-deuda', width);
    await page.getByRole('button', {name: 'Volver', exact:true}).click();
    await page.getByRole('button', { name: 'Pagar / Reponer' }).click();
    await page.getByRole('button', { name: 'Confirmar reposición', exact: true }).click();
    assert.equal(await page.getByRole('button', { name: 'Recibido', exact: true }).isDisabled(), true);
    await captura('deuda-enviado', width);
    await seleccionar(page.getByLabel('Viendo como', { exact: true }), 'Edison');
    await page.getByRole('button', { name: 'Recibido', exact: true }).click();
    await page.getByText('Reposición recibida por Edison', { exact: true }).waitFor();
    await captura('deuda-recibido', width);
    await seleccionar(page.getByLabel('Viendo como', { exact: true }), 'Fernando');
    await navegar('Eventos');
    await page.getByRole('button', { name: /Ver detalles/ }).first().click();
    await page.getByRole('button', { name: 'Ver foto boleta de Combustible', exact: true }).click();
    await captura('evento-boleta', width);
    await page.keyboard.press('Escape');
    await seleccionar(page.getByLabel('Viendo como', { exact: true }), 'Edison');
    assert.equal(await page.getByLabel('Seleccionar todo', { exact: true }).isDisabled(), true);
    await captura('evento-involucrado', width);
    await seleccionar(page.getByLabel('Viendo como', { exact: true }), 'Cristian');
    assert.equal(await page.getByLabel('Seleccionar todo', { exact: true }).isDisabled(), true);
    await seleccionar(page.getByLabel('Viendo como', { exact: true }), 'Fernando');
    await page.getByLabel('Seleccionar todo', { exact: true }).check();
    await captura('evento-seleccion', width);
    await page.getByRole('button', { name: 'Dar OK a seleccionados', exact: true }).click();
    assert.equal(await page.getByText('OK por Fernando', { exact: true }).count(), 3);
    await page.getByLabel('Seleccionar todo', { exact: true }).check();
    await captura('evento-aprobado', width);
    await page.getByRole('button', { name: 'Transferir desde Caja Principal', exact: true }).click();
    assert.equal(await page.getByText('Transferido', { exact: true }).count(), 3);
    await captura('evento-transferido', width);
    await page.getByRole('button', { name: 'Volver a eventos', exact: true }).click();
    await navegar('Equipo');
    await page.getByRole('button', { name: 'Invitar integrante', exact: true }).click();
    await page.getByRole('button', { name: 'Generar invitación', exact: true }).click();
    await captura('invitacion', width);
    assert.match(await valorControl(page.getByLabel('Código de invitación')), /^EQ-/);
    await page.keyboard.press('Escape');
    resultados.push(`${width}px: modales, automáticos, resumen, boleta, aprobación, bloqueo de involucrados, transferencia e invitación`);
  }
  await page.goto(`${base}/qa/prototipos.html?reiniciar=1`);
  await page.getByRole('button', { name: 'Gasto rápido', exact: true }).click();
  await page.getByLabel('Monto', { exact: true }).fill('23000');
  await page.getByLabel('Concepto', { exact: true }).fill('Compra QA');
  await page.getByRole('button', { name: 'Guardar', exact: true }).click();
  await page.getByText('Compra QA', { exact: true }).waitFor();
  assert.equal(await page.locator('[role="dialog"]').count(), 0);
  assert.equal(await page.evaluate(() => document.body.style.overflow), '');
  resultados.push('Gasto de ejemplo: guarda y libera el scroll');
  await navegar('Movimientos');
  await page.getByLabel('Buscar concepto').fill('Hospedaje');
  assert.match(await page.locator('main tbody').textContent(), /Hospedaje/);
  assert.equal(await page.locator('main tbody tr').count(), 1);
  const descarga = page.waitForEvent('download');
  await page.getByRole('button', { name: 'Exportar Excel', exact: true }).click();
  assert.equal((await descarga).suggestedFilename(), 'Movimientos.xlsx');
  resultados.push('Filtros por concepto y exportación real a Excel');
  await navegar('Eventos');
  await page.getByRole('button', { name: /Ver detalles/ }).first().click();
  await page.getByLabel('Seleccionar Combustible', { exact: true }).check();
  assert.equal(await page.getByRole('button', { name: 'Transferir desde Caja Principal', exact: true }).isDisabled(), true);
  await page.getByRole('button', { name: 'Dar OK a seleccionados', exact: true }).click();
  assert.equal(await page.getByText('OK por Fernando', { exact: true }).count(), 1);
  assert.equal(await page.locator('span').filter({hasText:/^Pendiente de OK$/}).count(), 2);
  await page.getByLabel('Seleccionar Combustible', { exact: true }).check();
  await page.getByRole('button', { name: 'Transferir desde Caja Principal', exact: true }).click();
  assert.equal(await page.getByText('Transferido', { exact: true }).count(), 1);
  assert.equal(await page.getByLabel('Seleccionar Combustible', { exact: true }).isDisabled(), true);
  await page.getByRole('button', { name: 'Volver a eventos', exact: true }).click();
  resultados.push('Aprobación individual sin aprobar otras filas y transferencia solo tras OK');
  await navegar('Equipo');
  await seleccionar(page.getByLabel('Permiso de Edison', { exact: true }), 'Cargar y ver');
  assert.equal(await valorControl(page.getByLabel('Permiso de Edison', { exact: true })), 'Cargar y ver');
  resultados.push('Permiso actualizado en la fila del integrante');

  await verificarLogicaCompleta(page, base, captura, resultados);
  await page.goto(`${base}/qa/controles.html`);
  const boton = page.locator('[data-async]');
  const icono = page.locator('[data-icon]');
  for (const [control, count, rechazar] of [[boton, 1, false], [icono, 2, true]]) {
    await control.evaluate(el => { el.click(); el.click(); });
    await assert.doesNotReject(() => control.waitFor());
    assert.equal(await control.isDisabled(), true);
    assert.equal(await control.getAttribute('aria-busy'), 'true');
    assert.equal(await page.locator('[data-llamadas]').textContent(), String(count));
    await page.locator(rechazar ? '[data-rechazar]' : '[data-resolver]').click();
    await page.waitForFunction(selector => !document.querySelector(selector).disabled, rechazar ? '[data-icon]' : '[data-async]');
    if (rechazar) {
      await page.getByText('No se pudo completar. Revisá los datos e intentá de nuevo.', { exact: true }).waitFor();
      assert.equal((await page.locator('body').textContent()).includes('SQL detalle privado'), false);
    }
  }
  await boton.click();
  assert.equal(await page.locator('[data-llamadas]').textContent(), '3');
  await page.locator('[data-resolver]').click();
  resultados.push('Button e IconButton: doble clic bloqueado, liberación tras éxito/error y reintento');
  await page.evaluate(() => { document.body.style.overflow = 'auto'; });
  await page.locator('[data-abrir]').click();
  await page.locator('[data-anidar]').click();
  await page.keyboard.press('Escape');
  assert.equal(await page.locator('[role="dialog"]').count(), 1);
  assert.equal(await page.evaluate(() => document.body.style.overflow), 'hidden');
  await page.keyboard.press('Escape');
  assert.equal(await page.locator('[role="dialog"]').count(), 0);
  assert.equal(await page.evaluate(() => document.body.style.overflow), 'auto');
  assert.equal(await page.locator('[data-abrir]').evaluate(el => el === document.activeElement), true);
  resultados.push('Modales anidados: Escape cierra solo el superior, restaura overflow previo y foco');

  await page.evaluate(() => sessionStorage.removeItem('qa-data'));
  await page.goto(`${base}/historial`);
  await page.getByRole('heading', { name: 'Movimientos', exact: true }).waitFor();
  await page.evaluate(async () => {
    const servicio = await import('/src/services/gastos.service.js');
    await servicio.insertarGastos(Array.from({ length: 20 }, (_, i) => ({ concepto: `QA ${i}`, monto: 2000, moneda: 'PYG', fecha: '2026-11-27', pagador_id: 'qa-user' })));
    window.location.reload();
  });
  await page.getByRole('heading', { name: 'Movimientos', exact: true }).waitFor();
  await page.getByRole('navigation', { name: 'Paginación' }).getByRole('button', { name: 'Siguiente' }).click();
  assert.match(await page.getByRole('navigation', { name: 'Paginación' }).textContent(), /2 de/);
  assert.equal(await page.evaluate(() => window.scrollY), 0);
  resultados.push('Movimientos real con servicios aislados: paginación y scroll al inicio');
  const siguiente = page.getByRole('navigation', { name: 'Paginación' }).getByRole('button', { name: 'Siguiente' });
  await siguiente.click();
  await page.evaluate(() => { window.confirm = () => true; });
  const antes = await page.getByRole('navigation', { name: 'Paginación' }).textContent();
  assert.match(antes, /3 de 3/);
  while (/3 de 3/.test(await page.getByRole('navigation', { name: 'Paginación' }).textContent())) {
    const totalAntes = await page.getByRole('navigation', { name: 'Paginación' }).textContent();
    await page.getByRole('button', { name: /^Eliminar / }).first().click();
    await page.waitForFunction(texto => document.querySelector('nav[aria-label="Paginación"]').textContent !== texto, totalAntes);
  }
  assert.match(await page.getByRole('navigation', { name: 'Paginación' }).textContent(), /2 de 2/);
  resultados.push('Al borrar la última fila de una página vuelve a la página disponible');
  await verificarCatalogos(page, base, captura, resultados);
  await verificarCorreccionesUX(page, base, captura, resultados);
  assert.deepEqual(errores, []);
  assert.deepEqual(externos, []);
  await fs.writeFile(new URL('resultados.json', out), JSON.stringify({ resultados, errores, externos }, null, 2));
  console.log(JSON.stringify({ verificaciones: resultados.length, capturas, errores, externos }));
} finally {
  await browser.close();
}
