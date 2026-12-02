import styles from "./organizacion.module.css";
import { Monto } from "../../../shared/ui/Monto";
import PanelHistorialSalarial from '../../ingresos/components/PanelHistorialSalarial';
import { useState } from 'react';
import { ArrowDownLeft, CalendarClock, Clock3, Plus } from '../../../shared/ui/Iconos';
import { Button, SegmentedControl, Select } from '../../../shared/ui';
import PanelIngresosFijos from '../../ingresos/components/PanelIngresosFijos';
import PanelHistorialIngresos from '../../ingresos/components/PanelHistorialIngresos';
import { sueldosPendientesDeAcreditar } from '../../ingresos/lib/sueldosProgramados';
import { Kpi } from './FinanzasUI';
import CuentaPorCobrar from './CuentaPorCobrar';
import { mensualidadesPorCobrar } from '../lib/mensualidades';
import { calcularFechaCobroReal } from '../../../shared/lib/formatters';
export default function IngresosOrganizacion({
  clientes,
  programados,
  movimientos,
  onCobrar,
  onProgramar,
  onEditar,
  onNuevaCuenta,
  onEditarCuenta,
  onEliminarCuenta,
  onCancelarPlan,
  onAnularIngreso,
  controlador,
  api,
  onRegistrar,
  actor = 'Fernando',
  hoy = new Date(2026, 10, 27),
  detalleVencidas = '1 mensualidad vencida',
  historialSalarios,
  onEliminarProgramado,
  onCobrarProgramado,
  usuarioActual,
  datosHogar
}) {
  const [persona, setPersona] = useState('');
  const cuentas = clientes.filter(c => !persona || c.nombre === persona);
  const pendientePersona = cuentas.filter(c => c.estado !== 'Cobrado').reduce((s, c) => s + c.monto, 0);
  const [pestana, setPestana] = useState('clientes');
  const mensualidades = mensualidadesPorCobrar(clientes);
  const accionesCuenta = { onCobrar, onCancelarPlan, onEditarCuenta, onEliminarCuenta };
  const ingresos = movimientos.filter(m => m.tipo === 'Ingreso');
  const fijos = api?.programados || programados;
  const permisos = controlador?.datosHogar || datosHogar || {
    rol: 'miembro'
  };
  // Solo ver no recibe acciones de carga ni de cobro: el servidor las rechazaría.
  const soloLectura = permisos.rol === 'lectura';
  const usuario = controlador?.usuarioActual || usuarioActual || {
    id: 'Edison'
  };
  // Con datos reales cada programado trae cobradoEsteMes; pendiente = día hábil de cobro alcanzado y sin cobro vigente.
  const hoyTexto = `${hoy.getFullYear()}-${String(hoy.getMonth() + 1).padStart(2, '0')}-${String(hoy.getDate()).padStart(2, '0')}`;
  const pendientes = programados.some(p => 'cobradoEsteMes' in p)
    ? programados.filter(p => !p.cobradoEsteMes && calcularFechaCobroReal(p.dia_recurrencia, hoy.getMonth() + 1, hoy.getFullYear(), p.solo_dias_habiles, p.ajuste_dia_habil).fechaStr <= hoyTexto)
    : sueldosPendientesDeAcreditar(programados, ingresos, actor, hoy);
  return <div className={styles.pagina}>
    <div className={styles.metricas}><Kpi titulo="Cobrado este mes" monto={<Monto valor={ingresos.reduce((s, m) => s + m.monto, 0)} />} detalle="Disponible en tus cajas" icon={ArrowDownLeft} tono="success" /><Kpi titulo="Por cobrar · Clientes" monto={<Monto valor={clientes.filter(c => c.estado !== 'Cobrado').reduce((s, c) => s + c.monto, 0)} />} detalle={detalleVencidas} icon={Clock3} tono="warning" /><Kpi titulo="Ingresos automáticos" monto={<Monto valor={programados.reduce((s, p) => s + p.monto, 0)} />} detalle={`${programados.length} programados · ${pendientes.length} por acreditar hoy`} icon={CalendarClock} /></div>
    <div className={styles.barra}><SegmentedControl etiqueta="Ingresos" opciones={[{
        valor: 'clientes',
        etiqueta: 'Por cobrar'
      }, {
        valor: 'automaticos',
        etiqueta: 'Ingresos mensuales'
      }, {
        valor: 'historial',
        etiqueta: 'Historial cobrado'
      }, {
        valor: 'salarios',
        etiqueta: 'Historial salarial'
      }]} valor={pestana} onChange={setPestana} />{!soloLectura && !onNuevaCuenta && <Button onClick={onRegistrar || api?.registrarNuevo}><Plus size={16} />Registrar ingreso</Button>}</div>
    {pestana === 'clientes' && <section className={styles.lista}>
      <div className={styles.encabezado}><h2 className={styles.titulo}>Cuentas por cobrar</h2><span className={styles.secundario}>{hoy.toLocaleDateString('es-PY', { month: 'long', year: 'numeric' })}</span></div>
      <div className={styles.filtros}>
        <div className={styles.barra}><Select searchable aria-label="Persona o cliente" className={styles.selectorPersona} value={persona} onChange={e => setPersona(e.target.value)}><option value="">Todas las personas/clientes</option>{[...new Set(clientes.map(c => c.nombre))].map(n => <option key={n}>{n}</option>)}</Select>{!soloLectura && <Button variante="secondary" onClick={onNuevaCuenta}><Plus size={16} />Nueva cuenta por cobrar</Button>}</div>
        <p className={styles.totalPersona}>Total pendiente {persona && `de ${persona}`} <strong className={styles.importe}><Monto valor={pendientePersona} /></strong></p>
      </div>
      <div className={styles.lista}>{!cuentas.length && <p className={styles.meta}>{persona ? 'No hay cuentas por cobrar para esta persona.' : 'Todavía no hay cuentas por cobrar.'}</p>}{cuentas.map(c => <CuentaPorCobrar key={c.id} cuenta={c} soloLectura={soloLectura} {...accionesCuenta} />)}</div>
    </section>}
    {pestana === 'automaticos' && <div className={styles.pagina}>
      <section className={styles.lista} aria-label="Mensualidades de clientes">
        <div className={styles.encabezado}><div><h2 className={styles.titulo}>Mensualidades de clientes</h2><p className={styles.meta}>Al confirmar el cobro se registra el ingreso y se genera el próximo vencimiento mensual.</p></div></div>
        {!mensualidades.length && <p className={styles.meta}>No hay mensualidades activas por cobrar. Al crear una cuenta, elegí «Mensualidad hasta cancelar» para verla acá.</p>}
        {mensualidades.map(c => <CuentaPorCobrar key={c.id} cuenta={c} soloLectura={soloLectura} {...accionesCuenta} />)}
      </section>
      <section className={styles.lista} aria-label="Sueldos e ingresos programados"><div className={styles.encabezado}><h2 className={styles.titulo}>Sueldos e ingresos programados</h2>{!soloLectura && <Button onClick={onProgramar}><Plus size={16} />Programar ingreso</Button>}</div><PanelIngresosFijos programados={fijos} usuarioActual={usuario} datosHogar={permisos} getNombreUsuario={id => fijos.find(p => p.usuario_id === id)?.beneficiario || id} verificarSiFueCobradoEsteMes={api?.verificarSiFueCobradoEsteMes || (p => p.cobradoEsteMes ?? ingresos.some(i => i.concepto === p.descripcion))} abrirEdicion={api?.abrirEdicion || onEditar} eliminarProgramado={api?.eliminarProgramado || onEliminarProgramado || onEditar} confirmarRecepcion={api?.confirmarRecepcion || onCobrarProgramado || onEditar} /></section></div>}
    {pestana === 'historial' && <div className={styles.pagina}><PanelHistorialIngresos ingresos={ingresos} datosHogar={permisos} usuarioActual={usuario} getNombreUsuario={id => id} eliminarIngresoMensual={onAnularIngreso || api?.eliminarIngresoMensual || onEditar} /></div>}
    {pestana === 'salarios' && <div className={styles.pagina}><PanelHistorialSalarial historialSalarios={api?.historialSalarios || historialSalarios || []} /></div>}
  </div>;
}
