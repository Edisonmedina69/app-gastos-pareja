import styles from "../../../../shared/ui/Registros.module.css";
import { Select } from '../../../../shared/ui/Select';
import { avisarError } from "../../../../shared/lib/avisos";
import { useState } from 'react';
import { toast } from 'react-hot-toast';
import { Loader2 } from '../../../../shared/ui/Iconos';
import { formatarInput, desformatearInput } from '../../../../shared/lib/formatters';
import * as gastosProgramadosService from '../../../../services/gastosProgramados.service';
import { valoresInicialesPrevision } from '../../lib/formularios';
import { FormPage } from '../../../../shared/ui/FormPage';

/** Alta o ajuste de una previsión (tope mensual de gasto por categoría). */
export default function ModalPrevision({
  prevision,
  usuarioActual,
  otroUsuario,
  datosHogar,
  monedaGlobal,
  onClose,
  onGuardado,
  destinatarios,
  alGuardar
}) {
  const [ini] = useState(() => valoresInicialesPrevision(prevision, monedaGlobal));
  const idPrevisionEditando = ini.idPrevisionEditando;
  const [guardando, setGuardando] = useState(false);
  const [previsionConcepto, setPrevisionConcepto] = useState(ini.previsionConcepto);
  const [previsionMontoFormateado, setPrevisionMontoFormateado] = useState(ini.previsionMontoFormateado);
  const [previsionMoneda, setPrevisionMoneda] = useState(ini.previsionMoneda);
  const [previsionParaQuien, setPrevisionParaQuien] = useState(ini.previsionParaQuien);
  // Organización (alGuardar): destinatario = un integrante o todo el equipo (valor vacío).
  const [destinatario, setDestinatario] = useState(prevision?.responsable_usuario_id || '');
  const guardarPrevision = async e => {
    e.preventDefault();
    const montoLimpio = previsionMontoFormateado ? desformatearInput(previsionMontoFormateado) : 0;
    if (guardando || !usuarioActual || !datosHogar) return;
    setGuardando(true);
    const toastId = toast.loading("Guardando previsión...");
    try {
      if (alGuardar) {
        await alGuardar({ nombre: previsionConcepto.trim(), monto: montoLimpio, destinatario });
        toast.success(idPrevisionEditando ? "¡Previsión ajustada! " : "¡Previsión creada! ", { id: toastId });
        onGuardado();
        return;
      }
      const conceptoFinal = `[PRESUPUESTO] ${previsionConcepto.trim()}`;
      if (idPrevisionEditando) {
        const {
          error
        } = await gastosProgramadosService.actualizarGastoProgramado(idPrevisionEditando, {
          concepto: conceptoFinal,
          monto: montoLimpio,
          moneda: previsionMoneda,
          dia_recurrencia: 1,
          categoria: "Otros",
          para_quien: previsionParaQuien
        });
        if (error) throw error;
        toast.success("¡Previsión ajustada! ", {
          id: toastId
        });
      } else {
        const {
          error
        } = await gastosProgramadosService.insertarGastosProgramados([{
          espacio_id: datosHogar.espacio_id,
          usuario_id: usuarioActual.id,
          concepto: conceptoFinal,
          monto: montoLimpio,
          moneda: previsionMoneda,
          dia_recurrencia: 1,
          categoria: "Otros",
          para_quien: previsionParaQuien
        }]);
        if (error) throw error;
        toast.success("¡Previsión creada! ", {
          id: toastId
        });
      }
      onGuardado();
    } catch (err) {
      avisarError(err, {
        id: toastId
      });
    } finally {
      setGuardando(false);
    }
  };
  return <FormPage resumen={<><p className={styles.texto}>{previsionConcepto || "Previsión"}</p><p className={styles.importe}>{previsionMontoFormateado || "0"} {previsionMoneda}</p><p className={styles.texto}>{"Límite de gasto mensual"}</p></>} onClose={onClose} ariaLabel={idPrevisionEditando ? 'Ajustar previsión' : 'Nueva previsión'}>
      <h2 className={styles.fila}>
        {idPrevisionEditando ? 'Ajustar Previsión' : 'Nueva Previsión'}
      </h2>
      <form onSubmit={guardarPrevision} className={styles.formulario}>
        <div className={styles.campo}>
          <label className={styles.etiqueta}>Nombre de la Previsión / Sobre</label>
          <input type="text" aria-label="Nombre de la previsión" placeholder="Ej: Belleza, Ocio, Cine, Ropa..." value={previsionConcepto} onChange={e => setPrevisionConcepto(e.target.value)} required className={styles.control} />
        </div>

        <div className={styles.campo}>
          <label className={styles.etiqueta}>Monto Límite Mensual</label>
          <div>
            <input type="text" aria-label="Monto límite mensual" value={previsionMontoFormateado} onChange={e => setPrevisionMontoFormateado(formatarInput(e.target.value))} placeholder="0" required className={styles.control} />
            <span>{previsionMoneda}</span>
          </div>
        </div>

        {alGuardar && <div className={styles.campo}>
          <label htmlFor="prevision-destino" className={styles.etiqueta}>Destinado a</label>
          <Select id="prevision-destino" aria-label="Destinado a" value={destinatario} onChange={e => setDestinatario(e.target.value)}>
            {(destinatarios || []).map(d => <option key={d.valor || 'equipo'} value={d.valor}>{d.etiqueta}</option>)}
          </Select>
        </div>}

        {!alGuardar && <div className={styles.grilla}>
          <div className={styles.campo}>
            <label className={styles.etiqueta}>Moneda</label>
            <Select value={previsionMoneda} onChange={e => setPrevisionMoneda(e.target.value)} disabled={!!idPrevisionEditando}>
              <option value="PYG">PYG</option>
              <option value="BRL">BRL</option>
            </Select>
          </div>
          <div className={styles.campo}>
            <label className={styles.etiqueta}>Destinado A</label>
            <Select value={previsionParaQuien} onChange={e => setPrevisionParaQuien(e.target.value)}>
              <option value="Ambos">Ambos (Compartido)</option>
              <option value="Yo">{usuarioActual?.nombre || 'Solo Yo'}</option>
              {otroUsuario && <option value="Pareja">{otroUsuario.nombre} (Pareja)</option>}
            </Select>
          </div>
        </div>}

        <button type="submit" disabled={guardando} className={styles.accion}>
          {guardando ? <Loader2 className={styles.cargando} /> : "GUARDAR PREVISIÓN"}
        </button>
      </form>
    </FormPage>;
}
