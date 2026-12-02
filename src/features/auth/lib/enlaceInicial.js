import { leerEnlaceRecuperacion } from './contrasena.js';

/**
 * Se evalúa antes que el cliente de Supabase (main.jsx lo importa primero): Supabase limpia la URL al
 * procesar el enlace del correo, así que el tipo de enlace se captura acá, una sola vez por carga.
 * Solo un enlace de recuperación habilita poner una contraseña nueva sin escribir la actual.
 */
export const enlaceInicial = typeof window === 'undefined'
  ? { recuperacion: false, error: '' }
  : leerEnlaceRecuperacion(window.location.hash, window.location.search);
