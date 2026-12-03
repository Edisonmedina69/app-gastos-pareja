import { useEffect, useState } from 'react';
import { Button, Modal } from '../../../../shared/ui';
import { Monto } from '../../../../shared/ui/Monto';
import { obtenerCotizacionMaxicambios } from '../../../../services/cotizaciones.service';
import styles from '../../../../shared/ui/Registros.module.css';
import { FechaReal } from '../../../../shared/ui/FechaReal';
import { fechaLocal } from '../../../organizacion/lib/adaptadores';

/** Confirma y registra en la caja un débito que ya ocurrió fuera de la app. */
export default function ModalDebitoFijo({ deuda, cajas, onClose, onConfirmar }) {
  const moneda = deuda.moneda || 'PYG';
  // dolar.melizeche.com solo publica el dólar; otras monedas usan la tasa acordada.
  const conCotizacion = moneda === 'USD';
  const [resultado, setResultado] = useState({ dato: null, cargando: conCotizacion });
  const [tasaManual, setTasaManual] = useState(null);
  const [fecha, setFecha] = useState(fechaLocal);
  const cotizacion = resultado.dato;
  const cargando = conCotizacion && resultado.cargando;
  const sinCotizacion = moneda !== 'PYG' && !cargando && !cotizacion;
  const tasaUsada = Number(tasaManual ?? cotizacion?.venta);
  const valido = moneda === 'PYG' || tasaUsada > 1;
  const caja = cajas.find(c => c.id === deuda.caja_debito_id);

  useEffect(() => {
    if (!conCotizacion) return;
    let vigente = true;
    obtenerCotizacionMaxicambios().then(dato => {
      if (vigente) setResultado({ dato, cargando: false });
    });
    return () => { vigente = false; };
  }, [conCotizacion]);

  async function confirmar(e) {
    e.preventDefault();
    if (!valido || cargando) return;
    const usaMaxicambios = tasaManual == null && Boolean(cotizacion);
    if (await onConfirmar({
      fecha,
      tasaBase: moneda === 'PYG' ? null : tasaUsada,
      fuenteTasa: usaMaxicambios ? 'MaxiCambios' : 'Manual',
      cotizacionActualizada: usaMaxicambios ? cotizacion.actualizada : null,
    })) onClose();
  }

  return <Modal titulo="Registrar débito" onClose={onClose}>
    <form className={styles.formulario} onSubmit={confirmar}>
      <p className={styles.nombre}>{deuda.concepto}</p>
      <p className={styles.texto}>Importe: <Monto valor={deuda.monto} moneda={moneda} /></p>
      <p className={styles.texto}>Caja: {caja?.nombre || 'Caja seleccionada'}</p>
      <FechaReal value={fecha} onChange={e => setFecha(e.target.value)} />
      <p className={styles.texto}>Vencimiento del período: {deuda.vencimiento || deuda.fecha_vencimiento}. Para pagos anteriores, confirmá la tasa que se usó ese día.</p>
      {moneda !== 'PYG' && <>
        {conCotizacion && <p className={styles.texto} role="status">{cargando ? 'Consultando MaxiCambios…' : cotizacion ? `MaxiCambios · venta referencial · actualizada ${cotizacion.actualizada}` : 'No se pudo obtener la cotización de MaxiCambios.'}</p>}
        <label className={styles.campo}>
          <span>Tasa de venta · 1 {moneda} en PYG</span>
          <input type="number" min="1.01" step="any" value={tasaManual ?? cotizacion?.venta ?? ''} onChange={e => setTasaManual(e.target.value)} required />
        </label>
        {tasaManual != null && cotizacion && <p className={styles.texto}>Tasa ajustada a mano: se registrará como cotización manual.</p>}
        {sinCotizacion && <p className={styles.texto}>Ingresá la tasa acordada para continuar; la app no usará una cotización vieja.</p>}
        {valido && <p className={styles.texto}>Se registrarán <Monto valor={deuda.monto * tasaUsada} moneda="PYG" /> a la tasa indicada: 1 {moneda} = {new Intl.NumberFormat('es-PY', { maximumFractionDigits: 2 }).format(tasaUsada)} PYG.</p>}
      </>}
      <p className={styles.texto}>La app no hace el débito bancario ni descuenta la caja al llegar el vencimiento. Confirmalo solo después de verificar que el banco cobró; hasta entonces seguirá pendiente.</p>
      <div className={styles.acciones}>
        <Button type="button" variante="secondary" onClick={onClose}>Cancelar</Button>
        <Button type="submit" cargando={cargando} disabled={!valido || cargando}>Registrar débito</Button>
      </div>
    </form>
  </Modal>;
}
