import { lazy, Suspense, useCallback, useEffect, useRef, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { toast } from 'react-hot-toast';
import styles from '../../../prototypes/Prototipos.module.css';
import FormulariosPrototipo from '../../../prototypes/FormulariosPrototipo';
import { useEstadoOptimista } from '../../../shared/hooks/useEstadoOptimista';
import { EntradaRapida } from '../../../shared/ui/EntradaRapida';
import { feedbackConfirmacion } from '../../../shared/lib/feedback';
import { Monto } from '../../../shared/ui/Monto';
import { Cotizacion } from '../../../shared/ui/Cotizacion';
import { Button, Field, IconButton, Input, Modal, Select } from '../../../shared/ui';
import { Bell, Plus, Sparkles, Building2, ArrowUpRight, Bot } from '../../../shared/ui/Iconos';
import { obtenerCotizacion, obtenerCotizacionMaxicambios } from '../../../services/cotizaciones.service';
import { useMontosOcultos } from '../../../shared/hooks/useMontosOcultos';
// Los avisos traen montos en el texto ("Gs. 1.250.000"): con valores ocultos se enmascaran como en el resto de la app.
const enmascararMontos = texto => texto.replace(/(Gs\.|USD|BRL) [\d.,]+/g, '$1 *****');
import { formatarInput, desformatearInput } from '../../../shared/lib/formatters';
import { avisarExito, avisarError } from '../../../shared/lib/avisos';
import { formatearErrorAmigable } from '../../../shared/lib/erroresAmigables';
import { obtenerCajaUsuario, normalizarMovimientoCaja } from '../../../shared/lib/cajas';
import { reducirImagen } from '../../../shared/lib/imagenes';
import Sidebar from '../../../app/layout/Sidebar';
import HeaderMovil from '../../../app/layout/HeaderMovil';
import Navegacion from '../../../app/layout/Navegacion';
import { SECCIONES_ORGANIZACION } from '../../../app/navegacion';
import Inicio from '../../dashboard/components/Inicio';
import Historial from '../../historial/components/Historial';
import Ingresos from '../../ingresos/components/Ingresos';
import Cuentas from '../../deudas/components/Cuentas';
import IngresoMagico from '../../dashboard/components/IngresoMagico';
import { contextoAsistente } from '../lib/adaptadores';
const AsistenteGemini = lazy(() => import('../../asistente/components/AsistenteGemini'));
const SuperadminOrganizaciones = lazy(() => import('../../admin/components/SuperadminOrganizaciones'));
import ModalDeuda from '../../deudas/components/modales/ModalDeuda';
import ModalCompra from '../../deudas/components/modales/ModalCompra';
import ModalAbono from '../../deudas/components/modales/ModalAbono';
import ModalPagarFijo from '../../deudas/components/modales/ModalPagarFijo';
import ModalDebitoFijo from '../../deudas/components/modales/ModalDebitoFijo';
import ModalMedioPago from '../../deudas/components/modales/ModalMedioPago';
import ModalPrevision from '../../deudas/components/modales/ModalPrevision';
import { calcularSaldoEInteres } from '../../deudas/lib/ciclosTarjeta';
import EventosOrganizacion from './EventosOrganizacion';
import EquipoOrganizacion from './EquipoOrganizacion';
import { VerComprobanteOrg, VerAdjuntoOperacionOrg, VistaPreviaComprobante } from './ComprobanteOrg';
import { PantallaNuevaTransferencia } from './TesoreriaOrg';
import { Estado, Avatar } from './FinanzasUI';
import { calcularAjusteMovimiento } from '../lib/auditoria';
import { construirVistaOrganizacion, fechaLocal, plantillaDeRol, primerVencimientoPrestamo, rolInterfaz } from '../lib/adaptadores';
import { listarComprobantesOperacionesOrg, transferirOrg, subirAdjuntoOperacionOrg } from '../../../services/tesoreria.service';
import { actualizarMiembro, crearInvitacion, invitarPorCorreo, vigenciaContexto, listarInvitaciones, revocarInvitacion, salirDeEspacio } from '../../../services/espacios.service';
import {
  listarCajasOrg, listarMovimientosCajaOrg, listarEquipoOrg, obtenerFotoEspacioOrg, listarCuentasPorCobrarOrg, listarDeudasOrg, listarDebitosDeudasOrg,
  listarEventosOrg, listarParticipantesEventosOrg, listarGastosEventosOrg, actualizarPerfilOrg, crearCajaOrg, registrarMovimientoCajaOrg,
  guardarCuentaPorCobrarOrg, crearPlanCobroOrg, cancelarPlanCobroOrg, eliminarCuentaPorCobrarOrg, cobrarCuentaPorCobrarOrg, cobrarMesesCuentaPorCobrarOrg, guardarDeudaOrg, debitarDeudaOrg, pagarDeudaOrg, archivarDeudaOrg, reponerDeudaOrg,
  puedeReponerDeudaOrg, confirmarRecepcionDeudaOrg, crearEventoOrg, registrarGastoEventoOrg, editarGastoEventoOrg, aprobarGastosEventoOrg,
  transferirGastosEventoOrg, eliminarEventoOrg, ajustarMovimientoCajaOrg,
  listarCuotasDeudasOrg, listarComprasTarjetaOrg, listarPagosDeudasOrg, guardarTarjetaOrg, registrarCompraTarjetaOrg,
  ajustarCompraTarjetaOrg, pagarCuotaDeudaOrg, cerrarCicloTarjetaOrg, cerrarCiclosVencidosOrg, deshacerCierreTarjetaOrg, guardarPrestamoOrg, actualizarMedioPagoDeudaOrg,
  listarPrevisionesOrg, listarGastosPrevisionOrg, guardarPrevisionOrg, archivarPrevisionOrg, registrarGastoPrevisionOrg,
  listarIngresosProgramadosOrg, listarAcreditacionesOrg, listarHistorialSalariosOrg, guardarIngresoProgramadoOrg, archivarIngresoProgramadoOrg,
  acreditarIngresoProgramadoOrg, acreditarIngresosProgramadosOrg, renombrarOrganizacionOrg, generarAvisosOrg, listarAvisosOrg, listarLecturasAvisosOrg, marcarAvisosLeidosOrg,
} from '../../../services/organizacion.service';

const subtitulos = {
  inicio: 'El pulso de tu organización.',
  historial: 'Cada entrada y salida, con su historia.',
  ingresos: 'Lo que cobraste y lo que viene.',
  cuentas: 'Compromisos claros. Cajas al día.',
  eventos: 'Un viaje, un equipo, todos los gastos.',
  equipo: 'Tu gente y sus accesos, sin vueltas.',
};
const mesActual = () => new Date().toLocaleDateString('es-PY', { month: 'long', year: 'numeric' }).replace(' de ', ' ').replace(/^./, c => c.toUpperCase());
function saludoOrganizacion(nombre) {
  const partes = new Intl.DateTimeFormat('es-PY', {
    timeZone: 'America/Asuncion',
    hour: '2-digit',
    hourCycle: 'h23',
    weekday: 'long',
  }).formatToParts(new Date());
  const hora = Number(partes.find(parte => parte.type === 'hour')?.value ?? 12);
  const dia = partes.find(parte => parte.type === 'weekday')?.value;
  const momento = hora >= 5 && hora < 12 ? 'Buen día' : hora < 19 && hora >= 12 ? 'Buenas tardes' : 'Buenas noches';
  const frase = dia === 'lunes'
    ? 'Lunerooo, arrancamos con todo, che.'
    : dia === 'viernes'
      ? 'Viernesss, ya se siente el finde, che.'
      : 'Todo en orden por acá, che.';
  return { titulo: `${momento}, ${nombre}`, frase };
}
const clave = () => crypto.randomUUID();
const precision = (importe, moneda) => moneda === 'PYG' ? Math.round(importe) : Math.round(importe * 100) / 100;

/** Experiencia unificada de Organización: el prototipo aprobado conectado a Supabase. */
// Cotización vigente para mostrar en PYG las deudas en otra moneda: USD con la venta de MaxiCambios
// (la misma fuente del débito) y, si no responde, la referencia general; BRL con la referencia general.
async function cotizacionesDeudas(deudas = []) {
  const monedas = [...new Set(deudas.filter(d => d.activa && d.moneda && d.moneda !== 'PYG').map(d => d.moneda))];
  const pares = await Promise.all(monedas.map(async moneda => {
    if (moneda === 'USD') {
      const maxi = await obtenerCotizacionMaxicambios();
      if (maxi?.venta > 1) return [moneda, { tasa: maxi.venta, fuente: 'MaxiCambios', actualizada: maxi.actualizada }];
    }
    const tasa = await obtenerCotizacion(moneda, 'PYG');
    return [moneda, tasa > 1 ? { tasa, fuente: 'Referencia' } : null];
  }));
  return Object.fromEntries(pares.filter(([, c]) => c));
}

export default function OrganizacionApp({ activo, session, espacios = [], onSeleccionarEspacio, onRefrescarEspacios }) {
  const navigate = useNavigate();
  const usuarioId = session.user.id;
  const espacioId = activo.id;
  const [vista, cambiarVista] = useEstadoOptimista(null);
  const [error, setError] = useState('');
  const [pantalla, setPantalla] = useState('inicio');
  const [moneda, setMoneda] = useState('PYG');
  const [modal, setModal] = useState(null);
  const [magico, setMagico] = useState(false);
  const [asistente, setAsistente] = useState(false);
  const [panelSuperadmin, setPanelSuperadmin] = useState(false);
  // Superadmin de la plataforma (perfil): administra organizaciones, sin permisos financieros dentro de ellas.
  const esSuperadmin = activo.perfil?.rol === 'superadmin';
  // Avisos que estaban sin leer al abrir la campana: se resaltan mientras el panel sigue abierto.
  const [avisosNuevos, setAvisosNuevos] = useState([]);
  const montosOcultos = useMontosOcultos();
  const [invitacion, setInvitacion] = useState(null);
  const [avisos, setAvisos] = useState(false);
  const [temaOscuro, setTemaOscuro] = useState(() => document.documentElement.classList.contains('dark'));
  const [montoEditar, setMontoEditar] = useState('');
  const [motivoReversion, setMotivoReversion] = useState('');
  const [movimientoResaltadoId, setMovimientoResaltadoId] = useState(null);
  const [perfilForm, setPerfilForm] = useState({ nombre: '', apodo: '', foto: '', fotoOrg: '' });
  const enCurso = useRef(false);
  const adjuntoEnCurso = useRef(null);
  useEffect(() => { document.documentElement.classList.toggle('dark', temaOscuro); }, [temaOscuro]);

  const leer = useCallback(async () => {
    const esVigente = vigenciaContexto();
    // Cierre automático de ciclos de tarjeta vencidos (sin permiso de edición no hace nada).
    await cerrarCiclosVencidosOrg(espacioId);
    // Acreditación automática de sueldos e ingresos programados del mes (sin permiso de cobro no hace nada).
    await acreditarIngresosProgramadosOrg(espacioId);
    // Avisos del día (vencimientos, atrasos, previsiones excedidas, sueldos acreditados); sin duplicados.
    await generarAvisosOrg(espacioId);
    const r = await Promise.all([
      listarEquipoOrg(espacioId), listarCajasOrg(espacioId), listarMovimientosCajaOrg(espacioId), listarCuentasPorCobrarOrg(espacioId),
      listarDeudasOrg(espacioId), listarEventosOrg(espacioId), listarParticipantesEventosOrg(espacioId), listarGastosEventosOrg(espacioId),
      obtenerFotoEspacioOrg(espacioId), listarCuotasDeudasOrg(espacioId), listarComprasTarjetaOrg(espacioId), listarPagosDeudasOrg(espacioId),
      listarPrevisionesOrg(espacioId), listarGastosPrevisionOrg(espacioId),
      listarIngresosProgramadosOrg(espacioId), listarAcreditacionesOrg(espacioId), listarHistorialSalariosOrg(espacioId),
      listarAvisosOrg(espacioId), listarLecturasAvisosOrg(espacioId), listarInvitaciones(espacioId), listarComprobantesOperacionesOrg(espacioId),
      listarDebitosDeudasOrg(espacioId),
      puedeReponerDeudaOrg(espacioId),
    ]);
    const fallo = r.find(x => x?.error)?.error;
    if (fallo) throw fallo;
    if (!esVigente()) return null;
    const [equipo, cajas, movimientos, cuentasPorCobrar, deudas, eventos, participantes, gastosEventos] = r.map(x => x.data || []);
    const cotizaciones = await cotizacionesDeudas(deudas);
    if (!esVigente()) return null;
    return construirVistaOrganizacion({ cotizaciones, equipo, cajas, movimientos, cuentasPorCobrar, deudas, eventos, participantes, gastosEventos, fotoEspacio: r[8].data,
      cuotasDeudas: r[9].data || [], comprasTarjeta: r[10].data || [], pagosDeudas: r[11].data || [], previsiones: r[12].data || [], gastosPrevision: r[13].data || [],
      ingresosProgramados: r[14].data || [], acreditaciones: r[15].data || [], historialSalarios: r[16].data || [],
      avisos: r[17].data || [], lecturasAvisos: r[18].data || [], invitaciones: r[19].data || [], comprobantesOperaciones: r[20].data || [], deudaDebitos: r[21].data || [], puedeReponer: r[22].data === true }, usuarioId);
  }, [espacioId, usuarioId]);

  useEffect(() => {
    let vigente = true;
    leer().then(v => { if (vigente && v) cambiarVista(() => v); }).catch(e => { if (vigente) setError(formatearErrorAmigable(e)); });
    return () => { vigente = false; };
  }, [leer, cambiarVista]);

  // Lo que cargan otros integrantes aparece sin recargar: al volver a la app (celular), al cambiar de
  // sección y cada minuto mientras está visible. Nunca durante una operación propia ni con un formulario abierto.
  const modalAbierto = useRef(false);
  modalAbierto.current = Boolean(modal);
  const refrescarEnSegundoPlano = useCallback(() => {
    if (enCurso.current || modalAbierto.current || document.visibilityState !== 'visible') return;
    leer().then(v => { if (v && !enCurso.current) cambiarVista(() => v); }).catch(() => {});
  }, [leer, cambiarVista]);
  useEffect(() => {
    const alVolver = () => refrescarEnSegundoPlano();
    document.addEventListener('visibilitychange', alVolver);
    window.addEventListener('focus', alVolver);
    const intervalo = setInterval(refrescarEnSegundoPlano, 60000);
    return () => {
      document.removeEventListener('visibilitychange', alVolver);
      window.removeEventListener('focus', alVolver);
      clearInterval(intervalo);
    };
  }, [refrescarEnSegundoPlano]);
  // La primera carga ya la hace el efecto de arriba; esto refresca solo al cambiar de sección.
  const pantallaAnterior = useRef(pantalla);
  useEffect(() => {
    if (pantallaAnterior.current === pantalla) return;
    pantallaAnterior.current = pantalla;
    refrescarEnSegundoPlano();
  }, [pantalla, refrescarEnSegundoPlano]);

  /**
   * Parche optimista + RPC. Al confirmar, el estado pasa a la lectura fresca del servidor;
   * si el servidor rechaza, el parche se retira solo y se muestra un aviso amigable.
   */
  const operar = useCallback(async (parche, operacion, mensaje) => {
    if (enCurso.current) return false;
    enCurso.current = true;
    const caja = {};
    try {
      await cambiarVista(v => caja.fresca ?? parche(v), async () => {
        const r = await operacion();
        if (r?.error) throw r.error;
        caja.fresca = await leer();
        return r;
      });
      feedbackConfirmacion();
      avisarExito(mensaje);
      return true;
    } catch (e) {
      avisarError(e);
      return false;
    } finally {
      enCurso.current = false;
    }
  }, [cambiarVista, leer]);

  // Formularios con guardado propio (asistente de deudas, compra y pago): al terminar, releer del servidor.
  const refrescar = async () => { const v = await leer(); if (v) cambiarVista(() => v); };
  const exigir = async solicitud => { const r = await solicitud; if (r?.error) throw r.error; return r; };

  if (error) return <div role="alert" className={styles.principal}><p className={styles.texto}>{error}</p><Button onClick={() => window.location.reload()}>Reintentar</Button></div>;
  if (!vista) return <p role="status" className={styles.principal}>Cargando organización…</p>;

  const { cajas, movimientos, clientes, eventos, roles, perfiles, actor, miembroPorClave, usuarioPorClave } = vista;
  const actual = SECCIONES_ORGANIZACION.find(s => s.id === pantalla);
  const saludo = pantalla === 'inicio' ? saludoOrganizacion(activo.nombre) : null;
  const perfilActual = perfiles[actor] || { nombre: activo.perfil?.nombre || 'Integrante', apodo: '', foto: '' };
  const rolActual = roles[actor] || 'Solo ver';
  // Solo ver consulta sin acciones de carga: la interfaz no ofrece lo que el servidor rechazaría.
  const soloVer = rolActual === 'Solo ver';
  const datosHogar = { nombre_familia: activo.nombre, foto_organizacion: vista.fotoEspacio, espacio_id: espacioId, rol: rolInterfaz(rolActual) };
  const usuarioActual = { id: usuarioId, nombre: perfilActual.nombre, apodo: perfilActual.apodo, foto: perfilActual.foto };
  const personas = Object.keys(roles);
  const cajaDe = id => cajas.find(c => c.id === id);
  const abrir = (tipo, datos) => {
    if (tipo === 'reponer' && (!vista.puedeReponer || !cajas.some(c => c.principal) || datos?.estado !== 'Pendiente')) return;
    setModal({ tipo, datos, idempotencia: clave() });
  };
  const cerrar = () => setModal(null);
  function navegar(id) {
    setPantalla(id);
    window.scrollTo({ top: 0, behavior: 'instant' });
  }
  const sumarCaja = (cs, id, delta) => cs.map(c => c.id === id ? { ...c, saldo: c.saldo + delta } : c);
  const nuevoMovimiento = datos => ({ id: clave(), fecha: fechaLocal(), persona: actor, usuario_id: usuarioId, moneda: 'PYG', medio: 'transferencia', categoria: 'Diarios', evento: 'Gastos Diarios', comprobante: '', auditoria: [], normalizado: true, ...datos });

  function abrirModalPerfil() {
    setPerfilForm({ nombre: perfilActual.nombre, apodo: perfilActual.apodo || '', foto: perfilActual.foto || '', fotoOrg: vista.fotoEspacio || '' });
    abrir('perfil');
  }
  function abrirAuditoria(m, anular = false) {
    setMontoEditar(formatarInput(String(m.monto)));
    setMotivoReversion('');
    abrir(anular ? 'reversion' : 'editarMovimiento', m);
  }
  function accionEvento(evento, gasto, eliminar = false) {
    if (gasto.movimientoId) {
      const movimiento = movimientos.find(m => m.id === gasto.movimientoId);
      if (movimiento) abrirAuditoria(movimiento, eliminar);
      return;
    }
    setMontoEditar(formatarInput(String(gasto.monto)));
    abrir(eliminar ? 'eliminarPendiente' : 'editarPendiente', { ...gasto, eventoId: evento.id, origen: 'evento' });
  }

  async function guardar(tipo, valores, archivo = null) {
    const esVigente = vigenciaContexto();
    if (tipo === 'reponer') {
      // Revalidar antes de subir el adjunto: los permisos pueden haber cambiado con el modal abierto.
      const permiso = await puedeReponerDeudaOrg(espacioId);
      if (!esVigente()) return;
      if (permiso.error) { avisarError(permiso.error); return; }
      if (permiso.data !== true) { toast.error('Necesitás permiso de pagos de cuentas para reponer desde la Caja Principal. Pedí a un administrador que revise tu acceso.'); return; }
    }
    const fecha = valores.get('fechaReal') || fechaLocal();
    const monto = Number(valores.get('monto'));
    const cajaId = valores.get('caja') || obtenerCajaUsuario(cajas, usuarioActual);
    const caja = cajaDe(cajaId);
    let hecho = false;
    let rutaAdjunto = null;
    if (archivo) {
      if (!['application/pdf', 'image/jpeg', 'image/png'].includes(archivo.type) || archivo.size < 1 || archivo.size > 10485760) {
        avisarError(new Error('Elegí un PDF, JPG o PNG de hasta 10 MiB.'));
        return;
      }
      const eventoAdjunto = tipo === 'gastoEvento' ? modal.datos.id : valores.get('evento') || null;
      const previo = adjuntoEnCurso.current;
      if (previo?.clave === modal.idempotencia && previo.archivo === archivo && previo.evento === eventoAdjunto) {
        rutaAdjunto = previo.ruta;
      } else {
        rutaAdjunto = await subirAdjuntoOperacionOrg(espacioId, archivo, eventoAdjunto);
        if (!esVigente()) return;
        adjuntoEnCurso.current = { clave: modal.idempotencia, archivo, evento: eventoAdjunto, ruta: rutaAdjunto };
      }
    }
    const comprobanteGuardado = rutaAdjunto ? `@archivo:${rutaAdjunto}|${valores.get('comprobante') || ''}` : valores.get('comprobante');
    if (tipo === 'gasto' || tipo === 'gastoEvento') {
      const concepto = valores.get('concepto');
      const monedaGasto = valores.get('moneda') || 'PYG';
      const tasa = Number(valores.get('tasa')) || 1;
      const eventoId = valores.get('evento') || (tipo === 'gastoEvento' ? modal.datos.id : '');
      if (eventoId) {
        const gasto = { id: clave(), concepto, monto: Math.round(monto * (monedaGasto === 'PYG' ? 1 : tasa)), persona: actor, caja: cajaId, medio: valores.get('medio'), estado: 'Pendiente de OK', comprobante: valores.get('comprobante'), url: rutaAdjunto || undefined };
        hecho = await operar(v => ({ ...v, eventos: v.eventos.map(ev => ev.id === eventoId ? { ...ev, gastos: [...ev.gastos, gasto] } : ev) }),
          () => registrarGastoEventoOrg(espacioId, { eventoId, concepto, monto, moneda: monedaGasto, tasa: monedaGasto === 'PYG' ? 1 : tasa, cajaId, medio: valores.get('medio'), comprobante: valores.get('comprobante'), comprobanteUrl: rutaAdjunto }),
          'Gasto enviado a revisión');
      } else {
        const m = normalizarMovimientoCaja(nuevoMovimiento({ fecha, concepto, monto, moneda: monedaGasto, tasa, caja: cajaId, medio: valores.get('medio'), tipo: 'Egreso', comprobante: valores.get('comprobante'), comprobanteUrl: rutaAdjunto, normalizado: false }), cajas);
        const importe = precision(m.importeCuenta, caja?.moneda || 'PYG');
        // Con previsión elegida, el gasto y su vínculo se registran juntos; superar el límite solo avisa (igual que familiar).
        const prevision = vista.previsiones.find(p => p.id === valores.get('presupuesto'));
        const mesPago = fecha.slice(0, 7);
        const consumoMes = prevision?.consumidoPorMes?.[mesPago] || 0;
        const datosGasto = { fecha, idempotencia: modal.idempotencia, cuentaId: cajaId, importe, concepto, medio: valores.get('medio'), comprobante: comprobanteGuardado, tasaBase: caja?.moneda === 'PYG' ? null : caja?.tasa_base, pedirReposicion: valores.has('reposicion') };
        hecho = await operar(v => ({ ...v, movimientos: [m, ...v.movimientos], cajas: sumarCaja(v.cajas, cajaId, -importe), previsiones: v.previsiones.map(p => p.id === prevision?.id ? { ...p, consumido: p.consumido + (mesPago === fechaLocal().slice(0, 7) ? m.monto : 0), consumidoPorMes: { ...p.consumidoPorMes, [mesPago]: consumoMes + m.monto } } : p) }),
          () => prevision ? registrarGastoPrevisionOrg(espacioId, { ...datosGasto, previsionId: prevision.id }) : registrarMovimientoCajaOrg(espacioId, { ...datosGasto, tipo: 'pago' }),
          valores.has('reposicion') ? 'Gasto guardado · Reposición solicitada' : 'Guardado con éxito');
        if (hecho && prevision && consumoMes + m.monto > prevision.monto) toast(`¡Límite superado en la previsión "${prevision.nombre}" para ${mesPago}!`, { icon: '⚠️', duration: 5000 });
      }
    } else if (tipo === 'cuentaCobrar') {
      const cliente = valores.get('persona') || valores.get('nombrePersona');
      const tipoPlan = valores.get('tipoPlan') || 'unica';
      hecho = await operar(v => v,
        () => tipoPlan === 'unica'
          ? guardarCuentaPorCobrarOrg(espacioId, { cliente, concepto: valores.get('concepto'), monto, vencimiento: valores.get('vencimiento'), frecuencia: 'unica' })
          : crearPlanCobroOrg(espacioId, { cliente, concepto: valores.get('concepto'), monto, vencimiento: valores.get('vencimiento'), tipo: tipoPlan, cantidad: tipoPlan === 'cuotas' ? Number(valores.get('cantidadCuotas')) : null }),
        tipoPlan === 'cuotas' ? 'Proyecto dividido en cuotas' : tipoPlan === 'mensual' ? 'Mensualidad creada' : 'Guardado con éxito');
    } else if (tipo === 'programar') {
      // Etapa 1e: sueldo o ingreso programado real (antes se guardaba como cuenta por cobrar mensual).
      const descuento = desformatearInput(valores.get('descuento') || '') || 0;
      hecho = await operar(v => v, () => guardarIngresoProgramadoOrg(espacioId, { id: modal.datos?.id || null, descripcion: valores.get('concepto'), monto, dia: Number(valores.get('dia')) || 1, cajaId,
        beneficiarioUsuarioId: usuarioPorClave[valores.get('responsable')] || null, montoDescuento: precision(descuento, caja?.moneda || 'PYG'), conceptoDescuento: descuento > 0 ? valores.get('conceptoDescuento') : null }),
        modal.datos?.id ? 'Ingreso programado actualizado' : 'Ingreso programado');
    } else if (tipo === 'caja') {
      const principal = valores.has('principal');
      const monedaCaja = valores.get('moneda') || 'PYG';
      hecho = await operar(v => ({ ...v, cajas: [...v.cajas.map(c => ({ ...c, principal: principal ? false : c.principal })), { id: clave(), nombre: valores.get('nombre'), responsable: valores.get('responsable'), principal, moneda: monedaCaja, tasa_base: Number(valores.get('tasa')) || 1, saldo: 0 }] }),
        () => crearCajaOrg(espacioId, { nombre: valores.get('nombre'), moneda: monedaCaja, responsableMiembroId: miembroPorClave[valores.get('responsable')], esPrincipal: principal, tasaBase: monedaCaja === 'PYG' ? null : Number(valores.get('tasa')) }),
        'Guardado con éxito');
    } else if (tipo === 'cobro') {
      const cliente = modal.datos;
      if (cliente.estado === 'Cobrado') return;
      const cantidadMeses = Number(valores.get('meses')) || 1;
      const montoTotal = cliente.monto * cantidadMeses;
      const tasaCliente = cliente.moneda === 'PYG' ? 1 : Number(valores.get('tasa'));
      const importe = precision(montoTotal * tasaCliente / (caja?.moneda === 'PYG' ? 1 : caja?.tasa_base || 1), caja?.moneda || 'PYG');
      const conceptoCobro = cantidadMeses > 1 ? `${cliente.concepto} · ${cantidadMeses} meses` : cliente.concepto;
      const ejecutarCobro = () => cantidadMeses > 1
        ? cobrarMesesCuentaPorCobrarOrg(espacioId, { fecha, idempotencia: modal.idempotencia, id: cliente.id, cantidadMeses, cuentaId: cajaId, medio: valores.get('medio'), comprobante: comprobanteGuardado, tasaBase: cliente.moneda === 'PYG' ? null : tasaCliente })
        : cobrarCuentaPorCobrarOrg(espacioId, { fecha, idempotencia: modal.idempotencia, id: cliente.id, cuentaId: cajaId, medio: valores.get('medio'), comprobante: comprobanteGuardado, tasaBase: cliente.moneda === 'PYG' ? null : tasaCliente });
      hecho = await operar(v => ({ ...v, clientes: v.clientes.map(c => c.id === cliente.id ? { ...c, estado: 'Cobrado' } : c), cajas: sumarCaja(v.cajas, cajaId, importe), movimientos: [nuevoMovimiento({ fecha, concepto: conceptoCobro, monto: montoTotal, moneda: cliente.moneda || 'PYG', categoria: 'Ingresos', evento: 'Ingresos', caja: cajaId, tipo: 'Ingreso' }), ...v.movimientos] }),
        ejecutarCobro,
        cantidadMeses > 1 ? `${cantidadMeses} mensualidades cobradas en un movimiento` : 'Cobro registrado');
    } else if (tipo === 'reponer') {
      const r = modal.datos;
      hecho = await operar(v => ({ ...v, reposiciones: v.reposiciones.map(x => x.id === r.id ? { ...x, estado: 'Enviado' } : x) }),
        () => reponerDeudaOrg(espacioId, { idempotencia: modal.idempotencia, id: r.id, medio: valores.get('medio'), comprobante: comprobanteGuardado }), 'Reposición enviada');
    } else if (tipo === 'evento') {
      const involucrados = valores.getAll('integrantes');
      hecho = await operar(v => ({ ...v, eventos: [...v.eventos, { id: clave(), nombre: valores.get('nombre'), tipo: valores.get('tipo'), fecha: valores.get('fecha'), involucrados, gastos: [] }] }),
        () => crearEventoOrg(espacioId, { nombre: valores.get('nombre'), tipo: valores.get('tipo'), fecha: valores.get('fecha'), participantes: involucrados.map(k => usuarioPorClave[k]) }), 'Guardado con éxito');
    } else if (tipo === 'invitacion') {
      const rol = valores.get('rol');
      const esVigente = vigenciaContexto();
      const correo = valores.get('correo')?.trim();
      const r = correo ? await invitarPorCorreo(espacioId, plantillaDeRol(rol), correo) : await crearInvitacion(espacioId, plantillaDeRol(rol), 1);
      if (!esVigente()) return;
      if (r.error) { avisarError(r.error); return; }
      const token = correo ? r.data : r.data?.[0];
      if (!token?.token) { avisarError(new Error('No se pudo crear la invitación.')); return; }
      setInvitacion({ correo, enviado: token.enviado, codigo: token.token, rol, enlace: `${window.location.origin}/invitacion#token=${token.token}`, vence: new Date(token.vence_at).toLocaleDateString('es-PY') });
      return;
    } else if (tipo === 'deuda') {
      const debito = valores.has('debito');
      hecho = await operar(v => v, () => guardarDeudaOrg(espacioId, { id: modal.datos?.id || null, titulo: valores.get('concepto'), monto, vencimiento: valores.get('fecha'), debitoAutomatico: debito, cajaDebitoId: debito ? cajaId : null, moneda: valores.get('moneda') || 'PYG', comprobanteUrl: rutaAdjunto }), 'Guardado con éxito');
    }
    if (hecho) setModal(null);
  }

  async function aplicarAuditoria(anular) {
    const m = movimientos.find(v => v.id === modal.datos.id);
    if (!m || m.anulado) return;
    const { registro, deltas } = calcularAjusteMovimiento(m, desformatearInput(montoEditar), motivoReversion, actor, anular);
    const cajaOrigen = cajaDe(m.caja);
    const nuevoImporte = anular ? null : precision(m.importeCuenta * registro.monto / m.monto, cajaOrigen?.moneda || 'PYG');
    const hecho = await operar(v => ({ ...v, movimientos: v.movimientos.map(x => x.id === m.id ? registro : x), cajas: v.cajas.map(c => ({ ...c, saldo: c.saldo + deltas.filter(d => d.caja === c.id).reduce((s, d) => s + d.monto, 0) })) }),
      () => m.compraId
        ? ajustarCompraTarjetaOrg(espacioId, { compraId: m.compraId, motivo: motivoReversion, nuevoMonto: anular ? null : registro.monto })
        : ajustarMovimientoCajaOrg(espacioId, { idempotencia: clave(), operacionId: m.id, motivo: motivoReversion, nuevoImporte }),
      anular ? 'Registro anulado · Saldo ajustado' : 'Registro ajustado');
    if (hecho) setModal(null);
  }

  async function registrarGastoIA(datos) {
    const cajaId = obtenerCajaUsuario(cajas, usuarioActual);
    const caja = cajaDe(cajaId);
    // La IA puede detectar USD o BRL: sin cotización el gasto no se puede convertir a PYG (antes fallaba).
    const monedaIA = datos.moneda || 'PYG';
    const tasa = monedaIA === 'PYG' ? 1 : Number(datos.tasa_cambio) || await obtenerCotizacion(monedaIA, 'PYG');
    if (!(tasa > 0)) throw new Error('No se pudo obtener la cotización. Cargá el gasto con Gasto rápido.');
      const m = normalizarMovimientoCaja(nuevoMovimiento({ concepto: datos.concepto, monto: Number(datos.monto), moneda: monedaIA, tasa, caja: cajaId, tipo: 'Egreso', normalizado: false }), cajas);
      const importe = precision(m.importeCuenta, caja?.moneda || 'PYG');
      await operar(v => ({ ...v, movimientos: [m, ...v.movimientos], cajas: sumarCaja(v.cajas, cajaId, -importe) }), () => registrarMovimientoCajaOrg(espacioId, { idempotencia: clave(), tipo: 'pago', cuentaId: cajaId, importe, concepto: datos.concepto, tasaBase: caja?.moneda === 'PYG' ? null : caja?.tasa_base }), 'Guardado con éxito');
  }

  const aprobar = (eventoId, ids) => operar(v => ({ ...v, eventos: v.eventos.map(e => e.id === eventoId ? { ...e, gastos: e.gastos.map(g => ids.includes(g.id) && g.estado === 'Pendiente de OK' ? { ...g, estado: `OK por ${actor}` } : g) } : e) }),
    () => aprobarGastosEventoOrg(espacioId, eventoId, ids), 'Gastos aprobados');
  const transferir = (eventoId, ids) => operar(v => ({ ...v, eventos: v.eventos.map(e => e.id === eventoId ? { ...e, gastos: e.gastos.map(g => ids.includes(g.id) ? { ...g, estado: 'Transferido' } : g) } : e) }),
    () => transferirGastosEventoOrg(espacioId, { idempotencia: clave(), eventoId, ids }), 'Transferencia registrada');

  const selectorEspacio = <Select aria-label="Organización activa" value={espacioId} onChange={e => {
    if (e.target.value === '__crear-organizacion__') { navigate('/crear-organizacion'); return; }
    if (e.target.value !== espacioId) onSeleccionarEspacio?.(e.target.value);
  }}>{(espacios.length ? espacios : [{ id: espacioId, nombre: activo.nombre }]).map(e => <option key={e.id} value={e.id}>{e.nombre}</option>)}<option value="__crear-organizacion__">Crear organización</option></Select>;
  const pendientesRevision = eventos.flatMap(e => e.involucrados.includes(actor) ? [] : e.gastos.filter(g => g.estado === 'Pendiente de OK').map(g => ({ ...g, evento: e.nombre })));
  const reposicionesAbiertas = vista.reposiciones.filter(r => r.estado !== 'Recibido');
  const avisosSinLeer = vista.avisos.filter(a => !a.leido).length;
  const cantidadAvisos = pendientesRevision.length + reposicionesAbiertas.length + avisosSinLeer;
  // Al abrir la campana se marcan leídos los avisos guardados (las tareas pendientes siguen hasta resolverse).
  const abrirAvisos = () => {
    setAvisos(true);
    setAvisosNuevos(vista.avisos.filter(a => !a.leido).map(a => a.id));
    if (avisosSinLeer) cambiarVista(v => ({ ...v, avisos: v.avisos.map(a => ({ ...a, leido: true })) }), async () => { const r = await marcarAvisosLeidosOrg(espacioId); if (r?.error) throw r.error; return r; }).catch(() => {});
  };
  const notificaciones = <IconButton etiqueta={`Notificaciones (${cantidadAvisos} sin leer)`} onClick={abrirAvisos} className={styles.notificaciones}><Bell size={18} />{cantidadAvisos > 0 && <span className={styles.punto} />}</IconButton>;
  const reposicionModal = modal?.tipo === 'reponer' ? { titulo: modal.datos.titulo, titular: modal.datos.titular, caja: modal.datos.caja, monto: modal.datos.monto } : undefined;

  // Formularios de deudas: son páginas completas (FormPage) y reemplazan la pantalla dentro del área principal.
  const formularioDeuda = modal?.tipo === 'prevision' ? <ModalPrevision prevision={modal.datos} usuarioActual={usuarioActual} datosHogar={datosHogar} monedaGlobal="PYG" onClose={cerrar} onGuardado={() => { cerrar(); refrescar(); }}
      destinatarios={[{ valor: '', etiqueta: 'Todo el equipo (Compartido)' }, ...personas.map(clave => ({ valor: usuarioPorClave[clave], etiqueta: clave }))]}
      alGuardar={v => exigir(guardarPrevisionOrg(espacioId, { id: modal.datos?.id || null, nombre: v.nombre, monto: v.monto, responsableUsuarioId: v.destinatario || null }))} />
    : modal?.tipo === 'pagoFijo' ? <ModalPagarFijo gastoFijoAPagar={modal.datos} usuarioActual={usuarioActual} datosHogar={datosHogar} cajas={cajas} onClose={cerrar} onGuardado={() => { cerrar(); refrescar(); }} onEditarMedioPago={item => abrir('medioPago', item)}
      alGuardar={v => exigir(pagarDeudaOrg(espacioId, { fecha: v.fecha, idempotencia: modal.idempotencia, id: modal.datos.id, cuentaId: v.cajaId, medio: v.medio, importe: precision(v.monto, modal.datos.moneda) }))} />
    : modal?.tipo === 'medioPago' ? <ModalMedioPago item={modal.datos} tipo="deuda" onClose={cerrar} onGuardado={() => { cerrar(); refrescar(); }}
      alGuardar={v => exigir(actualizarMedioPagoDeudaOrg(espacioId, { id: modal.datos.id, ...v }))} />
    : modal?.tipo === 'deudaFinanciera' ? <ModalDeuda deudaEditando={modal.datos} tiposPermitidos={!modal.datos ? ['fija', 'flexible', 'tarjeta_credito'] : modal.datos.tipo === 'tarjeta_credito' ? ['tarjeta_credito'] : ['fija', 'flexible']} usuarioActual={usuarioActual} datosHogar={datosHogar} monedaGlobal={moneda} saludFinanciera={{ ingresos: 0, carga: 0, indice: 0 }} cajas={cajas} onClose={cerrar} onGuardado={() => { cerrar(); refrescar(); }}
      alGuardar={v => exigir(v.tipo === 'tarjeta_credito'
        ? guardarTarjetaOrg(espacioId, { id: v.id, titulo: v.titulo, linea: v.linea, diaCierre: v.diaCierre, diaVencimiento: v.diaVencimiento, tasaInteres: v.tasaInteres, nroTarjeta: v.nroTarjeta.replace(/\D/g, '').slice(-4) || null, saldoInicial: v.montoTotal, moneda: v.moneda })
        : guardarPrestamoOrg(espacioId, { id: v.id, titulo: v.titulo, flexible: v.tipo === 'flexible', montoCuota: precision(v.montoCuota, v.moneda), cantidadCuotas: v.cantidadCuotas, primerVencimiento: primerVencimientoPrestamo(v), cuotasPagadas: v.cuotasPagadas, tasaInteres: v.tasaInteres, cargos: precision(v.cargos || 0, v.moneda), moneda: v.moneda }))} /> : modal?.tipo === 'compraTarjeta' ? <ModalCompra compraSeleccionada={modal.datos} usuarioActual={usuarioActual} datosHogar={datosHogar} onClose={cerrar} onGuardado={() => { cerrar(); refrescar(); }}
      alGuardar={v => exigir(registrarCompraTarjetaOrg(espacioId, { deudaId: modal.datos.id, concepto: v.concepto, monto: v.monto }))} /> : modal?.tipo === 'pagoCuota' ? <ModalAbono pagoSeleccionado={modal.datos} onEditarMedioPago={item => abrir('medioPago', item)} usuarioActual={usuarioActual} datosHogar={datosHogar} monedaGlobal={modal.datos.maestra.moneda} onClose={cerrar} onGuardado={() => { cerrar(); refrescar(); }}
      alGuardar={v => exigir(pagarCuotaDeudaOrg(espacioId, { fecha: v.fecha, idempotencia: modal.idempotencia, cuotaId: v.cuota.id, importe: precision(v.monto, v.maestra.moneda) }))} /> : null;
  return <div className={`prototipo ${styles.aplicacion}`}>
    <Sidebar datosHogar={datosHogar} usuarioActual={usuarioActual} activeTab={pantalla} setActiveTab={navegar} secciones={SECCIONES_ORGANIZACION} selectorEspacio={selectorEspacio} onEditarPerfil={abrirModalPerfil} />
    <div className={styles.contenedor}>
      <HeaderMovil selectorEspacio={selectorEspacio} datosHogar={datosHogar} usuarioActual={usuarioActual} acciones={notificaciones} onEditarPerfil={abrirModalPerfil} />
      <header className={styles.breadcrumb}><div className={styles.ruta}><Building2 size={15} /><span>{activo.nombre}</span><span className={styles.separador}>/</span><span className={styles.actual}>{actual.label}</span></div><div className={styles.contexto}><EntradaRapida onGasto={() => abrir('gasto')} onIngreso={() => { navegar('ingresos'); abrir('cuentaCobrar'); }} onEvento={() => { navegar('eventos'); abrir('evento'); }} onNavegar={navegar} /><Button variante="secondary" tamano="sm" aria-label={temaOscuro ? 'Cambiar a modo claro' : 'Cambiar a modo oscuro'} onClick={() => setTemaOscuro(t => !t)}>{temaOscuro ? 'Modo claro' : 'Modo oscuro'}</Button><div className={styles.soloEscritorio}>{notificaciones}</div></div></header>
      <main className={styles.principal}>
        {formularioDeuda || <>
        <div className={styles.encabezado}><div><h1 className={styles.titulo}>{saludo?.titulo || actual.label}</h1><p className={styles.subtitulo}>{saludo?.frase || subtitulos[pantalla]}</p></div><div className={styles.herramientas}>
          {pantalla === 'inicio' ? <><Cotizacion moneda={moneda} /><Select aria-label="Moneda" className={styles.selectorCorto} value={moneda} onChange={e => setMoneda(e.target.value)}><option value="PYG"> PYG</option><option value="USD"> USD</option><option value="BRL"> BRL</option></Select>{!soloVer && <Button variante="secondary" onClick={() => setMagico(true)}><Sparkles size={16} />Gasto IA (Voz/Foto)</Button>}<Button variante="secondary" onClick={() => setAsistente(true)}><Bot size={16} />Asistente IA</Button>{esSuperadmin && <Button variante="secondary" onClick={() => setPanelSuperadmin(true)}><Building2 size={16} />Superadmin</Button>}{!soloVer && <Button onClick={() => abrir('gasto')}><Plus size={16} />Gasto rápido</Button>}</> : <span className={styles.secundario}>{mesActual()}</span>}
        </div></div>
        {pantalla === 'inicio' && <Inicio organizacion={{ cajas, movimientos, clientes, deudas: [], moneda, actor, perfiles, reposicionPorCaja: vista.reposicionPorCaja, porReponer: vista.porReponer, vencimientos: vista.vencimientos, reposicionDestacada: vista.reposicionDestacada, salud: vista.salud, hoy: new Date(), onTransferir: soloVer ? undefined : () => abrir('transferencia'), onNuevaCaja: soloVer ? undefined : () => abrir('caja'), onReponer: () => navegar('cuentas'), onNavegar: navegar }} />}
        {pantalla === 'historial' && <Historial organizacion={{ movimientos, cajas, perfiles, pendienteReponer: vista.porReponer, integrantes: personas, eventosFiltro: [...eventos.map(e => e.nombre), 'Gastos Diarios', 'Ingresos'], nombreCaja: id => (cajaDe(id)?.nombre || '').replace(/^Caja\s+/i, ''), movimientoResaltadoId, onComprobante: m => abrir('comprobante', m), onEditar: soloVer ? undefined : m => abrirAuditoria(m), onRevertir: soloVer ? undefined : m => abrirAuditoria(m, true) }} />}
        {pantalla === 'ingresos' && <Ingresos organizacion={{ clientes, programados: vista.programados, historialSalarios: vista.historialSalarios, usuarioActual, datosHogar, movimientos, actor, hoy: new Date(), detalleVencidas: vista.detalleVencidas, onRegistrar: () => abrir('cuentaCobrar'), onCobrar: c => abrir('cobro', c), onProgramar: () => abrir('programar'), onEditar: p => abrir('programar', p?.id ? p : undefined), onEliminarProgramado: id => abrir('archivarProgramado', vista.programados.find(p => p.id === id)), onCobrarProgramado: p => operar(v => ({ ...v, programados: v.programados.map(x => x.id === p.id ? { ...x, cobradoEsteMes: true } : x) }), () => acreditarIngresoProgramadoOrg(espacioId, { idempotencia: clave(), id: p.id }), 'Ingreso acreditado'), onAnularIngreso: id => { const m = movimientos.find(v => v.id === id); if (m) abrirAuditoria(m, true); }, onNuevaCuenta: () => abrir('cuentaCobrar'), onEditarCuenta: c => { setMontoEditar(formatarInput(String(c.monto))); abrir('editarPendiente', { ...c, origen: 'cuenta' }); }, onEliminarCuenta: c => abrir('eliminarPendiente', { ...c, origen: 'cuenta' }), onCancelarPlan: c => abrir('cancelarPlanCobro', c) }} />}
        {pantalla === 'cuentas' && <Cuentas organizacion={{ deudas: [], usuarios: [], actor, demo: false, reposiciones: vista.reposiciones, kpis: vista.kpisDeudas, fijos: vista.fijos, archivadas: vista.archivadas, onReponer: r => abrir('reponer', r), onRecibir: r => operar(v => ({ ...v, reposiciones: v.reposiciones.map(x => x.id === r.id ? { ...x, estado: 'Recibido' } : x) }), () => confirmarRecepcionDeudaOrg(espacioId, { idempotencia: clave(), id: r.id }), 'Recepción confirmada'), tarjetasCredito: vista.tarjetas, prestamos: vista.prestamos, usuarioActual, datosHogar, onNuevoFijo: () => abrir('deuda'), previsiones: vista.previsiones, onNuevaPrevision: () => abrir('prevision'), onEditarPrevision: p => abrir('prevision', p), onEliminarPrevision: id => abrir('archivarPrevision', vista.previsiones.find(p => p.id === id)), accionesTarjeta: {
          onComprar: d => abrir('compraTarjeta', d),
          onPagar: (cuota, d) => abrir('pagoCuota', { cuota, maestra: d }),
          onCerrarCiclo: (d, cuota) => abrir('cerrarCiclo', { d, cuota }),
          onDeshacerCierre: d => abrir('deshacerCierre', { d }),
          onEditar: d => abrir('deudaFinanciera', d),
          onEliminar: d => abrir('archivarDeuda', { id: d.id, concepto: d.titulo }),
          // Último pago vigente de la deuda (los movimientos vienen del más reciente al más antiguo).
          onAuditarPago: d => { const ops = new Set(d.operaciones || []); const m = movimientos.find(x => !x.anulado && ops.has(x.id)); if (m) abrirAuditoria(m); else navegar('historial'); },
          onVerMovimiento: opId => { setMovimientoResaltadoId(opId); navegar('historial'); },
        }, // El débito automático se confirma manualmente; la tasa se fija en ese momento.
        onPagarFijo: d => d.debito_automatico ? abrir('debitarFijo', d) : abrir('pagoFijo', d), onVerComprobanteFijo: d => abrir('comprobante', { concepto: d.concepto, comprobanteUrl: d.comprobanteUrl }), onMedioPago: item => abrir('medioPago', item), onEditarFijo: d => abrir('deuda', d), onEliminarFijo: id => abrir('archivarDeuda', vista.fijos.find(f => f.id === id)), onNueva: () => abrir('deudaFinanciera'), onDetalle: () => {} }} />}
        {pantalla === 'eventos' && <EventosOrganizacion eventos={eventos} actor={actor} perfiles={perfiles} roles={roles} soloLectura={soloVer} onNuevo={() => abrir('evento')} onEditar={accionEvento} onEliminar={(e, g) => accionEvento(e, g, true)} onEliminarEvento={ev => { setMotivoReversion(''); abrir('eliminarEvento', ev); }} onComprobante={g => abrir('comprobante', g)} onAprobar={aprobar} onTransferir={transferir} />}
        {pantalla === 'equipo' && <EquipoOrganizacion roles={roles} cajas={cajas} actor={actor} perfiles={perfiles} onRol={rolActual !== 'Admin' ? undefined : (nombre, rol) => operar(v => ({ ...v, roles: { ...v.roles, [nombre]: rol } }), () => actualizarMiembro(espacioId, miembroPorClave[nombre], { plantilla: plantillaDeRol(rol) }), 'Permiso guardado')} onInvitar={soloVer ? undefined : () => { setInvitacion(null); abrir('invitacion'); }} onEditarPerfil={abrirModalPerfil} onEliminar={rolActual === 'Admin' ? nombre => abrir('eliminarMiembro', nombre) : undefined}
          invitaciones={rolActual === 'Admin' ? vista.invitaciones : undefined} onRevocarInvitacion={i => abrir('revocarInvitacion', i)} nombreOrganizacion={activo.nombre}
          onRenombrar={rolActual === 'Admin' ? () => { setMotivoReversion(activo.nombre); abrir('renombrarOrganizacion'); } : undefined} onSalir={() => abrir('salirOrganizacion')} />}
        </>}
      </main>
      <div className={styles.barraMovil}><Navegacion activeTab={pantalla} setActiveTab={navegar} secciones={SECCIONES_ORGANIZACION} ocultarAvisos /></div>
    </div>
    {modal?.tipo === 'transferencia' && <Modal titulo="Transferir / Cambiar moneda" ancho="xl" onClose={cerrar}><PantallaNuevaTransferencia onClose={cerrar} cuentas={cajas.map(c => ({ ...c, activa: true }))} alTransferir={async payload => { if (await operar(v => ({ ...v, cajas: sumarCaja(sumarCaja(v.cajas, payload.cuentaOrigenId, -payload.importeOrigen), payload.cuentaDestinoId, payload.importeDestino) }), () => transferirOrg(espacioId, payload), 'Transferencia registrada')) cerrar(); }} /></Modal>}
    {['reversion', 'editarMovimiento'].includes(modal?.tipo) && <Modal titulo={modal.tipo === 'reversion' ? 'Anular / Eliminar' : 'Editar / Ajustar'} onClose={cerrar}><form className={styles.formulario} onSubmit={async e => { e.preventDefault(); try { await aplicarAuditoria(modal.tipo === 'reversion'); } catch (err) { avisarError(err); } }}><p className={styles.nombre}>{modal.datos.concepto}</p><p className={styles.texto}>Este registro ya impactó en el saldo de la caja. Para modificarlo o anularlo, indicá el motivo; el saldo de la caja se ajustará automáticamente y quedará registrado el cambio.</p>{modal.tipo !== 'reversion' && <Field label="Nuevo monto">{props => <Input {...props} inputMode="numeric" value={montoEditar} onChange={e => setMontoEditar(formatarInput(e.target.value))} required />}</Field>}<Field label="Motivo">{props => <Input {...props} value={motivoReversion} onChange={e => setMotivoReversion(e.target.value)} required />}</Field><div className={styles.acciones}><Button variante="secondary" onClick={cerrar}>Cancelar</Button><Button type="submit">{modal.tipo === 'reversion' ? 'Confirmar reversión' : 'Guardar monto'}</Button></div></form></Modal>}
    {['editarPendiente', 'eliminarPendiente'].includes(modal?.tipo) && <Modal titulo={modal.tipo === 'eliminarPendiente' ? 'Eliminar registro pendiente' : 'Editar registro pendiente'} onClose={cerrar}><form className={styles.formulario} onSubmit={async e => {
        e.preventDefault();
        const d = modal.datos;
        const eliminar = modal.tipo === 'eliminarPendiente';
        const datosFormulario = new FormData(e.currentTarget);
        const cambio = { concepto: datosFormulario.get('concepto'), monto: desformatearInput(montoEditar) };
        if (d.origen === 'cuenta') cambio.vencimiento = datosFormulario.get('vencimiento');
        if (!eliminar && !(cambio.monto > 0)) return;
        const hecho = d.origen === 'cuenta'
          ? await operar(v => ({ ...v, clientes: eliminar ? v.clientes.filter(c => c.id !== d.id) : v.clientes.map(c => c.id === d.id ? { ...c, ...cambio } : c) }),
            () => eliminar ? eliminarCuentaPorCobrarOrg(espacioId, d.id) : guardarCuentaPorCobrarOrg(espacioId, { id: d.id, cliente: d.nombre, concepto: cambio.concepto, monto: cambio.monto, vencimiento: cambio.vencimiento || d.vencimiento, frecuencia: d.frecuencia, moneda: d.moneda }), 'Guardado')
          : await operar(v => ({ ...v, eventos: v.eventos.map(ev => ev.id === d.eventoId ? { ...ev, gastos: eliminar ? ev.gastos.filter(g => g.id !== d.id) : ev.gastos.map(g => g.id === d.id ? { ...g, ...cambio, estado: 'Pendiente de OK' } : g) } : ev) }),
            () => editarGastoEventoOrg(espacioId, { id: d.id, concepto: cambio.concepto, monto: cambio.monto, eliminar }), 'Guardado');
        if (hecho) cerrar();
      }}>{modal.tipo === 'eliminarPendiente' ? <p className={styles.texto}>¿Eliminar {modal.datos.concepto}? Este registro todavía no movió el saldo de una caja.{modal.datos.origen === 'evento' ? ' Queda anulado y visible en el evento, con quién lo eliminó.' : ''}</p> : <><Field label="Concepto">{props => <Input {...props} name="concepto" defaultValue={modal.datos.concepto} required />}</Field><Field label={modal.datos.totalCuotas ? `Importe · cuota ${modal.datos.numeroCuota} de ${modal.datos.totalCuotas}` : 'Monto'}>{props => <Input {...props} inputMode="decimal" value={montoEditar} onChange={e => setMontoEditar(formatarInput(e.target.value))} required />}</Field>{modal.datos.origen === 'cuenta' && <Field label="Fecha de vencimiento">{props => <Input {...props} type="date" name="vencimiento" defaultValue={modal.datos.vencimiento} required />}</Field>}{modal.datos.totalCuotas && <p className={styles.texto}>Podés ajustar el importe de esta cuota por redondeo y cambiar su vencimiento. Las demás cuotas no se modificarán.</p>}</>}<div className={styles.acciones}><Button variante="secondary" onClick={cerrar}>Cancelar</Button><Button type="submit">{modal.tipo === 'eliminarPendiente' ? 'Eliminar' : 'Guardar cambios'}</Button></div></form></Modal>}
    {modal?.tipo === 'cancelarPlanCobro' && <Modal titulo="Cancelar mensualidad" onClose={cerrar}><form className={styles.formulario} onSubmit={async e => {
        e.preventDefault();
        const hecho = await operar(v => v, () => cancelarPlanCobroOrg(espacioId, modal.datos.planId), 'Mensualidad cancelada');
        if (hecho) cerrar();
      }}><p className={styles.nombre}>{modal.datos.nombre} · {modal.datos.concepto}</p><p className={styles.texto}>Se detendrán los próximos vencimientos. Las facturas que ya se generaron seguirán pendientes de cobro.</p><div className={styles.acciones}><Button variante="secondary" onClick={cerrar}>Volver</Button><Button type="submit">Confirmar cancelación</Button></div></form></Modal>}
    {modal?.tipo === 'eliminarEvento' && <Modal titulo="Eliminar evento" onClose={cerrar}><form className={styles.formulario} onSubmit={async e => {
        e.preventDefault();
        const ev = modal.datos;
        const conImpacto = ev.gastos.some(g => g.movimientoId && g.estado !== 'Anulado');
        if (conImpacto && !motivoReversion.trim()) return;
        if (await operar(v => ({ ...v, eventos: v.eventos.filter(item => item.id !== ev.id) }), () => eliminarEventoOrg(espacioId, { idempotencia: clave(), eventoId: ev.id, motivo: conImpacto ? motivoReversion : null }), conImpacto ? 'Evento eliminado · Saldos revertidos' : 'Evento eliminado')) cerrar();
      }}><p className={styles.nombre}>{modal.datos.nombre}</p><p className={styles.texto}>{modal.datos.gastos.some(g => g.movimientoId && g.estado !== 'Anulado') ? 'Este evento tiene gastos transferidos. Indicá el motivo para anular sus transferencias y restaurar las cajas antes de eliminarlo.' : '¿Eliminar este evento y sus gastos pendientes? Todavía no impactó en ninguna caja.'}</p>{modal.datos.gastos.some(g => g.movimientoId && g.estado !== 'Anulado') && <Field label="Motivo">{props => <Input {...props} value={motivoReversion} onChange={e => setMotivoReversion(e.target.value)} required />}</Field>}<div className={styles.acciones}><Button variante="secondary" onClick={cerrar}>Cancelar</Button><Button type="submit">Confirmar eliminación</Button></div></form></Modal>}
    {modal?.tipo === 'revocarInvitacion' && <Modal titulo="Revocar invitación" onClose={cerrar}><form className={styles.formulario} onSubmit={async e => {
        e.preventDefault();
        if (await operar(v => ({ ...v, invitaciones: v.invitaciones.filter(i => i.id !== modal.datos.id) }), () => revocarInvitacion(espacioId, modal.datos.id), 'Invitación revocada')) cerrar();
      }}><p className={styles.texto}>El enlace de {modal.datos.rol} deja de funcionar. Quienes ya se unieron siguen en el equipo.</p><div className={styles.acciones}><Button variante="secondary" onClick={cerrar}>Cancelar</Button><Button type="submit">Revocar</Button></div></form></Modal>}
    {modal?.tipo === 'renombrarOrganizacion' && <Modal titulo="Renombrar organización" onClose={cerrar}><form className={styles.formulario} onSubmit={async e => {
        e.preventDefault();
        if (await operar(v => v, () => renombrarOrganizacionOrg(espacioId, motivoReversion), 'Organización renombrada')) { cerrar(); await onSeleccionarEspacio?.(espacioId); }
      }}><Field label="Nombre">{props => <Input {...props} value={motivoReversion} onChange={e => setMotivoReversion(e.target.value)} maxLength={80} required />}</Field><div className={styles.acciones}><Button variante="secondary" onClick={cerrar}>Cancelar</Button><Button type="submit">Guardar</Button></div></form></Modal>}
    {modal?.tipo === 'salirOrganizacion' && <Modal titulo="Salir de la organización" onClose={cerrar}><form className={styles.formulario} onSubmit={async e => {
        e.preventDefault();
        // Si sos el único admin con integrantes, el servidor lo impide: primero asigná otro administrador.
        if (await operar(v => v, () => salirDeEspacio(espacioId), 'Saliste de la organización')) { cerrar(); await onRefrescarEspacios?.(); }
      }}><p className={styles.texto}>Dejás de acceder a {activo.nombre}. Tus registros se conservan. Si sos el único administrador, primero asigná otro.</p><div className={styles.acciones}><Button variante="secondary" onClick={cerrar}>Cancelar</Button><Button type="submit">Salir</Button></div></form></Modal>}
    {modal?.tipo === 'archivarProgramado' && <Modal titulo="Eliminar ingreso programado" onClose={cerrar}><form className={styles.formulario} onSubmit={async e => {
        e.preventDefault();
        if (await operar(v => ({ ...v, programados: v.programados.filter(p => p.id !== modal.datos.id) }), () => archivarIngresoProgramadoOrg(espacioId, modal.datos.id), 'Ingreso programado eliminado')) cerrar();
      }}><p className={styles.nombre}>{modal.datos?.descripcion}</p><p className={styles.texto}>Deja de acreditarse cada mes. Los cobros ya registrados siguen en Movimientos.</p><div className={styles.acciones}><Button variante="secondary" onClick={cerrar}>Cancelar</Button><Button type="submit">Eliminar</Button></div></form></Modal>}
    {modal?.tipo === 'archivarPrevision' && <Modal titulo="Eliminar previsión" onClose={cerrar}><form className={styles.formulario} onSubmit={async e => {
        e.preventDefault();
        if (await operar(v => ({ ...v, previsiones: v.previsiones.filter(p => p.id !== modal.datos.id) }), () => archivarPrevisionOrg(espacioId, modal.datos.id), 'Previsión eliminada')) cerrar();
      }}><p className={styles.nombre}>{modal.datos?.nombre}</p><p className={styles.texto}>La previsión deja de mostrarse. Sus gastos siguen en Movimientos.</p><div className={styles.acciones}><Button variante="secondary" onClick={cerrar}>Cancelar</Button><Button type="submit">Eliminar</Button></div></form></Modal>}
    {modal?.tipo === 'archivarDeuda' && <Modal titulo="Eliminar deuda / fijo" onClose={cerrar}><form className={styles.formulario} onSubmit={async e => {
        e.preventDefault();
        const d = modal.datos;
        if (await operar(v => ({ ...v, fijos: v.fijos.filter(f => f.id !== d.id), tarjetas: v.tarjetas.filter(t => t.id !== d.id), prestamos: v.prestamos.filter(t => t.id !== d.id) }), () => archivarDeudaOrg(espacioId, d.id), 'Deuda eliminada')) cerrar();
      }}><p className={styles.nombre}>{modal.datos?.concepto}</p><p className={styles.texto}>La deuda pasa a Archivadas. Sus pagos ya registrados se conservan en Movimientos.</p><div className={styles.acciones}><Button variante="secondary" onClick={cerrar}>Cancelar</Button><Button type="submit">Eliminar</Button></div></form></Modal>}
    {modal?.tipo === 'cerrarCiclo' && (() => { const { saldoPendiente, interesGenerado } = calcularSaldoEInteres(modal.datos.d, modal.datos.cuota); return <Modal titulo="Cerrar ciclo de la tarjeta" onClose={cerrar}><form className={styles.formulario} onSubmit={async e => {
        e.preventDefault();
        if (await operar(v => v, () => cerrarCicloTarjetaOrg(espacioId, modal.datos.d.id), 'Ciclo cerrado · Nuevo ciclo iniciado')) cerrar();
      }}><p className={styles.nombre}>{modal.datos.d.titulo}</p><p className={styles.texto}>Saldo no pagado: <Monto valor={saldoPendiente} moneda={modal.datos.d.moneda} />{interesGenerado > 0 && <> · Interés ({modal.datos.d.tasa_interes}%): <Monto valor={interesGenerado} moneda={modal.datos.d.moneda} /></>}. Nuevo saldo inicial: <Monto valor={saldoPendiente + interesGenerado} moneda={modal.datos.d.moneda} />.</p><div className={styles.acciones}><Button variante="secondary" onClick={cerrar}>Cancelar</Button><Button type="submit">Cerrar ciclo</Button></div></form></Modal>; })()}
    {modal?.tipo === 'deshacerCierre' && <Modal titulo="Deshacer cierre" onClose={cerrar}><form className={styles.formulario} onSubmit={async e => {
        e.preventDefault();
        if (await operar(v => v, () => deshacerCierreTarjetaOrg(espacioId, modal.datos.d.id), 'Cierre deshecho')) cerrar();
      }}><p className={styles.nombre}>{modal.datos.d.titulo}</p><p className={styles.texto}>Se elimina el ciclo nuevo y se reactiva el anterior con sus compras.</p><div className={styles.acciones}><Button variante="secondary" onClick={cerrar}>Cancelar</Button><Button type="submit">Deshacer cierre</Button></div></form></Modal>}
    {modal?.tipo === 'eliminarMiembro' && <Modal titulo="Quitar integrante" onClose={cerrar}><form className={styles.formulario} onSubmit={async e => {
        e.preventDefault();
        const nombre = modal.datos;
        if (await operar(v => ({ ...v, roles: Object.fromEntries(Object.entries(v.roles).filter(([k]) => k !== nombre)) }), () => actualizarMiembro(espacioId, miembroPorClave[nombre], { activo: false }), `${nombre} fue quitado del equipo`)) cerrar();
      }}><p className={styles.texto}>¿Quitar a <strong>{modal.datos}</strong> del equipo? Sus movimientos históricos y su caja asociada se conservan para auditoría.</p><div className={styles.acciones}><Button variante="secondary" onClick={cerrar}>Cancelar</Button><Button type="submit">Quitar integrante</Button></div></form></Modal>}
    {modal?.tipo === 'perfil' && <Modal titulo="Perfil y organización" onClose={cerrar}><form className={styles.formulario} onSubmit={async e => {
        e.preventDefault();
        const nombre = perfilForm.nombre.trim() || perfilActual.nombre;
        const cambiarFotoEspacio = rolActual === 'Admin' && perfilForm.fotoOrg !== (vista.fotoEspacio || '');
        const hecho = await operar(v => ({ ...v, perfiles: { ...v.perfiles, [actor]: { nombre, apodo: perfilForm.apodo.trim(), foto: perfilForm.foto } }, fotoEspacio: cambiarFotoEspacio ? perfilForm.fotoOrg : v.fotoEspacio }),
          () => actualizarPerfilOrg(espacioId, { nombre, apodo: perfilForm.apodo.trim(), fotoUrl: perfilForm.foto, fotoEspacioUrl: perfilForm.fotoOrg, cambiarFotoEspacio }), 'Perfil y organización actualizados');
        if (hecho) cerrar();
      }}><div className={styles.contexto}><Avatar nombre={perfilForm.nombre || actor} foto={perfilForm.foto} /><div className={styles.concepto}><p className={styles.nombre}>{perfilForm.nombre || actor} {perfilForm.apodo && <Estado tono="primary">{perfilForm.apodo}</Estado>}</p><p className={styles.secundario}>Integrante activo en {activo.nombre}</p></div></div><Field label="Nombre del usuario">{props => <Input {...props} value={perfilForm.nombre} onChange={e => setPerfilForm(f => ({ ...f, nombre: e.target.value }))} required maxLength={80} />}</Field><Field label="Apodo (aparece como etiqueta al lado del nombre)">{props => <Input {...props} value={perfilForm.apodo} onChange={e => setPerfilForm(f => ({ ...f, apodo: e.target.value }))} placeholder="Ej: @edi o Edi" maxLength={40} />}</Field><div className={styles.contexto}><label className={styles.actor}><Button type="button" variante="secondary" tamano="sm" onClick={() => document.getElementById('input-foto-usuario')?.click()}>Cambiar foto del usuario</Button><input id="input-foto-usuario" aria-label="Foto del usuario" type="file" accept="image/*" style={{ display: 'none' }} onChange={e => { const f = e.target.files?.[0]; if (f) reducirImagen(f).then(foto => setPerfilForm(v => ({ ...v, foto }))).catch(avisarError); }} /></label>{rolActual === 'Admin' && <label className={styles.actor}><Button type="button" variante="secondary" tamano="sm" onClick={() => document.getElementById('input-foto-org')?.click()}>{`Cambiar foto de ${activo.nombre}`}</Button><input id="input-foto-org" aria-label={`Foto de la organización (${activo.nombre})`} type="file" accept="image/*" style={{ display: 'none' }} onChange={e => { const f = e.target.files?.[0]; if (f) reducirImagen(f).then(fotoOrg => setPerfilForm(v => ({ ...v, fotoOrg }))).catch(avisarError); }} /></label>}</div><div className={styles.acciones}><Button variante="secondary" onClick={cerrar}>Cancelar</Button><Button type="submit">Guardar perfil</Button></div></form></Modal>}
    {modal?.tipo === 'debitarFijo' && <ModalDebitoFijo deuda={modal.datos} cajas={cajas} onClose={cerrar} onConfirmar={cotizacion => operar(v => v, () => debitarDeudaOrg(espacioId, { idempotencia: modal.idempotencia, id: modal.datos.id, ...(cotizacion || {}) }), 'Débito registrado')} />}
    {modal && !['transferencia', 'reversion', 'editarMovimiento', 'editarPendiente', 'eliminarPendiente', 'cancelarPlanCobro', 'eliminarEvento', 'eliminarMiembro', 'archivarDeuda', 'perfil', 'deudaFinanciera', 'compraTarjeta', 'pagoCuota', 'pagoFijo', 'debitarFijo', 'medioPago', 'prevision', 'archivarPrevision', 'archivarProgramado', 'revocarInvitacion', 'renombrarOrganizacion', 'salirOrganizacion', 'cerrarCiclo', 'deshacerCierre'].includes(modal.tipo) && (modal.tipo === 'comprobante' ? <Modal titulo="Comprobante" onClose={cerrar} ancho="lg">{modal.datos.comprobanteId ? <VerComprobanteOrg espacioId={espacioId} adjuntoId={modal.datos.comprobanteId} previsualizar /> : modal.datos.comprobanteUrl || modal.datos.url ? <VerAdjuntoOperacionOrg documento={modal.datos} /> : <VistaPreviaComprobante documento={modal.datos} />}</Modal> : <FormulariosPrototipo demo={false} actor={usuarioActual} personas={personas} reposicion={reposicionModal} eventos={eventos} clientes={clientes} previsiones={vista.previsiones} gastos={movimientos.filter(m => m.tipo === 'Egreso')} tipo={modal.tipo} datos={modal.datos} cajas={cajas} invitacion={invitacion} onGuardar={guardar} onClose={cerrar} />)}
    {panelSuperadmin && <Modal titulo="Superadmin · Organizaciones" onClose={() => setPanelSuperadmin(false)} ancho="lg"><Suspense fallback={<p role="status">Cargando…</p>}><SuperadminOrganizaciones /></Suspense></Modal>}
    {asistente && <Modal titulo="Asistente IA" onClose={() => setAsistente(false)} ancho="lg"><Suspense fallback={<p role="status">Cargando…</p>}>
      <AsistenteGemini enModal usuarioActual={usuarioActual} monedaGlobal={moneda} saludFinanciera={vista.salud} {...contextoAsistente(vista)} />
    </Suspense></Modal>}
    {magico && <IngresoMagico isOpen onClose={() => setMagico(false)} monedaGlobal={moneda} onConfirm={datos => registrarGastoIA(datos).catch(avisarError)} />}
    {avisos && <Modal titulo="Notificaciones" onClose={() => setAvisos(false)}><div className={styles.avisos}>{vista.avisos.slice(0, 15).map(a => <div key={a.id} className={styles.aviso} data-tipo={a.tipo}><p className={styles.nombre}>{avisosNuevos.includes(a.id) && <span className={styles.sinLeer} role="img" aria-label="Nuevo" />}{a.titulo}</p><p className={styles.detalle}>{montosOcultos ? enmascararMontos(a.mensaje) : a.mensaje} · {new Date(a.fecha).toLocaleDateString('es-PY', { day: '2-digit', month: 'short' })}</p></div>)}{reposicionesAbiertas.map(r => <div key={r.id} className={styles.aviso}><p className={styles.nombre}>{r.estado === 'Enviado' ? 'Envío por confirmar' : 'Reposición pendiente'}</p><p className={styles.detalle}>{r.titulo} · {<Monto valor={r.monto} />} · {r.titular}</p></div>)}{pendientesRevision.length > 0 && <div className={styles.aviso}><p className={styles.nombre}>Gastos por revisar</p><p className={styles.detalle}>{pendientesRevision.length} gastos esperan tu revisión.</p></div>}{!cantidadAvisos && <p className={styles.texto}>Sin novedades.</p>}<Button className={styles.anchoCompleto} onClick={() => { setAvisos(false); navegar(pendientesRevision.length ? 'eventos' : 'cuentas'); }}>Revisar <ArrowUpRight size={16} /></Button></div></Modal>}
  </div>;
}
