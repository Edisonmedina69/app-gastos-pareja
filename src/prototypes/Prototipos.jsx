import { useEstadoOptimista } from '../shared/hooks/useEstadoOptimista';
import { EntradaRapida } from '../shared/ui/EntradaRapida';
import { feedbackConfirmacion } from '../shared/lib/feedback';
import styles from "./Prototipos.module.css";
import { Monto } from "../shared/ui/Monto";
import { calcularAjusteMovimiento } from '../features/organizacion/lib/auditoria';
import { obtenerCajaUsuario, normalizarMovimientoCaja } from '../shared/lib/cajas';
import { Cotizacion } from '../shared/ui/Cotizacion';
import { formatarInput, desformatearInput } from '../shared/lib/formatters';
import { PantallaNuevaTransferencia } from '../features/organizacion/components/TesoreriaOrg';
import { actualizarGasto, insertarGastos } from '../services/gastos.service';
import { actualizarIngreso, insertarIngresos } from '../services/ingresos.service';
import { Field, Input } from '../shared/ui';
import { useNavigate } from 'react-router-dom';
import { iniciarControladores, leerControladores, guardarContextoDeuda, guardarContextoIngreso, anotarCajaMovimiento } from '../../qa/controladores-prototipo';
import { useEffect, useRef, useState } from 'react';
import { Toaster } from 'react-hot-toast';
import { Bell, Plus, Sparkles, Building2, ArrowUpRight } from '../shared/ui/Iconos';
import Sidebar from '../app/layout/Sidebar';
import HeaderMovil from '../app/layout/HeaderMovil';
import Navegacion from '../app/layout/Navegacion';
import { SECCIONES_ORGANIZACION } from '../app/navegacion';
import Inicio from '../features/dashboard/components/Inicio';
import Historial from '../features/historial/components/Historial';
import Ingresos from '../features/ingresos/components/Ingresos';
import Cuentas from '../features/deudas/components/Cuentas';
import IngresoMagico from '../features/dashboard/components/IngresoMagico';
import EventosOrganizacion from '../features/organizacion/components/EventosOrganizacion';
import EquipoOrganizacion from '../features/organizacion/components/EquipoOrganizacion';
import { VistaPreviaComprobante } from '../features/organizacion/components/ComprobanteOrg';
import { Button, IconButton, Select, Modal } from '../shared/ui';
import { Estado, Avatar } from '../features/organizacion/components/FinanzasUI';
import { avisarExito, avisarError, opcionesToaster } from '../shared/lib/avisos';
import { personas, usuarios, perfilesIniciales, logosEspaciosIniciales, cajasIniciales, movimientosIniciales, clientesIniciales, programadosIniciales, deudaInicial, eventosIniciales } from './datos';
import FormulariosPrototipo from './FormulariosPrototipo';
import '../index.css';

