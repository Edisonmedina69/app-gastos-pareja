import styles from "../../../shared/ui/Registros.module.css";
import { CheckCircle, Calendar, Trash2, Hash, Edit2 } from '../../../shared/ui/Iconos';
import { formatearNumero } from '../../../shared/lib/formatters';

/** Pestaña "Fijos": servicios y compras recurrentes del mes. */
export default function ListaGastosFijos({
  deudasFijas,
  verificarSiFuePagadoEsteMes,
  preCargarPlantillas,
  abrirNuevoFijo,
  abrirEdicionFijo,
  abrirEdicionMedioPago,
  abrirPagoFijo,
  onVerComprobante,
  eliminarGastoFijo,
  soloLectura = false
}) {
  return deudasFijas.length === 0 ? <div className={`glass-card ${styles.registro}`}>
        <Calendar size={40} />
        <p className={styles.texto}>Sin gastos fijos programados</p>
        <p className={styles.texto}>
          Registrá tus servicios indispensables (agua, luz, internet) para tenerlos siempre a mano y simplificar tu control mensual.
        </p>
        {!soloLectura && <div className={styles.fila}>
          <button onClick={preCargarPlantillas} className={styles.accion}>
            Pre-cargar Plantilla de Supervivencia
          </button>
          <button onClick={() => {
        abrirNuevoFijo();
      }} className={styles.accion}>
            Agregar Gasto Fijo Manual
          </button>
        </div>}
      </div> : <div className={styles.grupo}>
        <div className={styles.barra}>
          <span>
            Servicios y Compras Recurrentes ({deudasFijas.length})
          </span>
          {!soloLectura && <button onClick={preCargarPlantillas} className={styles.accion}>
            + Recargar Plantilla Básica
          </button>}
        </div>

        {deudasFijas.map(f => {
      const pagado = verificarSiFuePagadoEsteMes(f);
      return <div key={f.id} className={`glass-card ${styles.registro}`}>
              <div className={styles.barra}>
                <div>
                  <div className={styles.fila}>
                    <h4 className={styles.titulo}>{f.concepto}</h4>
                    {pagado && <span className={styles.estado}>
                        DÉBITO REGISTRADO ESTE MES
                      </span>}
                  </div>
                  <p className={styles.texto}>
                    {f.debito_automatico ? 'Débito bancario · Confirmar en la app' : f.categoria} · Vence el {f.dia_recurrencia} de cada mes · {f.para_quien === 'Ambos' ? 'Familia' : `Para: ${f.para_quien}`}
                  </p>
                  {f.debito_automatico && !pagado && <p className={styles.estadoDeuda} data-tono={f.debitoVencido ? 'danger' : 'warning'} role="status">
                    {f.debitoVencido ? 'VENCIDO · FALTA CONFIRMAR EL DÉBITO CON EL BANCO' : 'PENDIENTE DE CONFIRMAR EL DÉBITO CON EL BANCO'}
                  </p>}
                  {f.cotizacionDebito && <p className={styles.texto}>Último débito: {formatearNumero(f.cotizacionDebito.importe, f.cotizacionDebito.moneda)} · 1 {f.cotizacionDebito.moneda} = {Number(f.cotizacionDebito.tasa).toLocaleString('es-PY')} PYG{f.cotizacionDebito.actualizada ? ` · Cotización ${f.cotizacionDebito.actualizada}` : ''} · {f.cotizacionDebito.fecha}</p>}
                  {f.comprobanteUrl && onVerComprobante && <button type="button" onClick={() => onVerComprobante(f)} className={styles.fila}>Ver comprobante</button>}
                  {f.medio_pago === 'transferencia' ? <button type="button" onClick={() => abrirEdicionMedioPago(f, 'gasto_fijo')} disabled={soloLectura} className={styles.fila}>
                      {f.tipo_cuenta === 'alias' && f.alias_cuenta && <><Hash size={10} /> Alias: {f.alias_cuenta} <Edit2 size={9} className={styles.icono} /></>}
                      {f.tipo_cuenta === 'nro_cuenta' && f.nro_cuenta && <><Hash size={10} /> Cta: {f.nro_cuenta} {f.nombre_titular ? `• ${f.nombre_titular}` : ''} <Edit2 size={9} className={styles.icono} /></>}
                      {!f.alias_cuenta && !f.nro_cuenta && <>Transferencia <Edit2 size={9} className={styles.icono} /></>}
                    </button> : f.medio_pago === 'efectivo' ? <button type="button" onClick={() => abrirEdicionMedioPago(f, 'gasto_fijo')} disabled={soloLectura} className={styles.fila}>
                       Pago en efectivo <Edit2 size={9} className={styles.icono} />
                    </button> : <button type="button" onClick={() => abrirEdicionMedioPago(f, 'gasto_fijo')} disabled={soloLectura} className={styles.fila}>
                       Sin medio de pago <Edit2 size={9} />
                    </button>}
                </div>
                {!soloLectura && <div className={styles.fila}>
                  <button aria-label={`Editar ${f.concepto}`} onClick={() => abrirEdicionFijo(f)} disabled={pagado} className={styles.accion}>
                    <Edit2 size={15} />
                  </button>
                  <button aria-label={`Eliminar ${f.concepto}`} onClick={() => eliminarGastoFijo(f.id, f.concepto)} className={styles.accion}>
                    <Trash2 size={15} />
                  </button>
                </div>}
              </div>

              <div className={styles.barra}>
                <div className={styles.importe}>
                  {f.monto > 0 ? formatearNumero(f.monto, f.moneda) : 'Monto Variable '}
                  {f.monto > 0 && f.moneda && f.moneda !== 'PYG' && <span className={styles.texto}> ≈ {f.montoPYG != null ? `${formatearNumero(f.montoPYG)}${f.cotizacionReferencia ? ` · ${f.cotizacionReferencia.fuente} 1 ${f.moneda} = ${Number(f.cotizacionReferencia.tasa).toLocaleString('es-PY')} Gs.` : ''}` : 'sin cotización'}</span>}
                </div>

                {soloLectura ? null : !pagado ? <button type="button" onClick={() => abrirPagoFijo(f)} className={`${styles.accion} ${styles.accionPrimaria}`}>
                    <CheckCircle size={14} /> {f.debito_automatico ? 'CONFIRMAR DÉBITO' : 'PAGAR / REGISTRAR'}
                  </button> : <div className={styles.estadoDeuda}>
                    <CheckCircle size={12} /> ABONADO EN EL MES
                  </div>}
              </div>
            </div>;
    })}
      </div>;
}
