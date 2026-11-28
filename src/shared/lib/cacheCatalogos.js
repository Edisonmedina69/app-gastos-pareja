import { agruparCatalogos } from './catalogos.js';
import { formatearErrorAmigable } from './erroresAmigables.js';

/** Almacén observable: deduplica consultas y descarta respuestas previas a un refresco. */
export function crearAlmacenCatalogos(cargar) {
  let estado = { ...agruparCatalogos([]), cargando: true, error: null };
  let peticion;
  let version = 0;
  let iniciado = false;
  const oyentes = new Set();
  const emitir = nuevo => { estado = nuevo; oyentes.forEach(fn => fn()); };
  function consultar(forzar = false) {
    if (!forzar && iniciado) return peticion || Promise.resolve();
    iniciado = true;
    const numero = ++version;
    emitir({ ...estado, cargando: true, error: null });
    peticion = Promise.resolve().then(() => cargar()).then(resultado => {
      if (resultado.error) throw resultado.error;
      if (numero === version) emitir({ ...agruparCatalogos(resultado.data), cargando: false, error: null });
    }).catch(error => {
      if (numero === version) emitir({ ...agruparCatalogos([]), cargando: false, error: formatearErrorAmigable(error) });
    }).finally(() => { if (numero === version) peticion = null; });
    return peticion;
  }
  return {
    obtener: () => estado,
    escuchar: fn => { oyentes.add(fn); return () => oyentes.delete(fn); },
    consultar,
  };
}
