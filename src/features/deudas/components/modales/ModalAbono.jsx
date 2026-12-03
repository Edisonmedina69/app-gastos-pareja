import { obtenerCotizacion } from '../../../../services/cotizaciones.service';
import { Monto } from "../../../../shared/ui/Monto";
import styles from "../../../../shared/ui/Registros.module.css";
import { Button, Field, Input } from '../../../../shared/ui';
import { FechaReal } from '../../../../shared/ui/FechaReal';
import { fechaLocal } from '../../../organizacion/lib/adaptadores';
import { avisarError } from "../../../../shared/lib/avisos";
import { useState, useRef } from 'react';
import { toast } from 'react-hot-toast';
import { Copy } from '../../../../shared/ui/Iconos';
import { formatarInput, desformatearInput, formatearFechaCorta } from '../../../../shared/lib/formatters';
import { insertarGastos } from '../../../../services/gastos.service';
import * as deudasService from '../../../../services/deudas.service';
import { FormPage } from '../../../../shared/ui/FormPage';

/** Abono a la cuota pendiente de una deuda (con cotización si se paga en otra moneda). */
export default function ModalAbono({
  pagoSeleccionado,
  usuarioActual,
  datosHogar,
  monedaGlobal,
  onClose,
  onGuardado,
  onEditarMedioPago, onContextoPago,
  alGuardar
}) {
  const bloqueo = useRef(false);
  const [guardando, setGuardando] = useState(false);
  const [fecha, setFecha] = useState(fechaLocal);
  async function procesarAbono(montoAbono, monedaAbono, tasaManual) {
    if (!pagoSeleccionado || bloqueo.current) return;
    bloqueo.current = true;
    setGuardando(true);
    const {
      cuota,
      maestra
    } = pagoSeleccionado;
    const toastId = toast.loading("Procesando pago...");
    try {
      if (alGuardar) {
        let montoDeuda = montoAbono;
        if (monedaAbono !== maestra.moneda) {
          if (!tasaManual) throw new Error("Debes ingresar la cotización manual");
          montoDeuda = montoAbono * parseFloat(tasaManual);
        }
        await alGuardar({ fecha, cuota, maestra, monto: montoDeuda });
        toast.success("Pago registrado!", { id: toastId });
        onGuardado();
        return;
      }
      const tasaBase=await obtenerCotizacion(monedaAbono,'PYG');
      if(monedaAbono!=='PYG'&&!(tasaBase>1))throw new Error('Confirmá una cotización válida.');
      let mMonedaDeuda = montoAbono;
      if (monedaAbono !== maestra.moneda) {
        if (!tasaManual) throw new Error("Debes ingresar la cotización manual");
        mMonedaDeuda = montoAbono * parseFloat(tasaManual);
      }
      const nAbonoTotal = Number(cuota.monto_abonado) + mMonedaDeuda;
      const estaPagado = nAbonoTotal >= cuota.monto_cuota;
      await deudasService.actualizarCuota(cuota.id, {
        monto_abonado: nAbonoTotal,
        estado: estaPagado ? 'pagado' : 'pendiente',
        fecha_pago: new Date().toISOString(),
        pagador_id: usuarioActual.id
      });
      if (maestra.tipo === 'tarjeta_credito') {
        await deudasService.actualizarDeuda(maestra.id, {
          linea_credito_disponible: Number(maestra.linea_credito_disponible) + mMonedaDeuda
        });
      }
      const gastoId=crypto.randomUUID();
      const resultadoGasto=await insertarGastos([{
        id:gastoId, tasa_cambio:tasaBase,
        concepto: `Pago Deuda: ${maestra.titulo}`,
        monto: montoAbono,
        categoria: "Pago Tarjeta de Crédito",
        usuario_id: usuarioActual.id,
        pagador_id: usuarioActual.id,
        para_quien: "Ambos",
        moneda: monedaAbono,
        espacio_id: datosHogar.espacio_id,
        medio_pago: maestra.medio_pago || 'transferencia',
        tipo_cuenta: maestra.tipo_cuenta || null,
        alias_cuenta: maestra.alias_cuenta || null,
        nro_cuenta: maestra.nro_cuenta || null,
        nombre_titular: maestra.nombre_titular || null,
        ci_titular: maestra.ci_titular || null
      }]);
      if(resultadoGasto.error)throw resultadoGasto.error;
      onContextoPago?.(gastoId,{deudaId:maestra.id,cuotaId:cuota.id,aporteDeuda:mMonedaDeuda});
      const {
        data: check
      } = await deudasService.listarEstadosCuotas(maestra.id);
      if (maestra.tipo !== 'tarjeta_credito' && check.every(c => c.estado === 'pagado')) {
        await deudasService.actualizarDeuda(maestra.id, {
          estado: 'cerrada'
        });
      }
      toast.success("Pago registrado!", {
        id: toastId
      });
      onGuardado();
    } catch (err) {
      avisarError(err, {
        id: toastId
      });
    } finally {
      bloqueo.current = false;
      setGuardando(false);
    }
  }
  const [mFormateado, setMFormateado] = useState(() => {
    if (!pagoSeleccionado) return '';
    const {
      cuota,
      maestra
    } = pagoSeleccionado;
    if (maestra.tipo === 'tarjeta_credito') {
      const minPago = cuota.pago_minimo || cuota.monto_cuota;
      return formatarInput(Math.max(0, minPago - Number(cuota.monto_abonado)));
    }
    return formatarInput(cuota.monto_cuota - cuota.monto_abonado);
  });
  const [mon, setMon] = useState(() => {
    if (!pagoSeleccionado) return monedaGlobal;
    return pagoSeleccionado.maestra.moneda;
  });
  const [t, setT] = useState('');
  if (!pagoSeleccionado) return null;
  const {
    maestra
  } = pagoSeleccionado;
  const esFija = maestra.tipo === 'fija';
  const reqT = mon !== maestra.moneda;
  return <FormPage resumen={<><p className={styles.texto}>{maestra.titulo}</p><p className={styles.importe}>{mFormateado || "0"} {mon}</p><p className={styles.texto}>{`Cuota ${pagoSeleccionado.cuota.numero_cuota}`}</p></>} onClose={onClose} ariaLabel={`Abonar a ${maestra.titulo}`}>
      <h3 className={styles.titulo}>Abonar a {maestra.titulo}</h3>
      <p className={styles.texto}>
        Cuota {pagoSeleccionado.cuota.numero_cuota} • Vence: {formatearFechaCorta(pagoSeleccionado.cuota.fecha_vencimiento)}
      </p>
      <div className={styles.grupo}>
        {alGuardar && <FechaReal value={fecha} onChange={e => setFecha(e.target.value)} />}
        <div>
          <Field label="Monto a pagar">{props => <Input {...props} type="text" value={mFormateado} onChange={e => setMFormateado(formatarInput(e.target.value))} placeholder="0" />}</Field>
          {esFija && <p className={styles.texto}>
              Las deudas con cuota fija requieren el pago del monto exacto de la cuota.
            </p>}
          {maestra.tipo === 'tarjeta_credito' && <div className={styles.fila}>
              <button type="button" onClick={() => {
            const minPago = pagoSeleccionado.cuota.pago_minimo || pagoSeleccionado.cuota.monto_cuota;
            setMFormateado(formatarInput(Math.max(0, minPago - Number(pagoSeleccionado.cuota.monto_abonado))));
          }} className={styles.fila}>
                Mínimo: {<Monto valor={Math.max(0, (pagoSeleccionado.cuota.pago_minimo || pagoSeleccionado.cuota.monto_cuota) - Number(pagoSeleccionado.cuota.monto_abonado))} moneda={maestra.moneda} />}
              </button>
              <button type="button" onClick={() => {
            setMFormateado(formatarInput(Math.max(0, pagoSeleccionado.cuota.monto_cuota - Number(pagoSeleccionado.cuota.monto_abonado))));
          }} className={styles.fila}>
                Total: {<Monto valor={Math.max(0, pagoSeleccionado.cuota.monto_cuota - Number(pagoSeleccionado.cuota.monto_abonado))} moneda={maestra.moneda} />}
              </button>
            </div>}
        </div>

        <div className={styles.grilla}>
          {['PYG', 'BRL', 'USD'].map(m => <button key={m} type="button" disabled={esFija} onClick={() => setMon(m)} className={styles.accion} data-active={mon === m}>
              {m}
            </button>)}
        </div>

        {/* ── DATOS DE CUENTA GUARDADOS (con opción de copiar) ── */}
        {maestra.medio_pago === 'transferencia' && <div className={styles.grupo}>
            {maestra.tipo_cuenta === 'alias' && maestra.alias_cuenta && <div className={styles.barra}>
                <div>
                  <p className={styles.texto}>Alias / CBU para transferir</p>
                  <p className={styles.texto}>{maestra.alias_cuenta}</p>
                </div>
                <button type="button" onClick={() => {
            navigator.clipboard.writeText(maestra.alias_cuenta);
            toast.success("¡Alias copiado al portapapeles! ", {
              icon: ""
            });
          }} className={styles.fila}>
                  <Copy size={12} /> Copiar Alias
                </button>
              </div>}
            {maestra.tipo_cuenta === 'nro_cuenta' && maestra.nro_cuenta && <div className={styles.grupo}>
                <div className={styles.barra}>
                  <div>
                    <p className={styles.texto}>Nro. de Cuenta</p>
                    <p className={styles.texto}>{maestra.nro_cuenta}</p>
                  </div>
                  <button type="button" onClick={() => {
              navigator.clipboard.writeText(maestra.nro_cuenta);
              toast.success("¡Número de cuenta copiado! ", {
                icon: ""
              });
            }} className={styles.fila}>
                    <Copy size={12} /> Copiar Cuenta
                  </button>
                </div>
                {maestra.nombre_titular && <div>
                    <p className={styles.texto}>Titular</p>
                    <p className={styles.texto}>{maestra.nombre_titular}</p>
                  </div>}
                {maestra.ci_titular && <div>
                    <p className={styles.texto}>CI / Documento</p>
                    <p className={styles.texto}>{maestra.ci_titular}</p>
                  </div>}
              </div>}
            {!maestra.alias_cuenta && !maestra.nro_cuenta && <div className={styles.barra}>
                <span>Sin datos de cuenta configurados</span>
                <button type="button" onClick={() => {
            onClose();
            onEditarMedioPago(maestra, 'deuda');
          }} className={styles.accion}>
                  + Agregar datos
                </button>
              </div>}
          </div>}
        {maestra.medio_pago === 'efectivo' && <div className={styles.fila}>
            <span></span>
            <p className={styles.texto}>Pago en efectivo — no requiere datos de cuenta</p>
          </div>}

        {reqT && <Field label="Cotización aplicada">{props => <Input {...props} type="number" step="0.0001" value={t} onChange={e => setT(e.target.value)} />}</Field>}
        <div className={`form-actions ${styles.acciones}`}>
          <button onClick={() => onClose()} className={styles.fila}>CANCELAR</button>
          <Button cargando={guardando} onClick={() => procesarAbono(desformatearInput(mFormateado), mon, t)} disabled={!mFormateado || reqT && !t || (alGuardar && (!fecha || fecha > fechaLocal()))} className={styles.fila}>PAGAR</Button>
        </div>
      </div>
    </FormPage>;
}
