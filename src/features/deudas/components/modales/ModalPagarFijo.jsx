import styles from "../../../../shared/ui/Registros.module.css";
import { Select } from '../../../../shared/ui/Select';
import { useValorCatalogo } from '../../../../shared/hooks/useCatalogos';
import { SelectorCatalogo } from '../../../../shared/ui/SelectorCatalogo';
import { avisarError } from "../../../../shared/lib/avisos";
import { useState } from 'react';
import { toast } from 'react-hot-toast';
import { Copy } from '../../../../shared/ui/Iconos';
import { formatarInput, desformatearInput } from '../../../../shared/lib/formatters';
import { insertarGastos } from '../../../../services/gastos.service';
import { valoresInicialesPagoFijo } from '../../lib/formularios';
import { FormPage } from '../../../../shared/ui/FormPage';
import { obtenerCajaUsuario } from '../../../../shared/lib/cajas';
import { FechaReal } from '../../../../shared/ui/FechaReal';
import { fechaLocal } from '../../../organizacion/lib/adaptadores';

/** Registra el pago real del mes de un gasto fijo. */
export default function ModalPagarFijo({
  gastoFijoAPagar,
  usuarioActual,
  otroUsuario,
  datosHogar,
  onClose,
  onGuardado,
  onEditarMedioPago,
  cajas,
  alGuardar
}) {
  const [ini] = useState(() => valoresInicialesPagoFijo(gastoFijoAPagar, usuarioActual?.id));
  const [pagarMontoFormateado, setPagarMontoFormateado] = useState(ini.pagarMontoFormateado);
  const [pagarMoneda, setPagarMoneda] = useState(ini.pagarMoneda);
  const [pagarPagadorId, setPagarPagadorId] = useState(ini.pagarPagadorId);
  const [pagarParaQuien, setPagarParaQuien] = useState(ini.pagarParaQuien);
  const [pagarMedioPago, setPagarMedioPago] = useValorCatalogo('medio_pago', gastoFijoAPagar?.medio_pago ?? undefined);
  // Organización (alGuardar): el pago sale de una caja; por defecto, la del usuario.
  const [cajaPago, setCajaPago] = useState(() => obtenerCajaUsuario(cajas, usuarioActual) || cajas?.[0]?.id || '');
  const [guardando, setGuardando] = useState(false);
  const [fecha, setFecha] = useState(fechaLocal);
  const registrarPagoGastoFijo = async e => {
    e.preventDefault();
    const montoLimpio = desformatearInput(pagarMontoFormateado);
    if (!montoLimpio || !gastoFijoAPagar || !usuarioActual || !datosHogar) return;
    if (guardando) return;
    const toastId = toast.loading("Registrando pago de servicio...");
    setGuardando(true);
    try {
      if (alGuardar) {
        await alGuardar({ fecha, monto: montoLimpio, medio: pagarMedioPago, cajaId: cajaPago || null });
        toast.success("¡Pago registrado y guardado! ", { id: toastId });
        onGuardado();
        return;
      }
      const {
        error
      } = await insertarGastos([{
        espacio_id: datosHogar.espacio_id,
        usuario_id: usuarioActual.id,
        pagador_id: pagarPagadorId,
        concepto: `[FIJO] ${gastoFijoAPagar.concepto}`,
        monto: montoLimpio,
        moneda: pagarMoneda,
        categoria: gastoFijoAPagar.categoria,
        para_quien: pagarParaQuien,
        medio_pago: pagarMedioPago,
        tipo_cuenta: gastoFijoAPagar?.tipo_cuenta || null,
        alias_cuenta: gastoFijoAPagar?.alias_cuenta || null,
        nro_cuenta: gastoFijoAPagar?.nro_cuenta || null,
        nombre_titular: gastoFijoAPagar?.nombre_titular || null,
        ci_titular: gastoFijoAPagar?.ci_titular || null
      }]);
      if (error) throw error;
      toast.success("¡Pago registrado y guardado! ", {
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
  };
  return <FormPage resumen={<><p className={styles.texto}>{gastoFijoAPagar.concepto}</p><p className={styles.importe}>{pagarMontoFormateado || "0"} {pagarMoneda}</p><p className={styles.texto}>{pagarMedioPago}</p></>} onClose={onClose} ariaLabel="Pagar servicio">
      <h2 className={styles.fila}>
        Pagar Servicio
      </h2>
      <p className={styles.texto}>{gastoFijoAPagar.concepto}</p>
      <form onSubmit={registrarPagoGastoFijo} className={styles.formulario}>
        {alGuardar && <><FechaReal value={fecha} onChange={e => setFecha(e.target.value)} /><p className={styles.texto}>Vencimiento del período a pagar: {gastoFijoAPagar.vencimiento || gastoFijoAPagar.fecha_vencimiento}. Para otro período, revisá el siguiente vencimiento después de guardar.</p></>}
        <div className={styles.campo}>
          <label htmlFor="pago-fijo-monto" className={styles.etiqueta}>Monto real de la factura</label>
          <div>
            <input id="pago-fijo-monto" type="text" value={pagarMontoFormateado} onChange={e => setPagarMontoFormateado(formatarInput(e.target.value))} placeholder="0" required className={styles.control} />
            <span>{pagarMoneda}</span>
          </div>
        </div>

        {alGuardar && <div className={styles.campo}>
          <label id="pago-fijo-caja-label" htmlFor="pago-fijo-caja" className={styles.etiqueta}>Caja de pago</label>
          <Select id="pago-fijo-caja" aria-labelledby="pago-fijo-caja-label" value={cajaPago} onChange={e => setCajaPago(e.target.value)} required>
            {(cajas || []).map(c => <option key={c.id} value={c.id}>{c.nombre}</option>)}
          </Select>
        </div>}

        {!alGuardar && <div className={styles.grilla}>
          <div className={styles.campo}>
            <label className={styles.etiqueta}>Moneda</label>
            <Select value={pagarMoneda} onChange={e => setPagarMoneda(e.target.value)}>
              <option value="PYG">PYG</option>
              <option value="BRL">BRL</option>
            </Select>
          </div>
          <div className={styles.campo}>
            <label className={styles.etiqueta}>Quién Pagó</label>
            <Select value={pagarPagadorId} onChange={e => setPagarPagadorId(e.target.value)}>
              <option value={usuarioActual?.id}>{usuarioActual?.nombre} (Yo)</option>
              {otroUsuario && <option value={otroUsuario.id}>{otroUsuario.nombre}</option>}
            </Select>
          </div>
        </div>}

        {!alGuardar && <div className={styles.campo}>
          <label className={styles.etiqueta}>Alcance del Gasto</label>
          <Select value={pagarParaQuien} onChange={e => setPagarParaQuien(e.target.value)}>
            <option value="Ambos">Ambos (Compartido 50/50)</option>
            <option value="Yo">Solo Yo</option>
            <option value="Pareja">Pareja</option>
          </Select>
        </div>}

        {/* ── MEDIO DE PAGO ── */}
        <div className={styles.campo}>
          <label id="pago-fijo-medio-label" htmlFor="pago-fijo-medio" className={styles.etiqueta}>Medio de pago</label>
          <SelectorCatalogo id="pago-fijo-medio" aria-labelledby="pago-fijo-medio-label" grupo="medio_pago" value={pagarMedioPago} onChange={e => setPagarMedioPago(e.target.value)} />
        </div>

        {/* ── DATOS DE CUENTA GUARDADOS (con opción de copiar) ── */}
        {pagarMedioPago === 'transferencia' && <div className={styles.grupo}>
            {gastoFijoAPagar?.tipo_cuenta === 'alias' && gastoFijoAPagar?.alias_cuenta && <div className={styles.barra}>
                <div>
                  <p className={styles.texto}>Alias / CBU para transferir</p>
                  <p className={styles.texto}>{gastoFijoAPagar.alias_cuenta}</p>
                </div>
                <button type="button" onClick={() => {
            navigator.clipboard.writeText(gastoFijoAPagar.alias_cuenta);
            toast.success("¡Alias copiado al portapapeles! ", {
              icon: ""
            });
          }} className={styles.fila}>
                  <Copy size={12} /> Copiar Alias
                </button>
              </div>}
            {gastoFijoAPagar?.tipo_cuenta === 'nro_cuenta' && gastoFijoAPagar?.nro_cuenta && <div className={styles.grupo}>
                <div className={styles.barra}>
                  <div>
                    <p className={styles.texto}>Nro. de Cuenta</p>
                    <p className={styles.texto}>{gastoFijoAPagar.nro_cuenta}</p>
                  </div>
                  <button type="button" onClick={() => {
              navigator.clipboard.writeText(gastoFijoAPagar.nro_cuenta);
              toast.success("¡Número de cuenta copiado! ", {
                icon: ""
              });
            }} className={styles.fila}>
                    <Copy size={12} /> Copiar Cuenta
                  </button>
                </div>
                {gastoFijoAPagar.nombre_titular && <div>
                    <p className={styles.texto}>Titular</p>
                    <p className={styles.texto}>{gastoFijoAPagar.nombre_titular}</p>
                  </div>}
                {gastoFijoAPagar.ci_titular && <div>
                    <p className={styles.texto}>CI / Documento</p>
                    <p className={styles.texto}>{gastoFijoAPagar.ci_titular}</p>
                  </div>}
              </div>}
            {!gastoFijoAPagar?.alias_cuenta && !gastoFijoAPagar?.nro_cuenta && <div className={styles.barra}>
                <span>Sin datos de cuenta configurados</span>
                <button type="button" onClick={() => {
            onClose();
            onEditarMedioPago(gastoFijoAPagar, 'gasto_fijo');
          }} className={styles.accion}>
                  + Agregar datos
                </button>
              </div>}
          </div>}

        {/* ── AVISO EFECTIVO ── */}
        {pagarMedioPago === 'efectivo' && <div className={styles.fila}>
            <span></span>
            <p className={styles.texto}>Pago en efectivo — no requiere datos de cuenta</p>
          </div>}

        <button type="submit" disabled={guardando} className={styles.accion}>
          CONFIRMAR PAGO
        </button>
      </form>
    </FormPage>;
}
