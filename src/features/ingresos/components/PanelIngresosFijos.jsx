import { Monto } from "../../../shared/ui/Monto";
import styles from "../../../shared/ui/Registros.module.css";
import { Clock, CheckCircle, Trash2, Edit2, CreditCard } from '../../../shared/ui/Iconos';
import { calcularFechaCobroReal } from '../../../shared/lib/formatters';
export default function PanelIngresosFijos({
  automaticos = false,
  abrirEdicion,
  confirmarRecepcion,
  datosHogar,
  eliminarProgramado,
  getNombreUsuario,
  programados,
  usuarioActual,
  verificarSiFueCobradoEsteMes
}) {
  return <>
      <div className={styles.fila}>
        <Clock size={20} className={styles.icono} />
        <p className={styles.texto}>
          Acreditación por fecha · Ajuste a día hábil.
        </p>
      </div>
      {programados.length === 0 ? <div className={`glass-card ${styles.registro}`}><Clock size={40} /><p className={styles.texto}>Sin sueldos programados</p></div> : programados.map(p => {
      const cobrado = verificarSiFueCobradoEsteMes(p);
      const calculoFecha = calcularFechaCobroReal(p.dia_recurrencia, new Date().getMonth() + 1, new Date().getFullYear(), p.solo_dias_habiles ?? true, p.ajuste_dia_habil || 'anterior');
      return <div key={p.id} className={`glass-card ${styles.registro}`}>
              <div className={styles.barra}>
                <div>
                  <div className={styles.fila}>
                    <h4 className={styles.titulo}>{p.descripcion}</h4>
                    <span className={styles.estado}>
                      {p.categoria || "Sueldo"}
                    </span>
                  </div>
                  <p className={styles.texto}>
                    Día {p.dia_recurrencia} · Caja {p.caja || 'asignada'}
                    {calculoFecha.esAjustado && <span>
                        (Cobro hábil: {new Date(calculoFecha.fechaStr + "T00:00:00").toLocaleDateString("es-PY", {
                  weekday: 'short',
                  day: 'numeric',
                  month: 'short'
                })})
                      </span>}
                    {!calculoFecha.esAjustado && ` • ${getNombreUsuario(p.usuario_id)}`}
                  </p>
                  {p.monto_descuento > 0 && <p className={styles.fila}>
                      <CreditCard size={11} /> Débito Automático: -{<Monto valor={p.monto_descuento} moneda={p.moneda} />} ({p.concepto_descuento || 'Pago / Descuento'})
                    </p>}
                </div>
                <div className={styles.fila}>
                  {(p.usuario_id === usuarioActual?.id || datosHogar?.rol === 'superadmin' || datosHogar?.rol === 'admin_hogar') && <>
                      <button aria-label={`Editar ${p.descripcion}`} onClick={() => abrirEdicion(p)} disabled={cobrado} className={styles.accion}><Edit2 size={16} /></button>
                      <button aria-label={`Eliminar ${p.descripcion}`} onClick={() => eliminarProgramado(p.id)} className={styles.accion}><Trash2 size={16} /></button>
                    </>}
                </div>
              </div>
              <div className={styles.barra}>
                <div>
                  <div className={styles.importe}>{<Monto valor={p.monto} moneda={p.moneda} />}</div>
                  {p.monto_descuento > 0 && <div>
                      Monto libre estimado: {<Monto valor={p.monto - p.monto_descuento} moneda={p.moneda} />}
                    </div>}
                </div>
                {cobrado ? <div className={styles.estadoDeuda}>
                    <CheckCircle size={14} /> COBRADO
                  </div> : automaticos ? <span className={styles.estado}>Programado</span> : <button type="button" onClick={() => confirmarRecepcion(p)} className={`${styles.accion} ${styles.accionPrimaria}`}>
                    <CheckCircle size={14} /> COBRAR
                  </button>}
              </div>
            </div>;
    })}
    </>;
}
