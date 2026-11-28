import test from 'node:test';
import assert from 'node:assert/strict';
import {normalizarMovimientoCaja} from './cajas.js';
import {calcularAjusteMovimiento} from '../../features/organizacion/lib/auditoria.js';
test('USD se registra en PYG y afecta la unidad real de la caja destino sin doble conversión',()=>{
 const cajas=[{id:'usd',moneda:'USD',tasa_base:7500}];
 const m=normalizarMovimientoCaja({caja:'usd',tipo:'Ingreso',moneda:'USD',monto:100,tasa_cambio:7500},cajas);
 assert.equal(m.monto,750000);assert.equal(m.importeCuenta,100);
 assert.equal(normalizarMovimientoCaja(m,cajas),m);
 const ajuste=calcularAjusteMovimiento(m,900000,'Factura final','Fernando');
 assert.deepEqual(ajuste.deltas,[{caja:'usd',monto:20}]);
 assert.equal(calcularAjusteMovimiento(ajuste.registro,null,'Duplicado','Fernando',true).deltas[0].monto,-120);
});
test('una cotización ausente no inventa paridad para una caja extranjera',()=>{
 assert.throws(()=>normalizarMovimientoCaja({caja:'usd',monto:100,moneda:'PYG'},[{id:'usd',moneda:'USD'}]));
});
