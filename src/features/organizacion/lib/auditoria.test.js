import test from 'node:test';
import assert from 'node:assert/strict';
import { calcularAjusteMovimiento } from './auditoria.js';
import { obtenerCajaUsuario } from '../../../shared/lib/cajas.js';
test('un ajuste y su anulación restauran ambos saldos sin borrar historia', () => {
 const original = { monto: 100, caja: 'a', tipo: 'Transferencia', cuentaDestinoId: 'b', importeDestino: 750000 };
 const ajuste = calcularAjusteMovimiento(original, 120, 'Diferencia de factura', 'Fernando');
 assert.deepEqual(ajuste.deltas,[{caja:'a',monto:-20},{caja:'b',monto:150000}]);
 const anulado = calcularAjusteMovimiento(ajuste.registro, null, 'Duplicado', 'Edison', true);
 assert.deepEqual(anulado.deltas,[{caja:'a',monto:120},{caja:'b',monto:-900000}]);
 assert.equal(anulado.registro.auditoria.length,2);
 assert.equal(original.auditoria,undefined);
 assert.throws(() => calcularAjusteMovimiento(anulado.registro,1,'Otra vez','a'));
 assert.throws(() => calcularAjusteMovimiento(original,1,'','a'));
});
test('la caja asignada tiene prioridad y la principal resuelve usuarios sin caja',()=> {
 const cajas=[{id:'p',principal:true,responsable:'Fernando'},{id:'e',responsable:'Edison'}];
 assert.equal(obtenerCajaUsuario(cajas,'Edison'),'e');
 assert.equal(obtenerCajaUsuario(cajas,{id:'Cristian'}),'p');
});
