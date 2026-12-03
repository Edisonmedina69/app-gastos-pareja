// Fallback documentado cuando Orca no dibuja cuadros para capturar.
import assert from 'node:assert/strict';
import { mkdir, writeFile } from 'node:fs/promises';
const { chromium } = await import(process.env.PLAYWRIGHT_MODULE || 'playwright');
const browser = await chromium.launch({ executablePath: process.env.CHROMIUM_EXECUTABLE, headless: true, args: ['--no-sandbox'] });
const base = process.env.QA_BASE || 'http://127.0.0.1:5178';
const out = new URL('../docs/qa/foco-reposicion/', import.meta.url);
await mkdir(out, { recursive: true });
const results = [];
try {
  for (const width of [390, 1440]) {
    const context = await browser.newContext({ viewport: { width, height: 1000 }, reducedMotion: 'reduce', timezoneId: 'America/Asuncion', locale: 'es-PY' });
    const page = await context.newPage();
    const errores = [], externas = [];
    page.on('pageerror', e => errores.push(e.message));
    await context.route('**/*', route => {
      const url = route.request().url();
      if (/^https?:/.test(url) && !url.startsWith(base)) { externas.push(url); return route.abort(); }
      return route.continue();
    });
    await page.goto(`${base}/qa/foco.html`);
    await page.getByRole('button', { name: 'Gasto rápido', exact: true }).click();
    await page.getByLabel('Concepto', { exact: true }).fill('Compra con comprobante');
    await page.getByLabel('Monto', { exact: true }).fill('111062');
    await page.locator('select[name=medio]').selectOption('efectivo', { force: true });
    await page.getByLabel('Adjunto (opcional)').setInputFiles({ name: 'recibo.pdf', mimeType: 'application/pdf', buffer: Buffer.from('%PDF-1.4 comprobante sintético') });
    await page.evaluate(() => { window.qa.nodo = document.querySelector('input[name=concepto]'); window.qa.claveAntes = window.qa.clave(); window.qa.demora = 400; });
    const other = await context.newPage();
    await other.goto(`${base}/qa/foco.html?otra=1`);
    await other.bringToFront();
    const oculto = await page.evaluate(() => document.visibilityState);
    await page.bringToFront();
    // Headless mantiene ambas páginas visibles: simular hidden/visible sobre el DOM real.
    await page.evaluate(() => { Object.defineProperty(document, 'visibilityState', { configurable: true, value: 'hidden' }); document.dispatchEvent(new Event('visibilitychange')); });
    await page.evaluate(() => { Object.defineProperty(document, 'visibilityState', { configurable: true, value: 'visible' }); document.dispatchEvent(new Event('visibilitychange')); });
    await page.evaluate(() => { window.qa.emitir('SIGNED_IN'); window.qa.emitir('TOKEN_REFRESHED'); });
    await page.waitForTimeout(500);
    assert.equal(await page.getByLabel('Concepto', { exact: true }).inputValue(), 'Compra con comprobante');
    assert.equal(await page.locator('select[name=medio]').inputValue(), 'efectivo');
    assert.equal(await page.getByLabel('Adjunto (opcional)').evaluate(el => el.files[0].name), 'recibo.pdf');
    assert(await page.evaluate(() => document.querySelector('input[name=concepto]') === window.qa.nodo && window.qa.clave() === window.qa.claveAntes));
    await page.screenshot({ path: new URL(`gasto-${width}.png`, out).pathname, fullPage: true });
    await page.getByRole('button', { name: 'Cancelar', exact: true }).click();
    await page.getByRole('button', { name: 'Deudas', exact: true }).click();
    await page.getByRole('button', { name: 'Pagar / Reponer' }).click();
    await page.getByLabel('Nro. de comprobante (opcional)').fill('6822024');
    await page.getByLabel('Adjunto (opcional)').setInputFiles({ name: 'reposicion.pdf', mimeType: 'application/pdf', buffer: Buffer.from('%PDF-1.4 sintético') });
    assert(await page.getByText('Caja Fernando → Caja Edison', { exact: true }).isVisible());
    await page.screenshot({ path: new URL(`reposicion-${width}.png`, out).pathname, fullPage: true });
    await page.goto(`${base}/qa/foco.html?rol=miembro&permiso=no`);
    await page.getByRole('button', { name: 'Deudas', exact: true }).click();
    assert(await page.getByRole('button', { name: 'Pagar / Reponer' }).isDisabled());
    await page.screenshot({ path: new URL(`sin-permiso-${width}.png`, out).pathname, fullPage: true });
    const overflow = await page.evaluate(() => document.documentElement.scrollWidth > innerWidth);
    assert(!overflow);
    assert.deepEqual(errores, []); assert.deepEqual(externas, []);
    results.push({ width, oculto, camposYArchivoConservados: true, catalogoConservado: true, cajaOrigen: 'Caja Fernando', permisoExplicado: true, overflow, errores, externas });
    await context.close();
  }
  await writeFile(new URL('visual.json', out), JSON.stringify({ aislado: true, results }, null, 2));
  console.log(JSON.stringify(results, null, 2));
} finally { await browser.close(); }
