import { Monto } from "../../../../shared/ui/Monto";
import styles from "../../../../shared/ui/Registros.module.css";
import { obtenerCajaUsuario } from '../../../../shared/lib/cajas';
import { useValorCatalogo } from '../../../../shared/hooks/useCatalogos';
import { SelectorCatalogo } from '../../../../shared/ui/SelectorCatalogo';
import { Field, Select, Button, Input } from '../../../../shared/ui';
import { avisarError } from "../../../../shared/lib/avisos";
import { useState, useEffect } from 'react';
import { toast } from 'react-hot-toast';
import { CreditCard, Loader2, AlertTriangle, ChevronDown, ChevronUp, Hash, Percent, Settings2, ArrowRight, ArrowLeft } from '../../../../shared/ui/Iconos';
import { formatarInput, desformatearInput } from '../../../../shared/lib/formatters';
import * as deudasService from '../../../../services/deudas.service';
import { ajustarDiaHabil } from '../../lib/ciclosTarjeta';
import { valoresInicialesDeuda } from '../../lib/formularios';
import { FormPage } from '../../../../shared/ui/FormPage';

/**
 * Asistente de 3 pasos para crear o editar una deuda (préstamo, cuotas fijas o
 * tarjeta de crédito). Con `deudaEditando` arranca precargado.
 */
