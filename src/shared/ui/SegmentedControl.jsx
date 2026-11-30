import styles from './Controles.module.css';
import { transicionar } from '../lib/transiciones';
import { cn } from '../lib/cn';
export function SegmentedControl({opciones,valor,onChange,etiqueta,className,estirar=false}) {return <div role="tablist" aria-label={etiqueta} className={cn(styles.pestanas,className)}>{opciones.map(op=><button key={op.valor} type="button" role="tab" aria-selected={op.valor===valor} onClick={e=>transicionar(()=>onChange(op.valor),{inmediato:e.detail===0})} className={cn(styles.pestana,estirar && styles.estirar)}>{op.etiqueta}</button>)}</div>;}
