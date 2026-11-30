// Códigos con los que las RPC propias explican una validación al usuario (raise ... using errcode).
const CODIGOS_VALIDACION = new Set(['22023', '23514', '23505']);
// Señales de un mensaje técnico (de Postgres, de red o interno): nunca se muestran.
const TECNICO = /[_{}<>=[\]]|\b(sql|select|insert|update|delete|violates|constraint|column|relation|function|syntax|null value|duplicate key|permission denied|invalid input|uuid|jsonb|numeric|idempotencia|token|fallback|undefined|stack)\b/i;

/**
 * Mensaje de validación propio, pulido para el usuario: oración en español, sin detalles técnicos ni
 * paréntesis internos, con mayúscula inicial y punto final. Devuelve null si no es apto para mostrar.
 */
export function mensajeValidacion(error) {
  const codigo = String(error?.code || '');
  const original = typeof error?.message === 'string' ? error.message.trim() : '';
  if (!CODIGOS_VALIDACION.has(codigo) || !original) return null;
  // Los paréntesis traen aclaraciones internas: se quitan antes de evaluar el texto.
  const limpio = original.replace(/\s*\([^)]*\)/g, '').replace(/\s+/g, ' ').trim();
  if (TECNICO.test(limpio)) return null;
  if (/inexistente/i.test(limpio)) return 'Ese registro ya no existe. Actualizá la pantalla e intentá de nuevo.';
  if (limpio.length < 8 || limpio.length > 180 || !/\s/.test(limpio) || !/^[¿¡A-ZÁÉÍÓÚÑ]/.test(limpio)) return null;
  return /[.!?]$/.test(limpio) ? limpio : `${limpio}.`;
}

/** Nunca devuelve mensajes crudos, detalles de red ni datos de la base; sí las validaciones propias, pulidas. */
export function formatearErrorAmigable(error) {
  const codigo = String(error?.code || error?.status || '');
  const mensaje = typeof error === 'string' ? error : String(error?.message || '');
  const validacion = mensajeValidacion(error);
  if (validacion) return validacion;
  if (codigo === '23505') return 'Este registro ya existe. Revisá los datos.';
  if (codigo === '23503') return 'Este registro está en uso. Revisá sus vínculos.';
  if (['42501', '403'].includes(codigo)) return 'No tenés permiso para esta acción.';
  if (['401', 'PGRST301', 'PGRST303'].includes(codigo) || /jwt expired|invalid login credentials/i.test(mensaje)) {
    return 'Revisá tu acceso e iniciá sesión de nuevo.';
  }
  if (codigo === '429') return 'Esperá un momento e intentá de nuevo.';
  if (/fetch|network|timeout|connection|offline/i.test(mensaje)) return 'Revisá tu conexión e intentá de nuevo.';
  return 'No se pudo completar. Revisá los datos e intentá de nuevo.';
}
