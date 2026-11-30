import { obtenerCajaUsuario } from '../../../shared/lib/cajas';
import { lazy, Suspense } from 'react';
const IngresosOrganizacion = lazy(() => import('../../organizacion/components/IngresosOrganizacion'));
import { avisarError } from "../../../shared/lib/avisos";
import { useState, useEffect } from "react";
import { useLocation, useNavigate } from "react-router-dom";
import { toast } from "react-hot-toast";
import { formatarInput, desformatearInput, calcularFechaCobroReal } from "../../../shared/lib/formatters";
import { obtenerCotizacion } from "../../../services/cotizaciones.service";
import {
  actualizarIngresoProgramado,
  eliminarIngreso,
  eliminarIngresoProgramado,
  insertarHistorialSalario,
  insertarIngresoProgramado,
  insertarIngresos,
  listarHistorialSalarios,
  listarIngresosProgramadosActivos,
} from "../../../services/ingresos.service";
import { insertarGastos } from "../../../services/gastos.service";
import { actualizarCuota } from "../../../services/deudas.service";
import {
  Plus, Wallet, TrendingUp, Calendar, User, ArrowUpRight, X,
  Settings, Clock, CheckCircle, RefreshCcw, Landmark, Trash2, Edit2, History, Loader2,
  CalendarDays, Tag, Percent, CreditCard, Link2, ArrowRight, ArrowLeft
} from '../../../shared/ui/Iconos';
import ModalIngreso from './ModalIngreso';
import PanelHistorialSalarial from './PanelHistorialSalarial';
import PanelIngresosFijos from './PanelIngresosFijos';
import PanelHistorialIngresos from './PanelHistorialIngresos';

