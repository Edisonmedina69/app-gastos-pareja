import { Monto } from "../../../shared/ui/Monto";
import styles from "../../../shared/ui/Registros.module.css";
import { NombreCatalogo } from '../../../shared/ui/NombreCatalogo';
import { motion, AnimatePresence } from 'framer-motion';
import { CheckCircle, Sparkles, Lock, Users, AlertTriangle, ChevronDown, ChevronUp, Calendar, Trash2, Hash, Edit2, Clock } from '../../../shared/ui/Iconos';
import { formatearNumero, formatearFechaCorta, obtenerFechaCierreExacta, obtenerPlanAmortizacion } from '../../../shared/lib/formatters';

/** Tarjeta expandible de una deuda (préstamo, cuotas o tarjeta de crédito). */
export default function TarjetaDeuda({
  d,
  pestana,
  datosHogar,
  deudaExpandida,
  setDeudaExpandida,
  usuarioActual,
  usuarios,
  abrirEdicionMedioPago,
  iniciarEdicionDeuda,
  eliminarDeuda,
  cerrarCicloTarjeta,
  deshacerCierreTarjeta,
  verificarSiFuePagadaEsteMes,
  onCargarCompra,
  onAbonar,
  onAuditarPago,
  onVerMovimiento
}) {
  const cuotaActual = d.cuotas_detalle?.filter(c => c.estado === 'pendiente').sort((a, b) => new Date(a.fecha_vencimiento) - new Date(b.fecha_vencimiento))[0];
  const estaExpandida = deudaExpandida === d.id;
  const esMia = d.creador_id === usuarioActual?.id;
  // Solo ver (organización) consulta sin acciones: el servidor rechazaría pagos, compras y ediciones.
  const soloLectura = datosHogar?.rol === 'lectura';
  const creador = usuarios?.find(u => u.id === d.creador_id);
  const nombreCreador = creador ? creador.nombre : 'Pareja';
  const totalPagado = d.cuotas_detalle?.reduce((acc, c) => acc + Number(c.monto_abonado), 0) || 0;
  const totalMontoDeuda = d.cuotas_detalle?.reduce((acc, c) => acc + Number(c.monto_cuota), 0) || 0;
  const porcProgreso = totalMontoDeuda > 0 ? totalPagado / totalMontoDeuda * 100 : 0;
  const cuotasPagadasCount = d.cuotas_detalle?.filter(c => c.estado === 'pagado').length || 0;
  const cuotasTotalesCount = d.cuotas_detalle?.length || 0;
  const pagadaEsteMes = verificarSiFuePagadaEsteMes(d);
  return <motion.div key={d.id} layout className={`glass-card ${styles.registro}`}>
      <div className={styles.cabeceraDeuda}>
        <button type="button" aria-expanded={estaExpandida} className={styles.encabezadoDeuda} onClick={() => setDeudaExpandida(estaExpandida ? null : d.id)}>
          <span className={styles.fila}>
            <h4 className={styles.titulo}>{d.titulo}</h4>
            {d.alcance === 'individual' ? <span className={styles.fila}><Lock size={12} /> {esMia ? 'Mía' : `De ${nombreCreador}`}</span> : d.alcance && <span className={styles.fila}><Users size={12} /> Familiar</span>}
            {pagadaEsteMes && <span className={styles.pagadaMes}>Este mes pagado</span>}
          </span>
          <span className={styles.texto}>
            {d.tipo === 'tarjeta_credito' ? 'Tarjeta de Crédito' : d.tipo === 'fija' ? 'Préstamo Fijo' : 'Crédito Flexible'}
            {d.nro_tarjeta && ` · Term. ${d.nro_tarjeta}`}
            {d.tasa_interes > 0 && ` · Interés: ${d.tasa_interes}%`}
            {d.alcance && ` · ${d.alcance}`}
          </span>
        </button>
        <div className={styles.accionesCabecera}>
          {d.medio_pago === 'transferencia' ? <button type="button" onClick={() => abrirEdicionMedioPago(d, 'deuda')} disabled={soloLectura} className={styles.botonMedioPago}>
              {d.tipo_cuenta === 'alias' && d.alias_cuenta ? <>Alias: {d.alias_cuenta}</> : d.tipo_cuenta === 'nro_cuenta' && d.nro_cuenta ? <>Cta: {d.nro_cuenta}{d.nombre_titular ? ` · ${d.nombre_titular}` : ''}</> : <>Transferencia</>} <Edit2 size={12} />
            </button> : d.medio_pago === 'efectivo' ? <button type="button" onClick={() => abrirEdicionMedioPago(d, 'deuda')} disabled={soloLectura} className={styles.botonMedioPago}>
               Pago en efectivo <Edit2 size={12} />
            </button> : <button type="button" onClick={() => abrirEdicionMedioPago(d, 'deuda')} disabled={soloLectura} className={styles.botonMedioPago}>
              {d.medio_pago ? <NombreCatalogo grupo="medio_pago" codigo={d.medio_pago} /> : 'Sin medio de pago'} <Edit2 size={12} />
            </button>}
          {!soloLectura && onAuditarPago && d.cuotas_detalle?.some(c => Number(c.monto_abonado) > 0) && <button type="button" onClick={() => onAuditarPago(d, false)} className={styles.accion}>Ajustar pago</button>}
          {!soloLectura && (esMia || datosHogar.rol === 'superadmin' || datosHogar.rol === 'admin_hogar') && <span className={styles.accionesIconos}>
            <button type="button" onClick={() => iniciarEdicionDeuda(d)} title="Editar compromiso" aria-label={`Editar ${d.titulo}`} className={styles.iconoAccion}><Edit2 size={16} /></button>
            <button type="button" onClick={() => eliminarDeuda(d)} title="Eliminar compromiso" aria-label={`Eliminar ${d.titulo}`} className={styles.iconoAccion}><Trash2 size={16} /></button>
          </span>}
        </div>
        <div className={styles.estadoVencimiento}>
          {(() => {
          const hoy = new Date();
          hoy.setHours(0, 0, 0, 0);
          const cuotasVencidas = d.cuotas_detalle?.filter(c => {
            if (c.estado !== 'pendiente') return false;
            const fv = new Date(c.fecha_vencimiento);
            fv.setHours(0, 0, 0, 0);
            return fv < hoy;
          }) || [];
          const diffDias = cuotaActual ? Math.ceil((new Date(new Date(cuotaActual.fecha_vencimiento).setHours(0, 0, 0, 0)) - hoy) / (1000 * 60 * 60 * 24)) : null;
          return <div className={styles.estadoResumen}>
              {cuotasVencidas.length > 0 ? <span className={styles.estadoDeuda} data-tono="danger"><AlertTriangle size={11} /> {cuotasVencidas.length} {cuotasVencidas.length === 1 ? 'atrasada' : 'atrasadas'}</span> : diffDias !== null && diffDias >= 0 && diffDias <= 7 ? <span className={styles.estadoDeuda} data-tono="warning">{diffDias === 0 ? 'vence hoy' : `vence en ${diffDias} ${diffDias === 1 ? 'día' : 'días'}`}</span> : <span className={styles.estadoDeuda}>al día</span>}
              {cuotaActual && <span className={styles.vencimientoLinea}>VENCE {formatearFechaCorta(cuotaActual.fecha_vencimiento)}</span>}
            </div>;
        })()}
        </div>
      </div>

      {d.tipo === 'tarjeta_credito' ? <div>
          {/* Resumen Principal (Siempre visible) */}
          <div className={styles.resumenTarjeta}>
            <div className={styles.usoLinea}>
              <div className={styles.etiquetaLinea}>Uso de línea</div>
              <div className={styles.valorLinea}>
                {<Monto valor={Math.max(0, d.linea_credito_total - d.linea_credito_disponible)} moneda={d.moneda} />}
                <span>de {<Monto valor={d.linea_credito_total} moneda={d.moneda} />}</span>
              </div>
            </div>
            <button type="button" aria-expanded={estaExpandida} onClick={() => setDeudaExpandida(estaExpandida ? null : d.id)} className={`${styles.accion} ${styles.accionDetalle}`}>
              <span>{estaExpandida ? 'Ocultar Detalles' : 'Ver Detalles'}</span>
              {estaExpandida ? <ChevronUp size={12} /> : <ChevronDown size={12} />}
            </button>
          </div>
          <progress className={styles.progreso} value={d.linea_credito_total > 0 ? Math.min(100, Math.max(0, (d.linea_credito_total - d.linea_credito_disponible) / d.linea_credito_total * 100)) : 0} max="100" data-exceso={d.linea_credito_disponible < 0 || undefined} aria-label="Uso de línea de crédito" />

          {/* Detalle Expandible */}
          <AnimatePresence>
            {estaExpandida && <motion.div initial={{
          opacity: 0,
          height: 0
        }} animate={{
          opacity: 1,
          height: 'auto'
        }} exit={{
          opacity: 0,
          height: 0
        }} className={styles.grupo}>
                {/* ALERTAS INTELIGENTES */}
                {(() => {
            const alertas = [];
            const hoy = new Date();
            hoy.setHours(0, 0, 0, 0);

            // 1. Sobregiro
            if (d.linea_credito_disponible < 0) {
              alertas.push({
                id: 'sobregiro',
                icono: <AlertTriangle size={12} />,
                texto: `Sobregirado por ${formatearNumero(Math.abs(d.linea_credito_disponible), d.moneda)}`,
                clase: 'bg-destructive/10 border-destructive/20 text-destructive'
              });
            }

            // 2. Uso elevado
            if (d.linea_credito_disponible >= 0 && d.linea_credito_total > 0 && (d.linea_credito_total - d.linea_credito_disponible) / d.linea_credito_total > 0.8) {
              alertas.push({
                id: 'uso_elevado',
                icono: <AlertTriangle size={12} />,
                texto: `Uso elevado: ${((d.linea_credito_total - d.linea_credito_disponible) / d.linea_credito_total * 100).toFixed(0)}% de tu línea`,
                clase: 'bg-warning/10 border-warning/20 text-warning'
              });
            }

            // 3. Evaluar TODAS las cuotas atrasadas acumuladas
            const cuotasVencidas = d.cuotas_detalle?.filter(c => {
              if (c.estado !== 'pendiente') return false;
              const fv = new Date(c.fecha_vencimiento);
              fv.setHours(0, 0, 0, 0);
              return fv < hoy;
            }) || [];
            if (cuotasVencidas.length > 0) {
              const fechasStr = cuotasVencidas.map(c => formatearFechaCorta(c.fecha_vencimiento)).join(", ");
              alertas.push({
                id: 'cuotas_vencidas_multiples',
                icono: <AlertTriangle size={14} className={styles.icono} />,
                texto: ` ¡ATENCIÓN! Tenés ${cuotasVencidas.length} ${cuotasVencidas.length === 1 ? 'cuota atrasada' : 'cuotas atrasadas'} (Vencidas el: ${fechasStr})`,
                clase: 'bg-destructive/20 border-destructive/40 text-destructive font-black'
              });
            } else if (cuotaActual && cuotaActual.estado === 'pendiente') {
              const venc = new Date(cuotaActual.fecha_vencimiento);
              venc.setHours(0, 0, 0, 0);
              const diffVencDays = Math.ceil((venc - hoy) / (1000 * 60 * 60 * 24));
              if (diffVencDays === 0) {
                alertas.push({
                  id: 'vence_hoy',
                  icono: <AlertTriangle size={12} className={styles.icono} />,
                  texto: 'PAGO VENCE HOY ',
                  clase: 'bg-destructive/15 border-destructive/35 text-destructive font-extrabold'
                });
              } else if (diffVencDays > 0 && diffVencDays <= 3) {
                alertas.push({
                  id: 'vence_pronto',
                  icono: <Clock size={12} className={styles.icono} />,
                texto: `Vence en ${diffVencDays} ${diffVencDays === 1 ? 'día' : 'días'}`,
                  clase: 'bg-warning/10 border-warning/25 text-warning'
                });
              }
            }

            // 4. Cierre
            if (d.fecha_cierre_tarjeta) {
              const cierreActualStr = obtenerFechaCierreExacta(cuotaActual.fecha_vencimiento, d.fecha_cierre_tarjeta);
              if (cierreActualStr) {
                const cierre = new Date(cierreActualStr);
                cierre.setHours(0, 0, 0, 0);
                const diffCierreDays = Math.ceil((cierre - hoy) / (1000 * 60 * 60 * 24));
                if (diffCierreDays === 0) {
                  alertas.push({
                    id: 'cierra_hoy',
                    icono: <Sparkles size={12} />,
                    texto: 'Hoy cierra el periodo de facturación ',
                    clase: 'bg-primary/15 border-primary/35 text-accent-foreground'
                  });
                } else if (diffCierreDays > 0 && diffCierreDays <= 3) {
                  alertas.push({
                    id: 'cierra_pronto',
                    icono: <Calendar size={12} />,
                    texto: `Cierre de periodo en ${diffCierreDays} ${diffCierreDays === 1 ? 'día' : 'días'} `,
                    clase: 'bg-primary/10 border-primary/25 text-accent-foreground/80'
                  });
                } else if (diffCierreDays < 0 && diffCierreDays >= -3) {
                  alertas.push({
                    id: 'recien_cerrado',
                    icono: <CheckCircle size={12} />,
                    texto: `Periodo cerró hace ${Math.abs(diffCierreDays)} días `,
                    clase: 'bg-success/10 border-success/25 text-success'
                  });
                }
              }
            }
            if (alertas.length === 0) return null;
            return <div className={styles.campo}>
                      {alertas.map(al => <div key={al.id} className={styles.fila}>
                          {al.icono}
                          <span>{al.texto}</span>
                        </div>)}
                    </div>;
          })()}

                {/* DETALLE DE LÍNEA DE CRÉDITO */}
                <div className={styles.resumenLinea}>
                  <div>
                    <div>Disponible</div>
                    <div>
                      {<Monto valor={d.linea_credito_disponible} moneda={d.moneda} />}
                    </div>
                  </div>
                  <div>
                    <div>Consumido</div>
                    <div>
                      {<Monto valor={Math.max(0, d.linea_credito_total - d.linea_credito_disponible)} moneda={d.moneda} />}
                    </div>
                  </div>
                  <div>
                    <div>Línea Total</div>
                    <div>
                      {<Monto valor={d.linea_credito_total} moneda={d.moneda} />}
                    </div>
                  </div>
                </div>

                {/* LÍNEA DE FECHAS DE CIERRE */}
                {(() => {
            if (!cuotaActual || !d.fecha_cierre_tarjeta) return null;
            const cierreActualStr = obtenerFechaCierreExacta(cuotaActual.fecha_vencimiento, d.fecha_cierre_tarjeta);
            if (!cierreActualStr) return null;
            const parts = cierreActualStr.split("-");
            const cy = parseInt(parts[0], 10);
            const cm = parseInt(parts[1], 10) - 1;
            const cd = parseInt(parts[2], 10);
            const prevCierre = new Date(cy, cm - 1, cd);
            const nextCierre = new Date(cy, cm + 1, cd);
            const formatLocalYMD = date => {
              const y = date.getFullYear();
              const m = String(date.getMonth() + 1).padStart(2, '0');
              const d = String(date.getDate()).padStart(2, '0');
              return `${y}-${m}-${d}`;
            };
            const prevCierreStr = formatLocalYMD(prevCierre);
            const nextCierreStr = formatLocalYMD(nextCierre);
                    return <div className={styles.fechasTarjeta}>
                      <div className={styles.detalleFecha}>
                        <span> Cierre Anterior:</span>
                        <span>{formatearFechaCorta(prevCierreStr)}</span>
                      </div>
                      <div className={styles.detalleFecha}>
                        <span> Cierre Actual:</span>
                        <span>{formatearFechaCorta(cierreActualStr)}</span>
                      </div>
                      <div className={styles.detalleFecha}>
                        <span> Próximo Cierre:</span>
                        <span>{formatearFechaCorta(nextCierreStr)}</span>
                      </div>
                      <div className={`${styles.detalleFecha} ${styles.fechaVencimiento}`}>
                        <span>Vence el</span>
                        <span>{formatearFechaCorta(cuotaActual.fecha_vencimiento)}</span>
                      </div>
                    </div>;
          })()}

                {/* WIDGET PROYECCIÓN DE INTERESES (SUDAMERIS STYLE) */}
                {d.tasa_interes > 0 && cuotaActual && d.linea_credito_total - d.linea_credito_disponible > 0 && (() => {
            const saldoConsumido = d.linea_credito_total - d.linea_credito_disponible;
            const minPagoVal = cuotaActual.pago_minimo || saldoConsumido * 0.1;
            const mesesProyeccion = 10;
            const interesTotalEstimado = saldoConsumido * (d.tasa_interes / 100) * (mesesProyeccion / 12);
            return <div className={styles.proyeccion}>
                       <strong>Proyección</strong><span>Si pagás solo el pago mínimo ({<Monto valor={minPagoVal} moneda={d.moneda} />}), te llevará aprox. <strong>{mesesProyeccion} meses</strong> liquidar el saldo total y pagarás un aproximado de <strong>{<Monto valor={interesTotalEstimado} moneda={d.moneda} />}</strong> en intereses.</span>
                    </div>;
          })()}
              </motion.div>}
          </AnimatePresence>
        </div> : <div>
          <div className={styles.barra}>
            <span>Progreso ({cuotasPagadasCount}/{cuotasTotalesCount} cuotas) · {porcProgreso.toFixed(0)}%</span>
            <button type="button" aria-expanded={estaExpandida} onClick={() => setDeudaExpandida(estaExpandida ? null : d.id)} className={`${styles.accion} ${styles.accionDetalle}`}>
              <span>{estaExpandida ? 'Ocultar Detalles' : 'Ver Detalles'}</span>
              {estaExpandida ? <ChevronUp size={12} /> : <ChevronDown size={12} />}
            </button>
          </div>
          <progress className={styles.progreso} value={porcProgreso} max="100" aria-label="Cuotas pagadas" />
        </div>}

      {(() => {
      let montoAPagar = 0;
      let etiquetaMonto = 'Cuota Actual';
      const hoy = new Date();
      hoy.setHours(0, 0, 0, 0);
      const cuotasAtrasadas = d.cuotas_detalle?.filter(c => {
        if (c.estado !== 'pendiente') return false;
        const fv = new Date(c.fecha_vencimiento);
        fv.setHours(0, 0, 0, 0);
        return fv < hoy;
      }) || [];
      if (pestana === 'activas') {
        if (cuotasAtrasadas.length > 0) {
          etiquetaMonto = `${cuotasAtrasadas.length} ${cuotasAtrasadas.length === 1 ? 'Cuota Atrasada' : 'Cuotas Atrasadas'}`;
          montoAPagar = cuotasAtrasadas.reduce((acc, c) => acc + (Number(c.monto_cuota) - Number(c.monto_abonado)), 0);
        } else if (cuotaActual) {
          if (d.tipo === 'tarjeta_credito') {
            etiquetaMonto = 'Pago Mínimo';
            const minPago = cuotaActual.pago_minimo || cuotaActual.monto_cuota;
            montoAPagar = Math.max(0, minPago - Number(cuotaActual.monto_abonado));
          } else {
            montoAPagar = cuotaActual.monto_cuota - cuotaActual.monto_abonado;
          }
        }
      } else {
        etiquetaMonto = 'Total Pagado';
        montoAPagar = totalPagado;
      }
      return <div className={styles.barra}>
            <div>
              <div>{etiquetaMonto}</div>
              <div className={styles.importe}>{<Monto valor={montoAPagar} moneda={d.moneda} />}</div>
            </div>
            {!soloLectura && pestana === 'activas' && cuotaActual && (d.alcance !== 'individual' || esMia) && (() => {
          let mostrarCerrarCiclo = false;
          if (d.tipo === 'tarjeta_credito' && d.fecha_cierre_tarjeta) {
            const cierreActualStr = obtenerFechaCierreExacta(cuotaActual.fecha_vencimiento, d.fecha_cierre_tarjeta);
            if (cierreActualStr) {
              const hoy = new Date();
              hoy.setHours(0, 0, 0, 0);
              const cierre = new Date(cierreActualStr);
              cierre.setHours(0, 0, 0, 0);
              mostrarCerrarCiclo = hoy >= cierre;
            }
          }
          return <div className={`${styles.fila} ${styles.accionesTarjeta}`}>
                  {d.tipo === 'tarjeta_credito' && <button type="button" onClick={() => {
              onCargarCompra(d);
            }} className={styles.accion}>
                      CARGAR COMPRA
                    </button>}
                  {mostrarCerrarCiclo && <button type="button" onClick={() => cerrarCicloTarjeta(d, cuotaActual)} className={styles.accion}>
                       CERRAR CICLO
                    </button>}
                  <button type="button" onClick={() => {
              onAbonar(cuotaActual, d);
            }} className={`${styles.accion} ${styles.accionPrimaria}`}>
                    ABONAR
                  </button>
                </div>;
        })()}
          </div>;
    })()}

      {estaExpandida && <motion.div id={`detalle-deuda-${d.id}`} initial={{
      opacity: 0,
      height: 0
    }} animate={{
      opacity: 1,
      height: 'auto'
    }} className={styles.grupo}>
              {d.tipo === 'fija' && d.tasa_interes > 0 ? <div className={styles.tablaCuotas}>
              <table>
                <thead>
                  <tr>
                    <th>Cuota</th>
                    <th>Vencimiento</th>
                    <th>Capital</th>
                    <th>Interés</th>
                    <th>Cargos/Seguros</th>
                    <th>Cuota Total</th>
                    <th>Estado</th>
                  </tr>
                </thead>
                <tbody>
                  {(() => {
              const plan = obtenerPlanAmortizacion(d.cuotas_detalle?.[0]?.monto_cuota || 0, d.cuotas_detalle?.length || 1, d.tasa_interes, d.cuotas_detalle?.[0]?.cargos || 0);
              return d.cuotas_detalle?.sort((a, b) => a.numero_cuota - b.numero_cuota).map((c, idx) => {
                const amort = plan[idx] || {
                  capital: c.monto_cuota,
                  interes: 0,
                  cargos: 0
                };
                return <tr key={c.id}>
                          <td>{c.numero_cuota}</td>
                          <td>{formatearFechaCorta(c.fecha_vencimiento)}</td>
                          <td>{<Monto valor={amort.capital} moneda={d.moneda} />}</td>
                          <td>{<Monto valor={amort.interes} moneda={d.moneda} />}</td>
                          <td>{<Monto valor={c.cargos || 0} moneda={d.moneda} />}</td>
                          <td>{<Monto valor={c.monto_cuota} moneda={d.moneda} />}</td>
                          <td>
                            <span className={styles.estado}>
                              {c.estado}
                            </span>
                          </td>
                        </tr>;
              });
            })()}
                </tbody>
              </table>
            </div> : <div className={styles.panelDetalles}>
              {d.cuotas_detalle?.sort((a, b) => a.numero_cuota - b.numero_cuota).map(c => {
          const closedCuotas = d.cuotas_detalle?.filter(x => x.estado === 'pagado') || [];
          const maxClosedNum = closedCuotas.length > 0 ? Math.max(...closedCuotas.map(x => x.numero_cuota)) : -1;
          const nextPendiente = d.cuotas_detalle?.find(x => x.numero_cuota === c.numero_cuota + 1 && x.estado === 'pendiente');
          const pagosCuota = c.pagos || [];
          const abonadoPrevio = Number(c.monto_abonado) > 0 && pagosCuota.length === 0;
          const hoy = new Date();
          hoy.setHours(0, 0, 0, 0);
          const fv = c.fecha_vencimiento ? new Date(c.fecha_vencimiento) : null;
          if (fv) fv.setHours(0, 0, 0, 0);
          const esVencida = c.estado !== 'pagado' && fv && fv < hoy;
          const estadoVisual = c.estado === 'pagado' ? 'pagado' : esVencida ? 'vencida' : 'pendiente';
          return <div key={c.id} className={styles.cuotaFila} data-estado={estadoVisual}>
                    <div className={styles.cabeceraCuota}>
                      <div className={styles.estadoCuota}>
                        <strong>Cuota {c.numero_cuota}</strong>
                        <span className={styles.estadoDeuda} data-tono={estadoVisual === 'pagado' ? undefined : estadoVisual === 'vencida' ? 'danger' : 'warning'}>
                          {c.estado === 'pagado' ? 'Pagada' : esVencida ? `Vencida · ${formatearFechaCorta(c.fecha_vencimiento)}` : `Vence ${formatearFechaCorta(c.fecha_vencimiento)}`}
                        </span>
                        {!soloLectura && d.tipo === 'tarjeta_credito' && c.estado === 'pagado' && c.numero_cuota === maxClosedNum && nextPendiente && <button type="button" onClick={e => {
                  e.stopPropagation();
                  deshacerCierreTarjeta(d, c);
                }} className={styles.accion}>
                            Deshacer Cierre
                          </button>}
                      </div>
                      <div className={styles.importeCuota}>
                        <strong>{<Monto valor={c.monto_cuota} moneda={d.moneda} />}</strong>
                        {!soloLectura && c.estado === 'pendiente' && (d.alcance !== 'individual' || esMia) && <button type="button" onClick={e => {
                  e.stopPropagation();
                  onAbonar(c, d);
                }} className={`${styles.accion} ${styles.accionPrimaria}`}>
                            ABONAR
                          </button>}
                      </div>
                    </div>
                    {pagosCuota.map((p, idx) => <div key={`${c.id}-p-${idx}`} className={styles.pagoCuota}>
                      <span>{formatearFechaCorta(p.fecha)}{p.caja ? ` · ${p.caja}` : ''}{p.persona ? ` · ${p.persona}` : ''} · {<Monto valor={p.monto} moneda={d.moneda} />}</span>
                      {onVerMovimiento && p.operacionId && <button type="button" className={styles.accion} onClick={e => { e.stopPropagation(); onVerMovimiento(p.operacionId); }}>Ver movimiento</button>}
                    </div>)}
                    {abonadoPrevio && <div className={styles.pagoCuota}><span>Registrado en la app anterior · {<Monto valor={c.monto_abonado} moneda={d.moneda} />}</span></div>}
                  </div>;
        })}
            </div>}
        </motion.div>}
    </motion.div>;
}
