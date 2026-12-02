import { useRef, useState } from 'react';
import { useNavigate } from 'react-router-dom';
import { Button } from '../../../shared/ui';
import { actualizarContrasena, verificarAltaInvitada } from '../../../services/auth.service';
import { validarNuevaContrasena } from '../lib/contrasena';
import { CampoContrasena, MensajeError, PantallaAcceso } from './CamposAcceso';
import styles from './Login.module.css';

export default function ActivarInvitacion() {
  const navigate = useNavigate();
  const [enlace] = useState(() => new URLSearchParams(window.location.hash.slice(1)));
  const [verificada, setVerificada] = useState(false);
  const [nueva, setNueva] = useState('');
  const [confirmacion, setConfirmacion] = useState('');
  const [error, setError] = useState('');
  const [ocupado, setOcupado] = useState(false);
  const bloqueo = useRef(false);
  const valido = /^[a-f\d]{48}$/i.test(enlace.get('token') || '') && Boolean(enlace.get('verificacion'));

  async function continuar(e) {
    e.preventDefault();
    if (bloqueo.current || !valido) return;
    setError('');
    if (verificada) {
      const problema = validarNuevaContrasena(nueva, confirmacion);
      if (problema) { setError(problema); return; }
    }
    bloqueo.current = true;
    setOcupado(true);
    try {
      if (!verificada) {
        const r = await verificarAltaInvitada(enlace.get('verificacion'));
        if (r.error || !r.data?.session) throw new Error('El enlace venció o ya se usó. Pedí una invitación nueva.');
        window.history.replaceState(null, '', '/activar-invitacion');
        setVerificada(true);
      } else {
        const r = await actualizarContrasena(nueva);
        if (r.error) throw new Error('No se pudo guardar la contraseña. Intentá nuevamente.');
        navigate(`/invitacion#token=${enlace.get('token')}`, { replace: true });
      }
    } catch (err) { setError(err.message || 'No se pudo verificar el enlace. Intentá nuevamente.'); }
    finally { bloqueo.current = false; setOcupado(false); }
  }

  return <PantallaAcceso titulo={verificada ? 'Elegí tu contraseña' : 'Te invitaron a ÑandeFinanza'}>
    <form className={styles.formulario} onSubmit={continuar}>
      {!valido ? <MensajeError error="El enlace está incompleto. Abrí el enlace del correo o pedí una invitación nueva." /> : <>
        <p className={styles.texto}>{verificada ? 'Guardá una contraseña para entrar la próxima vez. Después elegí tu nombre, apodo y foto para entrar directamente a la organización que te invitó.' : 'Verificá tu correo para crear tu acceso. Si tenías otra cuenta abierta, se cambiará a la cuenta invitada.'}</p>
        {verificada && <>
          <CampoContrasena id="clave-invitado" etiqueta="Contraseña nueva" nueva valor={nueva} onCambio={setNueva} autoFocus />
          <CampoContrasena id="confirmacion-invitado" etiqueta="Repetí la contraseña" nueva valor={confirmacion} onCambio={setConfirmacion} />
        </>}
        <MensajeError error={error} />
        <Button type="submit" cargando={ocupado}>{verificada ? 'Guardar y completar perfil' : 'Verificar mi correo'}</Button>
        {!verificada && <Button variante="ghost" disabled={ocupado} onClick={() => navigate(`/invitacion#token=${enlace.get('token')}`, { replace: true })}>Ya elegí mi contraseña</Button>}
      </>}
    </form>
  </PantallaAcceso>;
}
