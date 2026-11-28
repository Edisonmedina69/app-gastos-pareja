import styles from "../../../shared/ui/Formularios.module.css";
import { Modal, Field, Input, Button } from '../../../shared/ui';

/** Confirmación compartida por tesorería y el libro de movimientos. */
export default function ModalReversionOrg({
  motivo,
  onMotivo,
  ocupado = false,
  error,
  onClose,
  onConfirm
}) {
  return <Modal titulo="Revertir operación contabilizada" onClose={onClose}><form onSubmit={onConfirm} className={styles.formulario}><p className={styles.ayuda}>Se registra una contrapartida. El original se conserva.</p><Field label="Motivo de reversión">{props => <Input {...props} name="motivo_reversion" required maxLength={300} value={motivo} onChange={e => onMotivo(e.target.value)} placeholder="Ej. Monto o caja incorrectos" />}</Field>{error && <p role="alert" className={styles.error}>{error}</p>}<div className={styles.acciones}><Button type="submit" visual="peligro" cargando={ocupado} disabled={!motivo.trim()}>Confirmar reversión</Button><Button visual="secundario" disabled={ocupado} onClick={onClose}>Cancelar</Button></div></form></Modal>;
}
