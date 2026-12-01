/** Distribuye el total en cuotas iguales y deja cualquier diferencia en la última. */
export function calcularCuotas(total, cantidad, moneda = 'PYG') {
  const decimales = moneda === 'PYG' ? 0 : 2;
  const factor = 10 ** decimales;
  const unidades = Math.round(Number(total) * factor);
  const n = Math.trunc(Number(cantidad));
  if (!Number.isFinite(unidades) || unidades <= 0 || n < 1 || n > 120) return [];
  const base = Math.floor(unidades / n);
  const cuotas = Array(n).fill(base);
  cuotas[n - 1] += unidades - base * n;
  return cuotas.map(x => x / factor);
}

/** Repite el día elegido; en meses cortos usa su último día, sin desplazar meses siguientes. */
export function fechasCuotas(fechaInicial, cantidad) {
  const [anio, mes, dia] = String(fechaInicial || '').split('-').map(Number);
  const n = Math.trunc(Number(cantidad));
  if (!anio || !mes || !dia || n < 1 || n > 120) return [];
  return Array.from({ length: n }, (_, i) => {
    const fechaMes = new Date(Date.UTC(anio, mes - 1 + i, 1));
    const ultimoDia = new Date(Date.UTC(fechaMes.getUTCFullYear(), fechaMes.getUTCMonth() + 1, 0)).getUTCDate();
    const diaAjustado = Math.min(dia, ultimoDia);
    return `${fechaMes.getUTCFullYear()}-${String(fechaMes.getUTCMonth() + 1).padStart(2, '0')}-${String(diaAjustado).padStart(2, '0')}`;
  });
}
