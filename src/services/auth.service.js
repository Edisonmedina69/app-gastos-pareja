import { supabase, obtenerClienteSinSesion } from "./supabaseClient";

/** Sesión actual (misma forma que `supabase.auth.getSession()`). */
export const obtenerSesion = () => supabase.auth.getSession();

/** Suscribe a cambios de sesión. Devuelve `{ data: { subscription } }`. */
export const escucharCambiosSesion = (callback) => supabase.auth.onAuthStateChange(callback);

export const iniciarSesion = (email, password) =>
  supabase.auth.signInWithPassword({ email, password });

/**
 * Envía el correo con el enlace para elegir una contraseña nueva. Supabase no revela si la cuenta
 * existe: la respuesta es la misma para cualquier correo.
 */
export const enviarRecuperacionContrasena = (email, redirectTo) =>
  supabase.auth.resetPasswordForEmail(email, { redirectTo });

/** Cambia la contraseña de la sesión actual. */
export const actualizarContrasena = password => supabase.auth.updateUser({ password });
export const verificarAltaInvitada = token => supabase.auth.verifyOtp({ token_hash: token, type: 'invite' });

/**
 * Comprueba la contraseña actual sin tocar la sesión abierta: inicia sesión en un cliente sin
 * persistencia y cierra esa sesión temporal enseguida.
 */
export async function verificarContrasenaActual(email, password) {
  const cliente = obtenerClienteSinSesion();
  const r = await cliente.auth.signInWithPassword({ email, password });
  if (!r.error) await cliente.auth.signOut({ scope: "local" });
  return { error: r.error };
}

/** Cierra las demás sesiones del usuario y conserva la de este dispositivo. */
export const cerrarOtrasSesiones = () => supabase.auth.signOut({ scope: "others" });

/** Cierra la sesión en este dispositivo. */
export const cerrarSesion = () => supabase.auth.signOut();

/** Cierra la sesión en todos los dispositivos del usuario. */
export const cerrarSesionGlobal = () => supabase.auth.signOut({ scope: "global" });

/**
 * Registra una cuenta nueva sin tocar la sesión activa (lo usa el superadmin
 * para dar de alta miembros de un hogar).
 */
export const registrarCuentaSinSesion = (email, password) =>
  obtenerClienteSinSesion().auth.signUp({ email, password });
