import { useRef, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { toast } from 'react-hot-toast';
import { ArrowLeft, CheckCircle } from '../../../shared/ui/Iconos';
import { Button } from '../../../shared/ui';
import { actualizarContrasena, cerrarOtrasSesiones, verificarContrasenaActual } from '../../../services/auth.service';
import { LARGO_MINIMO, campoDelProblema, mensajeErrorAcceso, validarNuevaContrasena } from '../lib/contrasena';
import { CampoContrasena, MensajeError, PantallaAcceso } from './CamposAcceso';
import styles from './Login.module.css';

/** Cambio de contraseña con la sesión abierta: pide la actual para que una sesión ajena no pueda cambiarla. */
export default function CambiarContrasena({ session }) {
  const navigate = useNavigate();
  const [actual, setActual] = useState('');
  const [nueva, setNueva] = useState('');
  const [confirmacion, setConfirmacion] = useState('');
  const [error, setError] = useState('');
  // Campo con el problema: solo ese se marca en rojo ('' = error general).
  const [campoError, setCampoError] = useState('');
  const [guardando, setGuardando] = useState(false);
  const [listo, setListo] = useState(false);
  const campoActual = useRef(null);
  const volver = () => (window.history.length > 1 ? navigate(-1) : navigate('/', { replace: true }));

  async function guardar(e) {
    e.preventDefault();
    if (guardando) return;
    if (!actual) { setError('Escribí tu contraseña actual.'); setCampoError('actual'); campoActual.current?.focus(); return; }
    const problema = validarNuevaContrasena(nueva, confirmacion, actual);
    if (problema) { setError(problema); setCampoError(campoDelProblema(problema)); return; }
    setGuardando(true);
    setError('');
    setCampoError('');
    try {
      const { error: errorActual } = await verificarContrasenaActual(session.user.email, actual);
      if (errorActual) {
        setCampoError('actual');
        setError(errorActual.status === 400 || /invalid login/i.test(errorActual.message || '') ? 'La contraseña actual no es correcta.' : mensajeErrorAcceso(errorActual, 'No se pudo verificar tu contraseña actual.'));
        requestAnimationFrame(() => { campoActual.current?.focus(); campoActual.current?.select(); });
        return;
      }
      const { error: errorAuth } = await actualizarContrasena(nueva);
      if (errorAuth) throw errorAuth;
      await cerrarOtrasSesiones();
      setListo(true);
      toast.success('Contraseña actualizada');
    } catch (err) {
      setError(mensajeErrorAcceso(err, 'No se pudo cambiar la contraseña. Intentá de nuevo.'));
    } finally {
      setGuardando(false);
    }
  }

  if (listo) return <PantallaAcceso titulo="Contraseña actualizada">
    <div className={styles.formulario}>
      <p role="status" className={styles.aviso}><CheckCircle size={16} aria-hidden="true" />Listo. Cerramos la sesión en tus otros dispositivos; en este seguís conectado.</p>
      <Button tamano="lg" className={styles.enviar} onClick={() => navigate('/', { replace: true })}>Volver a la app</Button>
    </div>
  </PantallaAcceso>;
  return <PantallaAcceso titulo="Cambiar contraseña">
    <form onSubmit={guardar} className={styles.formulario} noValidate>
      <p className={styles.texto}>Cuenta: <strong>{session.user.email}</strong></p>
      <CampoContrasena ref={campoActual} id="contrasena-actual" etiqueta="Contraseña actual" valor={actual} onCambio={v => { setActual(v); setError(''); }} error={campoError === 'actual' ? error : ''} enterKeyHint="next" autoFocus />
      <CampoContrasena id="nueva-contrasena" etiqueta="Contraseña nueva" nueva valor={nueva} onCambio={v => { setNueva(v); setError(''); }}
        error={campoError === 'nueva' ? error : ''} ayuda={`Al menos ${LARGO_MINIMO} caracteres, con letras y números.`} enterKeyHint="next" />
      <CampoContrasena id="confirmar-contrasena" etiqueta="Repetí la contraseña nueva" nueva valor={confirmacion} onCambio={v => { setConfirmacion(v); setError(''); }} error={campoError === 'confirmacion' ? error : ''} enterKeyHint="go" />
      <MensajeError error={error} />
      <Button type="submit" tamano="lg" cargando={guardando} className={styles.enviar}>Cambiar contraseña</Button>
      <button type="button" className={styles.enlace} onClick={volver}><ArrowLeft size={14} aria-hidden="true" /> Volver sin cambiar</button>
    </form>
  </PantallaAcceso>;
}
