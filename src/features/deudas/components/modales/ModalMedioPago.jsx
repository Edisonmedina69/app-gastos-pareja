import styles from "../../../../shared/ui/Registros.module.css";
import { useValorCatalogo } from '../../../../shared/hooks/useCatalogos';
import { SelectorCatalogo } from '../../../../shared/ui/SelectorCatalogo';
import { avisarError } from "../../../../shared/lib/avisos";
import { useState } from 'react';
import { toast } from 'react-hot-toast';
import { Loader2, Hash } from '../../../../shared/ui/Iconos';
import * as deudasService from '../../../../services/deudas.service';
import * as gastosProgramadosService from '../../../../services/gastosProgramados.service';
import { valoresInicialesMedioPago } from '../../lib/formularios';
import { FormPage } from '../../../../shared/ui/FormPage';

/** Edición rápida del medio de pago y los datos de cuenta de un gasto fijo o deuda. */
export default function ModalMedioPago({
  item,
  tipo,
  onClose,
  onGuardado,
  alGuardar
}) {
  const [ini] = useState(() => valoresInicialesMedioPago(item));
  const medioPagoEditItem = {
    id: item.id,
    type: tipo
  };
  const [mpEditMedioPago, setMpEditMedioPago] = useValorCatalogo('medio_pago', item?.medio_pago ?? undefined);
  const [mpEditTipoCuenta, setMpEditTipoCuenta] = useState(ini.mpEditTipoCuenta);
  const [mpEditAlias, setMpEditAlias] = useState(ini.mpEditAlias);
  const [mpEditNroCuenta, setMpEditNroCuenta] = useState(ini.mpEditNroCuenta);
  const [mpEditNombreTitular, setMpEditNombreTitular] = useState(ini.mpEditNombreTitular);
  const [mpEditCiTitular, setMpEditCiTitular] = useState(ini.mpEditCiTitular);
  const [mpGuardando, setMpGuardando] = useState(false);
  const guardarMedioPago = async e => {
    e.preventDefault();
    if (!medioPagoEditItem || mpGuardando) return;
    setMpGuardando(true);
    const toastId = toast.loading("Actualizando medio de pago...");
    try {
      const datos = {
        medio: mpEditMedioPago,
        tipoCuenta: mpEditMedioPago === 'transferencia' ? mpEditTipoCuenta : null,
        alias: mpEditAlias.trim() || null, nroCuenta: mpEditNroCuenta.trim() || null,
        nombreTitular: mpEditNombreTitular.trim() || null, ciTitular: mpEditCiTitular.trim() || null
      };
      // Con alGuardar la persistencia la decide quien abre el formulario (organización vía RPC).
      if (alGuardar) {
        await alGuardar(datos);
        toast.success("¡Medio de pago actualizado! ", { id: toastId });
        onGuardado();
        return;
      }
      const actualizar = medioPagoEditItem.type === 'gasto_fijo' ? gastosProgramadosService.actualizarGastoProgramado : deudasService.actualizarDeuda;
      const {
        error
      } = await actualizar(medioPagoEditItem.id, {
        medio_pago: mpEditMedioPago,
        tipo_cuenta: mpEditMedioPago === 'transferencia' ? mpEditTipoCuenta : null,
        alias_cuenta: mpEditMedioPago === 'transferencia' && mpEditTipoCuenta === 'alias' ? mpEditAlias.trim() : null,
        nro_cuenta: mpEditMedioPago === 'transferencia' && mpEditTipoCuenta === 'nro_cuenta' ? mpEditNroCuenta.trim() : null,
        nombre_titular: mpEditMedioPago === 'transferencia' && mpEditTipoCuenta === 'nro_cuenta' ? mpEditNombreTitular.trim() : null,
        ci_titular: mpEditMedioPago === 'transferencia' && mpEditTipoCuenta === 'nro_cuenta' ? mpEditCiTitular.trim() : null
      });
      if (error) throw error;
      toast.success("¡Medio de pago actualizado! ", {
        id: toastId
      });
      onGuardado();
    } catch (err) {
      avisarError(err, {
        id: toastId
      });
    } finally {
      setMpGuardando(false);
    }
  };
  return <FormPage resumen={<><p className={styles.texto}>{item.titulo || item.concepto}</p><p className={styles.importe}>{""} {""}</p><p className={styles.texto}>{mpEditMedioPago}</p></>} onClose={onClose} ariaLabel="Medio de pago">
      <h2>Medio de Pago</h2>
      <form onSubmit={guardarMedioPago} className={styles.formulario}>
        <div className={styles.campo}>
          <label className={styles.etiqueta}>Medio de Pago</label>
          <SelectorCatalogo grupo="medio_pago" aria-label="Medio de pago" value={mpEditMedioPago} onChange={e => setMpEditMedioPago(e.target.value)} />
        </div>

        {mpEditMedioPago === 'transferencia' && <>
            <div className={styles.campo}>
              <label className={styles.etiqueta}>Tipo de Cuenta</label>
              <div className={styles.fila}>
                <button type="button" onClick={() => setMpEditTipoCuenta('alias')} className={styles.fila} data-active={mpEditTipoCuenta === 'alias'}>
                  Alias / CBU
                </button>
                <button type="button" onClick={() => setMpEditTipoCuenta('nro_cuenta')} className={styles.fila} data-active={mpEditTipoCuenta === 'nro_cuenta'}>
                  Nro. de Cuenta
                </button>
              </div>
            </div>

            {mpEditTipoCuenta === 'alias' ? <div className={styles.campo}>
                <label className={styles.etiqueta}>
                  <Hash size={12} /> Alias / CBU
                </label>
                <input type="text" placeholder="Ej: mi.alias.banco" value={mpEditAlias} onChange={e => setMpEditAlias(e.target.value)} className={styles.control} />
              </div> : <>
                <div className={styles.campo}>
                  <label className={styles.etiqueta}>
                    <Hash size={12} /> Número de Cuenta
                  </label>
                  <input type="text" placeholder="Ej: 001-123456-00" value={mpEditNroCuenta} onChange={e => setMpEditNroCuenta(e.target.value)} className={styles.control} />
                </div>
                <div className={styles.grilla}>
                  <div className={styles.campo}>
                    <label className={styles.etiqueta}>Nombre Completo</label>
                    <input type="text" placeholder="Titular de la cuenta" value={mpEditNombreTitular} onChange={e => setMpEditNombreTitular(e.target.value)} className={styles.control} />
                  </div>
                  <div className={styles.campo}>
                    <label className={styles.etiqueta}>CI / Documento</label>
                    <input type="text" placeholder="Ej: 1234567" value={mpEditCiTitular} onChange={e => setMpEditCiTitular(e.target.value)} className={styles.control} />
                  </div>
                </div>
              </>}
          </>}

        <button type="submit" disabled={mpGuardando} className={styles.accion}>
          {mpGuardando ? <Loader2 size={18} className={styles.cargando} /> : "GUARDAR"}
        </button>
      </form>
    </FormPage>;
}
