import { flushSync } from 'react-dom';

let transicion;
let capturando = false;
/** Un único commit por captura; degradación inmediata y segura sin soporte o con movimiento reducido. */
export function transicionar(actualizar,{inmediato=false}={}) {
  if (inmediato || capturando || typeof document === 'undefined' || !document.startViewTransition || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return actualizar();
  transicion?.skipTransition();
  transicion = document.startViewTransition(() => {
    capturando = true;
    try { flushSync(actualizar); } finally { capturando = false; }
  });
  transicion.finished.catch(() => {});
}