const subtitulos = {
  inicio: 'El pulso de tu organización.',
  historial: 'Cada entrada y salida, con su historia.',
  ingresos: 'Lo que cobraste y lo que viene.',
  cuentas: 'Compromisos claros. Cajas al día.',
  eventos: 'Un viaje, un equipo, todos los gastos.',
  equipo: 'Tu gente y sus accesos, sin vueltas.'
};
export default function Prototipos() {
  const navigate = useNavigate();
  const [restaurado]=useState(()=>{
    try {if(new URLSearchParams(location.search).has('reiniciar')){sessionStorage.removeItem('qa-prototipos-estado');return null;}return JSON.parse(sessionStorage.getItem('qa-prototipos-estado')||'null');}catch{return null;}
  });
  const [baseInicial]=useState(()=>iniciarControladores(Boolean(restaurado)));
  const [gastosProgramados, setGastosProgramados] = useState(baseInicial.programados);
  const [pantalla, setPantalla] = useState(() => SECCIONES_ORGANIZACION.find(s => s.label === decodeURIComponent(location.hash.slice(1)))?.id || 'inicio');
  const [espacio, setEspacio] = useState(restaurado?.espacio||'CaninDevs');
  const [actor, setActor] = useState(restaurado?.actor||'Fernando');
  const [cajas,setCajas,cajasConfirmados]=useEstadoOptimista(restaurado?.cajas||cajasIniciales);
  const [movimientos,setMovimientos,movimientosConfirmados]=useEstadoOptimista(restaurado?.movimientos||movimientosIniciales);
  const [clientes,setClientes,clientesConfirmados]=useEstadoOptimista(restaurado?.clientes||clientesIniciales);
  const [programados, setProgramados] = useState(programadosIniciales);
  const [deudas, setDeudas] = useState(baseInicial.deudas);
  const [eventos,setEventos,eventosConfirmados]=useEstadoOptimista(restaurado?.eventos||eventosIniciales);
  const [reposicionMovimientoId,setReposicionMovimientoId]=useState(restaurado?.reposicionMovimientoId||null);
  const [reposicion,setReposicion,reposicionConfirmada]=useEstadoOptimista(restaurado?.reposicion||'Pendiente');
  const [roles,setRoles,rolesConfirmados]=useEstadoOptimista(restaurado?.roles||{
    Fernando: 'Admin',
    Nelson: 'Cargar y ver',
    Cristian: 'Cargar y ver',
    Edison: 'Cargar y ver'
  });
  const [perfiles, setPerfiles] = useState(restaurado?.perfiles || perfilesIniciales);
  const [logosEspacios, setLogosEspacios] = useState(restaurado?.logosEspacios || logosEspaciosIniciales);
  const [nombrePerfil, setNombrePerfil] = useState('');
  const [apodoPerfil, setApodoPerfil] = useState('');
  const [fotoPerfil, setFotoPerfil] = useState('');
  const [fotoOrg, setFotoOrg] = useState('');
  const [moneda, setMoneda] = useState('PYG');
  const auditoriaEnCurso = useRef(false);
  const [motivoReversion, setMotivoReversion] = useState('');
  const [montoEditar, setMontoEditar] = useState('');
  const [modal, setModal] = useState(null);
  const [magico, setMagico] = useState(false);
  const [invitacion, setInvitacion] = useState(null);
  const [avisos, setAvisos] = useState(false);
  const [temaOscuro, setTemaOscuro] = useState(() => document.documentElement.classList.contains('dark'));
  useEffect(() => {
    document.documentElement.classList.toggle('dark', temaOscuro);
  }, [temaOscuro]);
  useEffect(()=>{
    // Sólo se persisten versiones confirmadas; un parche en vuelo nunca queda como saldo real.
    sessionStorage.setItem('qa-prototipos-estado',JSON.stringify({cajas:cajasConfirmados,movimientos:movimientosConfirmados,clientes:clientesConfirmados,eventos:eventosConfirmados,roles:rolesConfirmados,reposicion:reposicionConfirmada,reposicionMovimientoId,actor,espacio,perfiles,logosEspacios}));
  },[cajasConfirmados,movimientosConfirmados,clientesConfirmados,eventosConfirmados,rolesConfirmados,reposicionConfirmada,reposicionMovimientoId,actor,espacio,perfiles,logosEspacios]);
  const actual = SECCIONES_ORGANIZACION.find(s => s.id === pantalla);
  const perfilActual = perfiles[actor] || { nombre: actor, apodo: '', foto: '' };
  const datosHogar = {
    nombre_familia: espacio,
    foto_organizacion: logosEspacios[espacio] || '',
    espacio_id: 'qa-hogar',
    rol: roles[actor] === 'Admin' ? 'admin_hogar' : roles[actor] === 'Solo ver' ? 'lectura' : 'miembro'
  };
  function abrirModalPerfil() {
    setNombrePerfil(perfilActual.nombre || actor);
    setApodoPerfil(perfilActual.apodo || '');
    setFotoPerfil(perfilActual.foto || '');
    setFotoOrg(logosEspacios[espacio] || '');
    abrir('perfil');
  }
  function refrescarControladores() {
    const base = leerControladores();
    setDeudas(base.deudas);
    setGastosProgramados(base.programados);
    setProgramados(base.salarios);
    const filas = [...base.ingresos.map(m => ({
      ...m,
      tipo: 'Ingreso'
    })), ...base.gastos.map(m => ({
      ...m,
      tipo: 'Egreso'
    }))].map(m => ({
      ...m,
      fecha: (m.fecha_efectiva || m.fecha).slice(0, 10),
      persona: m.usuario_id || m.pagador_id,
      caja: m.caja || obtenerCajaUsuario(cajas, m.usuario_id || m.pagador_id),
      medio: m.medio || m.medio_pago || 'transferencia',
      evento: m.evento || 'Gastos Diarios',
      categoria: m.categoria || m.tipo_ingreso || 'Diarios'
    })).map(m=>normalizarMovimientoCaja(m,cajas));
    for (const m of filas.filter(m => !movimientos.some(v => v.id === m.id))) ajustarCaja(m.caja, m.tipo === 'Ingreso' ? m.importeCuenta : -m.importeCuenta);
    setMovimientos(prev => [...filas, ...prev.filter(m => !filas.some(f => f.id === m.id))]);
  }
  const controlador = {
    onAuditarDeuda: (deuda, anular) => {
      const pago = movimientos.filter(m=>m.concepto===`Pago Deuda: ${deuda.titulo}`&&!m.anulado).sort((a,b)=>b.fecha.localeCompare(a.fecha))[0];
      if (pago) abrirAuditoria(pago, anular);else abrir('historiaDeuda', deuda);
    },
    usuarioActual: {
      id: actor,
      nombre: actor
    },
    usuarios,
    otroUsuario: usuarios.find(u => u.id !== actor),
    datosHogar,
    deudas,
    gastos: leerControladores().gastos,
    ingresos: leerControladores().ingresos,
    gastosProgramados,
    monedaGlobal: moneda,
    obtenerDatos: refrescarControladores,
    getNombreUsuario: id => id,
    saludFinanciera: {
      ingresos: 8500000,
      carga: 1030000,
      indice: 12
    },
    cajas,
    onCrearCaja: () => abrir('caja'),
    onGuardarContextoDeuda: guardarContextoDeuda,
    onGuardarContextoIngreso: guardarContextoIngreso,
    anotarCajaMovimiento
  };
  const abrir = (tipo, datos) => setModal({
    tipo,
    datos
  });
  function navegar(id) {
    navigate({
      cuentas: '/deudas',
      ingresos: '/ingresos'
    }[id] || '/');
    setPantalla(id);
    window.history.replaceState(null, '', `#${SECCIONES_ORGANIZACION.find(s => s.id === id).label}`);
    window.scrollTo({
      top: 0,
      behavior: 'instant'
    });
  }
  function ajustarCaja(id, monto) {
    setCajas(cs => cs.map(c => c.id === id ? {
      ...c,
      saldo: c.saldo + monto
    } : c));
  }
  function crearMovimiento(datos) { return {id:crypto.randomUUID(),fecha:'2026-11-27',persona:actor,usuario_id:actor,moneda:'PYG',mes:11,anio:2026,medio:'transferencia',categoria:'Diarios',evento:'Gastos Diarios',comprobante:'84930',...datos}; }
  function registrar(datos) {const movimiento=crearMovimiento(datos);setMovimientos(ms=>[movimiento,...ms]);return movimiento.id;}
  async function confirmarMovimientoOptimista(movimiento,delta,solicitud,cambioCliente) {
    const esperar=()=>solicitud;
    await Promise.all([setMovimientos(ms=>[movimiento,...ms],esperar),setCajas(cs=>cs.map(c=>c.id===movimiento.caja?{...c,saldo:c.saldo+delta}:c),esperar),cambioCliente?setClientes(cambioCliente,esperar):Promise.resolve()]);
  }
  async function guardar(tipo, valores, archivo) {
    const monto = Number(valores.get('monto'));
    const caja = valores.get('caja') || obtenerCajaUsuario(cajas, actor);
    if (tipo === 'gasto' || tipo === 'gastoEvento') {
      const prevision = gastosProgramados.find(p => p.id === valores.get('presupuesto'));
      const concepto = prevision ? `[B: ${prevision.concepto.replace('[PRESUPUESTO] ', '')}] ${valores.get('concepto')}` : valores.get('concepto');
      const id = crypto.randomUUID();
      const eventoId = valores.get('evento') || (tipo === 'gastoEvento' ? modal.datos.id : '');
      if (eventoId) {
        setEventos(es => es.map(ev => ev.id === eventoId ? {
          ...ev,
          gastos: [...ev.gastos, {
            id,
            concepto,
            monto: monto*(Number(valores.get('tasa'))||1),
            moneda: valores.get('moneda') || 'PYG',
            tasa: Number(valores.get('tasa')) || 1,
            persona: actor,
            caja,
            medio: valores.get('medio'),
            estado: 'Pendiente de OK',
            archivo,
            comprobante: valores.get('comprobante')
          }]
        } : ev));
        setModal(null);
        avisarExito('Gasto enviado a revisión');
        return;
      }
      const tasa=Number(valores.get('tasa'))||1;
      const movimiento=normalizarMovimientoCaja(crearMovimiento({id,concepto,monto,moneda:valores.get('moneda'),tasa,caja,medio:valores.get('medio'),tipo:'Egreso',archivo,comprobante:valores.get('comprobante')}),cajas);
      const solicitud=insertarGastos([{id,concepto,monto,moneda:valores.get('moneda')||'PYG',categoria:'Diarios',medio_pago:valores.get('medio'),usuario_id:actor,pagador_id:actor,para_quien:'Ambos',espacio_id:datosHogar.espacio_id}]);
      await confirmarMovimientoOptimista(movimiento,-movimiento.importeCuenta,solicitud);
      anotarCajaMovimiento(id,{...movimiento});
    } else if (tipo === 'cuentaCobrar') {
      setClientes(cs => [...cs, {
        id: crypto.randomUUID(),
        nombre: valores.get('persona') || valores.get('nombrePersona'),
        concepto: valores.get('concepto'),
        monto,
        vencimiento: valores.get('vencimiento'),
        frecuencia: valores.get('frecuencia'),
        estado: 'Pendiente'
      }]);
    } else if (tipo === 'caja') {
      const principal = valores.has('principal');
      setCajas(cs => [...cs.map(c => ({
        ...c,
        principal: principal ? false : c.principal
      })), {
        id: crypto.randomUUID(),
        nombre: valores.get('nombre'),
        responsable: valores.get('responsable'),
        principal,
        moneda: valores.get('moneda'),
        tasa_base:Number(valores.get('tasa')) || 1,
        saldo: 0
      }]);
    } else if (tipo === 'cobro') {
      if (clientes.find(c => c.id === modal.datos.id)?.estado === 'Cobrado') return;
      const cliente = modal.datos;
      const id = crypto.randomUUID();
      const movimiento=normalizarMovimientoCaja(crearMovimiento({id,concepto:cliente.concepto,monto:cliente.monto,caja,tipo:'Ingreso',medio:valores.get('medio'),comprobante:valores.get('comprobante'),archivo}),cajas);
      const solicitud=insertarIngresos([{id,concepto:cliente.concepto,monto:cliente.monto,moneda:'PYG',usuario_id:actor,espacio_id:datosHogar.espacio_id,mes:11,anio:2026}]);
      await confirmarMovimientoOptimista(movimiento,movimiento.importeCuenta,solicitud,cs=>cs.map(c=>c.id===cliente.id?{...c,estado:'Cobrado'}:c));
      anotarCajaMovimiento(id,{...movimiento});
    } else if (tipo === 'reponer') {
      if (reposicion !== 'Pendiente') return;
      const origen = cajas.find(c => c.principal).id;
      ajustarCaja(origen, -320000);
      setReposicion('Enviado');
      const reposicionId = registrar({
        concepto: 'Reposición · Hosting',
        monto: 320000,
        caja: origen,
        tipo: 'Reposición',
        medio: valores.get('medio'),
        comprobante: valores.get('comprobante'),
        archivo
      });
      setReposicionMovimientoId(reposicionId);
    } else if (tipo === 'evento') {
      const involucrados = valores.getAll('integrantes');
      if (!involucrados.length) {
        avisarError(new Error());
        return;
      }
      setEventos(es => [...es, {
        id: crypto.randomUUID(),
        nombre: valores.get('nombre'),
        tipo: valores.get('tipo'),
        fecha: valores.get('fecha'),
        involucrados,
        gastos: []
      }]);
    } else if (tipo === 'invitacion') {
      setInvitacion({
        codigo: `EQ-${crypto.randomUUID().slice(0, 6).toUpperCase()}`,
        rol: valores.get('rol')
      });
      return;
    } else if (tipo === 'programar') {
      setProgramados(ps => [...ps, {
        id: crypto.randomUUID(),
        descripcion: valores.get('concepto'),
        monto,
        moneda: 'PYG',
        dia_recurrencia: Number(valores.get('dia')),
        solo_dias_habiles: true,
        ajuste_dia_habil: 'anterior',
        usuario_id: valores.get('responsable'),
        caja
      }]);
    } else if (tipo === 'deuda') {
      setDeudas(ds => [...ds, {
        ...deudaInicial,
        id: crypto.randomUUID(),
        titulo: valores.get('concepto'),
        cuotas_detalle: [{
          id: crypto.randomUUID(),
          numero_cuota: 1,
          monto_cuota: monto,
          monto_abonado: 0,
          estado: 'pendiente',
          fecha_vencimiento: valores.get('fecha')
        }],
        cajaDebito: valores.has('debito') ? caja : null
      }]);
    }
    setModal(null);
    feedbackConfirmacion();avisarExito(tipo === 'gasto' && valores.has('reposicion') ? 'Gasto guardado · Reposición solicitada' : 'Guardado con éxito');
  }
  function aprobar(eventoId, ids) {
    if (eventos.find(e => e.id === eventoId).involucrados.includes(actor)) return;
    setEventos(es => es.map(e => e.id === eventoId ? {
      ...e,
      gastos: e.gastos.map(g => ids.includes(g.id) && g.estado === 'Pendiente de OK' ? {
        ...g,
        estado: `OK por ${actor}`
      } : g)
    } : e));
    feedbackConfirmacion();avisarExito('Gastos aprobados');
  }
  function transferir(eventoId, ids) {
    const evento = eventos.find(e => e.id === eventoId);
    const gastos = evento.gastos.filter(g => ids.includes(g.id));
    if (evento.involucrados.includes(actor) || !gastos.length || gastos.some(g => !g.estado.startsWith('OK por'))) return;
    const total = gastos.reduce((s, g) => s + g.monto, 0);
    const principal = cajas.find(c => c.principal);
    if (principal.saldo < total) {
      avisarError(new Error());
      return;
    }
    const idsMovimientos = {};
    for (const g of gastos) {
      const id = crypto.randomUUID();
      idsMovimientos[g.id] = id;
      const destino = obtenerCajaUsuario(cajas, g.persona);
      ajustarCaja(principal.id, -g.monto);
      ajustarCaja(destino, g.monto);
      registrar({
        id,
        concepto: `Reposición · ${g.concepto}`,
        monto: g.monto,
        caja: principal.id,
        cuentaDestinoId: destino,
        importeDestino: g.monto,
        tipo: 'Reposición',
        evento: evento.nombre
      });
    }
    setEventos(es => es.map(e => e.id === eventoId ? {
      ...e,
      gastos: e.gastos.map(g => idsMovimientos[g.id] ? {
        ...g,
        estado: 'Transferido',
        movimientoId: idsMovimientos[g.id]
      } : g)
    } : e));
    feedbackConfirmacion();avisarExito('Transferencia registrada');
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
    abrir(eliminar ? 'eliminarPendiente' : 'editarPendiente', {
      ...gasto,
      eventoId: evento.id,
      origen: 'evento'
    });
    setMontoEditar(formatarInput(String(gasto.monto)));
  }
  async function aplicarAuditoria(anular) {
    if (auditoriaEnCurso.current) return;
    auditoriaEnCurso.current = true;
    try {
      const m = movimientos.find(v => v.id === modal.datos.id);
      if (!m || m.anulado) return;
      const {
        registro,
        deltas
      } = calcularAjusteMovimiento(m, desformatearInput(montoEditar), motivoReversion, actor, anular);
      const servicio=m.tipo==='Ingreso'?actualizarIngreso:actualizarGasto;
      const solicitud=m.cuentaDestinoId?Promise.resolve({error:null}):servicio(m.id,anular?{anulado:true,motivo:motivoReversion}:{monto:registro.monto});
      const esperar=()=>solicitud;
      await Promise.all([
        setMovimientos(ms=>ms.map(v=>v.id===m.id?registro:v),esperar),
        setCajas(cs=>cs.map(c=>({...c,saldo:c.saldo+deltas.filter(d=>d.caja===c.id).reduce((s,d)=>s+d.monto,0)})),esperar),
        setEventos(es=>es.map(ev=>({...ev,gastos:ev.gastos.map(g=>g.movimientoId===m.id?{...g,monto:registro.monto,estado:anular?'Anulado':'Transferido',auditoria:registro.auditoria}:g)})),esperar)
      ]);
      anotarCajaMovimiento(m.id,{...registro});setDeudas(leerControladores().deudas);
      if(anular&&m.id===reposicionMovimientoId)setReposicion('Pendiente');
      setModal(null);
      feedbackConfirmacion();avisarExito(anular ? 'Registro anulado · Saldo ajustado' : 'Registro ajustado');
    } finally {
      auditoriaEnCurso.current = false;
    }
  }
  const selectorEspacio = <Select aria-label="Organización activa" value={espacio} onChange={e => setEspacio(e.target.value)}><option>CaninDevs</option><option>Familia Medina</option></Select>;
  const notificaciones = <IconButton etiqueta="Notificaciones (2 sin leer)" onClick={() => setAvisos(true)} className={styles.notificaciones}><Bell size={18} /><span className={styles.punto} /></IconButton>;
  return <div className={`prototipo ${styles.aplicacion}`}>
    <Toaster position="top-center" toastOptions={opcionesToaster} />
    <Sidebar datosHogar={datosHogar} usuarioActual={{
      nombre: perfilActual.nombre || actor,
      apodo: perfilActual.apodo,
      foto: perfilActual.foto
    }} activeTab={pantalla} setActiveTab={navegar} secciones={SECCIONES_ORGANIZACION} selectorEspacio={selectorEspacio} onEditarPerfil={abrirModalPerfil} onSalir={() => avisarExito('Sesión de ejemplo')} onCerrarGlobal={() => avisarExito('Sesión de ejemplo')} />
    <div className={styles.contenedor}>
      <HeaderMovil selectorEspacio={selectorEspacio} datosHogar={datosHogar} usuarioActual={{
        nombre: perfilActual.nombre || actor,
        apodo: perfilActual.apodo,
        foto: perfilActual.foto
      }} acciones={notificaciones} onEditarPerfil={abrirModalPerfil} onSalir={() => avisarExito('Sesión de ejemplo')} onCerrarGlobal={() => avisarExito('Sesión de ejemplo')} />
      <header className={styles.breadcrumb}><div className={styles.ruta}><Building2 size={15} /><span>{espacio}</span><span className={styles.separador}>/</span><span className={styles.actual}>{actual.label}</span></div><div className={styles.contexto}><EntradaRapida onGasto={()=>abrir('gasto')} onIngreso={()=>{navegar('ingresos');navigate('/ingresos/nuevo');}} onEvento={()=>{navegar('eventos');abrir('evento');}} onNavegar={navegar}/><Button variante="secondary" tamano="sm" aria-label={temaOscuro ? 'Cambiar a modo claro' : 'Cambiar a modo oscuro'} onClick={() => setTemaOscuro(t => !t)}>{temaOscuro ? 'Modo claro' : 'Modo oscuro'}</Button><Estado>Prototipo · Datos de ejemplo</Estado><div className={styles.soloEscritorio}>{notificaciones}</div></div></header>
      <main className={styles.principal}>
        <div className={styles.encabezado}><div><h1 className={styles.titulo}>{actual.label}</h1><p className={styles.subtitulo}>{subtitulos[pantalla]}</p></div><div className={styles.herramientas}>
          {pantalla === 'inicio' ? <><Cotizacion moneda={moneda} /><Select aria-label="Moneda" className={styles.selectorCorto} value={moneda} onChange={e => setMoneda(e.target.value)}><option value="PYG"> PYG</option><option value="USD"> USD</option><option value="BRL"> BRL</option></Select><Button variante="secondary" onClick={() => setMagico(true)}><Sparkles size={16} />Gasto IA (Voz/Foto)</Button><Button onClick={() => abrir('gasto')}><Plus size={16} />Gasto rápido</Button></> : <span className={styles.secundario}>Noviembre 2026</span>}
        </div></div>
        {pantalla === 'inicio' && <Inicio organizacion={{
          cajas,
          movimientos,
          clientes,
          deudas,
          moneda,
          reposicion,
          actor,
          perfiles,
          onTransferir: () => abrir('transferencia'),
          onNuevaCaja: () => abrir('caja'),
          onReponer: () => navegar('cuentas'),
          onNavegar: navegar
        }} />}
        {pantalla === 'historial' && <Historial organizacion={{
          movimientos,
          cajas,
          perfiles,
          pendienteReponer: reposicion === 'Recibido' ? 0 : 320000,
          onComprobante: m => abrir('comprobante', m),
          onEditar: m => {
            abrirAuditoria(m);
          },
          onRevertir: m => {
            abrirAuditoria(m, true);
          }
        }} />}
        {pantalla === 'ingresos' && <Ingresos organizacion={{
          clientes,
          programados,
          movimientos,
          controlador,
          onCobrar: c => abrir('cobro', c),
          onProgramar: () => navigate('/ingresos/programar'),
          onEditar: () => abrir('programar'),
          onAnularIngreso: id => {
            const m = movimientos.find(v => v.id === id);
            if (m) abrirAuditoria(m, true);
          },
          onNuevaCuenta: () => abrir('cuentaCobrar'),
          onEditarCuenta: c => {
            setMontoEditar(formatarInput(String(c.monto)));
            abrir('editarPendiente', {
              ...c,
              origen: 'cuenta'
            });
          },
          onEliminarCuenta: c => abrir('eliminarPendiente', {
            ...c,
            origen: 'cuenta'
          })
        }} />}
        {pantalla === 'cuentas' && <Cuentas organizacion={{
          deudas,
          usuarios,
          reposicion,
          actor,
          controlador,
          onReponer: () => abrir('reponer'),
          onRecibir: () => {
            if (actor !== 'Edison' || reposicion !== 'Enviado') return;
            setReposicion('Recibido');
            ajustarCaja('Edison', 320000);
            setMovimientos(ms => ms.map(m => m.id === reposicionMovimientoId ? {
              ...m,
              cuentaDestinoId: 'Edison',
              importeDestino: 320000
            } : m));
            avisarExito('Recepción confirmada');
          },
          onNueva: () => navigate('/deudas/nueva'),
          onDetalle: () => navigate('/deudas')
        }} />}
        {pantalla === 'eventos' && <EventosOrganizacion eventos={eventos} actor={actor} perfiles={perfiles} onNuevo={() => abrir('evento')} onEditar={accionEvento} onEliminar={(e, g) => accionEvento(e, g, true)} onEliminarEvento={ev => {
          setMotivoReversion('');
          abrir('eliminarEvento', ev);
        }} onComprobante={g => abrir('comprobante', g)} onAprobar={aprobar} onTransferir={transferir} />}
        {pantalla === 'equipo' && <EquipoOrganizacion roles={roles} cajas={cajas} actor={actor} perfiles={perfiles} onRol={(nombre, rol) => {
          setRoles(rs => ({
            ...rs,
            [nombre]: rol
          }));
          avisarExito('Permiso guardado');
        }} onInvitar={() => {
          setInvitacion(null);
          abrir('invitacion');
        }} onEditarPerfil={abrirModalPerfil} onEliminar={nombre => abrir('eliminarMiembro', nombre)} />}
        <footer className={styles.pie}><span className={styles.secundario}>Vista de ejemplo · Sin operaciones reales</span><label className={styles.actor}>Viendo como<Select aria-label="Viendo como" className={styles.selectorCorto} value={actor} onChange={e => setActor(e.target.value)}>{personas.map(p => <option key={p}>{p}</option>)}</Select></label></footer>
      </main>
      <div className={styles.barraMovil}><Navegacion activeTab={pantalla} setActiveTab={navegar} secciones={SECCIONES_ORGANIZACION} ocultarAvisos /></div>
    </div>
    {modal?.tipo === 'historiaDeuda' && <Modal titulo="Pagos de la deuda" onClose={() => setModal(null)}><p className={styles.texto}>Los pagos se conservan. Elegí el movimiento de pago para ajustar su monto o anularlo con motivo.</p><p className={styles.parrafo}>Los pagos anteriores de esta deuda no tienen un movimiento vinculado en esta demostración.</p><Button className={styles.botonSeparado} onClick={() => {
        setModal(null);
        navegar('historial');
      }}>Ver movimientos</Button></Modal>}
    {modal?.tipo === 'transferencia' && <Modal titulo="Transferir / Cambiar moneda" ancho="xl" onClose={() => setModal(null)}><PantallaNuevaTransferencia onClose={() => setModal(null)} cuentas={cajas.map(c => ({
        ...c,
        moneda: c.moneda || 'PYG',
        activa: true
      }))} alTransferir={async v => {
        ajustarCaja(v.cuentaOrigenId, -v.importeOrigen);
        ajustarCaja(v.cuentaDestinoId, v.importeDestino);
        setCajas(cs => cs.map(c => c.id === v.cuentaOrigenId ? {
          ...c,
          tasa_base: v.tasaOrigenBase
        } : c.id === v.cuentaDestinoId ? {
          ...c,
          tasa_base: v.tasaDestinoBase
        } : c));
        registrar({
          concepto: 'Transferencia entre cajas',
          monto: v.importeOrigen,
          caja: v.cuentaOrigenId,
          cuentaDestinoId: v.cuentaDestinoId,
          importeDestino: v.importeDestino,
          tipo: 'Transferencia',
          motivo: v.motivo
        });
        setModal(null);
        avisarExito();
      }} /></Modal>}
    {['reversion', 'editarMovimiento'].includes(modal?.tipo) && <Modal titulo={modal.tipo === 'reversion' ? 'Anular / Eliminar' : 'Editar / Ajustar'} onClose={() => setModal(null)}><form className={styles.formulario} onSubmit={async e => {
        e.preventDefault();
        try {
          await aplicarAuditoria(modal.tipo === 'reversion');
        } catch (err) {
          avisarError(err);
        }
      }}><p className={styles.nombre}>{modal.datos.concepto}</p><p className={styles.texto}>Este registro ya impactó en el saldo de la caja. Para modificarlo o anularlo, indicá el motivo; el saldo de la caja se ajustará automáticamente y quedará registrado el cambio.</p>{modal.tipo !== 'reversion' && <Field label="Nuevo monto">{props => <Input {...props} inputMode="numeric" value={montoEditar} onChange={e => setMontoEditar(formatarInput(e.target.value))} required />}</Field>}<Field label="Motivo">{props => <Input {...props} value={motivoReversion} onChange={e => setMotivoReversion(e.target.value)} required />}</Field><div className={styles.acciones}><Button variante="secondary" onClick={() => setModal(null)}>Cancelar</Button><Button type="submit">{modal.tipo === 'reversion' ? 'Confirmar reversión' : 'Guardar monto'}</Button></div></form></Modal>}
    {['editarPendiente', 'eliminarPendiente'].includes(modal?.tipo) && <Modal titulo={modal.tipo === 'eliminarPendiente' ? 'Eliminar registro pendiente' : 'Editar registro pendiente'} onClose={() => setModal(null)}><form className={styles.formulario} onSubmit={e => {
        e.preventDefault();
        const d = modal.datos;
        const eliminar = modal.tipo === 'eliminarPendiente';
        const v = new FormData(e.currentTarget);
        const cambio = {
          concepto: v.get('concepto'),
          monto: desformatearInput(montoEditar)
        };
        if (!eliminar && !(cambio.monto > 0)) return;
        if (d.origen === 'cuenta') setClientes(cs => eliminar ? cs.filter(c => c.id !== d.id) : cs.map(c => c.id === d.id ? {
          ...c,
          ...cambio
        } : c));else setEventos(es => es.map(ev => ev.id === d.eventoId ? {
          ...ev,
          gastos: eliminar ? ev.gastos.filter(g => g.id !== d.id) : ev.gastos.map(g => g.id === d.id ? {
            ...g,
            ...cambio,
            estado: 'Pendiente de OK'
          } : g)
        } : ev));
        setModal(null);
        avisarExito('Guardado');
      }}>{modal.tipo === 'eliminarPendiente' ? <p className={styles.texto}>¿Eliminar {modal.datos.concepto}? Este registro todavía no movió el saldo de una caja.</p> : <><Field label="Concepto">{props => <Input {...props} name="concepto" defaultValue={modal.datos.concepto} required />}</Field><Field label="Monto">{props => <Input {...props} value={montoEditar} onChange={e => setMontoEditar(formatarInput(e.target.value))} required />}</Field></>}<div className={styles.acciones}><Button variante="secondary" onClick={() => setModal(null)}>Cancelar</Button><Button type="submit">{modal.tipo === 'eliminarPendiente' ? 'Eliminar' : 'Guardar'}</Button></div></form></Modal>}
    {modal?.tipo === 'eliminarEvento' && <Modal titulo="Eliminar evento" onClose={() => setModal(null)}><form className={styles.formulario} onSubmit={e => {
        e.preventDefault();
        const ev = modal.datos;
        const conImpacto = ev.gastos.filter(g => g.movimientoId && g.estado !== 'Anulado');
        if (conImpacto.length && !motivoReversion.trim()) return;
        for (const g of conImpacto) {
          const m = movimientos.find(v => v.id === g.movimientoId);
          if (m && !m.anulado) {
            const { registro, deltas } = calcularAjusteMovimiento(m, m.monto, motivoReversion, actor, true);
            setMovimientos(ms => ms.map(v => v.id === m.id ? registro : v));
            for (const d of deltas) ajustarCaja(d.caja, d.monto);
          }
        }
        setEventos(es => es.filter(item => item.id !== ev.id));
        setModal(null);
        feedbackConfirmacion();
        avisarExito(conImpacto.length ? 'Evento eliminado · Saldos revertidos' : 'Evento eliminado');
      }}><p className={styles.nombre}>{modal.datos.nombre}</p><p className={styles.texto}>{modal.datos.gastos.some(g => g.movimientoId && g.estado !== 'Anulado') ? 'Este evento tiene gastos transferidos. Indicá el motivo para anular sus transferencias y restaurar las cajas antes de eliminarlo.' : '¿Eliminar este evento y sus gastos pendientes? Todavía no impactó en ninguna caja.'}</p>{modal.datos.gastos.some(g => g.movimientoId && g.estado !== 'Anulado') && <Field label="Motivo">{props => <Input {...props} value={motivoReversion} onChange={e => setMotivoReversion(e.target.value)} required />}</Field>}<div className={styles.acciones}><Button variante="secondary" onClick={() => setModal(null)}>Cancelar</Button><Button type="submit">Confirmar eliminación</Button></div></form></Modal>}
    {modal?.tipo === 'eliminarMiembro' && <Modal titulo="Quitar integrante" onClose={() => setModal(null)}><form className={styles.formulario} onSubmit={e => {
        e.preventDefault();
        const nombre = modal.datos;
        setRoles(rs => Object.fromEntries(Object.entries(rs).filter(([k]) => k !== nombre)));
        setModal(null);
        feedbackConfirmacion();
        avisarExito(`${nombre} fue quitado del equipo`);
      }}><p className={styles.texto}>¿Quitar a <strong>{modal.datos}</strong> del equipo? Sus movimientos históricos y su caja asociada se conservan para auditoría.</p><div className={styles.acciones}><Button variante="secondary" onClick={() => setModal(null)}>Cancelar</Button><Button type="submit">Quitar integrante</Button></div></form></Modal>}
    {modal?.tipo === 'perfil' && <Modal titulo="Perfil y organización" onClose={() => setModal(null)}><form className={styles.formulario} onSubmit={e => {
        e.preventDefault();
        setPerfiles(ps => ({
          ...ps,
          [actor]: {
            nombre: nombrePerfil.trim() || actor,
            apodo: apodoPerfil.trim(),
            foto: fotoPerfil
          }
        }));
        setLogosEspacios(ls => ({
          ...ls,
          [espacio]: fotoOrg
        }));
        setModal(null);
        feedbackConfirmacion();
        avisarExito('Perfil y organización actualizados');
      }}><div className={styles.contexto}><Avatar nombre={nombrePerfil || actor} foto={fotoPerfil} /><div className={styles.concepto}><p className={styles.nombre}>{nombrePerfil || actor} {apodoPerfil && <Estado tono="primary">{apodoPerfil}</Estado>}</p><p className={styles.secundario}>Integrante activo en {espacio}</p></div></div><Field label="Nombre del usuario">{props => <Input {...props} value={nombrePerfil} onChange={e => setNombrePerfil(e.target.value)} required />}</Field><Field label="Apodo (aparece como etiqueta al lado del nombre)">{props => <Input {...props} value={apodoPerfil} onChange={e => setApodoPerfil(e.target.value)} placeholder="Ej: @edi o Edi" />}</Field><div className={styles.contexto}><label className={styles.actor}><Button type="button" variante="secondary" tamano="sm" onClick={() => document.getElementById('input-foto-usuario')?.click()}>Cambiar foto del usuario</Button><input id="input-foto-usuario" aria-label="Foto del usuario" type="file" accept="image/*" style={{ display: 'none' }} onChange={e => {
          const f = e.target.files?.[0];
          if (f) {
            const reader = new FileReader();
            reader.onload = () => setFotoPerfil(String(reader.result || ''));
            reader.readAsDataURL(f);
          }
        }} /></label><label className={styles.actor}><Button type="button" variante="secondary" tamano="sm" onClick={() => document.getElementById('input-foto-org')?.click()}>{`Cambiar foto de ${espacio}`}</Button><input id="input-foto-org" aria-label={`Foto de la organización (${espacio})`} type="file" accept="image/*" style={{ display: 'none' }} onChange={e => {
          const f = e.target.files?.[0];
          if (f) {
            const reader = new FileReader();
            reader.onload = () => setFotoOrg(String(reader.result || ''));
            reader.readAsDataURL(f);
          }
        }} /></label></div><div className={styles.acciones}><Button variante="secondary" onClick={() => setModal(null)}>Cancelar</Button><Button type="submit">Guardar perfil</Button></div></form></Modal>}
    {modal && !['historiaDeuda', 'transferencia', 'reversion', 'editarMovimiento', 'editarPendiente', 'eliminarPendiente', 'eliminarEvento', 'eliminarMiembro', 'perfil'].includes(modal.tipo) && (modal.tipo === 'comprobante' ? <Modal titulo="Comprobante" onClose={() => setModal(null)} ancho="lg"><VistaPreviaComprobante documento={modal.datos} /></Modal> : <FormulariosPrototipo actor={actor} eventos={eventos} clientes={clientes} previsiones={gastosProgramados.filter(p => p.concepto.startsWith('[PRESUPUESTO]'))} gastos={movimientos.filter(m => m.tipo === 'Egreso')} tipo={modal.tipo} datos={modal.datos} cajas={cajas} invitacion={invitacion} onGuardar={guardar} onClose={() => setModal(null)} />)}
    {magico && <IngresoMagico isOpen onClose={() => setMagico(false)} monedaGlobal={moneda} interpretar={async ({
      input
    }) => ({
      data: {
        concepto: input || 'Compra del día',
        monto: 85000,
        moneda,
        categoria: 'Diarios'
      }
    })} onConfirm={datos => {
      registrar({
        ...datos,
        caja: obtenerCajaUsuario(cajas, actor),
        tipo: 'Egreso'
      });
      ajustarCaja(obtenerCajaUsuario(cajas, actor), -datos.monto);
      avisarExito();
    }} />}
    {avisos && <Modal titulo="Notificaciones" onClose={() => setAvisos(false)}><div className={styles.avisos}><div className={styles.aviso}><p className={styles.nombre}>Reposición pendiente</p><p className={styles.detalle}>Hosting · {<Monto valor={320000} />} · Edison</p></div><div className={styles.aviso}><p className={styles.nombre}>Visita a cliente CDE</p><p className={styles.detalle}>3 gastos esperan tu revisión.</p></div><Button className={styles.anchoCompleto} onClick={() => {
          setAvisos(false);
          navegar('eventos');
        }}>Revisar gastos <ArrowUpRight size={16} /></Button></div></Modal>}
  </div>;
}
