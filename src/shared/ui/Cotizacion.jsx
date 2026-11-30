import styles from "./Cotizacion.module.css";
import { useState } from 'react';
import { useCotizacion } from '../hooks/useCotizacion';
import { Input } from './Field';
import { Button } from './Button';
export function Cotizacion({
  moneda,
  value,
  onChange
}) {
  const {
    tasa,
    cargando
  } = useCotizacion(moneda);
  const [editar, setEditar] = useState(false);
  if (moneda === 'PYG') return null;
  return <div className={styles.cotizacion}><span>{cargando ? 'Consultando cotización…' : tasa ? `1 ${moneda} = ${Number(tasa).toLocaleString('es-PY')} PYG` : 'Sin cotización · Indicá la tasa pactada'}</span>{onChange && <><Button variante="ghost" tamano="sm" onClick={() => setEditar(!editar)}>Ajustar tasa</Button>{(editar || !tasa) && <Input aria-label="Tasa pactada en PYG" name="tasa" inputMode="decimal" type="number" min="1.01" step="any" className={styles.tasa} value={value ?? tasa ?? ''} onChange={e => onChange(e.target.value)} required />}</>}</div>;
}
