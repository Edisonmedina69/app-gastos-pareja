import { Monto } from "../../../shared/ui/Monto";
import styles from "../../../shared/ui/Registros.module.css";
import { TrendingUp } from '../../../shared/ui/Iconos';
export default function PanelHistorialSalarial({
  historialSalarios
}) {
  return <>
       <h3 className={styles.titulo}>Línea del Tiempo Salarial</h3>
      {historialSalarios.length === 0 ? <div className={`glass-card ${styles.registro}`}><TrendingUp size={40} /><p className={styles.texto}>Sin ajustes previos</p></div> : historialSalarios.map(h => <div key={h.id} className={`glass-card ${styles.registro}`}>
            <div>
              <div>{h.motivo}</div>
              <div>{new Date(h.created_at).toLocaleDateString()}</div>
            </div>
            <div>
              <div>{<Monto valor={h.monto_anterior} moneda={h.moneda} />}</div>
              <div>→ {<Monto valor={h.monto_nuevo} moneda={h.moneda} />}</div>
            </div>
            <div><TrendingUp size={64} /></div>
          </div>)}
    </>;
}
