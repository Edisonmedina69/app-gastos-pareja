import { formatearMonedaOrg } from './tesoreria';

export const dinero = (monto, moneda = 'PYG') => formatearMonedaOrg(monto, moneda);
export const fecha = valor => new Date(`${valor}T12:00:00`).toLocaleDateString('es-PY', { day: '2-digit', month: 'short' });
