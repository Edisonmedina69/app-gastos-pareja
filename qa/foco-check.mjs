import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdirSync, copyFileSync, writeFileSync } from 'node:fs';

const cli = process.env.ORCA_CLI_COMMAND;
assert(cli, 'Usar la CLI de esta sesión Orca');
const base = process.env.QA_BASE || 'http://127.0.0.1:5178';
const anterior = process.env.QA_ANTES === '1';
const out = new URL('../docs/qa/foco-reposicion/', import.meta.url);
mkdirSync(out, { recursive: true });
function orca(...args) {
  const r = JSON.parse(execFileSync(cli, [...args, '--json'], { encoding: 'utf8', maxBuffer: 2e6 }));
  assert(r.ok, JSON.stringify(r));
  return r.result;
}
const page = orca('tab', 'create', '--url', `${base}/qa/foco.html`).browserPageId;
const evaluar = codigo => {
  const valor = orca('eval', '--page', page, '--expression', codigo).result;
  try { return JSON.parse(valor); } catch { return valor; }
};
const esperar = condicion => evaluar(`(async () => { for(let i=0;i<100;i++) { if (${condicion}) return true; await new Promise(r=>setTimeout(r,50)); } throw Error(${JSON.stringify(condicion)}); })()`);
const click = texto => evaluar(`[...document.querySelectorAll('button')].find(b => b.textContent.trim() === ${JSON.stringify(texto)}).click()`);
const checks = [];
function check(nombre, condicion) { assert.equal(evaluar(condicion), true, nombre); checks.push(nombre); }
function cargar(query = '') {
  orca('goto', '--page', page, '--url', `${base}/qa/foco.html${query}`);
  esperar(`[...document.querySelectorAll('button')].some(b=>b.textContent.trim()==='Deudas')`);
}
function abrirGasto() {
  click('Gasto rápido');
  esperar(`document.querySelector('input[name=concepto]')`);
  evaluar(`(() => { const el = document.querySelector('input[name=concepto]'); Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(el,'Comprobante en otra pestaña'); el.dispatchEvent(new Event('input',{bubbles:true})); const f = new DataTransfer(); f.items.add(new File(['%PDF-1.4 sintético'],'recibo.pdf',{type:'application/pdf'})); const input = document.querySelector('input[type=file]'); input.files=f.files; input.dispatchEvent(new Event('change',{bubbles:true})); window.qa.nodo = el; window.qa.claveAntes = window.qa.clave(); window.qa.vigente = window.qa.capturar(); })()`);
}
function conserva(nombre) {
  check(nombre, `document.querySelector('input[name=concepto]') === window.qa.nodo && window.qa.nodo.value === 'Comprobante en otra pestaña' && document.querySelector('input[type=file]').files[0]?.name === 'recibo.pdf' && document.body.textContent.includes('recibo.pdf') && window.qa.clave() === window.qa.claveAntes && window.qa.vigente()`);
}
function volver() {
  // Orca fija visibilityState=visible: ejercitar los listeners reales de retorno.
  evaluar(`document.dispatchEvent(new Event('visibilitychange')); window.dispatchEvent(new Event('focus'));`);
}
function captura(nombre) {
  if (process.env.QA_CAPTURAS !== '1') return;
  const r = orca('screenshot', '--page', page);
  const path = r.path || r.filePath || r.screenshotPath;
  if (path) copyFileSync(path, new URL(nombre, out));
  return r;
}
try {
  cargar();
  abrirGasto();
  evaluar('window.qa.demora=250; window.qa.lecturas=window.qa.llamadas.length');
  volver();
  esperar(`window.qa.llamadas.length > window.qa.lecturas`);
  if (anterior) {
    esperar(`!document.querySelector('input[name=concepto]')`);
    checks.push('HEAD anterior reproduce pérdida del formulario al volver visible');
    esperar(`document.body.textContent.includes('Buen día') || document.body.textContent.includes('Buenas')`);
    abrirGasto();
    evaluar(`window.qa.emitir('SIGNED_IN')`);
    esperar(`!document.querySelector('input[name=concepto]')`);
    checks.push('HEAD anterior reproduce pérdida por SIGNED_IN de la misma identidad');
    cargar('?rol=miembro&permiso=no'); click('Deudas');
    esperar(`document.body.textContent.includes('Servidor contabo')`);
    check('HEAD anterior ofrece reposición a miembro sin permiso efectivo', `[...document.querySelectorAll('button')].find(b=>b.textContent.includes('Pagar / Reponer'))?.disabled === false`);
    click('Pagar / Reponer');
    esperar(`document.querySelector('input[name=comprobante]')`);
    click('Confirmar reposición');
    esperar(`window.qa.llamadas.some(x=>x.nombre==='reponer_deuda_org')`);
    check('HEAD anterior reproduce RPC denegada y conserva estado Pendiente', `window.qa.estado==='Pendiente' && document.querySelector('input[name=comprobante]')!==null`);
  } else {
    conserva('visibilitychange/focus conserva el mismo nodo, campo, archivo y generación durante la lectura');
    esperar(`window.qa.llamadas.filter(x=>x.nombre==='listar_mis_espacios').length >= 2`);
    evaluar(`window.qa.emitir('SIGNED_IN')`);
    conserva('SIGNED_IN de la misma identidad conserva el borrador');
    evaluar(`window.qa.emitir('TOKEN_REFRESHED')`);
    conserva('TOKEN_REFRESHED conserva el borrador y catálogo');
    evaluar(`window.qa.fallo={message:'Failed to fetch'}; window.qa.demora=0`);
    volver();
    conserva('fallo de red de revalidación conserva borrador');
    captura('gasto-conservado.png');
    evaluar(`window.qa.fallo=null; window.qa.espacio='org2'`);
    volver();
    esperar(`!document.querySelector('input[name=concepto]')`);
    check('cambio remoto de organización invalida borrador y consultas anteriores', `!window.qa.vigente() && !document.body.textContent.includes('recibo.pdf')`);
    cargar(); abrirGasto();
    evaluar(`window.qa.demora=300; document.dispatchEvent(new Event('visibilitychange')); window.qa.emitir('SIGNED_OUT',null)`);
    esperar(`document.querySelector('input[type=password]')`);
    check('logout elimina formulario y archivo incluso con lectura anterior pendiente', `!document.body.textContent.includes('recibo.pdf') && !window.qa.vigente()`);
    evaluar(`window.qa.emitir('SIGNED_IN','u2')`);
    esperar(`document.body.textContent.includes('Buen día') || document.body.textContent.includes('Buenas')`);
    check('login de otro usuario no restaura borrador anterior', `!document.querySelector('input[name=concepto]') && !document.body.textContent.includes('recibo.pdf')`);
    cargar(); abrirGasto();
    evaluar(`window.qa.emitir('SIGNED_IN','u2')`);
    esperar(`!document.querySelector('input[name=concepto]')`);
    check('cambio directo de usuario elimina el borrador', `!window.qa.vigente()`);
    cargar(); abrirGasto();
    evaluar(`window.qa.fallo={code:'42501',message:'Acceso revocado'}; document.dispatchEvent(new Event('visibilitychange'))`);
    esperar(`!document.querySelector('input[name=concepto]')`);
    check('revocación de acceso descarta borrador y generación', `!window.qa.vigente()`);
    cargar(); abrirGasto();
    evaluar(`window.qa.sinMembresia=true; document.dispatchEvent(new Event('visibilitychange'))`);
    esperar(`!document.querySelector('input[name=concepto]')`);
    check('membresía ausente en revalidación descarta borrador', `!window.qa.vigente()`);
    cargar('?rol=miembro&permiso=no'); click('Deudas');
    esperar(`document.body.textContent.includes('Servidor contabo')`);
    check('miembro sin cuentas/pagar ve explicación y no puede iniciar reposición', `[...document.querySelectorAll('button')].find(b=>b.textContent.includes('Pagar / Reponer'))?.disabled === true && document.body.textContent.includes('permiso de pagos de cuentas')`);
    captura('reposicion-sin-permiso.png');
    cargar('?rol=admin&permiso=no'); click('Deudas');
    esperar(`document.body.textContent.includes('Servidor contabo')`);
    check('admin con permiso efectivo revocado tampoco puede reponer', `[...document.querySelectorAll('button')].find(b=>b.textContent.includes('Pagar / Reponer'))?.disabled === true`);
    cargar('?rol=lectura&permiso=no'); click('Deudas');
    esperar(`document.body.textContent.includes('Servidor contabo')`);
    check('lectura sin permiso no ofrece reposición', `![...document.querySelectorAll('button')].some(b=>b.textContent.includes('Pagar / Reponer')&&!b.disabled)`);
    cargar('?rol=lectura'); click('Deudas');
    esperar(`document.body.textContent.includes('Servidor contabo')`);
    check('lectura con permiso efectivo explícito puede iniciar reposición', `[...document.querySelectorAll('button')].find(b=>b.textContent.includes('Pagar / Reponer'))?.disabled === false`);
    click('Pagar / Reponer');
    esperar(`document.querySelector('input[name=comprobante]')`);
    click('Confirmar reposición');
    esperar(`!document.querySelector('input[name=comprobante]')`);
    check('lectura con permiso efectivo envía reposición sin habilitar otras acciones por rol', `window.qa.estado==='Enviado' && window.qa.llamadas.some(x=>x.nombre==='reponer_deuda_org') && ![...document.querySelectorAll('button')].some(b=>b.textContent.trim()==='Recibido')`);
    cargar('?rol=miembro'); click('Deudas');
    esperar(`document.body.textContent.includes('Servidor contabo')`);
    check('miembro con permiso efectivo concedido sí puede reponer', `[...document.querySelectorAll('button')].find(b=>b.textContent.includes('Pagar / Reponer'))?.disabled === false`);
    click('Pagar / Reponer');
    esperar(`document.querySelector('input[name=comprobante]')`);
    evaluar(`(() => { const input=document.querySelector('input[name=comprobante]'); Object.getOwnPropertyDescriptor(HTMLInputElement.prototype,'value').set.call(input,'6822024'); input.dispatchEvent(new Event('input',{bubbles:true})); const dt=new DataTransfer(); dt.items.add(new File(['%PDF-1.4 sintético'],'recibo.pdf',{type:'application/pdf'})); const file=document.querySelector('input[type=file]'); file.files=dt.files; file.dispatchEvent(new Event('change',{bubbles:true})); window.qa.permiso=false; })()`);
    click('Confirmar reposición');
    esperar(`document.body.textContent.includes('Necesitás permiso de pagos')`);
    check('revocación con modal abierto no sube adjunto ni llama RPC y conserva el comprobante', `window.qa.subidas.length===0 && !window.qa.llamadas.some(x=>x.nombre==='reponer_deuda_org') && document.querySelector('input[name=comprobante]').value==='6822024' && document.body.textContent.includes('recibo.pdf')`);
    evaluar(`window.qa.permiso=true; window.qa.rechazarReposicion=true`);
    click('Confirmar reposición');
    esperar(`window.qa.llamadas.some(x=>x.nombre==='reponer_deuda_org')`);
    check('rechazo RPC conserva formulario y archivo', `document.querySelector('input[name=comprobante]').value==='6822024' && document.body.textContent.includes('recibo.pdf')`);
    evaluar(`window.qa.rechazarReposicion=false`);
    // Esperar al finally del formulario tras el rechazo antes de reintentar.
    esperar(`[...document.querySelectorAll('button')].some(b=>b.textContent.includes('Confirmar reposición')&&!b.disabled)`);
    click('Confirmar reposición');
    esperar(`!document.querySelector('input[name=comprobante]')`);
    check('reintento reutiliza idempotencia y archivo subido sin duplicarlos', `(() => { const rpc=window.qa.llamadas.filter(x=>x.nombre==='reponer_deuda_org'); return rpc.length===2 && rpc[0].args.p_idempotencia===rpc[1].args.p_idempotencia && rpc[0].args.p_comprobante_nro===rpc[1].args.p_comprobante_nro && rpc[1].args.p_comprobante_nro.endsWith('|6822024') && window.qa.subidas.length===1 && window.qa.estado==='Enviado'; })()`);
    check('sin errores JavaScript', 'window.qa.errores.length===0');
  }
  writeFileSync(new URL(anterior ? 'antes.json' : 'validacion.json', out), JSON.stringify({ base, anterior, baseCommit: '83d1d626583fdeb0bdd30d48126f615826fce468', page, checks }, null, 2));
  console.log(JSON.stringify({ page, checks }, null, 2));
} finally {
  orca('tab', 'close', '--page', page);
}
