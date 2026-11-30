import { startTransition, useCallback, useOptimistic, useState } from 'react';
import { reducirEstadoOptimista } from '../lib/optimismo';

/** Estado transaccional de UI: el servidor confirma; un rechazo retira el parche. */
export function useEstadoOptimista(inicial) {
 const [confirmado,confirmar]=useState(()=>({valor:typeof inicial==='function'?inicial():inicial,aplicadas:new Set()}));
 const [visible,aplicar]=useOptimistic(confirmado,reducirEstadoOptimista);
 const cambiar=useCallback((cambio,operacion)=>new Promise((resolve,reject)=>{
  const accion={id:crypto.randomUUID(),cambio};
  startTransition(async()=>{
   aplicar(accion);
   try { const resultado=await operacion?.();if(resultado?.error)throw resultado.error;confirmar(anterior=>reducirEstadoOptimista(anterior,accion));resolve(resultado); }
   catch(error){reject(error);}
  });
 }),[aplicar]);
 return [visible.valor,cambiar,confirmado.valor];
}
