import test from 'node:test';
import assert from 'node:assert/strict';
import { reducirEstadoOptimista } from './optimismo.js';
test('rebasar una confirmación no duplica un movimiento ni vuelve a descontar el saldo',()=>{
 const original={valor:{saldo:100,filas:[]},aplicadas:new Set()};
 const accion={id:'gasto',cambio:s=>({saldo:s.saldo-10,filas:[...s.filas,'gasto']})};
 const pendiente=reducirEstadoOptimista(original,accion);
 assert.equal(reducirEstadoOptimista(pendiente,accion),pendiente);
 assert.deepEqual(original.valor,{saldo:100,filas:[]});
 assert.deepEqual(pendiente.valor,{saldo:90,filas:['gasto']});
});
