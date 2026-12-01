import { Select } from '../../../shared/ui/Select';
import { SelectorCatalogo, Field, SegmentedControl, Button } from '../../../shared/ui';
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
  Plus, AlertTriangle, Users, Sparkles, Activity, User, Loader2, ArrowUpRight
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
    if (val <= 30) return "text-success";
    if (val <= 40) return "text-warning";
    return "text-destructive";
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
      {/* Moneda y acciones de registro: lo primero que se usa al entrar. */}
      <div className="flex flex-wrap items-center justify-between gap-3">
        <h1 className="text-[1.75rem] leading-tight tracking-[-0.01em] text-foreground" style={{ fontFamily: 'var(--font-serif)' }}>Inicio</h1>
        <SegmentedControl etiqueta="Moneda" opciones={[{ valor: 'PYG', etiqueta: 'PYG' }, { valor: 'BRL', etiqueta: 'BRL' }]} valor={monedaGlobal} onChange={setMonedaGlobal} />
      </div>

      <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
         <button type="button" onClick={() => setMostrarMagico(true)} className="group flex items-center gap-4 p-4 sm:p-5 text-left rounded-2xl border border-border bg-card text-foreground shadow-[var(--shadow-surface)] transition-colors duration-150 hover:border-primary hover:bg-primary/10 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-ring">
            <span className="grid place-items-center w-12 h-12 shrink-0 rounded-xl bg-primary text-primary-foreground"><Sparkles size={24} aria-hidden="true" /></span>
            <span className="flex-1 min-w-0"><span className="block font-semibold">Gasto Inteligente</span><span className="block text-sm text-muted-foreground">Voz o Foto de Ticket</span></span>
            <ArrowUpRight size={18} aria-hidden="true" className="shrink-0 text-muted-foreground transition-colors group-hover:text-primary" />
         </button>
         <button type="button" onClick={() => setMostrarModalManual(true)} className="group flex items-center gap-4 p-4 sm:p-5 text-left rounded-2xl border border-border bg-card text-foreground shadow-[var(--shadow-surface)] transition-colors duration-150 hover:border-primary hover:bg-primary/10 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-ring">
            <span className="grid place-items-center w-12 h-12 shrink-0 rounded-xl bg-primary/15 text-primary"><Plus size={24} aria-hidden="true" /></span>
            <span className="flex-1 min-w-0"><span className="block font-semibold">Gasto Manual</span><span className="block text-sm text-muted-foreground">Registro Tradicional</span></span>
            <ArrowUpRight size={18} aria-hidden="true" className="shrink-0 text-muted-foreground transition-colors group-hover:text-primary" />
         </button>
      </div>

      {/* DASHBOARD PRINCIPAL */}
      <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 2xl:grid-cols-4 gap-4">
        {/* SALUD FINANCIERA */}
        <section aria-labelledby="inicio-endeudamiento" className="glass-card flex flex-col gap-4 p-4 sm:p-5 md:col-span-2 xl:col-span-1">
          <div className="flex flex-wrap gap-3 justify-between items-start">
            <div className="flex items-center gap-3">
              <span className={`grid place-items-center w-10 h-10 rounded-xl bg-muted ${getColorSalud(metricasActivas.indice)}`}><Activity size={20} aria-hidden="true" /></span>
              <div>
                <h2 id="inicio-endeudamiento" className="text-sm text-muted-foreground">Endeudamiento</h2>
                <p className={`text-[1.75rem] font-semibold leading-none tabular-nums mt-1 ${getColorSalud(metricasActivas.indice)}`}>{metricasActivas.indice.toFixed(1)}%</p>
              </div>
            </div>
            <SegmentedControl etiqueta="Ver endeudamiento de" opciones={[{ valor: 'individual', etiqueta: 'Yo' }, { valor: 'familiar', etiqueta: 'Hogar' }]} valor={filtroSalud} onChange={setFiltroSalud} />
          </div>

          <dl className="grid grid-cols-2 gap-3 border-t border-border pt-3 text-sm">
            <div><dt className="text-muted-foreground">Carga</dt><dd className="m-0 font-semibold tabular-nums">{formatearNumero(metricasActivas.carga, monedaGlobal)}</dd></div>
            <div><dt className="text-muted-foreground">Ingresos</dt><dd className="m-0 font-semibold tabular-nums">{formatearNumero(metricasActivas.ingresos, monedaGlobal)}</dd></div>
          </dl>

          <p className="text-sm text-muted-foreground">{metricasActivas.indice <= 35 ? ' ¡Excelente control!' : ' Cuidado con las cuotas.'}</p>
        </section>

        {/* SALDOS */}
        <section aria-labelledby="inicio-mi-saldo" className="glass-card p-4 sm:p-5">
           <h2 id="inicio-mi-saldo" className="flex items-center gap-2 text-sm text-muted-foreground"><User size={16} aria-hidden="true" />Mi Saldo</h2>
           <p className="text-[1.5rem] font-semibold tabular-nums text-foreground mt-2">{formatearNumero(saludFinanciera.ingresos - saludFinanciera.carga, monedaGlobal)}</p>
           <p className="text-sm text-muted-foreground mt-2 leading-relaxed">Ingresos propios menos cuotas pendientes del ciclo.</p>
        </section>
        <section aria-labelledby="inicio-saldo-hogar" className="glass-card p-4 sm:p-5">
           <h2 id="inicio-saldo-hogar" className="flex items-center gap-2 text-sm text-muted-foreground"><Users size={16} aria-hidden="true" />Saldo Hogar</h2>
           <p className="text-[1.5rem] font-semibold tabular-nums text-primary mt-2">{formatearNumero(saludFinanciera.balanceHogar, monedaGlobal)}</p>
           <p className="text-sm text-muted-foreground mt-2 leading-relaxed">Disponible tras gastos y compromisos del hogar.</p>
        </section>
        <section aria-labelledby="inicio-deudas" className="hidden 2xl:flex 2xl:flex-col glass-card p-4 sm:p-5">
          <h2 id="inicio-deudas" className="text-sm text-muted-foreground">Deudas activas</h2>
          <p className="text-[1.5rem] font-semibold tabular-nums mt-2">{deudas?.filter(d => d.estado !== 'cerrada').length || 0}</p>
          <p className="text-sm text-muted-foreground mt-2 leading-relaxed">{proximosVencimientos.length} cuotas vencen en los próximos 7 días.</p>
          <Button visual="fantasma" tamano="sm" className="mt-auto self-start" onClick={() => navigate('/deudas')}>Revisar deudas<ArrowUpRight size={15} aria-hidden="true" /></Button>
        </section>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-2 2xl:grid-cols-3 gap-4 items-start">
      {/* ALERTAS VENCIMIENTO */}
          <section aria-labelledby="inicio-vencimientos" className="glass-card p-4 sm:p-5">
            <h2 id="inicio-vencimientos" className="font-semibold text-foreground flex items-center gap-2"><AlertTriangle size={18} className="text-warning" aria-hidden="true" /> Vencimientos Críticos</h2>
            <p className="text-sm text-muted-foreground mt-1 mb-4">{proximosVencimientos.length} cuotas pendientes en los próximos 7 días.</p>
            <ul className="space-y-2">
              {proximosVencimientos.map(v => {
                const dias = Math.ceil((new Date(v.fecha_vencimiento) - new Date()) / (1000 * 60 * 60 * 24));
                return (
                <li key={v.id} className="flex flex-wrap justify-between items-center gap-x-4 gap-y-1 bg-background/60 p-3 rounded-xl border border-border">
                  <div className="min-w-0">
                    <p className="text-sm font-semibold text-foreground break-words">{v.titulo}</p>
                    <p className="text-xs text-muted-foreground">Cuota {v.numero_cuota}</p>
                  </div>
                  <div className="text-right ml-auto">
                    <p className="text-sm font-semibold tabular-nums text-foreground">{formatearNumero(v.monto_cuota - v.monto_abonado, v.moneda)}</p>
                    <p className="text-xs text-warning">
                      Vence: {formatearFechaCorta(v.fecha_vencimiento)} ({dias === 0 ? 'hoy' : `en ${dias} días`})
                    </p>
                  </div>
                </li>
                );
              })}
            </ul>
          </section>

      <section aria-labelledby="inicio-movimientos" className="glass-card p-4 sm:p-5 2xl:col-span-2">
        <div className="flex flex-wrap items-center justify-between gap-3 mb-2">
          <h2 id="inicio-movimientos" className="font-semibold text-foreground">Últimos movimientos</h2>
          <Button visual="fantasma" tamano="sm" onClick={() => navigate('/historial')}>Ver Libro Mayor<ArrowUpRight size={15} aria-hidden="true" /></Button>
        </div>
        <ul className="divide-y divide-border">
          {[...(gastos || []).map(g => ({ ...g, tipoMovimiento: 'Gasto', fechaMovimiento: g.fecha || g.created_at })), ...ingresos.map(i => ({ ...i, tipoMovimiento: 'Ingreso', fechaMovimiento: i.fecha_efectiva || i.fecha || i.created_at }))]
            .sort((a, b) => new Date(b.fechaMovimiento) - new Date(a.fechaMovimiento)).slice(0, 5).map(m => (
              <li key={`${m.tipoMovimiento}-${m.id}`} className="flex items-center justify-between gap-3 py-3">
                <div className="min-w-0"><p className="text-sm font-semibold break-words">{m.concepto}</p><p className="text-xs text-muted-foreground">{m.tipoMovimiento} · {formatearFechaCorta(m.fechaMovimiento)}</p></div>
                <span className={`text-sm font-semibold tabular-nums shrink-0 ${m.tipoMovimiento === 'Ingreso' ? 'text-success' : 'text-foreground'}`}>{m.tipoMovimiento === 'Ingreso' ? '+' : '−'}{formatearNumero(m.monto, m.moneda)}</span>
              </li>
            ))}
        </ul>
        {!gastos?.length && !ingresos.length && <p className="text-sm text-muted-foreground py-4">Todavía no hay movimientos registrados.</p>}
      </section>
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
