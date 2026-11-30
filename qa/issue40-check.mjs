import { seleccionar, valorControl } from './selectores.mjs';
import assert from 'node:assert/strict';

export async function verificarCatalogos(page, base, captura, resultados) {
  await page.setViewportSize({ width:1440, height:1000 });
  await page.goto(`${base}/qa/prototipos.html?reiniciar=1`);
  const nav = nombre => page.getByRole('navigation',{name:'Pantallas',exact:true}).getByRole('button',{name:nombre,exact:true}).click();
  await page.getByRole('button',{name:'Gasto rápido',exact:true}).click();
  const medio = page.getByLabel('Medio de pago',{exact:true});
  await medio.locator('option[value="transferencia"]').waitFor({state:'attached'});
  assert.equal(await valorControl(medio),'transferencia');
  assert.equal(await medio.locator('option:checked').textContent(),'Transferencia');
  const consultas = await page.evaluate(async () => (await import('/qa/store.js')).db.consultasCatalogos);
  assert.equal(consultas,1);
  await page.evaluate(async () => {
    const { insertarCatalogoQA } = await import('/qa/catalogos.service.js');
    const { db } = await import('/qa/store.js');
    window.__catalogosOriginales = structuredClone(db.catalogos);
    for (const fila of [
      {grupo:'medio_pago',codigo:'billetera_mango',nombre:'Billetera Mango',orden:70},
      {grupo:'tipo_evento',codigo:'visita_rural',nombre:'Visita Rural',orden:50},
      {grupo:'estado_registro',codigo:'en_revision',nombre:'En revisión',orden:60},
    ]) { const res = await insertarCatalogoQA(fila); if(res.error) throw Error('INSERT de catálogo rechazado'); }
  });
  await page.getByRole('dialog').getByRole('button',{name:'Actualizar opciones',exact:true}).click();
  await medio.locator('option[value="billetera_mango"]').waitFor({state:'attached'});
  assert.equal(await valorControl(medio),'transferencia');
  await seleccionar(medio, 'billetera_mango');
  await page.getByLabel('Concepto',{exact:true}).fill('Gasto con Mango');
  await page.getByLabel('Monto',{exact:true}).fill('22000');
  await captura('catalogos-medio-dinamico',1440);
  await page.getByRole('button',{name:'Guardar',exact:true}).click();
  await page.getByRole('dialog').waitFor({state:'detached'});
  assert.equal(await page.evaluate(async () => (await import('/qa/store.js')).db.gastos.find(g => g.concepto === 'Gasto con Mango').medio_pago),'billetera_mango');
  resultados.push('Catálogo: INSERT de medio nuevo aparece al actualizar, conserva Transferencia y guarda el código');
  await nav('Eventos');
  await page.getByRole('button',{name:'Nuevo evento',exact:true}).click();
  const tipo = page.getByLabel('Tipo',{exact:true});
  await tipo.locator('option[value="visita_rural"]').waitFor({state:'attached'});
  assert.equal(await valorControl(tipo),'viaje');
  await seleccionar(tipo, 'visita_rural');
  await page.getByLabel('Nombre del evento',{exact:true}).fill('Evento desde catálogo');
  await seleccionar(page.getByLabel('Agregar participante',{exact:true}), 'Edison');
  await captura('catalogos-tipo-evento-dinamico',1440);
  await page.getByRole('button',{name:'Guardar',exact:true}).click();
  await page.getByRole('dialog').waitFor({state:'detached'});
  assert.match(await page.getByRole('button',{name:/^Evento desde catálogo/}).textContent(),/Visita Rural/);
  resultados.push('Catálogo: tipo de evento insertado en el servicio aparece y se usa sin tocar componentes');
  await nav('Movimientos');
  await page.getByRole('button', { name: /^Filtros/ }).click();
  await page.getByLabel('Por Estado',{exact:true}).locator('option[value="en_revision"]').waitFor({state:'attached'});
  await seleccionar(page.getByLabel('Por Estado',{exact:true}), 'en_revision');
  await page.getByText('Sin coincidencias',{exact:true}).waitFor();
  await captura('catalogos-estado-dinamico',1440);
  resultados.push('Catálogo: filtro de estados consume códigos nuevos del backend');

  await nav('Inicio');
  await page.getByRole('button',{name:'Gasto rápido',exact:true}).click();
  const cuentaAntes = await page.evaluate(async () => (await import('/qa/store.js')).db.consultasCatalogos);
  await page.evaluate(async () => (await import('/qa/catalogos.service.js')).cambiarContextoCatalogosQA('otra-sesion:otro-espacio'));
  await page.waitForFunction(async antes => (await import('/qa/store.js')).db.consultasCatalogos > antes,cuentaAntes);
  await medio.locator('option[value="transferencia"]').waitFor({state:'attached'});
  assert.equal(await valorControl(medio),'transferencia');
  resultados.push('Catálogo: la caché deduplica consultas y se renueva al cambiar sesión/contexto');
  await page.evaluate(async () => { (await import('/qa/store.js')).db.errorCatalogos = true; });
  await page.getByRole('dialog').getByRole('button',{name:'Actualizar opciones',exact:true}).click();
  await page.getByRole('button',{name:'Reintentar opciones',exact:true}).waitFor();
  assert.equal((await page.locator('body').textContent()).includes('private_catalog_connection'),false);
  await captura('catalogos-error-amigable',1440);
  await page.evaluate(async () => { (await import('/qa/store.js')).db.errorCatalogos = false; });
  await page.getByRole('button',{name:'Reintentar opciones',exact:true}).click();
  await medio.locator('option[value="transferencia"]').waitFor({state:'attached'});
  await page.evaluate(async () => { (await import('/qa/store.js')).db.catalogos = []; });
  await page.getByRole('dialog').getByRole('button',{name:'Actualizar opciones',exact:true}).click();
  await medio.locator('option',{hasText:'Sin opciones disponibles'}).waitFor({state:'attached'});
  await page.getByLabel('Concepto',{exact:true}).fill('No debe guardarse');
  await page.getByLabel('Monto',{exact:true}).fill('1000');
  assert.equal(await page.getByRole('dialog').locator('form').evaluate(f => f.checkValidity()),false);
  await captura('catalogos-vacio',1440);
  await page.evaluate(async () => { (await import('/qa/store.js')).db.catalogos = window.__catalogosOriginales; });
  await page.getByRole('dialog').getByRole('button',{name:'Actualizar opciones',exact:true}).click();
  await medio.locator('option[value="transferencia"]').waitFor({state:'attached'});
  await page.keyboard.press('Escape');
  resultados.push('Catálogo: error amigable, reintento y estado vacío sin opciones inventadas ni envío válido');
}

if (process.argv[1]?.endsWith('/issue40-check.mjs')) {
  const { chromium } = await import(process.env.PLAYWRIGHT_MODULE || 'file:///tmp/gastos-playwright/node_modules/playwright/index.mjs');
  const browser = await chromium.launch({headless:true,args:['--no-sandbox']});
  const page = await browser.newPage({reducedMotion:'reduce'});
  const resultados = [];
  try {
    await verificarCatalogos(page,process.env.QA_URL || 'http://127.0.0.1:5175', async nombre => page.screenshot({path:`/tmp/issue40-${nombre}.png`,fullPage:true}),resultados);
    console.log(JSON.stringify(resultados));
  } finally { await browser.close(); }
}
