// Envía por correo los avisos nuevos de cada organización a sus integrantes.
// La llama pg_cron cada 5 minutos (public.disparar_avisos_correo) con la clave guardada en Vault.
// Secretos de la función: SMTP_HOST, SMTP_PORT (465), SMTP_USER, SMTP_PASSWORD, SMTP_FROM (opcional), APP_URL.
import { SMTPClient } from 'https://deno.land/x/denomailer@1.6.0/mod.ts';
import { agrupar, asunto, html, textoPlano, type Aviso } from './correo.ts';

const json = (data: unknown, status = 200) => new Response(JSON.stringify(data), {
  status, headers: { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' },
});

Deno.serve(async req => {
  if (req.method !== 'POST') return json({ error: 'Método no permitido' }, 405);
  const base = Deno.env.get('SUPABASE_URL')!;
  const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
  const rpc = async (name: string, args: unknown = {}) => {
    const res = await fetch(`${base}/rest/v1/rpc/${name}`, {
      method: 'POST',
      headers: { apikey: service, authorization: `Bearer ${service}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(args),
    });
    const texto = await res.text();
    if (!res.ok) throw new Error(`${name}: ${res.status} ${texto.slice(0, 200)}`);
    return texto ? JSON.parse(texto) : null;
  };
  try {
    // Solo la tarea programada conoce la clave (vive en Vault, no en el código).
    if (await rpc('avisos_correo_clave_valida', { p_clave: req.headers.get('x-avisos-clave') || '' }) !== true) {
      return json({ error: 'No autorizado' }, 401);
    }
    const generados = await rpc('generar_avisos_todas_org');
    const pendientes: Aviso[] = await rpc('avisos_correo_pendientes', { p_limite: 300 }) || [];
    if (!pendientes.length) return json({ generados, correos: 0, avisos: 0, errores: 0 });

    const host = Deno.env.get('SMTP_HOST');
    const usuario = Deno.env.get('SMTP_USER');
    if (!host || !usuario) return json({ error: 'Faltan los secretos SMTP_HOST y SMTP_USER' }, 500);
    const puerto = Number(Deno.env.get('SMTP_PORT') || 465);
    const clave = Deno.env.get('SMTP_PASSWORD');
    // 465 = TLS directo (Gmail). Sin TLS solo para el buzón de pruebas local.
    const cliente = new SMTPClient({
      connection: { hostname: host, port: puerto, tls: puerto === 465, auth: clave ? { username: usuario, password: clave } : undefined },
      debug: { allowUnsecure: puerto !== 465, noStartTLS: puerto !== 465, log: false },
    });
    const remitente = Deno.env.get('SMTP_FROM') || `ÑandeFinanza <${usuario}>`;
    const url = Deno.env.get('APP_URL') || 'https://app-gastos-cyan-six.vercel.app';

    let correos = 0, avisos = 0, errores = 0;
    for (const grupo of agrupar(pendientes)) {
      let error: string | null = null;
      try {
        await cliente.send({ from: remitente, to: grupo.email, subject: asunto(grupo), content: textoPlano(grupo, url), html: html(grupo, url) });
        correos += 1;
      } catch (e) {
        error = String((e as Error)?.message || e).slice(0, 300);
        errores += 1;
      }
      for (const a of grupo.avisos) {
        await rpc('registrar_aviso_correo', { p_aviso: a.aviso_id, p_usuario: a.usuario_id, p_error: error });
        if (!error) avisos += 1;
      }
    }
    try { await cliente.close(); } catch { /* la conexión ya pudo haberse cerrado */ }
    return json({ generados, correos, avisos, errores });
  } catch (e) {
    return json({ error: String((e as Error)?.message || e).slice(0, 300) }, 500);
  }
});
