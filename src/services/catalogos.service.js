import { supabase, obtenerClaveContextoCliente, escucharContextoCliente } from './supabaseClient';

export function listarCatalogosSistema(grupo) {
  let consulta = supabase.from('catalogos_sistema').select('id,grupo,codigo,nombre,es_default,orden,activo').eq('activo', true);
  if (grupo) consulta = consulta.eq('grupo', grupo);
  return consulta.order('grupo').order('orden').order('nombre');
}
export const obtenerClaveContextoCatalogos = obtenerClaveContextoCliente;
export const escucharContextoCatalogos = escucharContextoCliente;
