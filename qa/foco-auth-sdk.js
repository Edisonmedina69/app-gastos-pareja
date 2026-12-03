// Solo QA: Auth usa SDK/proveedor reales locales; finanzas permanecen sintéticas.
// eslint-disable-next-line no-restricted-imports
import { createClient as crearReal } from '@supabase/supabase-js';
import { createClient as crearFixture } from './foco-sdk';

export function createClient(_url, key, options) {
  const real = crearReal(location.origin, key, options);
  const fixture = crearFixture();
  const q = window.qa;
  q.auth = real.auth;
  q.eventosAuth = [];
  q.emitir = () => { throw new Error('Este modo requiere eventos del proveedor Auth real'); };
  real.auth.onAuthStateChange((evento, session) => {
    q.usuario = session?.user.id || null;
    if (q.usuario && !q.usuarios.includes(q.usuario)) {
      q.usuarios[q.usuarios[0] === 'u1' ? 0 : 1] = q.usuario;
    }
    q.eventosAuth.push(evento);
  });
  return { ...fixture, auth: real.auth };
}
