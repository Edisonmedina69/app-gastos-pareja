import styles from "./SelectorCatalogo.module.css";
import { useEffect, useRef, useState } from 'react';
import { useCatalogos } from '../hooks/useCatalogos';
import { Select } from './Field';
import { Button } from './Button';
import { RefreshCw } from './Iconos';

/** Valor = código estable del backend. No contiene listas ni defaults de negocio. */
export function SelectorCatalogo({
  grupo,
  value,
  onChange,
  preferirDefault = false,
  permitirTodos = false,
  etiquetaTodos = 'Todos',
  required = true,
  ...props
}) {
  const {
    opcionesPorGrupo,
    defaultPorGrupo,
    cargando,
    error,
    refrescar,
    claveContexto
  } = useCatalogos();
  const [eleccion, setEleccion] = useState(null);
  const aplicado = useRef(null);
  const opciones = opcionesPorGrupo[grupo] || [];
  const defecto = defaultPorGrupo[grupo] || '';
  useEffect(() => {
    if (!cargando && !error && preferirDefault && aplicado.current !== claveContexto) {
      aplicado.current = claveContexto;
      onChange?.({
        target: {
          value: defecto
        }
      });
    }
  }, [cargando, error, preferirDefault, claveContexto, defecto, onChange]);
  const actual = value ?? (eleccion?.clave === claveContexto ? eleccion.valor : permitirTodos ? '' : defecto);
  const existe = opciones.some(o => o.value === actual);
  const historico = value && !preferirDefault && !existe && !cargando && !error;
  return <div className={styles.campo}>
    <div className={styles.control}><Select {...props} required={required && !permitirTodos} value={existe || historico ? actual : ''} aria-busy={cargando || undefined} onChange={e => {
        if (cargando || error) return;
        setEleccion({
          clave: claveContexto,
          valor: e.target.value
        });
        onChange?.(e);
      }}>
      <option value="">{cargando ? 'Cargando opciones…' : error ? 'Opciones no disponibles' : permitirTodos ? etiquetaTodos : opciones.length ? 'Seleccionar' : 'Sin opciones disponibles'}</option>
      {historico && <option value={value} disabled>Actual · Opción no disponible</option>}
      {opciones.map(op => <option key={op.value} value={op.value}>{op.label}</option>)}
    </Select>{!error && <Button variante="ghost" aria-label="Actualizar opciones" disabled={cargando} onClick={refrescar}><RefreshCw size={15} /></Button>}</div>
    {error && <div role="alert" className={styles.error}><p>{error}</p><Button variante="ghost" onClick={refrescar}>Reintentar opciones</Button></div>}
  </div>;
}
