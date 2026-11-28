import styles from './Controles.module.css';
import { Button } from './Button';

/** Paginación controlada. El padre recorta los datos y resuelve el destino del scroll. */
export function Pagination({ pagina, total, porPagina = 10, onChange, destino, disabled = false }) {
  const paginas = Math.max(1, Math.ceil(total / Math.max(1, porPagina)));
  const actual = Math.min(paginas, Math.max(1, pagina));
  function cambiar(siguiente) {
    onChange(siguiente);
    if (destino?.current) {
      destino.current.scrollIntoView({ block: 'start', behavior: 'instant' });
      destino.current.focus({ preventScroll: true });
    } else window.scrollTo({ top: 0, behavior: 'instant' });
  }
  return <nav aria-label="Paginación" className={styles.paginacion}>
    <p role="status" className={styles.ayuda}>{total === 0 ? 'Sin registros' : `${actual} de ${paginas} · ${total} registros`}</p>
    <div className={styles.acciones}>
      <Button variante="secondary" disabled={disabled || actual <= 1} onClick={() => cambiar(actual - 1)}>Anterior</Button>
      <Button variante="secondary" disabled={disabled || actual >= paginas} onClick={() => cambiar(actual + 1)}>Siguiente</Button>
    </div>
  </nav>;
}
