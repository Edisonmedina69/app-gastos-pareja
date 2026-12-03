import styles from "./organizacion.module.css";
import { Monto } from "../../../shared/ui/Monto";
import { useLocation, useNavigate } from 'react-router-dom';
import { CuentasHogar } from '../../deudas/components/Cuentas';
import { useState } from 'react';
import { Zap, Server, Check, ArrowRight, Plus, Clock3, CreditCard } from '../../../shared/ui/Iconos';
import { Button, SegmentedControl } from '../../../shared/ui';
import TarjetaDeuda from '../../deudas/components/TarjetaDeuda';
import ListaGastosFijos from '../../deudas/components/ListaGastosFijos';
import ListaPrevisiones from '../../deudas/components/ListaPrevisiones';
import { Kpi, Panel, Estado } from './FinanzasUI';
export default function DeudasOrganizacion({
  deudas,
  usuarios,
  reposicion,
  actor,
  onReponer,
  onRecibir,
  onNueva,
  onDetalle,
  controlador,
  reposiciones,
  kpis,
  fijos,
  archivadas,
  onPagarFijo,
  onVerComprobanteFijo,
  onMedioPago,
  onEditarFijo,
  onEliminarFijo,
  onNuevoFijo,
  onNuevaPrevision,
  previsiones,
  onEditarPrevision,
  onEliminarPrevision,
  tarjetasCredito,
  prestamos,
  accionesTarjeta = {},
  usuarioActual,
  datosHogar,
  demo = true
}) {
  // Solo ver consulta sin acciones de carga, pago ni edición (el servidor las rechazaría).
  const soloLectura = datosHogar?.rol === 'lectura';
  const location = useLocation();
  const navigate = useNavigate();
  const [pestana, setPestana] = useState('activas');
  const [expandida, setExpandida] = useState(null);
  if (controlador && location.pathname.split('/').filter(Boolean).length > 1) return <CuentasHogar {...controlador} />;
  // Sin datos reales se conserva la tarjeta de ejemplo aprobada (Edison · Hosting).
  const tarjetas = reposiciones || [{ id: 'hosting', titulo: 'Servidor Cloud / Hosting', monto: 320000, caja: 'Caja de Edison', titular: 'Edison', fechaTexto: '15/11', comprobante: '84921', estado: reposicion, puedeRecibir: actor === 'Edison', detalle: 'Mensual · Infraestructura del equipo' }];
  const indicadores = kpis || { proximas: 700000, detalleProximas: 'Equipos e internet · Próximos 7 días', porReponer: reposicion === 'Recibido' ? 0 : 320000, detallePorReponer: 'Caja de Edison', pagado: 1020000, detallePagado: '3 compromisos al día' };
  return <div className={styles.pagina}>
    <div className={styles.metricas}><Kpi titulo="Próximas cuotas" monto={<Monto valor={indicadores.proximas} />} detalle={indicadores.detalleProximas} icon={CreditCard} /><Kpi titulo="Por reponer" monto={<Monto valor={indicadores.porReponer} />} detalle={indicadores.detallePorReponer} icon={Clock3} tono="warning" /><Kpi titulo="Pagado este mes" monto={<Monto valor={indicadores.pagado} />} detalle={indicadores.detallePagado} icon={Check} tono="success" /></div>
    <div className={styles.barra}><SegmentedControl etiqueta="Deudas" opciones={[{
        valor: 'activas',
        etiqueta: 'Activas'
      }, {
        valor: 'fijos',
        etiqueta: 'Fijos'
      }, {
        valor: 'reposiciones',
        etiqueta: 'Reposiciones'
      }, {
        valor: 'previsiones',
        etiqueta: 'Previsiones'
      }, {
        valor: 'archivadas',
        etiqueta: 'Archivadas'
      }]} valor={pestana} onChange={v => {
        setPestana(v);
        navigate(v === 'previsiones' ? '/previsiones' : v === 'fijos' ? '/fijos' : '/deudas');
      }} />{!soloLectura && <Button onClick={() => {
        if (pestana === 'fijos') onNuevoFijo ? onNuevoFijo() : navigate('/fijos/nuevo');
        else if (pestana === 'previsiones') onNuevaPrevision ? onNuevaPrevision() : navigate('/previsiones/nueva');
        else onNueva();
      }}><Plus size={16} />{pestana === 'fijos' ? 'Nuevo gasto fijo' : pestana === 'previsiones' ? 'Nueva previsión' : 'Nueva deuda / fijo'}</Button>}</div>
    {(pestana === 'activas' || pestana === 'reposiciones') && <div className={styles.columnasDos}>
      {tarjetas.map(r => <Panel key={r.id} titulo={r.titulo} accion={<span className={styles.positivo}><Server size={18} /></span>}>
        <div className={styles.barra}><span className={styles.importeGrande}>{<Monto valor={r.monto} />}</span><Estado tono={r.estado === 'Recibido' ? 'success' : 'warning'}>{r.estado === 'Recibido' ? 'Saldado' : r.estado === 'Enviado' ? 'Enviado' : 'Por reponer'}</Estado></div>
        <p className={styles.meta}>{r.detalle}</p>
        <div className={styles.aviso}><div className={styles.acciones}><Zap size={17} />Débito automático</div><p className={styles.texto}>Debitado de {r.caja}</p><p className={styles.meta}>{r.fechaTexto}{r.comprobante && ` · Transferencia #${r.comprobante}`}</p></div>
        <ol className={styles.pasos}>{['Debitado', 'Enviado', 'Recibido'].map((estado, i) => <li key={estado} className={styles.paso}><div className={"" + " " + styles.lineaPaso + " " + (i === 0 || i === 1 && r.estado !== 'Pendiente' || i === 2 && r.estado === 'Recibido' ? styles.pasoCompleto : styles.pasoPendiente)} /><span className={styles.secundario}>{estado}</span></li>)}</ol>
        <p className={styles.texto}>{r.estado === 'Pendiente' ? `Pendiente de reponer a ${r.titular}` : r.estado === 'Enviado' ? `${r.titular} debe confirmar la recepción` : `Reposición recibida por ${r.titular}`}</p>
        {!demo && r.estado === 'Pendiente' && !r.puedeReponer && <p className={styles.texto}>Para reponer necesitás permiso de pagos de cuentas y una Caja Principal. Pedí a un administrador que revise el acceso.</p>}
        {(!soloLectura || (!demo && r.puedeReponer)) && <div className={styles.acciones}>
          <Button visual="secundario" disabled={r.estado !== 'Pendiente' || (!demo && !r.puedeReponer)} onClick={() => onReponer(r)}>Pagar / Reponer <ArrowRight size={15} /></Button>
          {!soloLectura && <Button variante="secondary" disabled={r.estado !== 'Enviado' || !r.puedeRecibir} onClick={() => onRecibir(r)}><Check size={15} />Recibido</Button>}
        </div>}
      </Panel>)}
      {!demo && pestana === 'activas' && [...(tarjetasCredito || []), ...(prestamos || [])].map(d => <TarjetaDeuda key={d.id} d={d} pestana="activas" datosHogar={datosHogar} usuarioActual={usuarioActual} usuarios={usuarios} deudaExpandida={expandida} setDeudaExpandida={setExpandida} verificarSiFuePagadaEsteMes={() => false} abrirEdicionMedioPago={onMedioPago || accionesTarjeta.onEditar} iniciarEdicionDeuda={accionesTarjeta.onEditar} eliminarDeuda={accionesTarjeta.onEliminar} cerrarCicloTarjeta={accionesTarjeta.onCerrarCiclo} deshacerCierreTarjeta={accionesTarjeta.onDeshacerCierre} onCargarCompra={accionesTarjeta.onComprar} onAbonar={accionesTarjeta.onPagar} onAuditarPago={accionesTarjeta.onAuditarPago} onVerMovimiento={accionesTarjeta.onVerMovimiento} />)}
    {demo && !controlador && pestana === 'activas' && deudas.map(d => <TarjetaDeuda key={d.id} d={d} pestana="activas" datosHogar={controlador?.datosHogar || {
        rol: actor === 'Fernando' ? 'admin_hogar' : 'miembro'
      }} usuarioActual={{
        id: actor
      }} usuarios={usuarios} deudaExpandida={expandida} setDeudaExpandida={setExpandida} verificarSiFuePagadaEsteMes={() => false} abrirEdicionMedioPago={onDetalle} iniciarEdicionDeuda={onDetalle} eliminarDeuda={onDetalle} cerrarCicloTarjeta={onDetalle} deshacerCierreTarjeta={onDetalle} onCargarCompra={onDetalle} onAbonar={onDetalle} />)}
    </div>}
    {!demo && (pestana === 'activas' || pestana === 'fijos') && <ListaGastosFijos soloLectura={soloLectura} deudasFijas={fijos || []} verificarSiFuePagadoEsteMes={d => Boolean(d.pagadoEsteMes)} preCargarPlantillas={onNueva} abrirNuevoFijo={onNueva} abrirEdicionFijo={onEditarFijo || onDetalle} abrirEdicionMedioPago={onMedioPago || onEditarFijo || onDetalle} abrirPagoFijo={onPagarFijo || onDetalle} onVerComprobante={onVerComprobanteFijo} eliminarGastoFijo={onEliminarFijo || onDetalle} />}
    {demo && !controlador && pestana === 'activas' && <ListaGastosFijos deudasFijas={[{
      id: 'internet',
      concepto: 'Internet de oficina',
      categoria: 'Servicios',
      dia_recurrencia: 30,
      para_quien: 'Equipo',
      medio_pago: 'transferencia',
      monto: 220000,
      moneda: 'PYG'
    }]} verificarSiFuePagadoEsteMes={() => false} preCargarPlantillas={onNueva} abrirNuevoFijo={onNueva} abrirEdicionFijo={onDetalle} abrirEdicionMedioPago={onDetalle} abrirPagoFijo={onDetalle} eliminarGastoFijo={onDetalle} />}
    {controlador && pestana !== 'reposiciones' && <CuentasHogar {...controlador} pestanaControlada={pestana === 'previsiones' ? 'presupuestos' : pestana === 'archivadas' ? 'archivadas' : pestana === 'fijos' ? 'fijos' : 'activas'} onCambiarPestana={v => setPestana(v === 'presupuestos' ? 'previsiones' : v === 'archivadas' ? 'archivadas' : v === 'fijos' ? 'fijos' : 'activas')} />}
    {!demo && pestana === 'previsiones' && <ListaPrevisiones soloLectura={soloLectura} previsiones={previsiones || []} calcularGastoPrevision={nombre => (previsiones || []).find(p => p.nombre === nombre)?.consumido || 0} obtenerNombreDestinatario={p => p.para_quien} abrirNuevaPrevision={onNuevaPrevision || onNueva} abrirEdicionPrevision={onEditarPrevision || onDetalle} eliminarPrevision={onEliminarPrevision || onDetalle} />}
    {demo && !controlador && pestana === 'previsiones' && <ListaPrevisiones previsiones={[{
      id: 'presupuesto',
      concepto: '[PRESUPUESTO] Gastos de oficina',
      monto: 1000000,
      moneda: 'PYG',
      para_quien: 'Equipo'
    }]} calcularGastoPrevision={() => 420000} obtenerNombreDestinatario={() => 'Equipo'} abrirNuevaPrevision={onNueva} abrirEdicionPrevision={onDetalle} eliminarPrevision={onDetalle} />}
    {!demo && pestana === 'archivadas' && <Panel titulo="Compromisos cerrados">{(archivadas || []).map(d => <div key={d.id} className={styles.barra}><div><p className={styles.nombre}>{d.titulo}</p><p className={styles.meta}>{d.detalle}</p></div><div className={styles.derecha}><p className={styles.importe}>{<Monto valor={d.monto} moneda={d.moneda || 'PYG'} />}</p><div className={styles.meta}><Estado tono="success">Pagado</Estado></div></div></div>)}</Panel>}
    {demo && !controlador && pestana === 'archivadas' && <Panel titulo="Compromisos cerrados"><div className={styles.barra}><div><p className={styles.nombre}>Equipamiento inicial</p><p className={styles.meta}>12 de 12 cuotas · Finalizado el 05 nov</p></div><div className={styles.derecha}><p className={styles.importe}>{<Monto valor={3600000} />}</p><div className={styles.meta}><Estado tono="success">Pagado</Estado></div></div></div></Panel>}
  </div>;
}
