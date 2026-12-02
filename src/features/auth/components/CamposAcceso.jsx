import { forwardRef, useState } from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import { Lock, Eye, EyeOff, AlertTriangle } from '../../../shared/ui/Iconos';
import { Input, Label } from '../../../shared/ui';
import styles from './Login.module.css';

/** Marca y panel comunes a las pantallas de acceso (login, recuperar y cambiar contraseña). */
export function PantallaAcceso({ titulo, children }) {
  const reducir = useReducedMotion();
  const entrada = reducir ? {} : { initial: { opacity: 0, y: 12 }, animate: { opacity: 1, y: 0 }, transition: { duration: 0.6, ease: [0.16, 1, 0.3, 1] } };
  return <main className={styles.pagina}>
    <div className={styles.composicion}>
      <header className={styles.marca}>
        <span className={styles.sello} aria-hidden="true">Ñ</span>
        <div>
          <h1 className={styles.nombre}>ÑandeFinanza</h1>
          <p className={styles.origen}><span className={styles.bandera} aria-hidden="true"><i /><i /><i /></span>Sistema 100% Paraguayo</p>
        </div>
      </header>
      <motion.section {...entrada} className={styles.panel} aria-labelledby="acceso-titulo">
        <h2 id="acceso-titulo" className={styles.titulo}>{titulo}</h2>
        {children}
      </motion.section>
    </div>
  </main>;
}

/** Contraseña con botón para mostrarla; el autocompletado distingue la actual de la nueva. */
export const CampoContrasena = forwardRef(function CampoContrasena({ id, etiqueta, valor, onCambio, nueva = false, error, ayuda, ...resto }, ref) {
  const [ver, setVer] = useState(false);
  const descripcion = [error ? 'acceso-error' : null, ayuda ? `${id}-ayuda` : null].filter(Boolean).join(' ') || undefined;
  return <div className={styles.campo}>
    <Label htmlFor={id}>{etiqueta}</Label>
    <div className={styles.entrada}>
      <Lock aria-hidden="true" className={styles.icono} size={20} />
      <Input ref={ref} id={id} name={id} type={ver ? 'text' : 'password'} autoComplete={nueva ? 'new-password' : 'current-password'}
        autoCapitalize="none" autoCorrect="off" spellCheck={false} value={valor} onChange={e => onCambio(e.target.value)}
        aria-invalid={error ? true : undefined} aria-describedby={descripcion} className={styles.conRevelar} required {...resto} />
      <button type="button" className={styles.revelar} onClick={() => setVer(v => !v)} aria-controls={id} aria-pressed={ver}
        aria-label={ver ? 'Ocultar contraseña' : 'Mostrar contraseña'} title={ver ? 'Ocultar contraseña' : 'Mostrar contraseña'}>
        {ver ? <EyeOff size={20} aria-hidden="true" /> : <Eye size={20} aria-hidden="true" />}
      </button>
    </div>
    {ayuda && <p id={`${id}-ayuda`} className={styles.ayuda}>{ayuda}</p>}
  </div>;
});

export function MensajeError({ error }) {
  return <p id="acceso-error" role="alert" className={styles.error} hidden={!error}>
    {error && <><AlertTriangle size={16} aria-hidden="true" />{error}</>}
  </p>;
}
