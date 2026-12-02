// Recuperar y cambiar contraseña en celular (iPhone 13) contra el stack local de qa/movil/levantar_stack.sh.
// Los correos de Auth quedan en Mailpit (http://127.0.0.1:55624). Datos inventados; nunca usa producción.
//   bash qa/movil/levantar_stack.sh ; (app en :5177 apuntando al stack) ; node qa/movil/acceso-e2e.mjs <carpeta>
import fs from 'node:fs/promises';
import path from 'node:path';

const { chromium, devices } = await import(process.env.PLAYWRIGHT_MODULE || 'file:///tmp/gastos-playwright/node_modules/playwright/index.mjs');
const APP = process.env.QA_URL || 'http://127.0.0.1:5177';
const MAILPIT = 'http://127.0.0.1:55624';
const out = path.resolve(process.argv[2] || 'docs/qa/movil');
await fs.mkdir(out, { recursive: true });
const resultados = [];
async function paso(nombre, fn) {
  try { await fn(); resultados.push(['OK', nombre]); console.log(`OK ${nombre}`); }
  catch (e) { resultados.push(['FALLO', nombre]); console.log(`FALLO ${nombre}: ${String(e.message).split('\n')[0]}`); }
}
const verificar = (c, m) => { if (!c) throw new Error(m); };
const esperar = ms => new Promise(r => setTimeout(r, ms));

