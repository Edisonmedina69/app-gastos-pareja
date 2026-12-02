/** Conserva las cuentas originales: se cobran como clientes, nunca como sueldos automáticos. */
export function mensualidadesPorCobrar(clientes = []) {
  return clientes.filter(c =>
    (c.tipoPlan === 'mensual' || (!c.tipoPlan && c.frecuencia === 'mensual'))
    && c.planActivo !== false && c.estado !== 'Cobrado');
}
