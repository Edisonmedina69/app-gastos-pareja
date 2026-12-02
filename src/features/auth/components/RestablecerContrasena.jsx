import { useEffect, useRef, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { toast } from 'react-hot-toast';
import { ArrowRight, CheckCircle } from '../../../shared/ui/Iconos';
import { Button } from '../../../shared/ui';
import { actualizarContrasena, cerrarOtrasSesiones, cerrarSesion, escucharCambiosSesion, obtenerSesion } from '../../../services/auth.service';
import { enlaceInicial } from '../lib/enlaceInicial';
import { LARGO_MINIMO, campoDelProblema, mensajeErrorAcceso, validarNuevaContrasena } from '../lib/contrasena';
import { CampoContrasena, MensajeError, PantallaAcceso } from './CamposAcceso';
import styles from './Login.module.css';

/**
 * Destino del enlace "Olvidé mi contraseña". Solo un enlace de recuperación de esta carga habilita
 * elegir una contraseña nueva sin la actual; quien llega con una sesión común va a "Cambiar contraseña".
 */
export default function RestablecerContrasena() {
  const navigate = useNavigate();
  const [estado, setEstado] = useState(enlaceInicial.error ? 'invalido' : 'validando');
  const [motivo, setMotivo] = useState(enlaceInicial.error || '');
  const [nueva, setNueva] = useState('');
  const [confirmacion, setConfirmacion] = useState('');
  const [error, setError] = useState('');
  // Campo con el problema: solo ese se marca en rojo ('' = error general).
  const [campoError, setCampoError] = useState('');
  const [guardando, setGuardando] = useState(false);
  const campo = useRef(null);

  useEffect(() => {
    if (enlaceInicial.error) return undefined;
    let vigente = true;
    const resolver = sesion => {
      if (!vigente) return;
      if (sesion && enlaceInicial.recuperacion) {
        // El token del enlace no queda en la barra de direcciones ni en el historial.
        if (window.location.hash || window.location.search) window.history.replaceState(null, '', '/restablecer-contrasena');
        setEstado('formulario');
      }
      else if (sesion) navigate('/cambiar-contrasena', { replace: true });
      else if (!enlaceInicial.recuperacion) { setMotivo('Abrí el enlace que te enviamos por correo para elegir una contraseña nueva.'); setEstado('invalido'); }
    };
    const { data } = escucharCambiosSesion((evento, sesion) => { if (['PASSWORD_RECOVERY', 'SIGNED_IN', 'INITIAL_SESSION'].includes(evento)) resolver(sesion); });
    obtenerSesion().then(({ data: d }) => resolver(d.session));
    // Si el enlace no produce una sesión en unos segundos, venció o ya se usó.
    const espera = setTimeout(() => { if (vigente) setEstado(e => e === 'validando' ? (setMotivo('El enlace venció o ya se usó. Pedí uno nuevo.'), 'invalido') : e); }, 8000);
    return () => { vigente = false; clearTimeout(espera); data?.subscription?.unsubscribe(); };
  }, [navigate]);

  useEffect(() => { if (estado === 'formulario') campo.current?.focus(); }, [estado]);

  async function guardar(e) {
    e.preventDefault();
    if (guardando) return;
    const problema = validarNuevaContrasena(nueva, confirmacion);
    if (problema) { setError(problema); setCampoError(campoDelProblema(problema)); return; }
    setGuardando(true);
    setError('');
    setCampoError('');
    try {
      const { error: errorAuth } = await actualizarContrasena(nueva);
      if (errorAuth) throw errorAuth;
      // Quien tenía la contraseña vieja pierde el acceso en otros dispositivos.
      await cerrarOtrasSesiones();
      setEstado('listo');
      toast.success('Contraseña actualizada');
    } catch (err) {
      setError(mensajeErrorAcceso(err, 'No se pudo guardar la contraseña. Pedí un enlace nuevo e intentá otra vez.'));
    } finally {
      setGuardando(false);
    }
  }

  if (estado === 'validando') return <PantallaAcceso titulo="Elegí una contraseña nueva"><p role="status" className={styles.texto}>Validando el enlace…</p></PantallaAcceso>;
  if (estado === 'invalido') return <PantallaAcceso titulo="Enlace no válido">
    <div className={styles.formulario}>
      <MensajeError error={motivo} />
      <Button tamano="lg" className={styles.enviar} onClick={async () => { await cerrarSesion(); navigate('/?recuperar=1', { replace: true }); }}>
        Pedir un enlace nuevo <ArrowRight size={18} aria-hidden="true" />
      </Button>
    </div>
  </PantallaAcceso>;
  if (estado === 'listo') return <PantallaAcceso titulo="Listo">
    <div className={styles.formulario}>
      <p role="status" className={styles.aviso}><CheckCircle size={16} aria-hidden="true" />Tu contraseña se actualizó y cerramos la sesión en tus otros dispositivos.</p>
      <Button tamano="lg" className={styles.enviar} onClick={() => navigate('/', { replace: true })}>Entrar a ÑandeFinanza <ArrowRight size={18} aria-hidden="true" /></Button>
    </div>
  </PantallaAcceso>;
  return <PantallaAcceso titulo="Elegí una contraseña nueva">
    <form onSubmit={guardar} className={styles.formulario} noValidate>
      <CampoContrasena ref={campo} id="nueva-contrasena" etiqueta="Contraseña nueva" nueva valor={nueva} onCambio={v => { setNueva(v); setError(''); }}
        error={campoError === 'nueva' ? error : ''} ayuda={`Al menos ${LARGO_MINIMO} caracteres, con letras y números.`} enterKeyHint="next" />
      <CampoContrasena id="confirmar-contrasena" etiqueta="Repetí la contraseña" nueva valor={confirmacion} onCambio={v => { setConfirmacion(v); setError(''); }} error={campoError === 'confirmacion' ? error : ''} enterKeyHint="go" />
      <MensajeError error={error} />
      <Button type="submit" tamano="lg" cargando={guardando} className={styles.enviar}>Guardar contraseña <ArrowRight size={18} aria-hidden="true" /></Button>
    </form>
  </PantallaAcceso>;
}
