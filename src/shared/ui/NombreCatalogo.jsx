import { useCatalogos } from '../hooks/useCatalogos';

/** La etiqueta siempre viene del catálogo; nunca expone códigos internos como texto de interfaz. */
export function NombreCatalogo({ grupo, codigo, vacio = 'No disponible' }) {
  const { opcionesPorGrupo, cargando } = useCatalogos();
  return opcionesPorGrupo[grupo]?.find(op => op.value === codigo)?.label || (cargando ? 'Cargando…' : vacio);
}
