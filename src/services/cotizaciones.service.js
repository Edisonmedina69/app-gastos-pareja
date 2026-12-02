const cacheCotizaciones = {};
const CACHE_TTL_MS = 60 * 60 * 1000; // 1 hora
const CACHE_MAXICAMBIOS_MS = 2 * 60 * 1000;

export async function obtenerCotizacion(desde, hacia = "PYG") {
  if (!desde || desde === hacia) return 1;
  const clave = `${desde}_${hacia}`;
  const ahora = Date.now();

  // 1. Verificar caché en memoria
  if (cacheCotizaciones[clave] && (ahora - cacheCotizaciones[clave].timestamp < CACHE_TTL_MS)) {
    return cacheCotizaciones[clave].tasa;
  }

  // 2. Verificar localStorage
  try {
    const guardado = localStorage.getItem(`tasa_${clave}`);
    if (guardado) {
      const parsed = JSON.parse(guardado);
      if (Number.isFinite(parsed.tasa) && parsed.tasa > 0 && ahora - parsed.timestamp < CACHE_TTL_MS) {
        cacheCotizaciones[clave] = parsed;
        return parsed.tasa;
      }
    }
  } catch { /* localStorage no disponible: se ignora */ }

  // 3. Consultar API externa si venció o no existe
  try {
    const response = await fetch(`https://open.er-api.com/v6/latest/${desde}`, { signal: AbortSignal.timeout(10000) });
    if (!response.ok) return cacheCotizaciones[clave]?.tasa || null;
    const data = await response.json();
    
    if (Number.isFinite(data?.rates?.[hacia]) && data.rates[hacia] > 0) {
      const tasa = data.rates[hacia];
      const item = { tasa, timestamp: ahora };
      cacheCotizaciones[clave] = item;
      try {
        localStorage.setItem(`tasa_${clave}`, JSON.stringify(item));
      } catch { /* localStorage no disponible: se ignora */ }
      return tasa;
    }
    return cacheCotizaciones[clave]?.tasa || null;
  } catch {
    return cacheCotizaciones[clave]?.tasa || null;
  }
}

// Cotización de MaxiCambios publicada por dolar.melizeche.com (un único valor, sin sucursal).
// `actualizada` es la hora informada por la fuente, en hora de Paraguay ("AAAA-MM-DD HH:MM:SS").
const URL_DOLARPY = 'https://dolar.melizeche.com/api/1.0/';

export async function obtenerCotizacionMaxicambios() {
  const clave = 'maxicambios';
  const ahora = Date.now();
  if (cacheCotizaciones[clave] && ahora - cacheCotizaciones[clave].timestamp < CACHE_MAXICAMBIOS_MS) {
    return cacheCotizaciones[clave].dato;
  }
  try {
    const res = await fetch(URL_DOLARPY, { cache: 'no-store', signal: AbortSignal.timeout(8000) });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    const data = await res.json();
    const venta = Number(data?.dolarpy?.maxicambios?.venta);
    const compra = Number(data?.dolarpy?.maxicambios?.compra);
    const actualizada = typeof data?.updated === 'string' && /^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$/.test(data.updated) ? data.updated : null;
    if (!(venta > 1) || !actualizada) throw new Error('Respuesta incompleta');
    const dato = { proveedor: 'MaxiCambios', venta, compra: compra > 0 ? compra : null, actualizada };
    cacheCotizaciones[clave] = { dato, timestamp: ahora };
    return dato;
  } catch {
    // Sin dato fresco no se reutiliza uno viejo: el usuario ingresa la tasa acordada.
    return null;
  }
}
