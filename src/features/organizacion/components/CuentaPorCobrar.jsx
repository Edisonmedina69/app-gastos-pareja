import { Monto } from '../../../shared/ui/Monto';
import { ArrowRight } from '../../../shared/ui/Iconos';
import { Button } from '../../../shared/ui';
import { Avatar, Estado } from './FinanzasUI';
import { fecha } from '../lib/presentacion';
import styles from './organizacion.module.css';

export default function CuentaPorCobrar({ cuenta: c, soloLectura, onCobrar, onCancelarPlan, onEditarCuenta, onEliminarCuenta }) {
  return <article className={styles.fila}>
    <Avatar nombre={c.iniciales || c.nombre} className={styles.avatarGrande} />
    <div className={styles.concepto}>
      <h3 className={styles.nombre}>{c.nombre}</h3>
      <p className={styles.meta}>{c.concepto}</p>
      <p className={`${styles.meta} ${c.estado === 'Vencido' ? styles.advertencia : styles.silenciado}`}>Vence {fecha(c.vencimiento)}{c.totalCuotas ? ` · Cuota ${c.numeroCuota} de ${c.totalCuotas}` : ''}</p>
      {(c.tipoPlan === 'mensual' || c.frecuencia === 'mensual') && <p className={styles.meta}>{c.planActivo !== false ? 'Mensualidad activa' : 'Mensualidad cancelada · pendiente cobrable'}</p>}
    </div>
    <div className={styles.derecha}>
      <p className={styles.importe}><Monto valor={c.monto} moneda={c.moneda} /></p>
      <Estado tono={c.estado === 'Cobrado' ? 'success' : c.estado === 'Vencido' ? 'warning' : 'neutral'}>{c.estado}</Estado>
    </div>
    {!soloLectura && <Button variante={c.estado === 'Cobrado' ? 'ghost' : 'secondary'} disabled={c.estado === 'Cobrado'} onClick={() => onCobrar(c)}>Cobrar <ArrowRight size={15} /></Button>}
    {!soloLectura && c.estado !== 'Cobrado' && <div className={styles.acciones}>
      {c.tipoPlan === 'mensual' && c.planActivo && <Button variante="secondary" onClick={() => onCancelarPlan?.(c)}>Cancelar mensualidad</Button>}
      <Button variante="ghost" onClick={() => onEditarCuenta?.(c)}>{c.tipoPlan === 'cuotas' ? 'Editar cuota' : 'Editar'}</Button>
      <Button variante="ghost" onClick={() => onEliminarCuenta?.(c)}>Eliminar</Button>
    </div>}
  </article>;
}
