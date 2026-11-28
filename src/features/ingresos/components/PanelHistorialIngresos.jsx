import { Monto } from "../../../shared/ui/Monto";
import styles from "../../../shared/ui/Registros.module.css";
import { Wallet, Landmark, Trash2 } from '../../../shared/ui/Iconos';
export default function PanelHistorialIngresos({
  datosHogar,
  eliminarIngresoMensual,
  getNombreUsuario,
  ingresos,
  usuarioActual
}) {
  return <>
      <div className={styles.fila}>
        <Landmark size={20} className={styles.icono} />
        <p className={styles.texto}>
          Cobros recibidos · Mes actual.
        </p>
      </div>
      {ingresos.length === 0 ? <div className={`glass-card ${styles.registro}`}><Wallet size={40} /><p className={styles.texto}>No hay ingresos registrados</p></div> : ingresos.map(i => <div key={i.id} className={`glass-card ${styles.registro}`}>
            <div className={styles.fila}>
              <div className={styles.fila}><Landmark size={20} /></div>
              <div>
                <div>{i.concepto}</div>
                <div>
                  {getNombreUsuario(i.usuario_id)} • {i.fecha_efectiva ? new Date(i.fecha_efectiva + "T00:00:00").toLocaleDateString("es-PY") : new Date(i.fecha || i.created_at || new Date().toISOString()).toLocaleDateString("es-PY")}
                  {i.tipo_ingreso && <span>• {i.tipo_ingreso}</span>}
                </div>
              </div>
            </div>
            <div className={styles.fila}>
              <div>
                <div>+ {<Monto valor={i.monto} moneda={i.moneda} />}</div>
              </div>
              {(i.usuario_id === usuarioActual?.id || datosHogar?.rol === 'superadmin' || datosHogar?.rol === 'admin_hogar') && <button onClick={() => eliminarIngresoMensual(i.id, i.concepto)} title="Eliminar ingreso" className={styles.accion}>
                  <Trash2 size={15} />
                </button>}
            </div>
          </div>)}
    </>;
}
