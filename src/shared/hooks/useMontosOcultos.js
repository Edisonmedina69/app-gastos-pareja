import { useSyncExternalStore } from 'react';

let montosOcultos = true;
const oyentes = new Set();

export function useMontosOcultos() {
  return useSyncExternalStore(
    cb => {
      oyentes.add(cb);
      return () => oyentes.delete(cb);
    },
    () => montosOcultos,
    () => true
  );
}

export function alternarMontosOcultos(forzar) {
  montosOcultos = typeof forzar === 'boolean' ? forzar : !montosOcultos;
  for (const cb of oyentes) cb();
}
