import styles from "../../../../shared/ui/Registros.module.css";
import { Select } from '../../../../shared/ui/Select';
import { avisarError } from "../../../../shared/lib/avisos";
import { useState } from 'react';
import { toast } from 'react-hot-toast';
import { formatarInput, desformatearInput } from '../../../../shared/lib/formatters';
import { insertarGastos } from '../../../../services/gastos.service';
import * as deudasService from '../../../../services/deudas.service';
import { FormPage } from '../../../../shared/ui/FormPage';

/** Carga una compra en una tarjeta de crédito: gasto + disponible + saldo del ciclo. */
export default function ModalCompra({
  compraSeleccionada,
  usuarioActual,
  datosHogar,
  onClose,
  onGuardado,
  alGuardar
}) {
  const [compraConcepto, setCompraConcepto] = useState('');
  const [compraMontoFormateado, setCompraMontoFormateado] = useState('');
  const [compraCategoria, setCompraCategoria] = useState('Otros');
  const [guardando, setGuardando] = useState(false);
  async function procesarCompraTarjeta(e) {
    e.preventDefault();
    if (!compraSeleccionada || !usuarioActual || !datosHogar) return;
    const montoCompra = desformatearInput(compraMontoFormateado);
    if (!montoCompra || montoCompra <= 0) return;
    const toastId = toast.loading("Registrando compra con tarjeta...");
    setGuardando(true);
    try {
      if (alGuardar) {
        await alGuardar({ concepto: compraConcepto.trim(), monto: montoCompra, categoria: compraCategoria });
        toast.success("¡Compra registrada y disponible actualizado! ", { id: toastId });
        onGuardado();
        return;
      }
      const eid = datosHogar.espacio_id;
      const {
        error: errG
      } = await insertarGastos([{
        concepto: `${compraConcepto.trim()} (Tarjeta: ${compraSeleccionada.titulo})`,
        monto: montoCompra,
        categoria: compraCategoria,
        usuario_id: usuarioActual.id,
        pagador_id: usuarioActual.id,
        para_quien: compraSeleccionada.alcance === 'familiar' ? 'Ambos' : 'Yo',
        moneda: compraSeleccionada.moneda,
        espacio_id: eid,
        tasa_cambio: 1
      }]);
      if (errG) throw errG;
      const nuevoDisponible = Number(compraSeleccionada.linea_credito_disponible) - montoCompra;
      const {
        error: errDM
      } = await deudasService.actualizarDeuda(compraSeleccionada.id, {
        linea_credito_disponible: nuevoDisponible
      });
      if (errDM) throw errDM;
      const cuotaActual = compraSeleccionada.cuotas_detalle?.find(c => c.estado === 'pendiente');
      if (cuotaActual) {
        const nuevoMontoCuota = Number(cuotaActual.monto_cuota) + montoCompra;
        const {
          error: errC
        } = await deudasService.actualizarCuota(cuotaActual.id, {
          monto_cuota: nuevoMontoCuota
        });
        if (errC) throw errC;
      }
      toast.success("¡Compra registrada y disponible actualizado! ", {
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
  if (!compraSeleccionada) return null;
  return <FormPage resumen={<><p className={styles.texto}>{compraConcepto || compraSeleccionada.titulo}</p><p className={styles.importe}>{compraMontoFormateado || "0"} {compraSeleccionada.moneda}</p><p className={styles.texto}>{compraCategoria}</p></>} onClose={onClose} ariaLabel="Cargar compra">
      <h3 className={styles.titulo}>Cargar Compra</h3>
      <p className={styles.texto}>
        Tarjeta: {compraSeleccionada.titulo}
      </p>
      <form onSubmit={procesarCompraTarjeta} className={styles.formulario}>
        <div className={styles.campo}>
          <label className={styles.etiqueta}>Concepto / Comercio</label>
          <input type="text" placeholder="Ej: Supermercado, Biggie, combustible..." value={compraConcepto} onChange={e => setCompraConcepto(e.target.value)} required className={styles.control} />
        </div>

        <div className={styles.campo}>
          <label className={styles.etiqueta}>Monto de la Compra</label>
          <div>
            <input type="text" value={compraMontoFormateado} onChange={e => setCompraMontoFormateado(formatarInput(e.target.value))} placeholder="0" required className={styles.control} />
            <span>{compraSeleccionada.moneda}</span>
          </div>
        </div>

        <div className={styles.campo}>
          <label className={styles.etiqueta}>Categoría</label>
          <Select value={compraCategoria} onChange={e => setCompraCategoria(e.target.value)}>
            {["Supermercado", "Casa", "Salud", "Transporte", "Otros"].map(c => <option key={c} value={c}>{c}</option>)}
          </Select>
        </div>

        <div className={styles.fila}>
          <button type="button" onClick={() => {
          onClose();
        }} className={styles.fila}>
            CANCELAR
          </button>
          <button type="submit" disabled={guardando || !compraConcepto || !compraMontoFormateado} className={styles.fila}>
            REGISTRAR
          </button>
        </div>
      </form>
    </FormPage>;
}
