import { clsx } from 'clsx';

/**
 * @template {Record<string, Record<string, string>>} V
 * @param {{base?: string, variants?: V, defaultVariants?: {[K in keyof V]?: keyof V[K]}}} configuracion
 * @returns {(opciones?: {[K in keyof V]?: keyof V[K]} & {className?: string}) => string}
 */
export function receta({ base = '', variants = {}, defaultVariants = {} }) {
  return (opciones = {}) => clsx(base, ...Object.entries(variants).map(([nombre, valores]) => valores[String(opciones[nombre] ?? defaultVariants[nombre])]), opciones.className);
}

