import { Field, Input } from './Field';
import { fechaLocal } from '../../features/organizacion/lib/adaptadores';

export function FechaReal({ cobro = false, ...props }) {
  return <Field label={cobro ? 'Fecha real de cobro' : 'Fecha real de pago'} ayuda="Día en que se movió el dinero. Puede ser anterior a hoy; el vencimiento o período se conserva por separado.">
    {accesibles => <Input {...accesibles} name="fechaReal" type="date" required max={fechaLocal()} {...props} />}
  </Field>;
}
