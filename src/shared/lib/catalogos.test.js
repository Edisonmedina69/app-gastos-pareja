import { test } from 'node:test';
import assert from 'node:assert/strict';
import { normalizarCatalogos, obtenerOpcionesCatalogo, obtenerDefaultCatalogo, agruparCatalogos } from './catalogos.js';
import { crearAlmacenCatalogos } from './cacheCatalogos.js';

const fila = (codigo, extra = {}) => ({ grupo: 'medio_pago', codigo, nombre: codigo, orden: 10, activo: true, es_default: false, ...extra });
test('ordena por prioridad y nombre sin modificar los datos recibidos', () => {
  const items = Object.freeze([Object.freeze(fila('qr', { orden: 30 })), Object.freeze(fila('efectivo', { orden: 20 })), Object.freeze(fila('transferencia', { orden: 10, nombre: ' Transferencia ' }))]);
  assert.deepEqual(obtenerOpcionesCatalogo(items,'medio_pago').map(o => o.value), ['transferencia','efectivo','qr']);
  assert.equal(items[2].nombre, ' Transferencia ');
  assert.equal(normalizarCatalogos(items)[0].nombre, 'Transferencia');
});
test('el default explícito gana al primer registro y no cruza grupos', () => {
  const items = [fila('efectivo'), fila('transferencia', { orden: 20, es_default: true }), fila('viaje', { grupo: 'tipo_evento', es_default: true })];
  assert.equal(obtenerDefaultCatalogo(items,'medio_pago'), 'transferencia');
  assert.equal(obtenerDefaultCatalogo(items,'tipo_evento'), 'viaje');
  assert.equal(obtenerDefaultCatalogo([fila('z'), fila('a')],'medio_pago'), 'a');
});
test('sin opciones válidas devuelve vacío y nunca inventa Transferencia', () => {
  for (const items of [null, undefined, {}, [], [null, 1, {}], [fila('inactivo', { activo: false, es_default: true })]]) {
    assert.deepEqual(obtenerOpcionesCatalogo(items, 'medio_pago'), []);
    assert.equal(obtenerDefaultCatalogo(items, 'medio_pago'), '');
  }
  assert.deepEqual(obtenerOpcionesCatalogo([fila('',{}), fila('x',{ nombre:' ' }), fila('booleano',{ activo:'true' })], 'medio_pago'), []);
});
test('un INSERT de un código desconocido aparece sin enumeraciones de frontend', () => {
  const estado = agruparCatalogos([fila('billetera_mango',{ nombre:'Billetera Mango' }), fila('transferencia',{ es_default:true })]);
  assert.equal(estado.defaultPorGrupo.medio_pago, 'transferencia');
  assert(estado.opcionesPorGrupo.medio_pago.some(o => o.value === 'billetera_mango'));
});
test('la caché deduplica cargas y un refresco descarta respuestas viejas', async () => {
  const pendientes = [];
  const almacen = crearAlmacenCatalogos(() => new Promise(resolve => pendientes.push(resolve)));
  let notificaciones = 0;
  const salir = almacen.escuchar(() => notificaciones++);
  const primera = almacen.consultar();
  assert.equal(almacen.consultar(), primera);
  await Promise.resolve();
  const segunda = almacen.consultar(true);
  await Promise.resolve();
  assert.equal(pendientes.length, 2);
  pendientes[1]({ data: [fila('nuevo')] }); await segunda;
  pendientes[0]({ data: [fila('viejo')] }); await primera;
  assert.equal(almacen.obtener().defaultPorGrupo.medio_pago, 'nuevo');
  assert.equal(almacen.obtener().cargando, false);
  assert(notificaciones > 0); salir();
});
test('un error de carga no filtra SQL y permite reintentar sin conservar datos anteriores', async () => {
  let falla = true;
  const almacen = crearAlmacenCatalogos(async () => falla ? { error: { message:'SQL private_secret' } } : { data: [fila('qr')] });
  await almacen.consultar();
  assert.equal(almacen.obtener().catalogos.length, 0);
  assert.doesNotMatch(almacen.obtener().error,/SQL|private_secret/);
  falla = false; await almacen.consultar(true);
  assert.equal(almacen.obtener().error, null);
  assert.equal(almacen.obtener().defaultPorGrupo.medio_pago, 'qr');
});
