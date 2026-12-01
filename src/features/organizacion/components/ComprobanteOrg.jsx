import styles from "./ComprobanteOrg.module.css";
import { formatearErrorAmigable } from "../../../shared/lib/erroresAmigables";
import { ReceiptText } from '../../../shared/ui/Iconos';
import { enlaceAdjuntoOperacionOrg } from '../../../services/tesoreria.service';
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
    <div className={styles.encabezado}><div><ReceiptText className={styles.icono} size={28} /><h3 className={styles.emisor}>No hay un archivo adjunto</h3><p className={styles.meta}>{documento.concepto || 'Este movimiento'}</p></div></div>
    <p className={styles.meta}>No se guardó un documento para esta operación.{documento.comprobante ? ` La referencia registrada es ${documento.comprobante}.` : ''}</p>
  </article>;
}
import { useCallback, useEffect, useRef, useState } from 'react';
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
  adjuntoId,
  previsualizar = false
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
  const abrir = useCallback(async () => {
    if (!adjuntoId) return;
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
  }, [espacioId, adjuntoId]);
  useEffect(() => {
    if (previsualizar) void abrir();
  }, [previsualizar, abrir]);
  if (!adjuntoId) return null;
  return <div className={styles.enlaces}>
    {!previsualizar && <Button variante="secondary" tamano="sm" cargando={ocupado} onClick={abrir}>Consultar comprobante</Button>}
    {url && <a className={styles.enlace} href={url} target="_blank" rel="noopener noreferrer">Abrir documento en otra pestaña</a>}
    {ocupado && previsualizar && <p role="status" className={styles.estado}>Cargando comprobante…</p>}
    {error && <span role="alert" className={styles.error}>{error}</span>}
    {url && previsualizar && <iframe className={styles.pdf} src={url} title="Comprobante adjunto" />}
  </div>;
}

// Solo se abren archivos privados del bucket por enlace firmado; nunca una URL guardada tal cual.
const esUrlExterna = ruta => /^[a-z][a-z0-9+.-]*:/i.test(ruta || '');

/** Abre un adjunto privado guardado en Storage (solo por enlace firmado). */
export function VerAdjuntoOperacionOrg({ documento }) {
  const [url, setUrl] = useState('');
  const [urlDescarga, setUrlDescarga] = useState('');
  const [error, setError] = useState('');
  useEffect(() => {
    let vigente = true;
    const ruta = documento?.comprobanteUrl || documento?.url;
    if (!ruta) return undefined;
    if (esUrlExterna(ruta)) return undefined;
    Promise.all([enlaceAdjuntoOperacionOrg(ruta), enlaceAdjuntoOperacionOrg(ruta, true)]).then(([vista, descarga]) => {
      if (!vigente) return;
      if (vista.error || descarga.error) setError(formatearErrorAmigable(vista.error || descarga.error));
      else {
        setUrl(vista.data?.signedUrl || '');
        setUrlDescarga(descarga.data?.signedUrl || vista.data?.signedUrl || '');
      }
    }).catch(fallo => vigente && setError(formatearErrorAmigable(fallo)));
    return () => { vigente = false; };
  }, [documento]);
  const ruta = documento?.comprobanteUrl || documento?.url || '';
  if (esUrlExterna(ruta)) return <p role="alert" className={styles.error}>Este comprobante no es un archivo de la organización y no se puede abrir.</p>;
  if (error) return <p role="alert" className={styles.error}>{error}</p>;
  if (!url) return <p role="status" className={styles.estado}>Cargando documento…</p>;
  return <div className={styles.enlaces}>
    {ruta.toLowerCase().split('?')[0].endsWith('.pdf')
      ? <iframe className={styles.pdf} src={url} title={`Documento de ${documento.concepto || 'la operación'}`} />
      : <img className={styles.imagen} src={url} alt={`Documento de ${documento.concepto || 'la operación'}`} />}
    <a className={styles.enlace} href={urlDescarga} download>Descargar documento</a>
  </div>;
}