export function IngresosHogar({
  usuarioActual,
  ingresos,
  deudas = [],
  monedaGlobal,
  obtenerDatos,
  getNombreUsuario,
  datosHogar, cajas, renderContenido, onGuardarContextoIngreso,
}) {
  // UI State
  const [activeTab, setActiveTab] = useState("historial");
  const location = useLocation();
  const navigate = useNavigate();
  const mostrarModal = location.pathname !== '/ingresos';
  const cerrarFormulario = () => location.state?.desdeFormulario ? navigate(-1) : navigate('/ingresos');
  const setMostrarModal = (abrir) => { if (!abrir) cerrarFormulario(); };
  const [pasoIngreso, setPasoIngreso] = useState(1); // 1: Datos Básicos, 2: Programación/Descuentos
  const tipoRegistro = location.pathname.includes("programar") ? "fijo" : location.pathname.includes("editar") ? "edicion" : "variable";
  const [guardando, setGuardando] = useState(false);

  // Form State
  const [concepto, setConcepto] = useState("");
  const [montoFormateado, setMontoFormateado] = useState("");
  const [moneda, setMoneda] = useState(monedaGlobal);
  const [diaRecurrencia, setDiaRecurrencia] = useState("5");
  const [categoria, setCategoria] = useState("Salario Mensual");
  const [soloDiasHabiles, setSoloDiasHabiles] = useState(true);
  const [ajusteDiaHabil, setAjusteDiaHabil] = useState("anterior");

  // Modo de descuento: 'ninguno' | 'manual' | 'vinculado'
  const [modoDescuento, setModoDescuento] = useState("ninguno");
  const [montoDescuentoFormateado, setMontoDescuentoFormateado] = useState("");
  const [conceptoDescuento, setConceptoDescuento] = useState("");
  const [deudaVinculadaId, setDeudaVinculadaId] = useState("");

  const [fechaEfectiva, setFechaEfectiva] = useState(new Date().toISOString().split("T")[0]);

  const [cajaDestino, setCajaDestino] = useState(obtenerCajaUsuario(cajas, usuarioActual));
  const [tasaCambio, setTasaCambio] = useState(1);
  const [idEditando, setIdEditando] = useState(null);
  const [montoAnterior, setMontoAnterior] = useState(0);

  // Data State
  const [programados, setProgramados] = useState([]);
  const [historialSalarios, setHistorialSalarios] = useState([]);

  const CATEGORIAS_INGRESO = [
    "Salario Mensual",
    "Honorarios",
    "Rentas / Alquiler",
    "Ventas",
    "Freelance / Servicios",
    "Aguinaldo / Bono",
    "Otros"
  ];

  const cajaPredeterminada = obtenerCajaUsuario(cajas, usuarioActual);
  useEffect(() => {
    if (mostrarModal && tipoRegistro !== 'edicion') {
      setCajaDestino(cajaPredeterminada);
      setMoneda(monedaGlobal);
      setConcepto(tipoRegistro === 'fijo' ? "Salario Mensual" : "");
    }
  }, [mostrarModal, monedaGlobal, tipoRegistro, cajaPredeterminada]);

  useEffect(() => {
    let vigente = true;
    if (moneda !== "PYG") obtenerCotizacion(moneda, "PYG").then(tasa => { if(vigente)setTasaCambio(tasa); });
    else setTasaCambio(1);
    return () => { vigente=false; };
  }, [moneda]);

  useEffect(() => {
    if (datosHogar) {
      cargarProgramados();
      cargarHistorialSalarios();
    }
    // Recargar sólo cuando cambia el hogar, no en cada render del padre.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [datosHogar?.espacio_id]);

  async function cargarProgramados() {
    try {
      const { data, error } = await listarIngresosProgramadosActivos(datosHogar.espacio_id);

      if (error) throw error;
      setProgramados(data || []);
    } catch (e) {
      console.error("Error cargando programados:", e);
    }
  }

  async function cargarHistorialSalarios() {
    try {
      const { data, error } = await listarHistorialSalarios(datosHogar.espacio_id);

      if (error) throw error;
      setHistorialSalarios(data || []);
    } catch (e) {
      console.error("Error cargando historial:", e);
    }
  }

  async function registrarIngreso(e) {
    e.preventDefault();
    const montoLimpio = desformatearInput(montoFormateado);

    let montoDescLimpio = 0;
    let conceptoDescFinal = "";

    if (modoDescuento === "manual") {
      montoDescLimpio = desformatearInput(montoDescuentoFormateado);
      conceptoDescFinal = conceptoDescuento || "Descuento Automático";
    } else if (modoDescuento === "vinculado" && deudaVinculadaId) {
      const dSel = deudas.find(d => d.id === deudaVinculadaId);
      if (dSel) {
        const cuotaPend = dSel.cuotas_detalle?.find(c => c.estado === 'pendiente');
        montoDescLimpio = cuotaPend ? Number(cuotaPend.monto_cuota) - Number(cuotaPend.monto_abonado) : 0;
        conceptoDescFinal = `Pago Automático: ${dSel.titulo}`;
      }
    }

    if (!montoLimpio || guardando) return;
    if (moneda !== 'PYG' && !(Number(tasaCambio) > 1)) { toast.error('Confirmá la tasa en guaraníes.'); return; }

    setGuardando(true);
    const toastId = toast.loading("Procesando...");

    try {
      if (tipoRegistro === 'variable') {
        const fechaObj = new Date(fechaEfectiva);
        const { error } = await insertarIngresos([{
          usuario_id: usuarioActual.id,
          espacio_id: datosHogar.espacio_id,
          concepto: concepto || "Ingreso Extra",
          monto: montoLimpio,
          moneda: moneda,
          tasa_cambio: parseFloat(tasaCambio),
          tipo_ingreso: categoria,
          fecha_efectiva: fechaEfectiva,
          mes: fechaObj.getMonth() + 1,
          anio: fechaObj.getFullYear()
        }]);
        if (error) throw error;
        toast.success("¡Ingreso registrado! ", { id: toastId });
      } else if (tipoRegistro === 'fijo') {
        const { error } = await insertarIngresoProgramado({
          usuario_id: usuarioActual.id,
          espacio_id: datosHogar.espacio_id,
          descripcion: concepto,
          monto: montoLimpio,
          moneda: moneda,
          dia_recurrencia: parseInt(diaRecurrencia),
          categoria: categoria,
          solo_dias_habiles: soloDiasHabiles,
          ajuste_dia_habil: ajusteDiaHabil,
          monto_descuento: montoDescLimpio,
          concepto_descuento: conceptoDescFinal
        });
        if (error) throw error;
        toast.success("¡Ingreso programado! ", { id: toastId });
        cargarProgramados();
      } else if (tipoRegistro === 'edicion') {
        const nuevoMonto = montoLimpio;
        const { error: errUpd } = await actualizarIngresoProgramado(idEditando, {
            monto: nuevoMonto,
            descripcion: concepto,
            dia_recurrencia: parseInt(diaRecurrencia),
            categoria: categoria,
            solo_dias_habiles: soloDiasHabiles,
            ajuste_dia_habil: ajusteDiaHabil,
            monto_descuento: montoDescLimpio,
            concepto_descuento: conceptoDescFinal
          });
        if (errUpd) throw errUpd;

        if (nuevoMonto !== montoAnterior) {
          await insertarHistorialSalario({
            espacio_id: datosHogar.espacio_id,
            usuario_id: usuarioActual.id,
            ingreso_programado_id: idEditando,
            monto_anterior: montoAnterior,
            monto_nuevo: nuevoMonto,
            moneda: moneda,
            motivo: nuevoMonto > montoAnterior ? "Aumento Salarial" : "Ajuste Salarial"
          });
        }

        toast.success("¡Ajuste guardado! Recalculando... ", { id: toastId });
        cargarProgramados();
        cargarHistorialSalarios();
      }

      await onGuardarContextoIngreso?.({ tipoRegistro, concepto, caja: cajaDestino, deuda_vinculada_id: deudaVinculadaId, tasa_cambio: Number(tasaCambio) });
      setMostrarModal(false);
      resetForm();
      obtenerDatos();
    } catch (err) {
      avisarError(err, { id: toastId });
    } finally {
      setGuardando(false);
    }
  }

  async function confirmarRecepcion(prog) {
    const toastId = toast.loading(`Acreditando ${prog.descripcion}...`);
    try {
      const calculoFecha = calcularFechaCobroReal(
        prog.dia_recurrencia,
        new Date().getMonth() + 1,
        new Date().getFullYear(),
        prog.solo_dias_habiles ?? true,
        prog.ajuste_dia_habil || 'anterior'
      );

      const cotizacion = await obtenerCotizacion(prog.moneda, "PYG");
      if(prog.moneda!=='PYG' && !(cotizacion>1))throw new Error('Confirmá una cotización válida antes de cobrar.');

      // 1. Insertar el ingreso bruto
      const { error: errIngreso } = await insertarIngresos([{
        usuario_id: prog.usuario_id || usuarioActual.id,
        espacio_id: prog.espacio_id,
        concepto: `[FIJO] ${prog.descripcion}`,
        monto: prog.monto,
        moneda: prog.moneda,
        tasa_cambio: cotizacion,
        tipo_ingreso: prog.categoria || "Salario Mensual",
        fecha_efectiva: calculoFecha.fechaStr,
        mes: new Date().getMonth() + 1,
        anio: new Date().getFullYear()
      }]);
      if (errIngreso) throw errIngreso;

      // 2. Si tiene descuento/pago automático de cuenta, registrar el gasto
      if (prog.monto_descuento > 0) {
        await insertarGastos([{
          espacio_id: prog.espacio_id,
          usuario_id: prog.usuario_id || usuarioActual.id,
          pagador_id: prog.usuario_id || usuarioActual.id,
          concepto: `[Pago Automático] ${prog.concepto_descuento || 'Retención / Descuento'}`,
          monto: prog.monto_descuento,
          moneda: prog.moneda,
          tasa_cambio: cotizacion,
          categoria: "Retenciones / Descuentos",
          para_quien: "Individual",
          fecha: calculoFecha.fechaStr
        }]);

        // Si el concepto está vinculado a una deuda maestra existente, intentar abonar la cuota pendiente
        const deudam = deudas.find(d => prog.concepto_descuento && prog.concepto_descuento.includes(d.titulo));
        if (deudam) {
          const cuotaPend = deudam.cuotas_detalle?.find(c => c.estado === 'pendiente');
          if (cuotaPend) {
            const nuevoAbonado = Number(cuotaPend.monto_abonado) + Number(prog.monto_descuento);
            const estaPagada = nuevoAbonado >= Number(cuotaPend.monto_cuota);
            await actualizarCuota(cuotaPend.id, {
              monto_abonado: nuevoAbonado,
              estado: estaPagada ? 'pagado' : 'pendiente',
              fecha_pago: new Date().toISOString(),
              pagador_id: prog.usuario_id || usuarioActual.id
            });
          }
        }
      }

      await onGuardarContextoIngreso?.({ tipoRegistro: 'acreditacion', concepto: `[FIJO] ${prog.descripcion}`, caja: prog.caja });
      toast.success("¡Cobro y pago automático consolidado! ", { id: toastId });
      obtenerDatos();
    } catch (e) {
      console.error("Error al cobrar:", e);
      avisarError(e, { id: toastId });
    }
  }

  async function eliminarProgramado(id) {
    if (confirm("¿Eliminar este ingreso fijo?")) {
      const toastId = toast.loading("Eliminando...");
      try {
        const { error } = await eliminarIngresoProgramado(id);
        if (error) throw error;
        cargarProgramados();
        obtenerDatos();
        toast.success("Programación eliminada", { id: toastId });
      } catch (err) {
        avisarError(err, { id: toastId });
      }
    }
  }

  async function eliminarIngresoMensual(id, concepto) {
    if (window.confirm(`¿Seguro que querés eliminar el ingreso "${concepto}"?`)) {
      const toastId = toast.loading("Eliminando ingreso...");
      try {
        const { error } = await eliminarIngreso(id);
        if (error) throw error;
        toast.success("¡Ingreso eliminado! ", { id: toastId });
        obtenerDatos();
      } catch (err) {
        avisarError(err, { id: toastId });
      }
    }
  }

  const abrirEdicion = (p, reponer = false) => {
    setIdEditando(p.id);
    setMontoAnterior(p.monto);
    setConcepto(p.descripcion);
    setMontoFormateado(formatarInput(p.monto));
    setMoneda(p.moneda);
    setDiaRecurrencia(p.dia_recurrencia.toString());
    setCategoria(p.categoria || "Salario Mensual");
    setSoloDiasHabiles(p.solo_dias_habiles ?? true);
    setAjusteDiaHabil(p.ajuste_dia_habil || "anterior");

    if (p.deuda_vinculada_id) {
      setModoDescuento('vinculado'); setDeudaVinculadaId(p.deuda_vinculada_id);
    } else if (p.monto_descuento > 0) {
      setModoDescuento("manual");
      setMontoDescuentoFormateado(formatarInput(p.monto_descuento));
      setConceptoDescuento(p.concepto_descuento || "");
    } else {
      setModoDescuento("ninguno");
      setMontoDescuentoFormateado("");
      setConceptoDescuento("");
    }

    setPasoIngreso(1);
    if (!reponer) navigate(`/ingresos/${p.id}/editar`, { state: { desdeFormulario: true } });
  };

  useEffect(() => {
    const match = location.pathname.match(/^\/ingresos\/([^/]+)\/editar$/);
    const programa = match && programados.find(p => String(p.id) === match[1]);
    if (programa && idEditando !== programa.id) {
      abrirEdicion(programa, true);
    }
    // La URL identifica el registro; abrirEdicion repone los valores al recargar.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [location.pathname, programados]);

  const resetForm = () => {
    setMontoFormateado("");
    setConcepto("");
    setDiaRecurrencia("5");
    setCategoria("Salario Mensual");
    setSoloDiasHabiles(true);
    setAjusteDiaHabil("anterior");
    setModoDescuento("ninguno");
    setMontoDescuentoFormateado("");
    setConceptoDescuento("");
    setDeudaVinculadaId("");
    setFechaEfectiva(new Date().toISOString().split("T")[0]);
    setIdEditando(null);
    setMontoAnterior(0);
    setPasoIngreso(1);
  };

  const verificarSiFueCobradoEsteMes = (prog) => {
    return ingresos?.some(i =>
      i.concepto === `[FIJO] ${prog.descripcion}` &&
      Number(i.mes) === (new Date().getMonth() + 1) &&
      Number(i.anio) === new Date().getFullYear() &&
      i.usuario_id === prog.usuario_id
    ) || false;
  };

  return (
    <div className="space-y-6 pb-20">
      {!mostrarModal && (renderContenido ? renderContenido({ programados, historialSalarios, abrirEdicion, confirmarRecepcion, eliminarProgramado, eliminarIngresoMensual, verificarSiFueCobradoEsteMes, registrarNuevo: () => { resetForm(); navigate('/ingresos/nuevo'); } }) : <>
      <header className="flex flex-wrap gap-3 items-center justify-between">
        <h2 className="text-xl font-black text-foreground flex items-center gap-2">
          <TrendingUp className="w-5 h-5 text-success" /> Motor de Ingresos
        </h2>
        <div className="flex bg-muted/50 p-1 rounded-xl border border-border backdrop-blur-md">
          {['historial', 'programados', 'historial_salarios'].map(tab => (
            <button
              key={tab}
              onClick={() => setActiveTab(tab)}
              className={`px-3 py-2 rounded-lg text-xs font-black uppercase transition-colors duration-150 ${activeTab === tab ? 'bg-primary text-foreground shadow-lg' : 'text-muted-foreground'}`}
            >
              {tab === 'historial' ? 'Efectivos' : (tab === 'programados' ? 'Fijos' : <History size={14}/>)}
            </button>
          ))}
        </div>
      </header>

      <div className="grid grid-cols-2 gap-3">
        <button onClick={() => { resetForm(); navigate('/ingresos/nuevo', { state: { desdeFormulario: true } }); }} className="p-4 bg-success/20 border border-success/30 rounded-2xl flex flex-col items-center gap-2 hover:bg-success/30 transition-colors duration-150">
          <Plus className="text-success" />
          <span className="text-xs font-black text-foreground uppercase">Ingreso Rápido</span>
        </button>
        <button onClick={() => { resetForm(); navigate('/ingresos/programar', { state: { desdeFormulario: true } }); }} className="p-4 bg-muted/50 border border-border rounded-2xl flex flex-col items-center gap-2 hover:bg-muted transition-colors duration-150">
          <RefreshCcw className="text-accent-foreground" />
          <span className="text-xs font-black text-foreground uppercase">Programar Fijo</span>
        </button>
      </div>


        {activeTab === 'historial' && (
          <div key="historial" className="space-y-4">
            <PanelHistorialIngresos datosHogar={datosHogar} eliminarIngresoMensual={eliminarIngresoMensual} getNombreUsuario={getNombreUsuario} ingresos={ingresos} usuarioActual={usuarioActual} />
          </div>
        )}

        {activeTab === 'programados' && (
          <div key="programados" className="space-y-4">
            <PanelIngresosFijos abrirEdicion={abrirEdicion} confirmarRecepcion={confirmarRecepcion} datosHogar={datosHogar} eliminarProgramado={eliminarProgramado} getNombreUsuario={getNombreUsuario} programados={programados} usuarioActual={usuarioActual} verificarSiFueCobradoEsteMes={verificarSiFueCobradoEsteMes} />
          </div>
        )}

        {activeTab === 'historial_salarios' && (
          <div key="salarios" className="space-y-4">
            <PanelHistorialSalarial historialSalarios={historialSalarios} />
          </div>
        )}


      </>)}
      <ModalIngreso cajas={cajas} cajaDestino={cajaDestino} setCajaDestino={setCajaDestino} tasaCambio={tasaCambio} setTasaCambio={setTasaCambio} CATEGORIAS_INGRESO={CATEGORIAS_INGRESO} ajusteDiaHabil={ajusteDiaHabil} categoria={categoria} concepto={concepto} conceptoDescuento={conceptoDescuento} deudaVinculadaId={deudaVinculadaId} deudas={deudas} diaRecurrencia={diaRecurrencia} fechaEfectiva={fechaEfectiva} guardando={guardando} modoDescuento={modoDescuento} moneda={moneda} montoAnterior={montoAnterior} montoDescuentoFormateado={montoDescuentoFormateado} montoFormateado={montoFormateado} mostrarModal={mostrarModal} pasoIngreso={pasoIngreso} registrarIngreso={registrarIngreso} resetForm={resetForm} setAjusteDiaHabil={setAjusteDiaHabil} setCategoria={setCategoria} setConcepto={setConcepto} setConceptoDescuento={setConceptoDescuento} setDeudaVinculadaId={setDeudaVinculadaId} setDiaRecurrencia={setDiaRecurrencia} setFechaEfectiva={setFechaEfectiva} setModoDescuento={setModoDescuento} setMoneda={setMoneda} setMontoDescuentoFormateado={setMontoDescuentoFormateado} setMontoFormateado={setMontoFormateado} setMostrarModal={setMostrarModal} setPasoIngreso={setPasoIngreso} setSoloDiasHabiles={setSoloDiasHabiles} soloDiasHabiles={soloDiasHabiles} tipoRegistro={tipoRegistro} />
    </div>
  );
}

export default function Ingresos(props) {
  return props.organizacion?.controlador ? <IngresosHogar {...props.organizacion.controlador} renderContenido={api => <Suspense fallback={<p role="status">Cargando…</p>}><IngresosOrganizacion {...props.organizacion} api={api} /></Suspense>} /> : props.organizacion ? <Suspense fallback={<p role="status">Cargando…</p>}><IngresosOrganizacion {...props.organizacion} /></Suspense> : <IngresosHogar {...props} />;
}
