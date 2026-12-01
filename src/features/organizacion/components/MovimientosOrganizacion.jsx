import styles from "./organizacion.module.css";
import { Monto } from "../../../shared/ui/Monto";
import { useState } from 'react';
import { ArrowUpRight, ArrowDownLeft, ArrowLeftRight, Wallet, Download, Search, SlidersHorizontal, ReceiptText, X, Pencil, RotateCcw } from '../../../shared/ui/Iconos';
import * as XLSX from 'xlsx';
import { Button, Input, Select, SelectorCatalogo, NombreCatalogo, SegmentedControl, Pagination } from '../../../shared/ui';
import { Kpi, Panel, Barra, Estado, Direccion, IdentidadPersona } from './FinanzasUI';
import { fecha } from '../lib/presentacion';
export default function MovimientosOrganizacion({
  movimientos,
  cajas,
  perfiles = {},
  onComprobante,
  pendienteReponer = 0,
  onEditar,
  onRevertir,
  integrantes = ['Fernando', 'Nelson', 'Cristian', 'Edison'],
  eventosFiltro = ['Visita Cliente CDE', 'Fiesta Fin de Año', 'Gastos Diarios'],
  nombreCaja = id => id,
  movimientoResaltadoId = null
}) {
  const [vista, setVista] = useState('Detallado');
  const [mostrarFiltros, setMostrarFiltros] = useState(false);
  const [filtros, setFiltros] = useState({
    busqueda: '',
    persona: '',
    caja: '',
    evento: '',
    tipo: '',
    estado: '',
    desde: '',
    hasta: ''
  });
  const [pagina, setPagina] = useState(1);
  const cambiar = (campo, valor) => {
    setFiltros(f => ({
      ...f,
      [campo]: valor
    }));
    setPagina(1);
  };
  const filtrados = movimientos.filter(m => (!filtros.busqueda || m.concepto.toLocaleLowerCase().includes(filtros.busqueda.toLocaleLowerCase())) && (!filtros.persona || m.persona === filtros.persona) && (!filtros.caja || m.caja === filtros.caja) && (!filtros.evento || m.evento === filtros.evento) && (!filtros.tipo || m.tipo === filtros.tipo) && (!filtros.desde || m.fecha >= filtros.desde) && (!filtros.hasta || m.fecha <= filtros.hasta) && (!filtros.estado || filtros.estado === (m.estado_registro || (m.anulado ? 'anulado' : 'pagado_cobrado'))));
  const suma = tipo => filtrados.filter(m => m.tipo === tipo && !m.anulado).reduce((s, m) => s + m.monto, 0);
  const registros = filtrados.slice((pagina - 1) * 6, pagina * 6);
  function exportar() {
    const libro = XLSX.utils.book_new();
    XLSX.utils.book_append_sheet(libro, XLSX.utils.json_to_sheet(filtrados.map(m => ({
      Fecha: m.fecha,
      Concepto: m.concepto,
      Integrante: m.persona,
      Caja: nombreCaja(m.caja),
      Evento: m.evento,
      Tipo: m.tipo,
      Monto: m.monto,
      Medio: m.medio,
      Comprobante: m.comprobante
    }))), 'Movimientos');
    XLSX.writeFile(libro, 'Movimientos.xlsx');
  }
  return <div className={styles.pagina}>
    <div className={styles.metricas}><Kpi titulo="Ingresos" monto={<Monto valor={suma('Ingreso')} signo="+"/>} icon={ArrowDownLeft} tono="success" /><Kpi titulo="Egresos" monto={<Monto valor={suma('Egreso')} signo="−"/>} icon={ArrowUpRight} /><Kpi titulo="Por reponer" monto={<Monto valor={pendienteReponer} />} icon={ArrowLeftRight} tono="warning" /><Kpi titulo="Balance neto" monto={<Monto valor={suma('Ingreso') - suma('Egreso') - suma('Reposición')} />} icon={Wallet} /></div>
    <div className={styles.barra}><SegmentedControl etiqueta="Vista de movimientos" opciones={['Detallado', 'Resumido'].map(v => ({
        valor: v,
        etiqueta: v
      }))} valor={vista} onChange={setVista} /><Button variante="secondary" onClick={exportar}><Download size={16} />Exportar Excel</Button></div>
    <section aria-label="Filtros" className={styles.filtros}>
      <div className={styles.busqueda}>
        <Search size={18} className={styles.silenciado} />
        <Input aria-label="Buscar concepto" placeholder="Buscar por concepto…" value={filtros.busqueda} onChange={e => cambiar('busqueda', e.target.value)} />
        <Button variante="secondary" aria-expanded={mostrarFiltros} onClick={() => setMostrarFiltros(f => !f)}>
          <SlidersHorizontal size={16} />Filtros ({filtrados.length})
        </Button>
        {(filtros.busqueda || filtros.persona || filtros.caja || filtros.evento || filtros.tipo || filtros.estado || filtros.desde || filtros.hasta) && <Button variante="ghost" aria-label="Limpiar filtros" onClick={() => {
          setFiltros({
            busqueda: '',
            persona: '',
            caja: '',
            evento: '',
            tipo: '',
            estado: '',
            desde: '',
            hasta: ''
          });
          setPagina(1);
        }}><X size={16} /></Button>}
      </div>
      {mostrarFiltros && <>
        <div className={styles.filtrosCuatro}>
          {[['persona', 'Integrante', integrantes], ['caja', 'Caja', cajas.map(c => c.id)], ['evento', 'Evento', eventosFiltro], ['tipo', 'Tipo', ['Ingreso', 'Egreso', 'Reposición', 'Ajuste']]].map(([campo, nombre, opciones]) => <Select key={campo} aria-label={`Por ${nombre}`} value={filtros[campo]} onChange={e => cambiar(campo, e.target.value)}><option value="">{nombre} · Todos</option>{opciones.map(op => <option key={op} value={op}>{campo === 'caja' ? `Caja ${nombreCaja(op)}` : op}</option>)}</Select>)}
        </div>
        <div className={styles.filtrosTres}>
          <SelectorCatalogo grupo="estado_registro" aria-label="Por Estado" permitirTodos etiquetaTodos="Estado · Todos" value={filtros.estado} onChange={e => cambiar('estado', e.target.value)} />
          <Input aria-label="Desde" type="date" value={filtros.desde} onChange={e => cambiar('desde', e.target.value)} />
          <Input aria-label="Hasta" type="date" value={filtros.hasta} onChange={e => cambiar('hasta', e.target.value)} />
        </div>
      </>}
    </section>
    {vista === 'Resumido' ? <div className={styles.columnasTres}>{[['Integrante', 'persona'], ['Caja', 'caja'], ['Evento', 'evento']].map(([nombre, campo]) => {
        const grupos = Object.groupBy(filtrados, m => m[campo]);
        const total = filtrados.reduce((s, m) => s + m.monto, 0);
        return <Panel key={campo} titulo={`Por ${nombre.toLowerCase()}`}>{Object.entries(grupos).map(([grupo, lista]) => <div key={grupo} className={styles.resumen}><div className={styles.barra}><span className={styles.truncado}>{campo === 'caja' ? nombreCaja(grupo) : grupo}</span><span className={styles.importe}>{<Monto valor={lista.reduce((s, m) => s + m.monto, 0)} />}</span></div><Barra valor={lista.reduce((s, m) => s + m.monto, 0)} total={total} /></div>)}</Panel>;
      })}</div> : <section className={styles.lista}>
      <div className={styles.tablaEscritorio}><table className={styles.tabla}><thead className={styles.secundario}><tr>{['Movimiento', 'Caja / Integrante', 'Medio / Evento', 'Importe', ''].map((t, i) => <th key={i} className={styles.secundario}>{t}</th>)}</tr></thead><tbody className={styles.lista}>{registros.map(m => <tr key={m.id} id={`mov-${m.id}`} className={`${styles.filaTabla} ${movimientoResaltadoId === m.id ? styles.resaltado : ''}`}><td className={styles.celda}><div className={styles.acciones}><Direccion tipo={m.tipo} /><div><p className={styles.nombre}>{m.concepto} {m.etiquetaCuota && <Estado tono="primary">{m.etiquetaCuota}</Estado>}</p><p className={styles.meta}>{fecha(m.fecha)} · {m.tipo === 'Ajuste' ? 'Ajuste de caja' : m.categoria}</p></div></div></td><td className={styles.celda}><Estado>{nombreCaja(m.caja)}</Estado><p className={styles.meta}><IdentidadPersona nombre={m.persona} perfil={perfiles[m.persona]} /></p></td><td className={styles.celda}>{m.tipo === 'Ajuste' ? <span className={styles.silenciado}>—</span> : <><p className={styles.secundario}><NombreCatalogo grupo="medio_pago" codigo={m.medio} />{m.comprobante && <span className={styles.silenciado}> #{m.comprobante}</span>}</p><p className={styles.meta}>{m.evento}</p></>}</td><td className={"" + " " + styles.importe + " " + (m.tipo === 'Ingreso' ? styles.positivo : "")}>{m.tipo === 'Ingreso' || (m.tipo === 'Ajuste' && m.entrada) ? '+' : '−'}{<Monto valor={m.monto} />}</td><td className={styles.accionTabla}>{m.tipo !== 'Ajuste' && (m.comprobanteId || m.comprobanteUrl || m.comprobante) && <Button variante="ghost" aria-label={m.comprobanteId ? `Ver archivo adjunto de ${m.concepto}` : `Ver referencia ${m.comprobante} de ${m.concepto}`} onClick={() => onComprobante(m)}><ReceiptText size={17} /></Button>}{onEditar && <Button visual="fantasma" aria-label={`Editar monto de ${m.concepto}`} disabled={m.reversa_de || m.anulado} onClick={() => onEditar(m)}><Pencil size={15} /></Button>}{onRevertir && <Button visual="fantasma" aria-label={`Revertir ${m.concepto}`} disabled={m.reversa_de || m.anulado} onClick={() => onRevertir(m)}><RotateCcw size={15} /></Button>}{m.anulado && <Estado tono="destructive">Anulado</Estado>}{m.ajustado && !m.anulado && <Estado tono="warning">Ajustado</Estado>}{m.auditoria?.map((a, i) => <p key={i} className={styles.auditoria}>{a.accion} · {a.actor} · {a.motivo}</p>)}</td></tr>)}</tbody></table></div>
      <div className={styles.tablaMovil}>{registros.map(m => <article key={m.id} id={`mov-m-${m.id}`} className={`${styles.registroMovil} ${movimientoResaltadoId === m.id ? styles.resaltado : ''}`}><div className={styles.registroCabecera}><Direccion tipo={m.tipo} /><div className={styles.concepto}><p className={styles.nombre}>{m.concepto}</p><p className={styles.meta}>{fecha(m.fecha)} · {m.persona}</p></div><span className={"" + " " + styles.importe + " " + (m.tipo === 'Ingreso' ? styles.positivo : "")}>{m.tipo === 'Ingreso' || (m.tipo === 'Ajuste' && m.entrada) ? '+' : '−'}{<Monto valor={m.monto} />}</span></div><div className={styles.acciones}><Estado>Caja {nombreCaja(m.caja)}</Estado>{m.etiquetaCuota && <Estado tono="primary">{m.etiquetaCuota}</Estado>}{m.tipo !== 'Ajuste' && m.evento && <span className={styles.secundario}>{m.evento}</span>}</div>{m.tipo !== 'Ajuste' && (m.comprobanteId || m.comprobanteUrl || m.comprobante) && <div className={styles.pieRegistro}><span><NombreCatalogo grupo="medio_pago" codigo={m.medio} />{m.comprobante && ` · #${m.comprobante}`}</span><Button variante="ghost" tamano="sm" onClick={() => onComprobante(m)}><ReceiptText size={15} />{m.comprobanteId ? 'Ver archivo adjunto' : 'Ver referencia'}</Button></div>}<div className={styles.acciones}>{onEditar && <Button visual="fantasma" tamano="sm" disabled={m.reversa_de || m.anulado} onClick={() => onEditar(m)}><Pencil size={14} />Editar / Ajustar</Button>}{onRevertir && <Button visual="fantasma" tamano="sm" disabled={m.reversa_de || m.anulado} onClick={() => onRevertir(m)}><RotateCcw size={14} />Anular / Eliminar</Button>}{m.anulado && <Estado tono="destructive">Anulado</Estado>}{m.ajustado && !m.anulado && <Estado tono="warning">Ajustado</Estado>}{m.auditoria?.map((a, i) => <p key={i} className={styles.auditoria}>{a.accion} · {a.actor} · {a.motivo}</p>)}</div></article>)}</div>
      {!filtrados.length && <div className={styles.vacio}><Search size={28} className={styles.iconoVacio} /><p>Sin coincidencias</p><p className={styles.meta}>Probá con otros filtros.</p></div>}
      <div className={styles.paginacion}><Pagination pagina={pagina} total={filtrados.length} porPagina={6} onChange={setPagina} /></div>
    </section>}
  </div>;
}
