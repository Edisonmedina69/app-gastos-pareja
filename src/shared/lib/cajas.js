/** Prefiere la caja asignada al actor; conserva un fallback explícito a principal. */
export function obtenerCajaUsuario(cajas = [], usuario) {
  const id = typeof usuario === 'string' ? usuario : usuario?.id;
  const nombre = typeof usuario === 'string' ? usuario : usuario?.nombre;
  return cajas.find(c => c.responsable_id === id || c.usuario_id === id || c.responsable === id || c.responsable === nombre)?.id || cajas.find(c => c.principal || c.es_principal)?.id || cajas[0]?.id || '';
}

/** El libro de la organización usa PYG; cada caja conserva su unidad de cuenta. */
export function normalizarMovimientoCaja(movimiento,cajas) {
 if(movimiento.normalizado)return movimiento;
 const moneda=movimiento.moneda||'PYG';
 const tasa=moneda==='PYG'?1:Number(movimiento.tasa_cambio||movimiento.tasa);
 const caja=cajas.find(c=>c.id===movimiento.caja);
 const tasaCaja=(caja?.moneda||'PYG')==='PYG'?1:Number(caja?.tasa_base);
 if(!(tasa>0)||!(tasaCaja>0))throw new Error('Confirmá la cotización de la moneda y de la caja.');
 const base=Number(movimiento.monto)*tasa;
 const importeCuenta=Math.round(base/tasaCaja*100)/100;
 return {...movimiento,monto:Math.round(base),moneda:'PYG',monedaOriginal:moneda,montoOriginal:Number(movimiento.monto),tasa,importeCuenta,normalizado:true};
}