export default function ModalDeuda({
  deudaEditando,
  usuarioActual,
  datosHogar,
  monedaGlobal,
  saludFinanciera,
  onClose,
  onGuardado,
  cajas,
  onCrearCaja,
  onGuardarContexto,
  alGuardar,
  tiposPermitidos = ['fija', 'flexible', 'tarjeta_credito']
}) {
  const [debitoAutomatico, setDebitoAutomatico] = useState(Boolean(deudaEditando?.debito_automatico));
  const [cajaDebito, setCajaDebito] = useState(deudaEditando?.caja_debito_id || obtenerCajaUsuario(cajas, usuarioActual));
  const [ini] = useState(() => valoresInicialesDeuda(deudaEditando, monedaGlobal));
  const deudaEditandoId = ini.deudaEditandoId;
  const [pasoDeuda, setPasoDeuda] = useState(1); // 1: Tipo/Concepto, 2: Montos/Cuotas, 3: Vencimiento & Avanzado
  const [modoAvanzadoDeuda, setModoAvanzadoDeuda] = useState(false);
  const [guardando, setGuardando] = useState(false);
  const [titulo, setTitulo] = useState(ini.titulo);
  const [tipoDeuda, setTipoDeuda] = useState(tiposPermitidos.includes(ini.tipoDeuda) ? ini.tipoDeuda : tiposPermitidos[0]);
  const [alcanceDeuda, setAlcanceDeuda] = useState(ini.alcanceDeuda);
  const [nroTarjeta, setNroTarjeta] = useState(ini.nroTarjeta);
  const [tasaInteres, setTasaInteres] = useState(ini.tasaInteres);
  const [montoTotalFormateado, setMontoTotalFormateado] = useState(ini.montoTotalFormateado);
  const [lineaCreditoFormateada, setLineaCreditoFormateada] = useState(ini.lineaCreditoFormateada);
  const [pagoMinimoFormateado, setPagoMinimoFormateado] = useState(ini.pagoMinimoFormateado);
  const [cargosMensualesFormateado, setCargosMensualesFormateado] = useState(ini.cargosMensualesFormateado);
  const [cantidadCuotas, setCantidadCuotas] = useState(ini.cantidadCuotas);
  const [cuotasPagadas, setCuotasPagadas] = useState(ini.cuotasPagadas);
  const [diaVencimiento, setDiaVencimiento] = useState(ini.diaVencimiento);
  const [fechaCierreTarjeta, setFechaCierreTarjeta] = useState(ini.fechaCierreTarjeta);
  const [deudaMedioPago, setDeudaMedioPago] = useValorCatalogo('medio_pago', deudaEditando?.medio_pago ?? undefined);
  const [deudaTipoCuenta, setDeudaTipoCuenta] = useState(ini.deudaTipoCuenta);
  const [deudaAliasCuenta, setDeudaAliasCuenta] = useState(ini.deudaAliasCuenta);
  const [deudaNroCuenta, setDeudaNroCuenta] = useState(ini.deudaNroCuenta);
  const [deudaNombreTitular, setDeudaNombreTitular] = useState(ini.deudaNombreTitular);
  const [deudaCiTitular, setDeudaCiTitular] = useState(ini.deudaCiTitular);
  const [monedaDeuda, setMonedaDeuda] = useState(ini.monedaDeuda);
  const [modoMonto, setModoMonto] = useState(ini.modoMonto);
  const [fechaInicioDeuda, setFechaInicioDeuda] = useState(ini.fechaInicioDeuda);

  // Al abrir y al cambiar de tipo: moneda global y defaults de tarjeta (mismo comportamiento que antes).
  useEffect(() => {
    setMonedaDeuda(monedaGlobal);
    if (tipoDeuda === 'tarjeta_credito') {
      setCantidadCuotas(1);
      setModoMonto('total');
    } else if (modoMonto === 'total' && cantidadCuotas === 1) {
      setModoMonto('cuota');
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [monedaGlobal, tipoDeuda]);
  const cambiarModoMonto = nuevoModo => {
    if (nuevoModo === modoMonto) return;
    const valorActual = desformatearInput(montoTotalFormateado) || 0;
    const numCuotas = parseInt(cantidadCuotas) || 1;
    let nuevoValor = 0;
    if (nuevoModo === 'total') {
      nuevoValor = valorActual * numCuotas;
    } else {
      nuevoValor = valorActual / numCuotas;
    }
    setModoMonto(nuevoModo);
    setMontoTotalFormateado(formatarInput(Math.round(nuevoValor)));
  };
  const projectedHealth = () => {
    const inputVal = desformatearInput(montoTotalFormateado) || 0;
    if (!inputVal || !saludFinanciera.ingresos) return saludFinanciera.indice;
    let cuotaNueva = 0;
    if (tipoDeuda === 'tarjeta_credito') {
      cuotaNueva = inputVal / (parseInt(cantidadCuotas) || 1);
    } else {
      if (modoMonto === 'cuota') {
        cuotaNueva = inputVal;
      } else {
        cuotaNueva = inputVal / (parseInt(cantidadCuotas) || 1);
      }
    }
    const impact = alcanceDeuda === 'individual' ? cuotaNueva : cuotaNueva * 0.5;
    const cargaNueva = saludFinanciera.carga + impact;
    return cargaNueva / saludFinanciera.ingresos * 100;
  };
  async function guardarDeudaPro(e) {
    e.preventDefault();
    if (!usuarioActual || !datosHogar || guardando) return;
    setGuardando(true);
    const toastId = toast.loading(deudaEditandoId ? "Actualizando compromiso..." : "Registrando compromiso financiero...");
    try {
      const eid = datosHogar.espacio_id;
      const numCuotas = parseInt(cantidadCuotas) || 1;
      const yaPagadas = parseInt(cuotasPagadas) || 0;
      const inputMonto = desformatearInput(montoTotalFormateado) || 0;
      const lineaTotal = desformatearInput(lineaCreditoFormateada);
      let montoCuota = 0;
      let totalMonto = 0;
      if (tipoDeuda === 'tarjeta_credito') {
        montoCuota = inputMonto / numCuotas;
        totalMonto = inputMonto;
      } else {
        if (modoMonto === 'cuota') {
          montoCuota = inputMonto;
          totalMonto = inputMonto * numCuotas;
        } else {
          totalMonto = inputMonto;
          montoCuota = inputMonto / numCuotas;
        }
      }
      // Con alGuardar, la persistencia la decide quien abre el asistente (organización vía RPC).
      if (alGuardar) {
        await alGuardar({
          id: deudaEditandoId || null, tipo: tipoDeuda, titulo: titulo.trim(), moneda: monedaDeuda,
          linea: lineaTotal || 0, diaCierre: parseInt(fechaCierreTarjeta), diaVencimiento: parseInt(diaVencimiento),
          tasaInteres: parseFloat(tasaInteres) || 0, nroTarjeta: nroTarjeta.trim(), montoTotal: totalMonto, montoCuota,
          cantidadCuotas: numCuotas, cuotasPagadas: yaPagadas, fechaInicio: fechaInicioDeuda || null, medioPago: deudaMedioPago,
          cargos: desformatearInput(cargosMensualesFormateado) || 0,
          debitoAutomatico, cajaDebito: debitoAutomatico ? cajaDebito : null
        });
        toast.success(deudaEditandoId ? "¡Deuda actualizada con éxito! " : "¡Deuda registrada con éxito! ", { id: toastId });
        onGuardado();
        return;
      }
      if (deudaEditandoId && deudaEditando.cuotas_detalle?.some(c => Number(c.monto_abonado) > 0)) {
        const res = await deudasService.actualizarDeuda(deudaEditandoId, {
          titulo: titulo.trim(),
          medio_pago: deudaMedioPago
        });
        if (res.error) throw res.error;
        await onGuardarContexto?.(deudaEditandoId, {
          debito_automatico: debitoAutomatico,
          caja_debito_id: debitoAutomatico ? cajaDebito : null
        });
        toast.success('Datos actualizados · Pagos conservados', {
          id: toastId
        });
        onGuardado();
        return;
      }
      let maestraId = deudaEditandoId;
      if (deudaEditandoId) {
        const {
          error: errM
        } = await deudasService.actualizarDeuda(deudaEditandoId, {
          titulo: titulo.trim(),
          tipo: tipoDeuda,
          alcance: alcanceDeuda,
          permite_pago_parcial: tipoDeuda !== 'fija',
          moneda: monedaDeuda,
          linea_credito_total: lineaTotal || 0,
          linea_credito_disponible: (lineaTotal || 0) - (tipoDeuda === 'tarjeta_credito' ? totalMonto : 0),
          fecha_cierre_tarjeta: tipoDeuda === 'tarjeta_credito' ? parseInt(fechaCierreTarjeta) : null,
          nro_tarjeta: tipoDeuda === 'tarjeta_credito' ? nroTarjeta.trim() : null,
          estado: yaPagadas >= numCuotas ? 'cerrada' : 'activa',
          tasa_interes: tipoDeuda === 'tarjeta_credito' || tipoDeuda === 'fija' ? parseFloat(tasaInteres) || 0 : 0,
          medio_pago: deudaMedioPago,
          tipo_cuenta: deudaMedioPago === 'transferencia' ? deudaTipoCuenta : null,
          alias_cuenta: deudaMedioPago === 'transferencia' && deudaTipoCuenta === 'alias' ? deudaAliasCuenta.trim() : null,
          nro_cuenta: deudaMedioPago === 'transferencia' && deudaTipoCuenta === 'nro_cuenta' ? deudaNroCuenta.trim() : null,
          nombre_titular: deudaMedioPago === 'transferencia' && deudaTipoCuenta === 'nro_cuenta' ? deudaNombreTitular.trim() : null,
          ci_titular: deudaMedioPago === 'transferencia' && deudaTipoCuenta === 'nro_cuenta' ? deudaCiTitular.trim() : null
        });
        if (errM) throw errM;
        const {
          error: errDel
        } = await deudasService.eliminarCuotasDeDeuda(deudaEditandoId);
        if (errDel) throw errDel;
      } else {
        const {
          data: maestra,
          error: errM
        } = await deudasService.crearDeuda({
          espacio_id: eid,
          creador_id: usuarioActual.id,
          titulo: titulo.trim(),
          tipo: tipoDeuda,
          alcance: alcanceDeuda,
          permite_pago_parcial: tipoDeuda !== 'fija',
          moneda: monedaDeuda,
          linea_credito_total: lineaTotal || 0,
          linea_credito_disponible: (lineaTotal || 0) - (tipoDeuda === 'tarjeta_credito' ? totalMonto : 0),
          fecha_cierre_tarjeta: tipoDeuda === 'tarjeta_credito' ? parseInt(fechaCierreTarjeta) : null,
          nro_tarjeta: tipoDeuda === 'tarjeta_credito' ? nroTarjeta.trim() : null,
          estado: yaPagadas >= numCuotas ? 'cerrada' : 'activa',
          tasa_interes: tipoDeuda === 'tarjeta_credito' || tipoDeuda === 'fija' ? parseFloat(tasaInteres) || 0 : 0,
          medio_pago: deudaMedioPago,
          tipo_cuenta: deudaMedioPago === 'transferencia' ? deudaTipoCuenta : null,
          alias_cuenta: deudaMedioPago === 'transferencia' && deudaTipoCuenta === 'alias' ? deudaAliasCuenta.trim() : null,
          nro_cuenta: deudaMedioPago === 'transferencia' && deudaTipoCuenta === 'nro_cuenta' ? deudaNroCuenta.trim() : null,
          nombre_titular: deudaMedioPago === 'transferencia' && deudaTipoCuenta === 'nro_cuenta' ? deudaNombreTitular.trim() : null,
          ci_titular: deudaMedioPago === 'transferencia' && deudaTipoCuenta === 'nro_cuenta' ? deudaCiTitular.trim() : null
        });
        if (errM) throw errM;
        maestraId = maestra.id;
      }
      const cuotas = [];
      let fechaBase = new Date();
      if (fechaInicioDeuda) {
        const parts = fechaInicioDeuda.split("-");
        if (parts.length === 3) {
          fechaBase = new Date(parseInt(parts[0], 10), parseInt(parts[1], 10) - 1, parseInt(parts[2], 10));
        }
      }
      const hoyDia = fechaBase.getDate();
      const mesProximo = parseInt(diaVencimiento) < hoyDia ? 1 : 0;
      const mesInicio = fechaInicioDeuda ? fechaBase.getMonth() : fechaBase.getMonth() + mesProximo - yaPagadas;
      const anioBase = fechaBase.getFullYear();
      for (let i = 1; i <= numCuotas; i++) {
        let fv = new Date(anioBase, mesInicio + (i - 1), parseInt(diaVencimiento));
        fv = ajustarDiaHabil(fv);
        const esPagada = i <= yaPagadas;
        cuotas.push({
          deuda_maestra_id: maestraId,
          espacio_id: eid,
          numero_cuota: i,
          monto_cuota: montoCuota,
          monto_abonado: esPagada ? montoCuota : 0,
          cargos: tipoDeuda === 'fija' ? desformatearInput(cargosMensualesFormateado) || 0 : 0,
          pago_minimo: i === 1 ? desformatearInput(pagoMinimoFormateado) || 0 : 0,
          fecha_vencimiento: `${fv.getFullYear()}-${String(fv.getMonth() + 1).padStart(2, '0')}-${String(fv.getDate()).padStart(2, '0')}`,
          estado: esPagada ? 'pagado' : 'pendiente',
          fecha_pago: esPagada ? fechaInicioDeuda ? fv.toISOString() : new Date().toISOString() : null,
          pagador_id: esPagada ? usuarioActual.id : null
        });
      }
      const {
        error: errorCuotas
      } = await deudasService.insertarCuotas(cuotas);
      if (errorCuotas) throw errorCuotas;
      await onGuardarContexto?.(maestraId, {
        debito_automatico: debitoAutomatico,
        caja_debito_id: debitoAutomatico ? cajaDebito : null
      });
      toast.success(deudaEditandoId ? "¡Deuda actualizada con éxito! " : "¡Deuda registrada con éxito! ", {
        id: toastId
      });
      onGuardado();
    } catch (err) {
      avisarError(err, {
        id: toastId
      });
    } finally {
      setGuardando(false);
    }
  }
  const proyectado = projectedHealth();
  const zonaPeligro = proyectado > 40;
  return <FormPage resumen={<><p className={styles.texto}>{titulo || "Nuevo compromiso"}</p><p className={styles.importe}>{montoTotalFormateado || "0"} {monedaDeuda}</p><p className={styles.texto}>{`Paso ${pasoDeuda} de 3 · ${cantidadCuotas} cuotas`}</p></>} onClose={onClose} ariaLabel={deudaEditandoId ? 'Editar compromiso' : 'Nuevo compromiso'}>

      {/* Header con Indicador de Pasos / Wizard */}
      <div>
        <div className={styles.barra}>
          <span className={styles.estado}>
            Paso {pasoDeuda} de 3
          </span>
        </div>
        {/* Progress bar */}
        <progress className={styles.progreso} value={pasoDeuda} max="3" aria-label="Pasos de la deuda" />
      </div>

      <form onSubmit={guardarDeudaPro} className={styles.formulario}>
        {/* En organización préstamos y tarjetas no usan débito automático (lo rechaza el servidor). */}
        {cajas && !alGuardar && pasoDeuda === 3 && <section className={styles.grupo}><label className={styles.etiqueta}><input type="checkbox" checked={debitoAutomatico} onChange={e => setDebitoAutomatico(e.target.checked)} className={styles.control} />¿Tiene débito automático?</label>{debitoAutomatico && <><Field label="¿De qué caja se debita?">{props => <Select {...props} value={cajaDebito} onChange={e => setCajaDebito(e.target.value)} required>{cajas.map(c => <option key={c.id} value={c.id}>{c.nombre}</option>)}</Select>}</Field><Button variante="ghost" onClick={onCrearCaja}>+ Crear caja rápida</Button></>}</section>}

        {/* ── PASO 1: Alcance, Tipo y Descripción ── */}
        {pasoDeuda === 1 && <div className={styles.grupo}>
            {/* En organización (alGuardar) no hay alcance familiar/individual: la deuda es del equipo. */}
            {!alGuardar && <div className={styles.campo}>
              <label className={styles.etiqueta}>1. Alcance de la Deuda</label>
              <div className={styles.fila}>
                {['familiar', 'individual'].map(a => <button key={a} type="button" onClick={() => setAlcanceDeuda(a)} className={styles.fila} data-active={alcanceDeuda === a}>
                    {a === 'familiar' ? ' Compartida (Familiar)' : ' Individual'}
                  </button>)}
              </div>
            </div>}

            <div className={styles.campo}>
              <label className={styles.etiqueta}>{alGuardar ? '1.' : '2.'} Tipo de Compromiso</label>
              <div className={styles.fila}>
                {tiposPermitidos.map(t => {
              let label = t;
              if (t === 'fija') label = 'Cuota Fija';else if (t === 'flexible') label = 'Flexible';else if (t === 'tarjeta_credito') label = 'Tarjeta Crédito';
              return <button key={t} type="button" onClick={() => setTipoDeuda(t)} className={styles.fila} data-active={tipoDeuda === t}>
                      {label}
                    </button>;
            })}
              </div>
            </div>

            <div className={styles.campo}>
              <label className={styles.etiqueta}>{alGuardar ? '2.' : '3.'} Nombre / Descripción del Préstamo o Tarjeta</label>
              <input type="text" placeholder="Ej: Préstamo Vehículo Itaú, Tarjeta Continental..." aria-label="Nombre de la deuda" value={titulo} onChange={e => setTitulo(e.target.value)} required className={styles.control} />
              {tipoDeuda === 'fija' && <div className={styles.fila}>
                  <span>Sugeridos:</span>
                  {["Préstamo Consumo", "Préstamo Vehículo", "Hipotecario"].map(sug => <button key={sug} type="button" onClick={() => setTitulo(sug)} className={styles.accion}>
                      {sug}
                    </button>)}
                </div>}
            </div>

            <div className={`form-actions ${styles.acciones}`}>
              <button type="button" disabled={!titulo.trim()} onClick={() => setPasoDeuda(2)} className={styles.fila}>
                Siguiente: Montos y Cuotas <ArrowRight size={16} />
              </button>
            </div>
          </div>}

        {deudaEditando?.cuotas_detalle?.some(c => Number(c.monto_abonado) > 0) && <p className={styles.texto}>Los pagos y sus importes se conservan. Los ajustes de dinero se realizan desde el movimiento de pago.</p>}
        {/* ── PASO 2: Montos, Moneda y Cuotas ── */}
        {pasoDeuda === 2 && <div className={styles.grupo}>
            {tipoDeuda !== 'tarjeta_credito' && <div className={styles.campo}>
                <label className={styles.etiqueta}>Forma de Ingreso del Monto</label>
                <div className={styles.fila}>
                  <button type="button" onClick={() => cambiarModoMonto('cuota')} className={styles.fila} data-active={modoMonto === 'cuota'}>
                    Ingresar por Cuota
                  </button>
                  <button type="button" onClick={() => cambiarModoMonto('total')} className={styles.fila} data-active={modoMonto === 'total'}>
                    Ingresar por Monto Total
                  </button>
                </div>
              </div>}

            <div className={styles.montosDeuda}>
              <div className={styles.campo}>
                <label className={styles.etiqueta}>
                  {tipoDeuda === 'tarjeta_credito' ? 'Monto Deuda Actual' : modoMonto === 'cuota' ? 'Monto Cuota Mensual' : 'Monto Total Deuda'}
                </label>
                <input type="text" aria-label="Monto de la deuda" value={montoTotalFormateado} onChange={e => setMontoTotalFormateado(formatarInput(e.target.value))} placeholder="0" required className={styles.control} />
              </div>
              <div className={styles.campo}>
                <label className={styles.etiqueta}>Moneda</label>
                <Select value={monedaDeuda} onChange={e => setMonedaDeuda(e.target.value)}>
                  <option value="PYG">PYG (Gs.)</option>
                  <option value="BRL">BRL (R$)</option><option value="USD">USD</option>
                </Select>
              </div>
              {tipoDeuda !== 'tarjeta_credito' && <Field label="Cuotas">{props => <Input {...props} type="number" min="1" aria-label="Cantidad de cuotas" value={cantidadCuotas} onChange={e => setCantidadCuotas(e.target.value)} />}</Field>}
              <Field label="Vencimiento">{props => <Input {...props} type="date" value={fechaInicioDeuda} onChange={e => setFechaInicioDeuda(e.target.value)} />}</Field>
            </div>

            {(() => {
          const inputVal = desformatearInput(montoTotalFormateado) || 0;
          const numCuotas = parseInt(cantidadCuotas) || 1;
          if (!inputVal) return null;
          if (tipoDeuda !== 'tarjeta_credito') {
            if (modoMonto === 'cuota') {
              const totalCalculado = inputVal * numCuotas;
              return <div className={styles.barra}>
                      <span> Monto Total estimado:</span>
                      <span>{<Monto valor={totalCalculado} moneda={monedaDeuda} />}</span>
                    </div>;
            } else {
              const cuotaCalculada = Math.round(inputVal / numCuotas);
              return <div className={styles.barra}>
                      <span> Cuota estimada (lineal):</span>
                      <span>{<Monto valor={cuotaCalculada} moneda={monedaDeuda} />}</span>
                    </div>;
            }
          }
          return null;
        })()}

            {tipoDeuda === 'tarjeta_credito' ? <div className={styles.grilla}>
                <div className={styles.campo}>
                  <label className={styles.etiqueta}>Pago Mínimo</label>
                  <input type="text" value={pagoMinimoFormateado} onChange={e => setPagoMinimoFormateado(formatarInput(e.target.value))} placeholder="0" className={styles.control} />
                </div>
                <div className={styles.campo}>
                  <label className={styles.etiqueta}>Línea de Crédito</label>
                  <input type="text" aria-label="Línea de crédito total" value={lineaCreditoFormateada} onChange={e => setLineaCreditoFormateada(formatarInput(e.target.value))} placeholder="0" className={styles.control} />
                </div>
              </div> : <div className={styles.grilla}>
                <div className={styles.campo}>
                  <label className={styles.etiqueta}>Cuotas Totales</label>
                  <input type="number" min="1" aria-label="Cantidad de cuotas" value={cantidadCuotas} onChange={e => setCantidadCuotas(e.target.value)} className={styles.control} />
                </div>
                <div className={styles.campo}>
                  <label className={styles.etiqueta}>Cuotas Ya Pagadas</label>
                  <input type="number" min="0" max={cantidadCuotas} value={cuotasPagadas} onChange={e => setCuotasPagadas(e.target.value)} className={styles.control} />
                </div>
              </div>}

            <div className={`form-actions ${styles.acciones}`}>
              <button type="button" onClick={() => setPasoDeuda(1)} className={styles.fila}>
                <ArrowLeft size={16} /> Atrás
              </button>
              <button type="button" disabled={!montoTotalFormateado} onClick={() => setPasoDeuda(3)} className={styles.fila}>
                Siguiente: Vencimiento <ArrowRight size={16} />
              </button>
            </div>
          </div>}

        {/* ── PASO 3: Vencimientos y Opciones Avanzadas ── */}
        {pasoDeuda === 3 && <div className={styles.grupo}>
            <div className={styles.grilla}>
              <div className={styles.campo}>
                <label className={styles.etiqueta}>Fecha 1º Vencimiento</label>
                <input type="date" value={fechaInicioDeuda} onChange={e => setFechaInicioDeuda(e.target.value)} className={styles.control} />
              </div>
              <div className={styles.campo}>
                <label className={styles.etiqueta}>Día de Cobro Mensual</label>
                <input type="number" min="1" max="31" value={diaVencimiento} onChange={e => setDiaVencimiento(e.target.value)} className={styles.control} />
              </div>
            </div>

            {tipoDeuda === 'tarjeta_credito' && <div className={styles.campo}>
                <label htmlFor="deuda-dia-cierre" className={styles.etiqueta}>Día de Cierre de la Tarjeta</label>
                <input id="deuda-dia-cierre" type="number" inputMode="numeric" min="1" max="31" value={fechaCierreTarjeta} onChange={e => setFechaCierreTarjeta(e.target.value)} className={styles.control} />
                <p className={styles.texto}>Ese día se cierra el ciclo y se genera el saldo del mes siguiente.</p>
              </div>}

            {/* BOTÓN COLAPSABLE AVANZADO */}
            <div>
              <button type="button" onClick={() => setModoAvanzadoDeuda(!modoAvanzadoDeuda)} className={styles.barra}>
                <span className={styles.fila}>
                  <Settings2 size={16} />
                  {modoAvanzadoDeuda ? "Ocultar Intereses y CBU / Alias" : "Agregar Intereses o CBU / Alias (Opcional)"}
                </span>
                {modoAvanzadoDeuda ? <ChevronUp size={16} /> : <ChevronDown size={16} />}
              </button>
            </div>


              {modoAvanzadoDeuda && <div className={styles.grupo}>
                  {tipoDeuda === 'tarjeta_credito' && <div className={styles.grilla}>
                      <div className={styles.campo}>
                        <label className={styles.etiqueta}><Hash size={12} /> Últimos 4 dígitos</label>
                        <input type="text" maxLength="4" placeholder="Ej: 1234" value={nroTarjeta} onChange={e => setNroTarjeta(e.target.value.replace(/\D/g, ''))} className={styles.control} />
                      </div>
                      <div className={styles.campo}>
                        <label className={styles.etiqueta}><Percent size={12} /> Interés Anual (%)</label>
                        <input type="number" step="0.01" min="0" placeholder="Ej: 15" aria-label="Tasa de interés anual" value={tasaInteres} onChange={e => setTasaInteres(e.target.value)} className={styles.control} />
                      </div>
                    </div>}

                  {tipoDeuda === 'fija' && <div className={styles.grilla}>
                      <div className={styles.campo}>
                        <label className={styles.etiqueta}><Percent size={12} /> Interés Anual (%)</label>
                        <input type="number" step="0.01" min="0" placeholder="Ej: 24" aria-label="Tasa de interés anual" value={tasaInteres} onChange={e => setTasaInteres(e.target.value)} className={styles.control} />
                      </div>
                      <div className={styles.campo}>
                        <label className={styles.etiqueta}> Seguros / Cuota</label>
                        <input type="text" placeholder="Ej: 4.500" aria-label="Cargos y seguros" value={cargosMensualesFormateado} onChange={e => setCargosMensualesFormateado(formatarInput(e.target.value))} className={styles.control} />
                      </div>
                    </div>}

                  {/* Medio de pago & Cuenta */}
                  <div className={styles.campo}>
                    <label className={styles.etiqueta}>Medio de Pago habitual</label>
                    <SelectorCatalogo grupo="medio_pago" aria-label="Medio de pago" value={deudaMedioPago} onChange={e => setDeudaMedioPago(e.target.value)} />
                  </div>

                  {deudaMedioPago === 'transferencia' && <div className={styles.grupo}>
                      <div className={styles.fila}>
                        <button type="button" onClick={() => setDeudaTipoCuenta('alias')} className={styles.fila} data-active={deudaTipoCuenta === 'alias'}>Alias / CBU</button>
                        <button type="button" onClick={() => setDeudaTipoCuenta('nro_cuenta')} className={styles.fila} data-active={deudaTipoCuenta === 'nro_cuenta'}>Nro. Cuenta</button>
                      </div>
                      {deudaTipoCuenta === 'alias' ? <input type="text" aria-label="Alias o CBU" placeholder="Ej: mi.alias.banco" value={deudaAliasCuenta} onChange={e => setDeudaAliasCuenta(e.target.value)} className={styles.control} /> : <>
                          <input type="text" aria-label="Número de cuenta" placeholder="Ej: 001-123456-00" value={deudaNroCuenta} onChange={e => setDeudaNroCuenta(e.target.value)} className={styles.control} />
                          <div className={styles.grilla}>
                            <div className={styles.campo}>
                              <label htmlFor="deuda-titular" className={styles.etiqueta}>Nombre del Titular</label>
                              <input id="deuda-titular" type="text" autoComplete="name" placeholder="Titular de la cuenta" value={deudaNombreTitular} onChange={e => setDeudaNombreTitular(e.target.value)} className={styles.control} />
                            </div>
                            <div className={styles.campo}>
                              <label htmlFor="deuda-ci" className={styles.etiqueta}>CI / Documento</label>
                              <input id="deuda-ci" type="text" inputMode="numeric" placeholder="Ej: 1234567" value={deudaCiTitular} onChange={e => setDeudaCiTitular(e.target.value)} className={styles.control} />
                            </div>
                          </div>
                        </>}
                    </div>}
                </div>}


            {zonaPeligro && <div className={styles.fila}>
                <AlertTriangle size={20} className={styles.icono} />
                <p className={styles.texto}> ¡Índice al {proyectado.toFixed(1)}%! Superás el límite saludable del BCP (40%).</p>
              </div>}

            <div className={`form-actions ${styles.acciones}`}>
              <button type="button" onClick={() => setPasoDeuda(2)} className={styles.fila}>
                <ArrowLeft size={16} /> Atrás
              </button>
              <button type="submit" disabled={guardando} className={styles.fila} data-active={zonaPeligro}>
                {guardando ? <Loader2 size={18} className={styles.cargando} /> : deudaEditandoId ? "GUARDAR CAMBIOS" : "FINALIZAR Y REGISTRAR"}
              </button>
            </div>
          </div>}

      </form>
    </FormPage>;
}
