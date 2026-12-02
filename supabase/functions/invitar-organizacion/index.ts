import { SMTPClient } from 'https://deno.land/x/denomailer@1.6.0/mod.ts';
import { crearHandler } from './handler.ts';

Deno.serve(async req => {
  const config = {
    base: Deno.env.get('SUPABASE_URL')!, anon: Deno.env.get('SUPABASE_ANON_KEY')!,
    service: Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, app: Deno.env.get('APP_URL') || '',
    correoDisponible: Boolean(Deno.env.get('SMTP_HOST') && Deno.env.get('SMTP_USER') && Deno.env.get('SMTP_PASSWORD') && Deno.env.get('APP_URL')),
  };
  return crearHandler(config, async correo => {
    const host = Deno.env.get('SMTP_HOST');
    const usuario = Deno.env.get('SMTP_USER');
    if (!host || !usuario) throw new Error('SMTP sin configurar');
    const port = Number(Deno.env.get('SMTP_PORT') || 465);
    const password = Deno.env.get('SMTP_PASSWORD');
    const cliente = new SMTPClient({
      connection: { hostname: host, port, tls: port === 465, auth: password ? { username: usuario, password } : undefined },
      debug: { allowUnsecure: port !== 465, noStartTLS: port !== 465, log: false },
    });
    try { await cliente.send({ ...correo, from: Deno.env.get('SMTP_FROM') || `ÑandeFinanza <${usuario}>` }); }
    finally { try { await cliente.close(); } catch { /* ya cerrada */ } }
  })(req);
});
