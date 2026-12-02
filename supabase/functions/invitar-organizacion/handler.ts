const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-app-version',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Cache-Control': 'no-store',
};
const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status, headers: { ...cors, 'Content-Type': 'application/json' },
});
const escapar = (s: string) => s.replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]!);

type Config = { base: string; anon: string; service: string; app: string; correoDisponible?: boolean };
type Correo = { to: string; subject: string; content: string; html: string };

// Las dependencias permiten probar autorización y fallos de envío sin cuentas ni correos reales.
export function crearHandler(config: Config, enviar: (correo: Correo) => Promise<void>, red: typeof fetch = fetch) {
  return async (req: Request) => {
    if (req.method === 'OPTIONS') return new Response(null, { headers: cors });
    if (req.method !== 'POST') return json({ error: 'Método no permitido' }, 405);
    const authorization = req.headers.get('authorization');
    if (!authorization?.startsWith('Bearer ')) return json({ error: 'Iniciá sesión para invitar.' }, 401);
    if (config.correoDisponible === false) return json({ error: 'El envío por correo todavía no está disponible. Generá la invitación sin completar el correo y compartí el enlace.' }, 503);
    let entrada;
    try { entrada = await req.json(); } catch { return json({ error: 'Solicitud inválida.' }, 400); }
    const { espacioId, rol, correo } = entrada || {};
    if (typeof espacioId !== 'string' || !/^[\da-f]{8}(-[\da-f]{4}){3}-[\da-f]{12}$/i.test(espacioId)
      || !['miembro', 'lectura'].includes(rol) || typeof correo !== 'string'
      || correo.length > 254 || !/^[^\s@<>,;]+@[^\s@<>,;]+\.[^\s@<>,;]+$/.test(correo)) {
      return json({ error: 'Revisá el correo y el permiso de la invitación.' }, 400);
    }
    try {
      const app = new URL(config.app);
      if (app.protocol !== 'https:' && app.hostname !== 'localhost' && app.hostname !== '127.0.0.1') throw new Error('APP_URL');
      const headers = { apikey: config.anon, authorization, 'Content-Type': 'application/json', 'x-app-version': '2' };
      // La sesión del solicitante, nunca service_role, determina permiso y organización activa.
      const creada = await red(`${config.base}/rest/v1/rpc/crear_invitacion_org`, {
        method: 'POST', headers,
        body: JSON.stringify({ p_espacio_id_esperado: espacioId, p_rol: rol, p_max_usos: 1 }),
      });
      if (!creada.ok) return json({ error: 'No se pudo invitar. Revisá tus permisos y la organización activa.' }, creada.status === 401 ? 401 : 403);
      const [invitacion] = await creada.json();
      const enlace = new URL('/invitacion', app);
      enlace.hash = new URLSearchParams({ token: invitacion.token }).toString();
      try {
        // Generar no envía correo: usamos el mismo transporte SMTP de los avisos.
        const alta = await red(`${config.base}/auth/v1/admin/generate_link`, {
          method: 'POST',
          headers: { apikey: config.service, authorization: `Bearer ${config.service}`, 'Content-Type': 'application/json' },
          body: JSON.stringify({ type: 'invite', email: correo }),
        });
        const auth = await alta.json();
        if (alta.ok && auth.hashed_token) {
          enlace.pathname = '/activar-invitacion';
          enlace.hash = new URLSearchParams({ token: invitacion.token, verificacion: auth.hashed_token }).toString();
        } else if (auth.code !== 'email_exists' && auth.error_code !== 'email_exists') {
          throw new Error('No se pudo generar el acceso');
        }
        const url = enlace.toString();
        const content = `Te invitaron a una organización en ÑandeFinanza.\nAbrí el enlace para ingresar o elegir tu contraseña, completar tu perfil y entrar directamente a la organización que te invitó:\n${url}\nPermiso: ${rol === 'lectura' ? 'Solo ver' : 'Cargar y ver'}. La invitación permite un solo uso.\nSi no esperabas esta invitación, ignorá este correo.`;
        await enviar({ to: correo, subject: 'Te invitaron a una organización · ÑandeFinanza', content,
          html: `<p>Te invitaron a una organización en <strong>ÑandeFinanza</strong>.</p><p>Ingresá o elegí tu contraseña, completá tu perfil y entrá directamente a la organización que te invitó.</p><p><a href="${escapar(url)}">Ver invitación</a></p><p>Permiso: ${rol === 'lectura' ? 'Solo ver' : 'Cargar y ver'}. La invitación permite un solo uso.</p><p>Si no esperabas esta invitación, ignorá este correo.</p>` });
        return json({ ...invitacion, enviado: true });
      } catch {
        // El código creado sigue siendo válido; no fingir un envío ni perderlo al reintentar.
        return json({ ...invitacion, enviado: false });
      }
    } catch {
      return json({ error: 'No se pudo preparar la invitación. Intentá de nuevo.' }, 500);
    }
  };
}
