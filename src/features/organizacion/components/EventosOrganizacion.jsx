import styles from "./organizacion.module.css";
import { Monto } from "../../../shared/ui/Monto";
import { useCatalogos } from '../../../shared/hooks/useCatalogos';
import { motion, AnimatePresence } from 'framer-motion';
import { useState } from 'react';
import { Plane, PartyPopper, Plus, Check, ArrowUpRight, ReceiptText, LockKeyhole, CalendarDays, ArrowLeft, SlidersHorizontal, Trash2, ArrowRight } from '../../../shared/ui/Iconos';
import { Button, NombreCatalogo, Input, Select, Pagination } from '../../../shared/ui';
import { Panel, Avatar, Estado, IdentidadPersona } from './FinanzasUI';
import { fecha } from '../lib/presentacion';

export default function EventosOrganizacion({
  eventos,
  actor,
  perfiles = {},
  onNuevo,
  onEditar,
  onEliminar,
  onEliminarEvento,
  onComprobante,
  onAprobar,
  onTransferir,
  roles = {},
  soloLectura = false
}) {
  const { opcionesPorGrupo } = useCatalogos();
  const nombreTipo = tipo => opcionesPorGrupo.tipo_evento?.find(o => o.value === tipo)?.label || tipo;
  const [busqueda, setBusqueda] = useState('');
  const [tipo, setTipo] = useState('');
  const [estado, setEstado] = useState('');
  const [mostrarFiltros, setMostrarFiltros] = useState(false);
  const [pagina, setPagina] = useState(1);
  const [detalleId, setDetalleId] = useState(null);
  const [seleccion, setSeleccion] = useState([]);

  const filtrados = eventos.filter(e =>
    (!busqueda || e.nombre.toLowerCase().includes(busqueda.toLowerCase())) &&
    (!tipo || nombreTipo(e.tipo) === tipo) &&
    (!estado || (estado === 'pendientes'
      ? e.gastos.some(g => g.estado === 'Pendiente de OK')
      : e.gastos.length > 0 && e.gastos.every(g => g.estado === 'Transferido' || g.estado === 'Anulado')))
  );
  const visibles = filtrados.slice((pagina - 1) * 4, pagina * 4);
  const evento = eventos.find(e => e.id === detalleId) || null;

  function abrirDetalle(id) {
    setDetalleId(id);
    setSeleccion([]);
  }

  if (evento) {
    // Solo ver consulta el evento sin seleccionar ni aprobar, igual que un involucrado.
    const involucrado = evento.involucrados.includes(actor) || soloLectura;
    const todosIntegrantes = Object.keys(perfiles);
    const revisores = todosIntegrantes.filter(p => !evento.involucrados.includes(p) && roles[p] !== 'Solo ver');
    const textoRevisores = revisores.length > 0
      ? `Revisa ${revisores.map(r => perfiles[r]?.nombre || r).join(' o ')}`
      : 'Requiere otro integrante no involucrado para dar OK';
    const elegibles = evento.gastos.filter(g => !['Transferido', 'Anulado'].includes(g.estado));
    const seleccionados = involucrado ? [] : evento.gastos.filter(g => seleccion.includes(g.id));
    const puedeAprobar = seleccionados.some(g => g.estado === 'Pendiente de OK');
    const puedeTransferir = seleccionados.length > 0 && seleccionados.every(g => g.estado.startsWith('OK por'));
    const elegir = id => setSeleccion(s => s.includes(id) ? s.filter(n => n !== id) : [...s, id]);

    return <div className={styles.pagina}>
      <div className={styles.barra}>
        <div className={styles.acciones}>
          <Button variante="secondary" aria-label="Volver a eventos" onClick={() => { setDetalleId(null); setSeleccion([]); }}>
            <ArrowLeft size={16} />Volver a eventos
          </Button>
          <div>
            <h2 className={styles.titulo}>{evento.nombre}</h2>
            <span className={styles.meta}>{fecha(evento.fecha)} · {nombreTipo(evento.tipo)}</span>
          </div>
        </div>
        {!soloLectura && onEliminarEvento && <Button variante="ghost" aria-label={`Eliminar evento ${evento.nombre}`} onClick={() => onEliminarEvento(evento)}>
          <Trash2 size={16} />Eliminar evento
        </Button>}
      </div>
      <Panel titulo={`Gastos de ${evento.nombre}`}>
        <div className={styles.barra}>
          <div className={styles.participantes}>
            <div className={styles.avatares}>{evento.involucrados.map(p => <Avatar key={p} nombre={perfiles[p]?.nombre || p} foto={perfiles[p]?.foto} className={styles.avatarParticipante} />)}</div>
            <div>
              <p className={styles.texto}>{evento.involucrados.map((p, idx) => <span key={p}>{idx > 0 ? ' · ' : ''}<IdentidadPersona nombre={p} perfil={perfiles[p]} /></span>)}</p>
              <p className={styles.meta}>{textoRevisores}</p>
            </div>
          </div>
          <Estado tono={involucrado ? 'warning' : 'success'}>{soloLectura ? 'Solo lectura' : involucrado ? 'Requiere OK de otro integrante' : `Revisando como ${actor}`}</Estado>
        </div>
        {involucrado && <p className={styles.regla}><LockKeyhole size={16} />{soloLectura ? 'Tenés acceso de solo lectura: podés ver los gastos y sus comprobantes.' : 'Participás en este evento. Otro integrante debe aprobar.'}</p>}
        <div className={styles.seleccion}>
          <label className={styles.checkbox}>
            <input aria-label="Seleccionar todo" type="checkbox" checked={!involucrado && elegibles.length > 0 && elegibles.every(g => seleccion.includes(g.id))} disabled={involucrado || !elegibles.length} onChange={e => setSeleccion(e.target.checked ? elegibles.map(g => g.id) : [])} />
            Seleccionar todo
          </label>
          <div className={styles.texto}>
            <span className={styles.silenciado}>{seleccionados.length} seleccionados · </span>
            <strong className={styles.importe}>{<Monto valor={seleccionados.reduce((s, g) => s + g.monto, 0)} />}</strong>
          </div>
        </div>
        <div className={styles.lista}>
          {evento.gastos.map(g => <article key={g.id} className={styles.fila}>
            <label className={styles.seleccionGasto}>
              <input aria-label={`Seleccionar ${g.concepto}`} type="checkbox" checked={!involucrado && seleccion.includes(g.id)} disabled={involucrado || ['Transferido', 'Anulado'].includes(g.estado)} onChange={() => elegir(g.id)} />
              <span>
                <span className={styles.nombre}>{g.concepto}</span>
                <span className={styles.meta}>Pagó {g.persona} · <NombreCatalogo grupo="medio_pago" codigo={g.medio} /></span>
              </span>
            </label>
            <div className={styles.derecha}>
              <p className={styles.importe}>{<Monto valor={g.monto} />}</p>
              <div className={styles.meta}>
                <Estado tono={g.estado === 'Transferido' ? 'success' : g.estado.startsWith('OK') ? 'primary' : 'warning'}>{g.estado}</Estado>
                {g.auditoria?.at(-1)?.accion === 'Ajustado' && <Estado tono="warning">Ajustado</Estado>}
              </div>
            </div>
            {(g.url || g.comprobante) && <Button variante="secondary" aria-label={`${g.url ? 'Ver documento adjunto' : 'Ver referencia de comprobante'} de ${g.concepto}`} onClick={() => onComprobante({ ...g, fecha: evento.fecha })}>
              <ReceiptText size={17} />{g.url ? 'Ver documento adjunto' : 'Ver referencia'}
            </Button>}
            {!soloLectura && <><Button variante="ghost" disabled={g.estado === 'Anulado'} onClick={() => onEditar?.(evento, g)}>
              {g.movimientoId ? 'Editar / Ajustar' : 'Editar'}
            </Button>
            <Button variante="ghost" disabled={g.estado === 'Anulado'} onClick={() => onEliminar?.(evento, g)}>
              {g.movimientoId ? 'Anular / Eliminar' : 'Eliminar'}
            </Button></>}
            {g.auditoria?.map((a, i) => <p key={i} className={styles.auditoria}>{a.accion} · {a.actor} · {a.motivo}</p>)}
          </article>)}
          {!evento.gastos.length && <p className={styles.vacio}>Este evento aún no tiene gastos registrados.</p>}
        </div>
        <AnimatePresence initial={false}>
          {seleccionados.length > 0 && <motion.div key="seleccion" initial={{ opacity: 0, transform: 'translateY(8px)' }} animate={{ opacity: 1, transform: 'translateY(0)' }} exit={{ opacity: 0, transform: 'translateY(4px)' }} transition={{ duration: 0.18, ease: [0.16, 1, 0.3, 1] }} className={styles.flotante}>
            <Button visual={puedeAprobar ? 'solido' : 'secundario'} disabled={involucrado || !puedeAprobar} onClick={() => { onAprobar(evento.id, seleccionados.map(g => g.id)); setSeleccion([]); }}>
              <Check size={16} />Dar OK a seleccionados
            </Button>
            <Button visual={puedeTransferir ? 'solido' : 'secundario'} disabled={involucrado || !puedeTransferir} onClick={() => { onTransferir(evento.id, seleccionados.map(g => g.id)); setSeleccion([]); }}>
              <ArrowUpRight size={16} />Transferir desde Caja Principal
            </Button>
          </motion.div>}
        </AnimatePresence>
      </Panel>
    </div>;
  }

  return <div className={styles.pagina}>
    <div className={styles.barra}>
      <div className={styles.busquedaCompacta}>
        <Input aria-label="Buscar eventos" placeholder="Buscar evento…" value={busqueda} onChange={e => { setBusqueda(e.target.value); setPagina(1); }} />
        <Button variante="secondary" aria-expanded={mostrarFiltros} onClick={() => setMostrarFiltros(f => !f)}>
          <SlidersHorizontal size={16} />Filtros
        </Button>
      </div>
      {!soloLectura && <Button visual="solido" onClick={onNuevo}><Plus size={16} />Nuevo evento</Button>}
    </div>
    {mostrarFiltros && <div className={styles.filtrosCompactos}>
      <Select aria-label="Tipo de evento" value={tipo} onChange={e => { setTipo(e.target.value); setPagina(1); }}>
        <option value="">Todos los tipos</option>
        {[...new Set(eventos.map(e => nombreTipo(e.tipo)))].map(t => <option key={t}>{t}</option>)}
      </Select>
      <Select aria-label="Estado del evento" value={estado} onChange={e => { setEstado(e.target.value); setPagina(1); }}>
        <option value="">Todos los estados</option>
        <option value="pendientes">Pendiente de OK</option>
        <option value="transferidos">Transferidos</option>
      </Select>
    </div>}
    <section aria-label="Lista de eventos">
      <div className={styles.lista}>
        {visibles.map(e => {
          const Icon = ['viaje', 'Viaje'].includes(e.tipo) ? Plane : PartyPopper;
          const totalEvento = e.gastos.filter(g => g.estado !== 'Anulado').reduce((s, g) => s + g.monto, 0);
          return <article key={e.id} onDoubleClick={() => abrirDetalle(e.id)} className={styles.fila}>
            <button type="button" onClick={() => abrirDetalle(e.id)} aria-pressed={detalleId === e.id} className={styles.evento}>
              <Icon size={19} className={styles.silenciado} />
              <span className={styles.eventoNombre}>
                <span className={styles.truncado}>{e.nombre}</span>
                <span className={styles.eventoFecha}><CalendarDays size={12} />{fecha(e.fecha)} · {e.gastos.length} gastos · {nombreTipo(e.tipo)}</span>
              </span>
              <span className={styles.importe}>{<Monto valor={totalEvento} />}</span>
            </button>
            <div className={styles.acciones}>
              <Button variante="secondary" tamano="sm" onClick={() => abrirDetalle(e.id)}>
                Ver detalles <ArrowRight size={14} />
              </Button>
              {!soloLectura && onEliminarEvento && <Button variante="ghost" tamano="sm" aria-label={`Eliminar ${e.nombre}`} onClick={() => onEliminarEvento(e)}>
                Eliminar
              </Button>}
            </div>
          </article>;
        })}
        {!visibles.length && <p className={styles.vacio}>Sin eventos para estos filtros.</p>}
      </div>
      <Pagination pagina={pagina} total={filtrados.length} porPagina={4} onChange={setPagina} />
    </section>
  </div>;
}
