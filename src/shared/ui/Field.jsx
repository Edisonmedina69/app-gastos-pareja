import styles from './Controles.module.css';
import { forwardRef, useId } from "react";
import { cn } from "../lib/cn";

/** Etiqueta en mayúsculas pequeñas, usada sobre cada campo. */
export function Label({ className, ...props }) {
  return <label className={cn(styles.label, className)} {...props} />;
}

/** Input de texto de 16 px (evita el zoom automático de iOS) y 44 px de alto. */
export const Input = forwardRef(function Input({ className, ...props }, ref) {
  return <input ref={ref} className={cn(styles.control, className)} {...props} />;
});

export { Select } from "./Select";

/** Etiqueta + control + ayuda/error, con los `id` y `aria-*` conectados. */
export function Field({ label, ayuda, error, children, className }) {
  const id = useId();
  const idAyuda = `${id}-ayuda`;
  const hijo =
    typeof children === "function"
      ? children({ id, "aria-labelledby": `${id}-label`, "aria-describedby": ayuda || error ? idAyuda : undefined, "aria-invalid": error ? true : undefined })
      : children;
  return (
    <div className={cn(styles.campo, className)}>
      {label && <Label id={`${id}-label`} htmlFor={id}>{label}</Label>}
      {hijo}
      {(error || ayuda) && (
        <p id={idAyuda} className={cn(styles.ayuda, error && styles.error)}>
          {error || ayuda}
        </p>
      )}
    </div>
  );
}
