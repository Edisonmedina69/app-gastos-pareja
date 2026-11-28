import { useEffect, useState, useSyncExternalStore } from 'react';
import { listarCatalogosSistema, obtenerClaveContextoCatalogos, escucharContextoCatalogos } from '../../services/catalogos.service';
import { crearAlmacenCatalogos } from '../lib/cacheCatalogos';

let contextoActual;
let almacenActual;
function almacenPara(clave) {
  if (clave !== contextoActual || !almacenActual) {
    contextoActual = clave;
    almacenActual = crearAlmacenCatalogos(listarCatalogosSistema);
  }
  return almacenActual;
}

export function useCatalogos() {
  const claveContexto = useSyncExternalStore(escucharContextoCatalogos, obtenerClaveContextoCatalogos, obtenerClaveContextoCatalogos);
  const almacen = almacenPara(claveContexto);
  const estado = useSyncExternalStore(almacen.escuchar, almacen.obtener, almacen.obtener);
  useEffect(() => { almacen.consultar(); }, [almacen]);
  return { ...estado, claveContexto, refrescar: () => almacen.consultar(true) };
}

/** Los registros existentes conservan su código; las altas siguen el default hasta que el usuario elige. */
export function useValorCatalogo(grupo, inicial) {
  const { defaultPorGrupo } = useCatalogos();
  const [elegido, setElegido] = useState(inicial);
  return [elegido ?? defaultPorGrupo[grupo] ?? '', setElegido];
}
