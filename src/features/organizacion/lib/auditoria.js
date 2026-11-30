/** Deltas exactos sobre los importes originales, incluida la contrapartida de transferencias. */
export function calcularAjusteMovimiento(movimiento, nuevoMonto, motivo, actor, anular = false) {
  if (!motivo?.trim()) throw new Error('Indicá el motivo.');
  if (movimiento.anulado || movimiento.reversa_de) throw new Error('Este registro ya fue anulado.');
  const anterior = Number(movimiento.monto);
  const nuevo = anular ? 0 : Number(nuevoMonto);
  if (!Number.isFinite(nuevo) || nuevo < 0 || (!anular && nuevo === 0)) throw new Error('Ingresá un monto válido.');
  const factor = movimiento.tipo === 'Ingreso' ? 1 : -1;
  const importeCuentaAnterior=Number(movimiento.importeCuenta ?? anterior);
  const importeCuentaNuevo=Math.round(importeCuentaAnterior*nuevo/anterior*100)/100;
  const deltas = [{ caja: movimiento.caja, monto: (importeCuentaNuevo - importeCuentaAnterior) * factor }];
  const destinoNuevo = movimiento.cuentaDestinoId ? Math.round(Number(movimiento.importeDestino) * nuevo / anterior * 100) / 100 : undefined;
  if (movimiento.cuentaDestinoId) deltas.push({ caja: movimiento.cuentaDestinoId, monto: destinoNuevo - Number(movimiento.importeDestino) });
  const cambio = { actor, motivo: motivo.trim(), fecha: new Date().toISOString(), montoAnterior: anterior, montoNuevo: nuevo, accion: anular ? 'Anulado' : 'Ajustado' };
  return { deltas, registro: { ...movimiento, monto: anular ? anterior : nuevo, importeCuenta:anular?importeCuentaAnterior:importeCuentaNuevo, importeDestino: anular ? movimiento.importeDestino : destinoNuevo, anulado: anular, ajustado: !anular, auditoria: [...(movimiento.auditoria || []), cambio] } };
}
