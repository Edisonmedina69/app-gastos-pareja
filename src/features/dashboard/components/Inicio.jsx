import { Select } from '../../../shared/ui/Select';
import { SelectorCatalogo, Field } from '../../../shared/ui';
import { useCatalogos } from '../../../shared/hooks/useCatalogos';
import { lazy, Suspense } from 'react';
const InicioOrganizacion = lazy(() => import('../../organizacion/components/InicioOrganizacion'));
import { avisarError } from "../../../shared/lib/avisos";
import { useState } from "react";
import { useLocation, useNavigate } from "react-router-dom";
import { FormPage } from "../../../shared/ui/FormPage";
import { insertarGastos } from "../../../services/gastos.service";
import { toast } from "react-hot-toast";
import { formatearNumero, formatarInput, desformatearInput, formatearFechaCorta } from "../../../shared/lib/formatters";
import {
  Plus, Wallet, TrendingUp, AlertTriangle, Users,
  Sparkles, CreditCard, HeartPulse, Activity, User, X, Loader2
} from '../../../shared/ui/Iconos';
import IngresoMagico from "./IngresoMagico";

function InicioHogar({
  usuarioActual, gastos, ingresos = [], deudas,
  monedaGlobal, setMonedaGlobal, obtenerDatos, datosHogar,
  saludFinanciera, gastosProgramados
}) {
  const { defaultPorGrupo } = useCatalogos();
  const [mostrarMagico, setMostrarMagico] = useState(false);
  const location = useLocation();
  const navigate = useNavigate();
  const mostrarModalManual = location.pathname === '/gastos/nuevo';
  const setMostrarModalManual = (abrir) => abrir ? navigate('/gastos/nuevo', { state: { desdeFormulario: true } }) : location.state?.desdeFormulario ? navigate(-1) : navigate('/');
  const [concepto, setConcepto] = useState("");
  const [montoFormateado, setMontoFormateado] = useState("");
  const [categoria, setCategoria] = useState("Casa");
  const [guardando, setGuardando] = useState(false);
  const [previsionSeleccionada, setPrevisionSeleccionada] = useState("");

  const [filtroSalud, setFiltroSalud] = useState("individual");

  // Lógica Semáforo (HU-10)
  const getColorSalud = (indice) => {
    const val = indice !== undefined ? indice : (saludFinanciera?.indice || 0);
    if (val <= 30) return "text-emerald-400";
    if (val <= 40) return "text-amber-400";
    return "text-red-400";
  };

  const proximosVencimientos = deudas?.flatMap(d =>
    d.cuotas_detalle?.filter(c => {
      if (c.estado === 'pagado') return false;
      const h = new Date(); const v = new Date(c.fecha_vencimiento);
      const diff = Math.ceil((v - h) / (1000 * 60 * 60 * 24));
      return diff >= 0 && diff <= 7;
    }).map(c => ({ ...c, titulo: d.titulo, moneda: d.moneda }))
  ).sort((a,b) => new Date(a.fecha_vencimiento) - new Date(b.fecha_vencimiento)) || [];

  async function confirmarGastoMagico(datos) {
    if (!usuarioActual || !datosHogar) return;
    if (!defaultPorGrupo.medio_pago) { toast.error('Esperá que se carguen las opciones de pago.'); return; }
    const toastId = toast.loading("Registrando gasto inteligente...");
    try {
      const { error } = await insertarGastos([{
        ...datos, medio_pago: datos.medio_pago || defaultPorGrupo.medio_pago, usuario_id: usuarioActual.id, pagador_id: usuarioActual.id,
        para_quien: "Ambos", espacio_id: datosHogar.espacio_id, tasa_cambio: 1
      }]);
      if (error) throw error;
      toast.success("¡Gasto guardado! ", { id: toastId });
      obtenerDatos();
    } catch (err) { avisarError(err, { id: toastId }); }
  }

  const calcularGastoPrevision = (nombrePrevision, monedaPrevision) => {
    const ahora = new Date();
    const mesActual = ahora.getMonth();
    const anioActual = ahora.getFullYear();

    return gastos?.filter(g => {
      const fG = new Date(g.fecha || g.created_at);
      const coincideMes = fG.getMonth() === mesActual && fG.getFullYear() === anioActual;
      if (!coincideMes) return false;

      const coincideConcepto = g.concepto && g.concepto.startsWith(`[B: ${nombrePrevision}]`);
      const coincideMoneda = g.moneda === monedaPrevision;

      return coincideConcepto && coincideMoneda;
    }).reduce((acc, g) => acc + Number(g.monto), 0) || 0;
  };

  async function guardarGastoManual(e) {
    e.preventDefault();
    const medioPago = new FormData(e.currentTarget).get('medio_pago');
    const montoLimpio = desformatearInput(montoFormateado);
    if (!montoLimpio || guardando) return;
    setGuardando(true);
    const toastId = toast.loading("Guardando gasto...");
    try {
      const conceptoFinal = previsionSeleccionada
        ? `[B: ${previsionSeleccionada}] ${concepto.trim()}`
        : concepto.trim();

      // Check if budget limit is exceeded
      let isExceeded = false;
      if (previsionSeleccionada) {
        const pObj = gastosProgramados?.find(g => g.concepto === `[PRESUPUESTO] ${previsionSeleccionada}` && g.moneda === monedaGlobal);
        if (pObj && pObj.monto > 0) {
          const currentSpent = calcularGastoPrevision(previsionSeleccionada, monedaGlobal);
          if (currentSpent + montoLimpio > pObj.monto) {
            isExceeded = true;
          }
        }
      }

      const { error } = await insertarGastos([{
        concepto: conceptoFinal, monto: montoLimpio, categoria, medio_pago: medioPago,
        usuario_id: usuarioActual.id, pagador_id: usuarioActual.id,
        para_quien: "Ambos", moneda: monedaGlobal, espacio_id: datosHogar.espacio_id
      }]);
      if (error) throw error;
      toast.success("¡Gasto registrado! ", { id: toastId });

      if (isExceeded) {
        toast(() => (
          <span className="flex items-center gap-2 text-xs font-bold text-amber-500 uppercase tracking-wider">
            <AlertTriangle size={16} /> ¡Límite superado en previsión "{previsionSeleccionada}"!
          </span>
        ), { duration: 4000 });
      }

      setMostrarModalManual(false); setConcepto(""); setMontoFormateado("");
      setPrevisionSeleccionada("");
      obtenerDatos();
    } catch (err) { avisarError(err, { id: toastId }); }
    finally { setGuardando(false); }
  }

  const metricasActivas = saludFinanciera[filtroSalud] || saludFinanciera.individual || { carga: 0, ingresos: 0, indice: 0 };

  const pObj = previsionSeleccionada
    ? gastosProgramados?.find(g => g.concepto === `[PRESUPUESTO] ${previsionSeleccionada}` && g.moneda === monedaGlobal)
    : null;
  const limitePrevision = pObj ? pObj.monto : 0;
  const consumidoPrevision = pObj ? calcularGastoPrevision(previsionSeleccionada, monedaGlobal) : 0;
  const nuevoMontoGasto = desformatearInput(montoFormateado) || 0;
  const superado = limitePrevision > 0 && (consumidoPrevision + nuevoMontoGasto > limitePrevision);
  const exceso = (consumidoPrevision + nuevoMontoGasto) - limitePrevision;

  return (
    <div className="space-y-6 pb-20">
      {!mostrarModalManual && <>
      {/* Selector Moneda */}
      <div className="flex justify-center">
        <div className="inline-flex p-1 bg-white/5 border border-white/10 rounded-full backdrop-blur-md">
          {[{id:"PYG", f:""}, {id:"BRL", f:""}].map(m => (
            <button key={m.id} onClick={() => setMonedaGlobal(m.id)} className={`px-4 py-1.5 rounded-full text-xs font-black transition-colors duration-150 ${monedaGlobal===m.id?'bg-indigo-600 text-white shadow-lg':'text-slate-400'}`}><span>{m.f}</span> {m.id}</button>
          ))}
        </div>
      </div>

      {/* DASHBOARD PRINCIPAL */}
      <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 2xl:grid-cols-4 gap-4">
        {/* SALUD FINANCIERA */}
        <div className="glass-card flex flex-col justify-between p-4 relative overflow-hidden min-h-[110px]">
          <div className="flex flex-wrap gap-3 justify-between items-start w-full">
            <div className="flex items-center gap-3">
              <div className={`w-10 h-10 rounded-xl bg-white/5 flex items-center justify-center ${getColorSalud(metricasActivas.indice)}`}><Activity size={20} /></div>
              <div>
                <div className="text-xs text-slate-400 font-black uppercase tracking-widest leading-none mb-1">Endeudamiento</div>
                <div className={`text-2xl font-black leading-none ${getColorSalud(metricasActivas.indice)}`}>{metricasActivas.indice.toFixed(1)}%</div>
              </div>
            </div>

            {/* Selector de Filtro */}
            <div className="flex bg-white/5 p-0.5 rounded-lg border border-white/5 backdrop-blur-md">
              {['individual', 'familiar'].map(f => (
                <button
                  key={f}
                  type="button"
                  onClick={() => setFiltroSalud(f)}
                  className={`px-2.5 py-1 rounded-md text-xs font-black uppercase transition-colors duration-150 ${filtroSalud === f ? 'bg-indigo-600 text-white shadow-sm' : 'text-slate-400'}`}
                >
                  {f === 'individual' ? 'Yo' : 'Hogar'}
                </button>
              ))}
            </div>
          </div>

          <div className="mt-3 border-t border-white/5 pt-2 flex flex-wrap gap-2 justify-between items-center text-xs text-slate-400 font-bold uppercase tracking-wider">
            <span>Carga: {formatearNumero(metricasActivas.carga, monedaGlobal)}</span>
            <span>Ingresos: {formatearNumero(metricasActivas.ingresos, monedaGlobal)}</span>
          </div>

          <p className="text-xs text-slate-400 italic mt-1.5">{metricasActivas.indice <= 35 ? ' ¡Excelente control!' : ' Cuidado con las cuotas.'}</p>
          <div className="absolute -bottom-2 -right-2 opacity-5"><HeartPulse size={56} /></div>
        </div>

        {/* SALDOS */}
        <div className="contents">
          <div className="glass-card p-4 border-l-4 border-l-emerald-500">
             <div className="flex items-center gap-1.5 text-slate-400 mb-1"><User size={12}/><span className="text-xs font-black uppercase">Mi Saldo</span></div>
             <div className="text-lg font-black text-white">{formatearNumero(saludFinanciera.ingresos - saludFinanciera.carga, monedaGlobal)}</div><p className="text-sm text-muted-foreground mt-3">Ingresos propios menos cuotas pendientes del ciclo.</p>
          </div>
          <div className="glass-card p-4 border-l-4 border-l-indigo-500">
             <div className="flex items-center gap-1.5 text-slate-400 mb-1"><Users size={12}/><span className="text-xs font-black uppercase">Saldo Hogar</span></div>
             <div className="text-lg font-black text-indigo-400">{formatearNumero(saludFinanciera.balanceHogar, monedaGlobal)}</div><p className="text-sm text-muted-foreground mt-3">Disponible tras gastos y compromisos del hogar.</p>
          </div>
        </div>
        <section className="hidden 2xl:block glass-card border-l-4 border-l-amber-500">
          <h3 className="text-xs font-black text-muted-foreground uppercase">Deudas activas</h3>
          <p className="text-2xl font-black tabular-nums mt-2">{deudas?.filter(d => d.estado !== 'cerrada').length || 0}</p>
          <p className="text-sm text-muted-foreground mt-3">{proximosVencimientos.length} cuotas vencen en los próximos 7 días.</p>
          <button onClick={() => navigate('/deudas')} className="text-sm text-indigo-300 underline mt-3 min-h-touch">Revisar deudas</button>
        </section>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-2 2xl:grid-cols-3 gap-4 items-start">
      {/* ALERTAS VENCIMIENTO */}

        {(
          <section className="glass-card border-l-4 border-l-amber-500">
            <h3 className="text-xs font-black text-white uppercase tracking-widest flex items-center gap-2 mb-4"><AlertTriangle size={16} className="text-amber-500" /> Vencimientos Críticos</h3>
            <p className="text-sm text-muted-foreground mb-4">{proximosVencimientos.length} cuotas pendientes en los próximos 7 días.</p>
            <div className="space-y-2">
              {proximosVencimientos.map(v => (
                <div key={v.id} className="flex justify-between items-center bg-white/5 p-3 rounded-xl border border-white/5 group hover:bg-white/10 transition-colors duration-150">
                  <div>
                    <div className="text-xs font-bold text-white group-hover:text-amber-400 transition-colors">{v.titulo}</div>
                    <div className="text-xs text-slate-400 font-bold uppercase">Cuota {v.numero_cuota}</div>
                  </div>
                  <div className="text-right">
                    <div className="text-sm font-black text-white">{formatearNumero(v.monto_cuota - v.monto_abonado, v.moneda)}</div>
                    <div className="text-xs text-amber-500 font-black uppercase tracking-tighter">
                      Vence: {formatearFechaCorta(v.fecha_vencimiento)} ({Math.ceil((new Date(v.fecha_vencimiento) - new Date()) / (1000 * 60 * 60 * 24)) === 0 ? 'hoy' : `en ${Math.ceil((new Date(v.fecha_vencimiento) - new Date()) / (1000 * 60 * 60 * 24))} días`})
                    </div>
                  </div>
                </div>
              ))}
            </div>
          </section>
        )}


      <section className="glass-card 2xl:col-span-2">
        <h3 className="font-bold mb-4">Últimos movimientos</h3>
        <div className="divide-y divide-white/10">
          {[...(gastos || []).map(g => ({ ...g, tipoMovimiento: 'Gasto', fechaMovimiento: g.fecha || g.created_at })), ...ingresos.map(i => ({ ...i, tipoMovimiento: 'Ingreso', fechaMovimiento: i.fecha_efectiva || i.fecha || i.created_at }))]
            .sort((a, b) => new Date(b.fechaMovimiento) - new Date(a.fechaMovimiento)).slice(0, 5).map(m => (
              <div key={`${m.tipoMovimiento}-${m.id}`} className="flex items-center justify-between gap-3 py-3">
                <div className="min-w-0"><p className="text-sm font-bold break-words">{m.concepto}</p><p className="text-xs text-muted-foreground">{m.tipoMovimiento} · {formatearFechaCorta(m.fechaMovimiento)}</p></div>
                <span className={`text-sm font-bold tabular-nums shrink-0 ${m.tipoMovimiento === 'Ingreso' ? 'text-emerald-300' : 'text-foreground'}`}>{m.tipoMovimiento === 'Ingreso' ? '+' : '−'}{formatearNumero(m.monto, m.moneda)}</span>
              </div>
            ))}
          {!gastos?.length && !ingresos.length && <p className="text-sm text-muted-foreground py-4">Todavía no hay movimientos registrados.</p>}
        </div>
        <button onClick={() => navigate('/historial')} className="text-sm text-indigo-300 underline mt-4 min-h-touch">Ver Libro Mayor</button>
      </section>
      </div>

      {/* BOTONES DE REGISTRO */}
      <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
         <button onClick={() => setMostrarMagico(true)} className="glass-card flex items-center justify-center gap-3 py-8 border-2 border-dashed border-indigo-500/30 hover:bg-indigo-600/5 hover:border-indigo-500 transition-colors duration-150 active:scale-[0.98] group">
            <div className="w-12 h-12 bg-indigo-600 rounded-2xl flex items-center justify-center text-white shadow-lg shadow-indigo-600/20 "><Sparkles size={24} /></div>
            <div className="text-left"><span className="block text-sm font-black text-white uppercase tracking-tight">Gasto Inteligente</span><span className="block text-xs text-slate-400 font-bold uppercase tracking-widest">Voz o Foto de Ticket</span></div>
         </button>
         <button onClick={() => setMostrarModalManual(true)} className="glass-card flex items-center justify-center gap-3 py-8 border-2 border-dashed border-emerald-500/30 hover:bg-emerald-600/5 hover:border-emerald-500 transition-colors duration-150 active:scale-[0.98]">
            <div className="w-12 h-12 bg-emerald-700 rounded-2xl flex items-center justify-center text-white shadow-lg shadow-emerald-600/20"><Plus size={24} /></div>
            <div className="text-left"><span className="block text-sm font-black text-white uppercase tracking-tight">Gasto Manual</span><span className="block text-xs text-slate-400 font-bold uppercase tracking-widest">Registro Tradicional</span></div>
         </button>
      </div>

      </>}

        {mostrarModalManual && (
          <FormPage ariaLabel="Nuevo gasto" onClose={() => { setMostrarModalManual(false); setPrevisionSeleccionada(''); }} resumen={<><p className="font-bold">{concepto || 'Gasto manual'}</p><p className="text-2xl tabular-nums mt-3">{formatearNumero(nuevoMontoGasto, monedaGlobal)}</p><p className="text-muted-foreground mt-2">{categoria}</p></>}>
              <form onSubmit={guardarGastoManual} className="space-y-4">
              <Field label="Medio de pago">{props => <SelectorCatalogo {...props} grupo="medio_pago" name="medio_pago" />}</Field>
                <input type="text" placeholder="¿En qué gastaste?" className="w-full bg-slate-900 border border-white/10 rounded-xl px-4 py-3 text-white outline-none text-base" value={concepto} onChange={(e) => setConcepto(e.target.value)} required />
                <div className="relative">
                  <input type="text" placeholder="0" className="w-full bg-slate-900 border border-white/10 rounded-2xl px-4 py-4 text-2xl font-black text-emerald-400 outline-none" value={montoFormateado} onChange={(e) => setMontoFormateado(formatarInput(e.target.value))} required />
                  <span className="absolute right-4 top-1/2 -translate-y-1/2 text-slate-400 font-black">{monedaGlobal}</span>
                </div>

                <div className="grid grid-cols-2 gap-3">
                  <div className="space-y-1">
                    <label className="text-xs font-bold text-slate-400 uppercase ml-1">Categoría</label>
                    <Select className="w-full bg-slate-900 border border-white/10 rounded-xl px-4 py-3 text-white text-base" value={categoria} onChange={(e) => setCategoria(e.target.value)}>
                       {["Casa", "Supermercado", "Ocio", "Salud", "Transporte", "Otros"].map(c => <option key={c} value={c}>{c}</option>)}
                    </Select>
                  </div>

                  <div className="space-y-1">
                    <label className="text-xs font-bold text-slate-400 uppercase ml-1">Previsión (Opcional)</label>
                    <Select
                      className="w-full bg-slate-900 border border-white/10 rounded-xl px-4 py-3 text-white text-base"
                      value={previsionSeleccionada}
                      onChange={(e) => setPrevisionSeleccionada(e.target.value)}
                    >
                      <option value="">Ninguna</option>
                      {gastosProgramados
                        ?.filter(g => g.concepto.startsWith("[PRESUPUESTO] ") && g.moneda === monedaGlobal)
                        .map(g => {
                          const nombreLimpio = g.concepto.replace("[PRESUPUESTO] ", "");
                          const owner = g.para_quien === 'Ambos' ? ' Ambos' : ` ${g.para_quien}`;
                          return (
                            <option key={g.id} value={nombreLimpio}>
                              {nombreLimpio} ({owner})
                            </option>
                          );
                        })}
                    </Select>
                  </div>
                </div>

                {/* ALERTA DE LÍMITE EXCEDIDO */}
                {superado && (
                  <div
                    className="bg-amber-500/10 border border-amber-500/20 rounded-xl p-3 text-xs text-amber-400 font-bold uppercase tracking-tight flex items-center gap-2"
                  >
                    <AlertTriangle size={14} className="text-amber-500 shrink-0" />
                    <span>¡Alerta! Este gasto superará el límite de la previsión por {formatearNumero(exceso, monedaGlobal)}.</span>
                  </div>
                )}

                <button type="submit" disabled={guardando} className="w-full py-4 bg-emerald-700 text-white font-black rounded-2xl shadow-lg shadow-emerald-900/20 active:scale-[0.98] transition-colors duration-150 mt-2">
                  {guardando ? <Loader2 className="animate-spin mx-auto"/> : "GUARDAR GASTO"}
                </button>
              </form>
          </FormPage>
        )}


      {mostrarMagico && <IngresoMagico isOpen={mostrarMagico} onClose={() => setMostrarMagico(false)} onConfirm={confirmarGastoMagico} monedaGlobal={monedaGlobal} />}
    </div>
  );
}

export default function Inicio(props) {
  return props.organizacion ? <Suspense fallback={<p role="status">Cargando…</p>}><InicioOrganizacion {...props.organizacion} /></Suspense> : <InicioHogar {...props} />;
}
