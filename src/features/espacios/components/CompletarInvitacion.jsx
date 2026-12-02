import { useEffect, useRef, useState } from 'react';
import { useLocation, useNavigate } from 'react-router-dom';
import { Button, Field, Input } from '../../../shared/ui';
import { aceptarInvitacion, obtenerIdentidad } from '../../../services/espacios.service';
import { actualizarPerfilOrg } from '../../../services/organizacion.service';
import { reducirImagen } from '../../../shared/lib/imagenes';
import { formatearErrorAmigable } from '../../../shared/lib/erroresAmigables';
import Login from '../../auth/components/Login';
import { MensajeError, PantallaAcceso } from '../../auth/components/CamposAcceso';
import { completarInvitacion } from '../lib/completarInvitacion';
import Espacios from './Espacios';
import styles from '../../auth/components/Login.module.css';
import perfilStyles from './CompletarInvitacion.module.css';

export default function CompletarInvitacion(contexto) {
  const { session, cargando, seleccionar, refrescar } = contexto;
  const { hash } = useLocation();
  const navigate = useNavigate();
  // El contenedor permanece montado durante login y recargas del contexto.
  const tokenEnURL = new URLSearchParams(hash.slice(1)).get('token') || '';
  const [tokenInicial] = useState(tokenEnURL);
  const token = tokenEnURL || tokenInicial;
  const [perfil, setPerfil] = useState({ usuarioId: null, nombre: '', apodo: '', foto: '' });
  const [error, setError] = useState('');
  const [intento, setIntento] = useState(0);
  const [guardando, setGuardando] = useState(false);
  const [procesandoFoto, setProcesandoFoto] = useState(false);
  const bloqueo = useRef(false);
  const usuarioActual = useRef(null);
  const aceptada = useRef(null);
  const archivoFoto = useRef(null);
  const usuarioId = session?.user.id;

  useEffect(() => { usuarioActual.current = usuarioId; }, [usuarioId]);
  useEffect(() => {
    if (!usuarioId || !token) return undefined;
    let vigente = true;
    obtenerIdentidad(usuarioId).then(r => {
      if (!vigente) return;
      if (r.error) { setError(formatearErrorAmigable(r.error)); return; }
      setPerfil({ usuarioId, nombre: r.data?.nombre === 'Integrante' ? '' : r.data?.nombre || '', apodo: r.data?.apodo || '', foto: r.data?.foto_url || '' });
      setError('');
    }).catch(() => { if (vigente) setError('No se pudo cargar tu perfil. Intentá de nuevo.'); });
    return () => { vigente = false; };
  }, [usuarioId, token, intento]);

  async function guardar(e) {
    e.preventDefault();
    if (bloqueo.current || procesandoFoto || perfil.usuarioId !== usuarioId) return;
    bloqueo.current = true;
    setGuardando(true);
    setError('');
    try {
      const previa = aceptada.current;
      await completarInvitacion({ token, perfil, espacioAceptado: previa?.usuarioId === usuarioId && previa.token === token ? previa.id : null }, {
        aceptar: aceptarInvitacion, seleccionar, guardarPerfil: actualizarPerfilOrg, refrescar,
        vigente: () => usuarioActual.current === usuarioId,
        alAceptar: id => { aceptada.current = { id, token, usuarioId }; },
      });
      navigate('/', { replace: true });
    } catch (err) {
      if (usuarioActual.current === usuarioId) setError(formatearErrorAmigable(err));
    } finally { bloqueo.current = false; setGuardando(false); }
  }

  async function elegirFoto(e) {
    const archivo = e.target.files?.[0];
    if (!archivo) return;
    setProcesandoFoto(true);
    setError('');
    try {
      if (archivo.size > 10 * 1024 * 1024) throw new Error('Elegí una imagen de hasta 10 MB.');
      const foto = await reducirImagen(archivo);
      if (usuarioActual.current === usuarioId) setPerfil(p => ({ ...p, foto }));
    } catch { if (usuarioActual.current === usuarioId) setError('No se pudo leer la foto. Elegí otra imagen de hasta 10 MB.'); }
    finally { setProcesandoFoto(false); e.target.value = ''; }
  }

  if (!session) return cargando ? <PantallaAcceso titulo="Tu invitación"><p role="status">Comprobando tu acceso…</p></PantallaAcceso> : <Login />;
  if (!token) return <Espacios {...contexto} errorCarga={contexto.error} />;
  if (!/^[a-f\d]{48}$/i.test(token)) return <PantallaAcceso titulo="Invitación no válida"><MensajeError error="Abrí el enlace completo que recibiste por correo." /></PantallaAcceso>;
  const listo = perfil.usuarioId === usuarioId;
  return <PantallaAcceso titulo="Completá tu perfil">
    <form className={styles.formulario} onSubmit={guardar}>
      <p className={styles.texto}>Tu invitación ya define la organización. Elegí cómo te verá tu equipo y entrá directamente.</p>
      {!listo ? <>
        <p role="status">Cargando tu perfil…</p>
        {error && <Button variante="secondary" onClick={() => setIntento(i => i + 1)}>Reintentar</Button>}
      </> : <fieldset disabled={guardando || procesandoFoto} className={perfilStyles.campos}>
        <div className={perfilStyles.fotoFila}>
          {perfil.foto ? <img src={perfil.foto} alt="Tu foto de perfil" className={perfilStyles.foto} /> : <span className={perfilStyles.iniciales} aria-hidden="true">{perfil.nombre.trim().slice(0, 1).toUpperCase() || 'Ñ'}</span>}
          <Field label="Foto de perfil (opcional)">{props => <div>
            <Button variante="secondary" tamano="sm" onClick={() => archivoFoto.current?.click()}>{perfil.foto ? 'Cambiar foto' : 'Elegir foto'}</Button>
            <input {...props} ref={archivoFoto} type="file" accept="image/*" onChange={elegirFoto} hidden />
          </div>}</Field>
        </div>
        <Field label="Nombre">{props => <Input {...props} name="nombre" autoComplete="name" value={perfil.nombre} onChange={e => setPerfil(p => ({ ...p, nombre: e.target.value }))} required maxLength={80} autoFocus />}</Field>
        <Field label="Apodo" ayuda="La etiqueta que aparece junto a tu nombre.">{props => <Input {...props} name="apodo" autoComplete="nickname" placeholder="Ej. Edi" value={perfil.apodo} onChange={e => setPerfil(p => ({ ...p, apodo: e.target.value }))} required maxLength={40} />}</Field>
        <Button type="submit" cargando={guardando} disabled={procesandoFoto}>{procesandoFoto ? 'Preparando foto…' : 'Guardar perfil y entrar'}</Button>
      </fieldset>}
      <MensajeError error={error} />
    </form>
  </PantallaAcceso>;
}
