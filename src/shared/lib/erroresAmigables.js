/** Nunca devuelve mensajes crudos, detalles de red ni datos de la base. */
export function formatearErrorAmigable(error) {
  const codigo = String(error?.code || error?.status || '');
  const mensaje = typeof error === 'string' ? error : String(error?.message || '');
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
