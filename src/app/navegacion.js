import { Home, CreditCard, PlusCircle, History, Bot, Shield, CalendarDays, Users } from '../shared/ui/Iconos';

/** Secciones principales de la app (barra lateral en escritorio). */
export function obtenerSecciones(esSuperadmin) {
  return [
    { id: "inicio", icon: Home, label: "Inicio" },
    { id: "cuentas", icon: CreditCard, label: "Deudas" },
    { id: "ingresos", icon: PlusCircle, label: "Ingresos" },
    { id: "historial", icon: History, label: "Movimientos" },
    { id: "asistente", icon: Bot, label: "Asistente" },
    ...(esSuperadmin ? [{ id: "admin", icon: Shield, label: "Admin" }] : []),
  ];
}

export const SECCIONES_ORGANIZACION = [
  { id: 'inicio', icon: Home, label: 'Inicio' },
  { id: 'historial', icon: History, label: 'Movimientos', labelMovil: 'Movim.' },
  { id: 'ingresos', icon: PlusCircle, label: 'Ingresos' },
  { id: 'cuentas', icon: CreditCard, label: 'Deudas' },
  { id: 'eventos', icon: CalendarDays, label: 'Eventos' },
  { id: 'equipo', icon: Users, label: 'Equipo' },
];
