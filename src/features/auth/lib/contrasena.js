/** Reglas puras del acceso: usuario, contraseña nueva y enlace de recuperación. */

export const DOMINIO_INTERNO = '@nandefinanza.com';
export const LARGO_MINIMO = 8;
// bcrypt (Supabase Auth) solo usa los primeros 72 bytes.
export const LARGO_MAXIMO = 72;

/** "edison" → correo del superadmin; usuario sin arroba → correo interno; correo → en minúsculas. */
export function normalizarUsuario(entrada) {
  const valor = String(entrada || '').trim().toLowerCase();
  if (valor.includes('@')) return valor;
  if (['edison', 'edisonmedina', 'edisonmedina415'].includes(valor)) return 'edisonmedina415@gmail.com';
  return `${valor}${DOMINIO_INTERNO}`;
}

/** Los usuarios internos no tienen casilla: no pueden recibir el correo de recuperación. */
export const tieneCorreoReal = email => Boolean(email) && !String(email).toLowerCase().endsWith(DOMINIO_INTERNO);

/** Campo al que corresponde un problema de validarNuevaContrasena (para marcar solo ese campo). */
export const campoDelProblema = problema => (/no coinciden/.test(problema) ? 'confirmacion' : 'nueva');

/** Devuelve el problema de la contraseña nueva o '' si es válida. */
export function validarNuevaContrasena(nueva, confirmacion, actual = null) {
  const texto = String(nueva || '');
  if (texto.trim().length === 0) return 'Escribí la contraseña nueva.';
  if (texto.length < LARGO_MINIMO) return `Usá al menos ${LARGO_MINIMO} caracteres.`;
  if (new TextEncoder().encode(texto).length > LARGO_MAXIMO) return `Usá como máximo ${LARGO_MAXIMO} caracteres.`;
  if (!/[A-Za-zÁÉÍÓÚáéíóúÑñ]/.test(texto) || !/\d/.test(texto)) return 'Combiná letras y números.';
  if (actual !== null && texto === actual) return 'La contraseña nueva tiene que ser distinta de la actual.';
  if (texto !== confirmacion) return 'Las contraseñas no coinciden.';
  return '';
}

/**
 * Lee el resultado del enlace del correo en la URL (Supabase lo deja en el fragmento o en la query).
 * - { recuperacion: true } si es un enlace válido de recuperación.
 * - { error } si el enlace venció o ya se usó.
 */
export function leerEnlaceRecuperacion(hash = '', search = '') {
  const fragmento = new URLSearchParams(String(hash).replace(/^#/, ''));
  const consulta = new URLSearchParams(String(search).replace(/^\?/, ''));
  const valor = clave => fragmento.get(clave) || consulta.get(clave);
  const error = valor('error_description') || valor('error');
  if (error) {
    const vencido = /expired|invalid|otp/i.test(`${valor('error_code') || ''} ${error}`);
    return { recuperacion: false, error: vencido ? 'El enlace venció o ya se usó. Pedí uno nuevo.' : 'No se pudo validar el enlace. Pedí uno nuevo.' };
  }
  return { recuperacion: valor('type') === 'recovery' || Boolean(consulta.get('code')), error: '' };
}

/** Traduce los errores de Supabase Auth sobre contraseñas y correos a un mensaje claro. */
export function mensajeErrorAcceso(error, alternativo) {
  const codigo = String(error?.code || '');
  const texto = String(error?.message || '');
  if (codigo === 'same_password' || /different from the old/i.test(texto)) return 'La contraseña nueva tiene que ser distinta de la actual.';
  if (codigo === 'weak_password' || /weak|at least/i.test(texto)) return 'La contraseña es muy fácil de adivinar. Probá con una más larga.';
  if (codigo.includes('rate_limit') || error?.status === 429 || /rate limit|seconds/i.test(texto)) return 'Ya enviamos un pedido hace poco. Esperá unos minutos e intentá de nuevo.';
  if (codigo === 'reauthentication_needed' || /reauthenticat/i.test(texto)) return 'Por seguridad, cerrá sesión, volvé a entrar e intentá de nuevo.';
  if (/fetch|network|offline/i.test(texto)) return 'Revisá tu conexión e intentá de nuevo.';
  return alternativo;
}