async function ultimoEnlace(correo) {
  for (let i = 0; i < 20; i++) {
    const r = await fetch(`${MAILPIT}/api/v1/search?query=${encodeURIComponent(`to:${correo}`)}`).then(x => x.json());
    if (r.messages?.length) {
      const m = await fetch(`${MAILPIT}/api/v1/message/${r.messages[0].ID}`).then(x => x.json());
      const enlace = (m.HTML || m.Text || '').match(/https?:\/\/[^"'\s<>]+verify[^"'\s<>]+/)?.[0];
      if (enlace) return enlace.replaceAll('&amp;', '&');
    }
    await esperar(500);
  }
  throw new Error(`no llegó el correo a ${correo}`);
}
const browser = await chromium.launch();
const contexto = () => browser.newContext({ ...devices['iPhone 13'], locale: 'es-PY', timezoneId: 'America/Asuncion', reducedMotion: 'reduce' });
async function entrar(page, correo, clave) {
  await page.goto(APP);
  await page.locator('#login-usuario').fill(correo);
  await page.locator('#login-password').fill(clave);
  await page.getByRole('button', { name: /ENTRAR/i }).click();
}
await fetch(`${MAILPIT}/api/v1/messages`, { method: 'DELETE' });

// ===== Olvidé mi contraseña (Cristian) =====
const c1 = await contexto(); const p1 = await c1.newPage();
await paso('A1 el login ofrece "¿Olvidaste tu contraseña?" y explica el caso de usuario sin correo', async () => {
  await p1.goto(APP);
  await p1.getByRole('button', { name: '¿Olvidaste tu contraseña?' }).click();
  await p1.locator('#recuperar-usuario').fill('fernando');
  await p1.getByRole('button', { name: /Enviarme el enlace/ }).click();
  await p1.getByText(/no tiene un correo/).waitFor({ timeout: 5000 });
  await p1.screenshot({ path: path.join(out, 'acceso-recuperar.png') });
});
await paso('A2 pedir el enlace muestra "Revisá tu correo" y llega el correo', async () => {
  await p1.locator('#recuperar-usuario').fill('qa-movil-2@example.invalid');
  await p1.getByRole('button', { name: /Enviarme el enlace/ }).click();
  await p1.getByRole('heading', { name: 'Revisá tu correo' }).waitFor({ timeout: 10000 });
  await p1.screenshot({ path: path.join(out, 'acceso-revisa-correo.png') });
  await ultimoEnlace('qa-movil-2@example.invalid');
});
await paso('A3 un correo que no existe recibe la misma respuesta (no revela cuentas)', async () => {
  await p1.getByRole('button', { name: /Volver a iniciar sesión/ }).click();
  await p1.getByRole('button', { name: '¿Olvidaste tu contraseña?' }).click();
  await p1.locator('#recuperar-usuario').fill('nadie@example.invalid');
  await p1.getByRole('button', { name: /Enviarme el enlace/ }).click();
  await p1.getByRole('heading', { name: 'Revisá tu correo' }).waitFor({ timeout: 10000 });
});
let enlace = '';
await paso('A4 el enlace abre "Elegí una contraseña nueva" y valida la contraseña', async () => {
  enlace = await ultimoEnlace('qa-movil-2@example.invalid');
  const c = await contexto(); const p = await c.newPage();
  await p.goto(enlace);
  await p.getByRole('heading', { name: 'Elegí una contraseña nueva' }).waitFor({ timeout: 15000 });
  verificar(!p.url().includes('access_token'), 'el token quedó en la URL');
  await p.locator('#nueva-contrasena').fill('corta1');
  await p.locator('#confirmar-contrasena').fill('corta1');
  await p.getByRole('button', { name: /Guardar contraseña/ }).click();
  await p.getByText('Usá al menos 8 caracteres.').waitFor();
  await p.locator('#nueva-contrasena').fill('Tereré2026');
  await p.locator('#confirmar-contrasena').fill('Tereré2026');
  await p.screenshot({ path: path.join(out, 'acceso-nueva-contrasena.png') });
  await p.getByRole('button', { name: /Guardar contraseña/ }).click();
  await p.getByRole('heading', { name: 'Listo' }).waitFor({ timeout: 10000 });
  await p.getByRole('button', { name: /Entrar a ÑandeFinanza/ }).click();
  await p.getByRole('heading', { name: 'Inicio' }).waitFor({ timeout: 20000 });
  await c.close();
});
await paso('A5 con la contraseña nueva entra y con la vieja no', async () => {
  const c = await contexto(); const p = await c.newPage();
  await entrar(p, 'qa-movil-2@example.invalid', 'clave-qa-123');
  await p.getByText(/Credenciales inválidas/).first().waitFor({ timeout: 10000 });
  await p.locator('#login-password').fill('Tereré2026');
  await p.getByRole('button', { name: /ENTRAR/i }).click();
  await p.getByRole('heading', { name: 'Inicio' }).waitFor({ timeout: 20000 });
  await c.close();
});
await paso('A6 el mismo enlace no sirve dos veces', async () => {
  const c = await contexto(); const p = await c.newPage();
  await p.goto(enlace);
  await p.getByRole('heading', { name: 'Enlace no válido' }).waitFor({ timeout: 15000 });
  await p.screenshot({ path: path.join(out, 'acceso-enlace-vencido.png') });
  await p.getByRole('button', { name: /Pedir un enlace nuevo/ }).click();
  await p.locator('#recuperar-usuario').waitFor({ timeout: 10000 });
  await c.close();
});
await paso('A7 entrar a /restablecer-contrasena sin enlace no permite cambiar nada', async () => {
  const c = await contexto(); const p = await c.newPage();
  await p.goto(`${APP}/restablecer-contrasena`);
  await p.getByRole('heading', { name: 'Enlace no válido' }).waitFor({ timeout: 15000 });
  verificar(await p.locator('#nueva-contrasena').count() === 0, 'muestra el formulario sin enlace');
  await c.close();
});

// ===== Cambiar contraseña con sesión (Edison), con otra sesión abierta =====
const otro = await contexto(); const po = await otro.newPage();
await entrar(po, 'qa-movil-1@example.invalid', 'clave-qa-123');
await po.getByRole('heading', { name: 'Inicio' }).waitFor({ timeout: 20000 });
const c2 = await contexto(); const p2 = await c2.newPage();
await paso('A8 "Cambiar contraseña" está en el menú de perfil del celular', async () => {
  await entrar(p2, 'qa-movil-1@example.invalid', 'clave-qa-123');
  await p2.getByRole('heading', { name: 'Inicio' }).waitFor({ timeout: 20000 });
  await p2.getByRole('button', { name: 'Menú de perfil' }).click();
  await p2.getByRole('link', { name: 'Cambiar contraseña' }).click();
  await p2.getByRole('heading', { name: 'Cambiar contraseña' }).waitFor({ timeout: 10000 });
});
await paso('A9 rechaza la contraseña actual incorrecta', async () => {
  await p2.locator('#contrasena-actual').fill('incorrecta1');
  await p2.locator('#nueva-contrasena').fill('Chipa2026');
  await p2.locator('#confirmar-contrasena').fill('Chipa2026');
  await p2.getByRole('button', { name: 'Cambiar contraseña' }).click();
  await p2.getByText('La contraseña actual no es correcta.').waitFor({ timeout: 10000 });
  await p2.screenshot({ path: path.join(out, 'acceso-cambiar.png') });
});
await paso('A10 con la actual correcta cambia, sigue conectado y cierra las otras sesiones', async () => {
  await p2.locator('#contrasena-actual').fill('clave-qa-123');
  await p2.getByRole('button', { name: 'Cambiar contraseña' }).click();
  await p2.getByRole('heading', { name: 'Contraseña actualizada' }).waitFor({ timeout: 10000 });
  await p2.getByRole('button', { name: 'Volver a la app' }).click();
  await p2.getByRole('heading', { name: 'Inicio' }).waitFor({ timeout: 20000 });
  // La otra sesión pierde el acceso al renovar su token.
  await po.evaluate(async () => { const k = Object.keys(localStorage).find(x => x.includes('auth-token')); const s = JSON.parse(localStorage.getItem(k)); s.expires_at = 0; localStorage.setItem(k, JSON.stringify(s)); });
  await po.reload();
  await po.locator('#login-usuario').waitFor({ timeout: 20000 });
});
await paso('A11 la contraseña nueva funciona en otro dispositivo', async () => {
  const c = await contexto(); const p = await c.newPage();
  await entrar(p, 'qa-movil-1@example.invalid', 'Chipa2026');
  await p.getByRole('heading', { name: 'Inicio' }).waitFor({ timeout: 20000 });
  await c.close();
});

await browser.close();
const fallos = resultados.filter(r => r[0] === 'FALLO').length;
console.log(`\nResultado: ${resultados.length - fallos} OK · ${fallos} FALLO`);
process.exit(fallos ? 1 : 0);
