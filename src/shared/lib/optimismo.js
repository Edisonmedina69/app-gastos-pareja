/** Una confirmación puede rebasar parches aún en vuelo; cada acción se aplica una vez. */
export function reducirEstadoOptimista(anterior,accion) {
 if(anterior.aplicadas.has(accion.id))return anterior;
 return {valor:typeof accion.cambio==='function'?accion.cambio(anterior.valor):accion.cambio,aplicadas:new Set([...anterior.aplicadas,accion.id])};
}
