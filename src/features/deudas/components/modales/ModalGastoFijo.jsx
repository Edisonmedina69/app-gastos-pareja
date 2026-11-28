import styles from "../../../../shared/ui/Registros.module.css";
import { Select } from '../../../../shared/ui/Select';
import { useValorCatalogo } from '../../../../shared/hooks/useCatalogos';
import { SelectorCatalogo } from '../../../../shared/ui/SelectorCatalogo';
import { avisarError } from "../../../../shared/lib/avisos";
import { useState } from 'react';
import { toast } from 'react-hot-toast';
import { motion } from 'framer-motion';
import { Loader2, Hash, Clock, ArrowRight, ArrowLeft } from '../../../../shared/ui/Iconos';
import { formatarInput, desformatearInput } from '../../../../shared/lib/formatters';
import * as gastosProgramadosService from '../../../../services/gastosProgramados.service';
import { valoresInicialesFijo } from '../../lib/formularios';
import { FormPage } from '../../../../shared/ui/FormPage';

/** Alta o ajuste de un gasto fijo mensual (servicios, alquiler, etc.). */
export default function ModalGastoFijo({
  fijo,
  usuarioActual,
  datosHogar,
  monedaGlobal,
  onClose,
  onGuardado
}) {
  const [ini] = useState(() => valoresInicialesFijo(fijo, monedaGlobal));
  const idFijoEditando = ini.idFijoEditando;
  const [pasoFijo, setPasoFijo] = useState(1); // 1: Datos principales, 2: Datos bancarios opcionales
  const [guardando, setGuardando] = useState(false);
  const [fijoConcepto, setFijoConcepto] = useState(ini.fijoConcepto);
  const [fijoMontoFormateado, setFijoMontoFormateado] = useState(ini.fijoMontoFormateado);
  const [fijoMoneda, setFijoMoneda] = useState(ini.fijoMoneda);
  const [fijoDiaRecurrencia, setFijoDiaRecurrencia] = useState(ini.fijoDiaRecurrencia);
  const [fijoCategoria, setFijoCategoria] = useState(ini.fijoCategoria);
  const [fijoParaQuien, setFijoParaQuien] = useState(ini.fijoParaQuien);
  const [fijoMedioPago, setFijoMedioPago] = useValorCatalogo('medio_pago', fijo?.medio_pago ?? undefined);
  const [fijoTipoCuenta, setFijoTipoCuenta] = useState(ini.fijoTipoCuenta);
  const [fijoAliasCuenta, setFijoAliasCuenta] = useState(ini.fijoAliasCuenta);
  const [fijoNroCuenta, setFijoNroCuenta] = useState(ini.fijoNroCuenta);
  const [fijoNombreTitular, setFijoNombreTitular] = useState(ini.fijoNombreTitular);
  const [fijoCiTitular, setFijoCiTitular] = useState(ini.fijoCiTitular);
  const guardarGastoFijo = async e => {
    e.preventDefault();
    const montoLimpio = fijoMontoFormateado ? desformatearInput(fijoMontoFormateado) : 0;
    if (guardando || !usuarioActual || !datosHogar) return;
    setGuardando(true);
    const toastId = toast.loading("Procesando compromiso fijo...");
    const timeoutId = setTimeout(() => {
      setGuardando(false);
      toast.error("Tiempo de espera agotado. Intentá de nuevo.", {
        id: toastId
      });
    }, 8000);
    try {
      if (idFijoEditando) {
        const {
          error
        } = await gastosProgramadosService.actualizarGastoProgramado(idFijoEditando, {
          concepto: fijoConcepto.trim(),
          monto: montoLimpio,
          dia_recurrencia: parseInt(fijoDiaRecurrencia),
          categoria: fijoCategoria,
          para_quien: fijoParaQuien,
          medio_pago: fijoMedioPago,
          tipo_cuenta: fijoMedioPago === 'transferencia' ? fijoTipoCuenta : null,
          alias_cuenta: fijoMedioPago === 'transferencia' && fijoTipoCuenta === 'alias' ? fijoAliasCuenta.trim() : null,
          nro_cuenta: fijoMedioPago === 'transferencia' && fijoTipoCuenta === 'nro_cuenta' ? fijoNroCuenta.trim() : null,
          nombre_titular: fijoMedioPago === 'transferencia' && fijoTipoCuenta === 'nro_cuenta' ? fijoNombreTitular.trim() : null,
          ci_titular: fijoMedioPago === 'transferencia' && fijoTipoCuenta === 'nro_cuenta' ? fijoCiTitular.trim() : null
        });
        clearTimeout(timeoutId);
        if (error) throw error;
        toast.success("¡Gasto fijo ajustado! ", {
          id: toastId
        });
      } else {
        const {
          error
        } = await gastosProgramadosService.insertarGastosProgramados([{
          espacio_id: datosHogar.espacio_id,
          usuario_id: usuarioActual.id,
          concepto: fijoConcepto.trim(),
          monto: montoLimpio,
          moneda: fijoMoneda,
          dia_recurrencia: parseInt(fijoDiaRecurrencia),
          categoria: fijoCategoria,
          para_quien: fijoParaQuien,
          medio_pago: fijoMedioPago,
          tipo_cuenta: fijoMedioPago === 'transferencia' ? fijoTipoCuenta : null,
          alias_cuenta: fijoMedioPago === 'transferencia' && fijoTipoCuenta === 'alias' ? fijoAliasCuenta.trim() : null,
          nro_cuenta: fijoMedioPago === 'transferencia' && fijoTipoCuenta === 'nro_cuenta' ? fijoNroCuenta.trim() : null,
          nombre_titular: fijoMedioPago === 'transferencia' && fijoTipoCuenta === 'nro_cuenta' ? fijoNombreTitular.trim() : null,
          ci_titular: fijoMedioPago === 'transferencia' && fijoTipoCuenta === 'nro_cuenta' ? fijoCiTitular.trim() : null
        }]);
        clearTimeout(timeoutId);
        if (error) throw error;
        toast.success("¡Gasto fijo programado! ", {
          id: toastId
        });
      }
      onGuardado();
    } catch (err) {
      clearTimeout(timeoutId);
      avisarError(err, {
        id: toastId
      });
    } finally {
      setGuardando(false);
    }
  };
  return <FormPage resumen={<><p className={styles.texto}>{fijoConcepto || "Gasto fijo"}</p><p className={styles.importe}>{fijoMontoFormateado || "0"} {fijoMoneda}</p><p className={styles.texto}>{`Día ${fijoDiaRecurrencia} de cada mes`}</p></>} onClose={onClose} ariaLabel={idFijoEditando ? 'Ajustar gasto fijo' : 'Programar gasto fijo'}>

      {/* Header Wizard Gasto Fijo */}
      <div>
        <div className={styles.barra}>
          <span className={styles.estado}>
            Paso {pasoFijo} de 2
          </span>
        </div>
        <div className={styles.fila}>
          <div className={styles.fila} />
          <div className={styles.fila} />
        </div>
      </div>

      <form onSubmit={guardarGastoFijo} className={styles.formulario}>
        {pasoFijo === 1 && <div className={styles.grupo}>
            <div className={styles.campo}>
              <label className={styles.etiqueta}>Concepto / Servicio</label>
              <input type="text" placeholder="Ej: Luz (ANDE), Agua, Alquiler..." value={fijoConcepto} onChange={e => setFijoConcepto(e.target.value)} required className={styles.control} />
            </div>

            <div className={styles.grilla}>
              <div className={styles.campo}>
                <label className={styles.etiqueta}>Monto Estimado</label>
                <input type="text" value={fijoMontoFormateado} onChange={e => setFijoMontoFormateado(formatarInput(e.target.value))} placeholder="Variable / Sin monto fijo" className={styles.control} />
              </div>
              <div className={styles.campo}>
                <label className={styles.etiqueta}>Moneda</label>
                <Select value={fijoMoneda} onChange={e => setFijoMoneda(e.target.value)} disabled={!!idFijoEditando}>
                  <option value="PYG">PYG</option>
                  <option value="BRL">BRL</option>
                </Select>
              </div>
            </div>

            <div className={styles.grilla}>
              <div className={styles.campo}>
                <label className={styles.etiqueta}>Día de Cobro/Venc.</label>
                <input type="number" min="1" max="31" value={fijoDiaRecurrencia} onChange={e => setFijoDiaRecurrencia(e.target.value)} required className={styles.control} />
              </div>
              <div className={styles.campo}>
                <label className={styles.etiqueta}>Categoría</label>
                <Select value={fijoCategoria} onChange={e => setFijoCategoria(e.target.value)}>
                  {["Casa", "Supermercado", "Salud", "Transporte", "Otros"].map(c => <option key={c} value={c}>{c}</option>)}
                </Select>
              </div>
            </div>

            <div className={styles.campo}>
              <label className={styles.etiqueta}>Alcance del Gasto</label>
              <Select value={fijoParaQuien} onChange={e => setFijoParaQuien(e.target.value)}>
                <option value="Ambos">Ambos (Familiar / Compartido)</option>
                <option value="Yo">Solo Yo</option>
                <option value="Pareja">Pareja</option>
              </Select>
            </div>

            <div className={`form-actions ${styles.acciones}`}>
              <button type="button" disabled={!fijoConcepto.trim()} onClick={() => setPasoFijo(2)} className={styles.fila}>
                Siguiente: Datos de Pago (Opcional) <ArrowRight size={16} />
              </button>
            </div>
          </div>}

        {pasoFijo === 2 && <div className={styles.grupo}>
            <div className={styles.campo}>
              <label className={styles.etiqueta}>Medio de Pago habitual</label>
              <SelectorCatalogo grupo="medio_pago" aria-label="Medio de pago" value={fijoMedioPago} onChange={e => setFijoMedioPago(e.target.value)} />
            </div>

            {fijoMedioPago === 'transferencia' && <div className={styles.grupo}>
                <div className={styles.fila}>
                  <button type="button" onClick={() => setFijoTipoCuenta('alias')} className={styles.fila} data-active={fijoTipoCuenta === 'alias'}>
                    Alias / CBU
                  </button>
                  <button type="button" onClick={() => setFijoTipoCuenta('nro_cuenta')} className={styles.fila} data-active={fijoTipoCuenta === 'nro_cuenta'}>
                    Nro. de Cuenta
                  </button>
                </div>

                {fijoTipoCuenta === 'alias' ? <div className={styles.campo}>
                    <label className={styles.etiqueta}>
                      <Hash size={12} /> Alias / CBU
                    </label>
                    <input type="text" placeholder="Ej: mi.alias.banco" value={fijoAliasCuenta} onChange={e => setFijoAliasCuenta(e.target.value)} className={styles.control} />
                  </div> : <div className={styles.grupo}>
                    <input type="text" placeholder="Nro. Cuenta (Ej: 001-123456-00)" value={fijoNroCuenta} onChange={e => setFijoNroCuenta(e.target.value)} className={styles.control} />
                    <div className={styles.grilla}>
                      <input type="text" placeholder="Titular" value={fijoNombreTitular} onChange={e => setFijoNombreTitular(e.target.value)} className={styles.control} />
                      <input type="text" placeholder="CI / Doc" value={fijoCiTitular} onChange={e => setFijoCiTitular(e.target.value)} className={styles.control} />
                    </div>
                  </div>}
              </div>}

            <div className={`form-actions ${styles.acciones}`}>
              <button type="button" onClick={() => setPasoFijo(1)} className={styles.fila}>
                <ArrowLeft size={16} /> Atrás
              </button>
              <button type="submit" disabled={guardando} className={styles.fila}>
                {guardando ? <Loader2 size={18} className={styles.cargando} /> : "FINALIZAR Y GUARDAR"}
              </button>
            </div>
          </div>}
      </form>
    </FormPage>;
}
