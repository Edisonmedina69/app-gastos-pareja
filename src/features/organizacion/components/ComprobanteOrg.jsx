import styles from "./ComprobanteOrg.module.css";
import { Monto } from "../../../shared/ui/Monto";
import { NombreCatalogo } from '../../../shared/ui/NombreCatalogo';
import { formatearErrorAmigable } from "../../../shared/lib/erroresAmigables";
import { fecha } from '../lib/presentacion';
import { ReceiptText, CheckCircle2 } from '../../../shared/ui/Iconos';
function ArchivoComprobante({
  archivo,
  concepto
}) {
  const elemento = useRef(null);
  useEffect(() => {
    const url = URL.createObjectURL(archivo);
    if (archivo.type === 'application/pdf') elemento.current.data = url;else elemento.current.src = url;
    return () => URL.revokeObjectURL(url);
  }, [archivo]);
  return archivo.type === 'application/pdf' ? <object ref={elemento} type="application/pdf" className={styles.pdf} aria-label="Comprobante PDF" /> : <img ref={elemento} alt={`Comprobante de ${concepto}`} className={styles.imagen} />;
}

/** Vista de documento ya normalizado; permite revisar un comprobante sin otra pestaña. */
export function VistaPreviaComprobante({
  documento
}) {
  if (documento.archivo instanceof Blob) return <ArchivoComprobante archivo={documento.archivo} concepto={documento.concepto} />;
  return <article aria-label="Vista previa del comprobante" className={styles.documento}>
    <div className={styles.encabezado}><div><ReceiptText className={styles.icono} size={28} /><h3 className={styles.emisor}>Comercial del Este</h3><p className={styles.meta}>RUC 80012345-6 · Ciudad del Este</p></div><span className={styles.ejemplo}>DOCUMENTO<br />DE EJEMPLO</span></div>
    <div className={styles.identificacion}><div><p className={styles.etiqueta}>Comprobante</p><p className={styles.codigo}>001-001-{documento.comprobante || '0084920'}</p></div><div className={styles.derecha}><p className={styles.etiqueta}>Fecha</p><p className={styles.fecha}>{fecha(documento.fecha || '2026-11-25')}</p></div></div>
    <div className={styles.fila}><div><p className={styles.nombre}>{documento.concepto}</p><p className={styles.meta}>1 unidad · IVA incluido</p></div><strong className={styles.importe}>{<Monto valor={documento.monto} />}</strong></div>
    <div className={styles.total}><span className={styles.nombre}>Total pagado</span><strong className={styles.totalImporte}>{<Monto valor={documento.monto} />}</strong></div><p className={styles.medio}><CheckCircle2 size={15} /><NombreCatalogo grupo="medio_pago" codigo={documento.medio || documento.medio_pago || 'transferencia'} /> · #{documento.comprobante || '84920'}</p>
    <div className={styles.barras} aria-hidden="true">{Array.from({
        length: 45
      }, (_, i) => <span key={i} className={"" + " " + styles.barra + " " + (i % 3 === 0 ? styles.barraAncha : styles.barraFina)} />)}</div><p className={styles.validez}>Muestra visual · Sin validez tributaria</p>
  </article>;
}
import { useEffect, useRef, useState } from 'react';
import { Button, Field, Input, Select } from '../../../shared/ui';
import { descartarComprobanteOrg, listarReservasComprobanteOrg, procesarComprobanteOrg, reservarComprobanteOrg, subirComprobanteOrg } from '../../../services/comprobantes.service';
import { vigenciaContexto } from '../../../services/espacios.service';
export function AdjuntarComprobanteOrg({
  espacioId,
  tipo,
  miembroId,
  bloqueado,
  alVerificar
}) {
  const [archivo, setArchivo] = useState(null);
  const [reserva, setReserva] = useState(null);
  const [reservas, setReservas] = useState([]);
  const [estado, setEstado] = useState('');
  const [error, setError] = useState('');
  const enCurso = useRef(false);
  const montado = useRef(true);
  useEffect(() => {
    montado.current = true;
    return () => {
      montado.current = false;
    };
  }, []);
  useEffect(() => {
    let vigente = true;
    listarReservasComprobanteOrg(espacioId, tipo, miembroId).then(r => {
      if (vigente && !r.error) setReservas(r.data || []);
    });
    return () => {
      vigente = false;
    };
  }, [espacioId, tipo, miembroId]);
  const ocupado = estado === 'Reservando…' || estado === 'Subiendo…' || estado === 'Verificando…';
  async function preparar() {
    if (!archivo && !reserva || enCurso.current) return;
    enCurso.current = true;
    const contextoVigente = vigenciaContexto();
    const vigente = () => montado.current && contextoVigente();
    setError('');
    try {
      if (archivo && (!['application/pdf', 'image/jpeg', 'image/png'].includes(archivo.type) || archivo.size < 1 || archivo.size > 10485760)) {
        throw new Error('Elegí un PDF, JPG o PNG de hasta 10 MiB.');
      }
      let actual = reserva;
      if (!actual) {
        setEstado('Reservando…');
        const r = await reservarComprobanteOrg(espacioId, {
          tipo,
          miembroId,
          nombre: archivo.name,
          mime: archivo.type,
          bytes: archivo.size
        });
        if (r.error) throw r.error;
        if (!vigente()) return;
        actual = r.data;
        setReserva(actual);
      }
      setEstado('Subiendo…');
      const subida = archivo ? await subirComprobanteOrg(actual, archivo) : {};
      if (!vigente()) return;
      // Si se perdió el acuse de subida, verificar el objeto existente permite retomar sin sobrescribir.
      setEstado('Verificando…');
      const verificado = await procesarComprobanteOrg(espacioId, actual.id);
      if (!vigente()) return;
      if (verificado.error) throw verificado.error;
      if (!verificado.data?.id) throw subida.error || new Error('No pudimos verificar el archivo. Reintentá.');
      setEstado('Comprobante verificado');
      alVerificar(actual.id);
    } catch (err) {
      if (vigente()) {
        setError(formatearErrorAmigable(err));
        setEstado('');
      }
    } finally {
      enCurso.current = false;
    }
  }
  async function cambiarArchivo(e) {
    const nuevo = e.target.files?.[0] || null;
    alVerificar(null);
    setError('');
    setEstado('');
    setArchivo(nuevo);
    const anterior = reserva;
    setReserva(null);
    if (anterior) {
      const r = await descartarComprobanteOrg(espacioId, anterior.id);
      if (r.error && montado.current) setError('No se pudo descartar la reserva anterior. Conservamos su archivo; podés continuar con el nuevo.');
    }
  }
  async function descartar() {
    if (!reserva || enCurso.current) return;
    const r = await descartarComprobanteOrg(espacioId, reserva.id);
    if (r.error) {
      setError(formatearErrorAmigable(r.error));
      return;
    }
    setReservas(lista => lista.filter(item => item.id !== reserva.id));
    setReserva(null);
    setArchivo(null);
    setEstado('');
    setError('');
    alVerificar(null);
  }
  return <div className={styles.adjuntar}>
    {reservas.length > 0 && <Field label="Retomar un comprobante pendiente" ayuda="Recuperá una subida anterior. Si el archivo no llegó a subirse, elegilo de nuevo debajo.">
      {props => <Select {...props} value={reserva?.id || ''} disabled={bloqueado || ocupado} onChange={e => {
        setReserva(reservas.find(r => r.id === e.target.value) || null);
        setArchivo(null);
        setEstado('');
        setError('');
        alVerificar(null);
      }}>
        <option value="">Adjuntar un archivo nuevo</option>
        {reservas.map(r => <option key={r.id} value={r.id}>{r.nombre_original} · {r.estado === 'listo' ? 'Verificado' : 'Pendiente'}</option>)}
      </Select>}
    </Field>}
    <Field label="Comprobante obligatorio" ayuda="PDF, JPG o PNG · hasta 10 MiB. Se conserva junto a la operación.">
      {props => <Input {...props} type="file" name="comprobante" accept="application/pdf,image/jpeg,image/png" disabled={bloqueado || ocupado} onChange={cambiarArchivo} />}
    </Field>
    <Button variante="secondary" disabled={!archivo && !reserva || bloqueado || ocupado || estado === 'Comprobante verificado'} onClick={preparar}>
      {ocupado ? estado : error ? 'Reintentar subida y verificación' : !archivo && reserva ? 'Verificar comprobante reservado' : 'Subir y verificar comprobante'}
    </Button>
    {reserva && <Button variante="secondary" disabled={bloqueado || ocupado} onClick={descartar}>Descartar comprobante pendiente</Button>}
    {estado && <p role="status" className={styles.estado}>{estado}</p>}
    {error && <p role="alert" className={styles.error}>{error}</p>}
  </div>;
}
export function VerComprobanteOrg({
  espacioId,
  adjuntoId
}) {
  const [url, setUrl] = useState('');
  const [error, setError] = useState('');
  const [ocupado, setOcupado] = useState(false);
  useEffect(() => {
    if (url) {
      const timer = setTimeout(() => setUrl(''), 55000);
      return () => clearTimeout(timer);
    }
  }, [url]);
  if (!adjuntoId) return null;
  async function abrir() {
    setOcupado(true);
    setError('');
    const vigente = vigenciaContexto();
    try {
      const r = await procesarComprobanteOrg(espacioId, adjuntoId, 'leer');
      if (r.error) throw r.error;
      if (vigente()) setUrl(r.data.url);
    } catch (err) {
      if (vigente()) setError(formatearErrorAmigable(err));
    } finally {
      setOcupado(false);
    }
  }
  return <span className={styles.enlaces}>
    <Button variante="secondary" tamano="sm" cargando={ocupado} onClick={abrir}>Consultar comprobante</Button>
    {url && <a className={styles.enlace} href={url} target="_blank" rel="noopener noreferrer">Abrir documento (60 s)</a>}
    {error && <span role="alert" className={styles.error}>{error}</span>}
  </span>;
}
