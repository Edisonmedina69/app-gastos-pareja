import { toast } from 'react-hot-toast';
import { formatearErrorAmigable } from './erroresAmigables';

export const opcionesToaster = {
  className: 'aviso-toast',
  style: {
    background: 'var(--bg-surface)',
    color: 'var(--text-main)',
    border: '1px solid var(--border-subtle)',
    borderRadius: 'var(--radius-base)',
    boxShadow: 'var(--shadow-elevated)',
    fontFamily: 'var(--font-sans)',
    fontSize: '0.8125rem',
    fontWeight: 500,
    padding: '10px 14px',
  },
  success: {
    iconTheme: {
      primary: 'var(--accent)',
      secondary: 'var(--text-on-accent)',
    },
  },
  error: {
    iconTheme: {
      primary: 'var(--color-danger)',
      secondary: 'var(--bg-surface)',
    },
  },
};

export const avisarExito = (mensaje = 'Guardado con éxito', opciones) => {
  toast.dismiss();
  return toast.success(mensaje, { duration: 2400, ...opcionesToaster, ...opciones });
};
export const avisarError = (error, opciones) => {
  toast.dismiss();
  return toast.error(formatearErrorAmigable(error), { duration: 2800, ...opcionesToaster, ...opciones });
};
