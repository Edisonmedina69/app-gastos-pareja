/** Fechas civiles: no convertir a UTC, que puede cambiar el día o el mes. */
export function esDelMes(fecha, hoy = new Date()) {
  const mes = `${hoy.getFullYear()}-${String(hoy.getMonth() + 1).padStart(2, '0')}`;
  return typeof fecha === 'string' && fecha.slice(0, 7) === mes;
}

/** Completa el historial con cursor estable; nunca entrega un resultado parcial tras un error. */
export async function leerHistorialCompleto(consultarPagina) {
  const filas = [];
  let cursor = null;
  for (;;) {
    const { data, error } = await consultarPagina(cursor);
    if (error) return { data: null, error };
    if (!data?.length) return { data: filas, error: null };
    filas.push(...data);
    const ultimo = data.at(-1);
    if (ultimo.id === cursor?.id) return { data: null, error: new Error('No se pudo completar el historial. Volvé a intentar.') };
    cursor = ultimo;
  }
}
