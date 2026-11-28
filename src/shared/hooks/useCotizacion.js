import { useEffect, useState } from 'react';
import { obtenerCotizacion } from '../../services/cotizaciones.service';
export function useCotizacion(moneda) {
  const [estado, setEstado] = useState({ moneda: 'PYG', tasa: 1, cargando: false });
  useEffect(() => {
    let vigente = true;
    if (moneda === 'PYG') return;
    obtenerCotizacion(moneda, 'PYG').then(tasa => { if (vigente) setEstado({ moneda, tasa: Number(tasa) > 1 ? Number(tasa) : null, cargando: false }); });
    return () => { vigente = false; };
  }, [moneda]);
  return moneda === 'PYG' ? { tasa: 1, cargando: false } : estado.moneda === moneda ? estado : { tasa: null, cargando: true };
}
