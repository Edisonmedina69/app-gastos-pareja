const ordenarNombre = new Intl.Collator('es', { sensitivity: 'base', numeric: true });

/** Acepta datos externos sin mutar sus filas ni inventar opciones ante una respuesta vacía. */
export function normalizarCatalogos(items) {
  if (!Array.isArray(items)) return [];
  const filas = items.filter(i => i && typeof i === 'object').map(i => ({
    id: typeof i.id === 'string' ? i.id : null,
    grupo: typeof i.grupo === 'string' ? i.grupo.trim() : '',
    codigo: typeof i.codigo === 'string' ? i.codigo.trim() : '',
    nombre: typeof i.nombre === 'string' ? i.nombre.trim() : '',
    activo: i.activo === true, es_default: i.es_default === true,
    orden: i.orden != null && String(i.orden).trim() && Number.isFinite(Number(i.orden)) ? Number(i.orden) : 10,
  })).filter(i => i.grupo && i.codigo && i.nombre);
  filas.sort((a,b) => ordenarNombre.compare(a.grupo,b.grupo) || a.orden-b.orden || ordenarNombre.compare(a.nombre,b.nombre) || a.codigo.localeCompare(b.codigo));
  const vistos = new Set();
  return filas.filter(i => { const clave = JSON.stringify([i.grupo,i.codigo]); if (vistos.has(clave)) return false; vistos.add(clave); return true; });
}
export function obtenerOpcionesCatalogo(items, grupo) {
  return normalizarCatalogos(items).filter(i => i.grupo === grupo && i.activo).map(i => ({ value: i.codigo, label: i.nombre, esDefault: i.es_default }));
}
export function obtenerDefaultCatalogo(items, grupo) {
  const opciones = obtenerOpcionesCatalogo(items, grupo);
  return (opciones.find(i => i.esDefault) || opciones[0])?.value || '';
}
export function agruparCatalogos(items) {
  const catalogos = normalizarCatalogos(items);
  const grupos = [...new Set(catalogos.map(i => i.grupo))];
  return {
    catalogos,
    opcionesPorGrupo: Object.fromEntries(grupos.map(g => [g, obtenerOpcionesCatalogo(catalogos,g)])),
    defaultPorGrupo: Object.fromEntries(grupos.map(g => [g, obtenerDefaultCatalogo(catalogos,g)])),
  };
}
