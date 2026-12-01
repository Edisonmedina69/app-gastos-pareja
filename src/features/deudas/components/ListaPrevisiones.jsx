import { Monto } from "../../../shared/ui/Monto";
import styles from "../../../shared/ui/Registros.module.css";
import { Calendar, Trash2, Edit2 } from '../../../shared/ui/Iconos';

/** Pestaña "Previsiones": topes de gasto mensuales y su consumo. */
export default function ListaPrevisiones({
  previsiones,
  calcularGastoPrevision,
  obtenerNombreDestinatario,
  abrirNuevaPrevision,
  abrirEdicionPrevision,
  eliminarPrevision,
  soloLectura = false
}) {
  return previsiones.length === 0 ? <div className={`glass-card ${styles.registro}`}>
        <Calendar size={40} />
        <p className={styles.texto}>Sin previsiones de gasto definidas</p>
        <p className={styles.texto}>
          Establecé límites mensuales para categorías específicas (ocio, belleza, salidas) para controlar tus gastos de manera inteligente y ver tu progreso en tiempo real.
        </p>
        {!soloLectura && <div className={styles.fila}>
          <button onClick={() => {
        abrirNuevaPrevision();
      }} className={styles.accion}>
            Definir Nueva Previsión
          </button>
        </div>}
      </div> : <div className={styles.grupo}>
        <div className={styles.barra}>
          <span>
            Previsiones de Gasto Activas ({previsiones.length})
          </span>
          {!soloLectura && <button onClick={() => {
        abrirNuevaPrevision();
      }} className={styles.accion}>
            + Nueva Previsión
          </button>}
        </div>

        {previsiones.map(p => {
      const nombreLimpio = p.concepto.replace("[PRESUPUESTO] ", "");
      const consumido = calcularGastoPrevision(nombreLimpio, p.moneda);
      const limite = p.monto;
      const porc = limite > 0 ? consumido / limite * 100 : 0;
      return <div key={p.id} className={`glass-card ${styles.registro}`}>
              <div className={styles.barra}>
                <div>
                  <h4 className={styles.titulo}>
                    {nombreLimpio}
                  </h4>
                  <span className={styles.estado}>
                    {p.para_quien === 'Ambos' ? ' Compartido' : ` Para: ${obtenerNombreDestinatario(p)}`}
                  </span>
                </div>
                {!soloLectura && <div className={styles.fila}>
                  <button aria-label={`Editar ${p.concepto}`} onClick={() => abrirEdicionPrevision(p)} className={styles.accion}>
                    <Edit2 size={15} />
                  </button>
                  <button aria-label={`Eliminar ${p.concepto}`} onClick={() => eliminarPrevision(p.id, p.concepto)} className={styles.accion}>
                    <Trash2 size={15} />
                  </button>
                </div>}
              </div>

              <div className={styles.grupo}>
                <div className={styles.barra}>
                  <span>Consumido este mes</span>
                  <span>
                    {<Monto valor={consumido} moneda={p.moneda} />} / <span>{limite > 0 ? <Monto valor={limite} moneda={p.moneda} /> : 'Variable'}</span>
                  </span>
                </div>

                {limite > 0 && <div>
                    <progress className={styles.progreso} value={Math.min(100,porc)} max="100" aria-label={`Consumo de ${nombreLimpio}`} data-exceso={porc>100}/>
    <div className={styles.barra}>
                      <span>
                        {porc > 100 ? <>Excedido por <Monto valor={consumido - limite} moneda={p.moneda} /></> : <>Disponible: <Monto valor={limite - consumido} moneda={p.moneda} /></>}
                      </span>
                      <span>
                        {porc.toFixed(0)}%
                      </span>
                    </div>
                  </div>}
              </div>
            </div>;
    })}
      </div>;
}
