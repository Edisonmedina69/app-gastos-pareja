import styles from './Controles.module.css';
import { forwardRef, useRef, useState } from "react";
import { Loader2 } from './Iconos';
import { cn } from "../lib/cn";
import { avisarError } from "../lib/avisos";

/**
 * Botón base. Siempre mide al menos 44 px de alto (objetivo táctil).
 * `cargando` muestra un spinner y deshabilita el botón.
 */
export const Button = forwardRef(function Button(
  { variante = "primary", visual, tamano = "md", cargando = false, className, children, disabled, type = "button", onClick, ...props },
  ref
) {
  const bloqueo = useRef(false);
  const [pendiente, setPendiente] = useState(false);
  const ocupado = cargando || pendiente;
  function alClick(evento) {
    if (bloqueo.current || disabled || ocupado) return;
    bloqueo.current = true;
    try {
      const resultado = onClick?.(evento);
      if (resultado && typeof resultado.then === "function") {
        setPendiente(true);
        Promise.resolve(resultado).catch(avisarError).finally(() => {
          bloqueo.current = false;
          setPendiente(false);
        });
      } else bloqueo.current = false;
    } catch (error) {
      bloqueo.current = false;
      throw error;
    }
  }
  return (
    <button
      ref={ref}
      type={type}
      disabled={disabled || ocupado}
      aria-busy={ocupado || undefined}
      onClick={alClick}
      className={cn(styles.boton, styles[visual || ({primary:'solido',secondary:'secundario',ghost:'fantasma',destructive:'peligro',success:'solido',outline:'secundario'})[variante] || 'solido'], styles[tamano], className)}
      {...props}
    >
      {ocupado && <Loader2 className={styles.cargando} size={18} aria-hidden="true" />}
      {children}
    </button>
  );
});

/** Botón cuadrado de 44 × 44 px para íconos. Requiere `etiqueta` (aria-label). */
export const IconButton = forwardRef(function IconButton(
  { etiqueta, variante = "ghost", className, children, type = "button", ...props },
  ref
) {
  return (
    <Button
      ref={ref}
      variante={variante}
      type={type}
      aria-label={etiqueta}
      title={etiqueta}
      className={cn(styles.icono, className)}
      {...props}
    >
      {children}
    </Button>
  );
});
