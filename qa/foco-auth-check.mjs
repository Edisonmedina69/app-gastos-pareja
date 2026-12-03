// Fallback headed: Orca/headless mantienen visibles ambas pestañas (ver HANDOFF).
import assert from 'node:assert/strict';
import { writeFile } from 'node:fs/promises';
const { chromium } = await import(process.env.PLAYWRIGHT_MODULE || 'playwright');
const base = 'http://127.0.0.1:5178';
const checks = [], errores = [], authHTTP = [];
const context = await chromium.launchPersistentContext('', { executablePath: process.env.CHROMIUM_EXECUTABLE || '/opt/google/chrome/chrome', headless: false, args: ['--no-sandbox'], viewport: { width: 1440, height: 1000 }, locale: 'es-PY', timezoneId: 'America/Asuncion' });
const browser = context.browser();
context.setDefaultTimeout(15000);
try {
  await context.route('**/*', route => {
    const url = new URL(route.request().url());
    if (url.protocol.startsWith('http') && url.origin !== base) return route.abort();
    return route.continue();
  });
  const page = context.pages()[0];
  // Playwright fuerza foco/visibilidad por defecto incluso en Chrome con pantalla.
  await (await context.newCDPSession(page)).send('Emulation.setFocusEmulationEnabled', { enabled: false });
  page.on('pageerror', e => { errores.push(e.message); console.error('Error JS:', e.message); });
  page.on('response', r => {
    if (!r.url().includes('/auth/v1/')) return;
    const url = new URL(r.url());
    authHTTP.push({ path: url.pathname, grant: url.searchParams.get('grant_type'), status: r.status() });
  });
  await page.goto(base + '/qa/foco.html');
  await page.waitForFunction(() => window.qa?.auth);
  // Credenciales nuevas solo locales; jamás se escriben en evidencia ni consola.
  for (const email of ['uno@foco.test', 'dos@foco.test']) {
    const error = await page.evaluate(async ({ email, password }) => {
      const r = await window.qa.auth.signUp({ email, password });
      return r.error?.message;
    }, { email, password: process.env.QA_AUTH_PASSWORD });
    assert.equal(error, undefined, 'alta en Auth local');
  }
  async function login(email) {
    const error = await page.evaluate(async ({ email, password }) => {
      const r = await window.qa.auth.signInWithPassword({ email, password });
      return r.error?.message;
    }, { email, password: process.env.QA_AUTH_PASSWORD });
    assert.equal(error, undefined, 'login en Auth local');
    await page.getByRole('button', { name: 'Gasto rápido', exact: true }).waitFor();
  }
  async function abrir() {
    await page.getByRole('button', { name: 'Gasto rápido', exact: true }).click();
    await page.getByLabel('Concepto', { exact: true }).fill('Borrador Auth local');
    await page.locator('select[name=medio]').selectOption('efectivo', { force: true });
    await page.getByLabel('Adjunto (opcional)').setInputFiles({ name: 'recibo.pdf', mimeType: 'application/pdf', buffer: Buffer.from('%PDF-1.4 sintético') });
    await page.evaluate(() => { window.qa.nodo = document.querySelector('input[name=concepto]'); window.qa.claveAntes = window.qa.clave(); window.qa.vigente = window.qa.capturar(); });
  }
  async function conserva(nombre) {
    assert(await page.evaluate(() => document.querySelector('input[name=concepto]') === window.qa.nodo && window.qa.nodo.value === 'Borrador Auth local' && document.querySelector('input[type=file]').files[0]?.name === 'recibo.pdf' && document.querySelector('select[name=medio]').value === 'efectivo' && window.qa.clave() === window.qa.claveAntes && window.qa.vigente()));
    checks.push(nombre);
  }
  await login('uno@foco.test');
  await abrir();
  await page.evaluate(() => { window.qa.visibilidad = []; document.addEventListener('visibilitychange', () => window.qa.visibilidad.push(document.visibilityState)); });
  const nueva = context.waitForEvent('page');
  await page.evaluate(() => window.open('/qa/foco.html', '_blank'));
  const other = await nueva;
  await (await context.newCDPSession(other)).send('Emulation.setFocusEmulationEnabled', { enabled: false });
  await other.waitForLoadState();
  await other.bringToFront();
  await other.waitForTimeout(300);
  const visibilidadReal = await page.evaluate(() => document.visibilityState);
  await page.bringToFront();
  if (visibilidadReal === 'hidden') await page.waitForFunction(() => window.qa.visibilidad.includes('hidden') && window.qa.visibilidad.includes('visible'));
  // Esperar a que terminen las lecturas disparadas por el retorno real.
  await page.waitForTimeout(600);
  await conserva(visibilidadReal === 'hidden' ? 'Pestaña real hidden/visible conserva nodo, campo, medio, PDF y generación' : 'Cambio entre páginas conserva borrador; Chrome informa visible en ambas (límite)');
  await login('uno@foco.test');
  await page.waitForTimeout(400);
  await conserva('SIGNED_IN del proveedor real para la misma identidad conserva borrador');
  // iat usa segundos: evitar comparar dos JWT emitidos dentro del mismo segundo.
  await page.waitForTimeout(1100);
  const refresh = await page.evaluate(async () => {
    const anterior = (await window.qa.auth.getSession()).data.session.access_token;
    const r = await window.qa.auth.refreshSession();
    return { error: r.error?.message, cambio: r.data.session?.access_token !== anterior };
  });
  assert.equal(refresh.error, undefined);
  assert(refresh.cambio);
  await page.waitForFunction(() => window.qa.eventosAuth.includes('TOKEN_REFRESHED'));
  await conserva('Renovación HTTP real del token conserva borrador y catálogo');
  await page.screenshot({ path: 'docs/qa/foco-reposicion/auth-real-local.png', fullPage: true });
  await page.evaluate(async () => { await window.qa.auth.signOut(); });
  await page.locator('input[type=password]').waitFor();
  assert(!await page.getByText('recibo.pdf', { exact: true }).count());
  assert(await page.evaluate(() => !window.qa.vigente()));
  await other.locator('input[type=password]').waitFor();
  checks.push('Logout real descarta borrador/archivo e invalida contexto en ambas pestañas');
  await login('dos@foco.test');
  assert(!await page.locator('input[name=concepto]').count());
  checks.push('Login de otra identidad real no recupera el borrador anterior');
  await abrir();
  await login('uno@foco.test');
  await page.waitForFunction(() => !document.querySelector('input[name=concepto]'));
  assert(await page.evaluate(() => !window.qa.vigente()));
  checks.push('Cambio directo de identidad real descarta borrador y generación');
  await abrir();
  await page.evaluate(() => { window.qa.espacio = 'org2'; });
  await other.bringToFront();
  await page.bringToFront();
  if (visibilidadReal !== 'hidden') await other.evaluate(() => {
    const canal = new BroadcastChannel('nandefinanza-espacio');
    canal.postMessage({ tipo: 'actualizar', usuario: window.qa.usuario });
    canal.close();
  });
  await page.waitForFunction(() => !document.querySelector('input[name=concepto]'));
  assert(await page.evaluate(() => !window.qa.vigente()));
  checks.push('Cambio de espacio descarta borrador (retorno o BroadcastChannel real)');
  assert.deepEqual(errores, []);
  assert(authHTTP.some(r => r.grant === 'refresh_token' && r.status === 200));
  await writeFile('docs/qa/foco-reposicion/auth-real-local.json', JSON.stringify({ auth: 'GoTrue v2.198.0 + supabase-js real, local y efímero', finanzas: 'Fixture sintética; permisos SQL se validan aparte', browser: await browser.version(), headed: true, visibilidadConOtraPaginaActiva: visibilidadReal, checks, authHTTP, errores }, null, 2));
  console.log(JSON.stringify({ checks, errores }));
} finally {
  await browser.close();
}
