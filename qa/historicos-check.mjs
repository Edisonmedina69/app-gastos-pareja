import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
const { chromium } = await import(process.env.PLAYWRIGHT_MODULE || 'playwright');
const browser = await chromium.launch({ executablePath: process.env.CHROMIUM_EXECUTABLE, headless: true, args: ['--no-sandbox'] });
const base = process.env.QA_BASE || 'http://127.0.0.1:5177';
const out = new URL('../docs/qa/historicos/', import.meta.url);
await fs.mkdir(out, { recursive: true });
const results = [];
try {
  for (const width of [390, 1440]) {
    const context = await browser.newContext({ viewport: { width, height: 1000 }, locale: 'es-PY', timezoneId: 'America/Asuncion', reducedMotion: 'reduce' });
    const page = await context.newPage();
    await page.clock.setFixedTime(new Date('2026-12-03T15:00:00-03:00'));
    const errors = [], externos = [];
    page.on('pageerror', e => errors.push(e.message));
    await page.route('**/*', route => {
      const url = route.request().url();
      if (/^https?:/.test(url) && !url.startsWith(base)) { externos.push(url); return route.abort(); }
      return route.continue();
    });
    for (const tipo of ['cobro', 'gasto', 'fijo', 'cuota', 'debito']) {
      await page.goto(`${base}/qa/historicos.html?tipo=${tipo}`);
      const date = page.getByLabel(tipo === 'cobro' ? 'Fecha real de cobro' : 'Fecha real de pago', { exact: true });
      await date.waitFor();
      assert.equal(await date.inputValue(), '2026-12-03', 'hoy local predeterminado');
      await date.fill('2026-10-20');
      if (tipo === 'cobro') await page.getByLabel('Meses a cobrar').fill('2');
      if (tipo === 'gasto') {
        await page.getByLabel('Concepto', { exact: true }).fill('Gasto anterior de octubre');
        await page.getByLabel('Monto', { exact: true }).fill('20000');
        await page.getByRole('combobox', { name: 'Previsión (opcional)', exact: true }).click();
        await page.getByRole('option', { name: 'Servicios', exact: true }).click();
      }
      const layout = await page.evaluate(() => ({
        overflow: document.documentElement.scrollWidth > innerWidth,
        etiquetas: [...document.querySelectorAll('label')].filter(l => l.getClientRects().length).map(l => {
          const control = l.control || document.getElementById(l.htmlFor);
          return { texto: l.textContent, size: parseFloat(getComputedStyle(l).fontSize), conectado: !!control && (l.control != null || control.getAttribute('aria-labelledby')?.split(' ').includes(l.id)) };
        }),
        ayuda: document.querySelector('input[type=date]')?.getAttribute('aria-describedby'),
      }));
      assert.equal(layout.overflow, false, `${tipo} desborda a ${width}`);
      assert(layout.etiquetas.every(l => l.size >= 16 && l.conectado), JSON.stringify(layout.etiquetas));
      assert(layout.ayuda, 'fecha con ayuda accesible');
      await page.evaluate(() => document.fonts.ready);
      await page.screenshot({ path: new URL(`${tipo}-${width}.png`, out).pathname, fullPage: true, animations: 'disabled' });
      if (tipo === 'cobro' || tipo === 'gasto') {
        await page.getByText('Adjuntar comprobante', { exact: true }).scrollIntoViewIfNeeded();
        await page.screenshot({ path: new URL(`${tipo}-comprobante-${width}.png`, out).pathname, fullPage: true, animations: 'disabled' });
      }
      const boton = page.getByRole('button', { name: tipo === 'cobro' ? 'Confirmar cobro de 2 meses' : tipo === 'gasto' ? /Guardar/ : tipo === 'fijo' ? 'CONFIRMAR PAGO' : tipo === 'cuota' ? 'PAGAR' : 'Registrar débito', exact: true });
      await boton.click();
      await page.waitForFunction(() => window.__historicoGuardado);
      const payload = await page.evaluate(() => window.__historicoGuardado);
      assert.equal(payload.fechaReal || payload.fecha, '2026-10-20', `${tipo}: fecha enviada al guardar`);
      if (tipo === 'cobro') assert.equal(payload.meses, '2');
      if (tipo === 'gasto') assert.equal(payload.presupuesto, 'prev');
      results.push({ width, tipo, layout, payload });
    }
    assert.deepEqual(errors, []);
    assert.deepEqual(externos, []);
    await context.close();
  }
  await fs.writeFile(new URL('validacion.json', out), JSON.stringify({ base, aislado: true, results }, null, 2));
  console.log('OK: 10 formularios móvil/escritorio, fechas históricas enviadas, etiquetas >=16px conectadas, sin desbordes, errores JS ni peticiones externas');
} finally {
  await browser.close();
}
