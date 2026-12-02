// Armado del correo de avisos: puro (sin red) para poder probarlo.

export type Aviso = {
  aviso_id: string; espacio_id: string; espacio_nombre: string; usuario_id: string;
  email: string; nombre: string; tipo: string; titulo: string; mensaje: string; creado: string;
};
export type Grupo = { clave: string; email: string; nombre: string; espacio: string; avisos: Aviso[] };

/** Un correo por integrante y organización: nunca se mezclan avisos de organizaciones distintas. */
export function agrupar(avisos: Aviso[]): Grupo[] {
  const grupos = new Map<string, Grupo>();
  for (const a of avisos) {
    const clave = `${a.usuario_id}:${a.espacio_id}`;
    if (!grupos.has(clave)) grupos.set(clave, { clave, email: a.email, nombre: a.nombre, espacio: a.espacio_nombre, avisos: [] });
    grupos.get(clave)!.avisos.push(a);
  }
  return [...grupos.values()];
}

export const escapar = (texto: string) => String(texto ?? '')
  .replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;').replaceAll("'", '&#39;');

// Orden: primero lo vencido, después lo que vence, después lo informativo.
const PRIORIDAD: Record<string, number> = { alerta: 0, info: 1, exito: 2 };
const ICONO: Record<string, string> = { alerta: '⚠️', info: '📅', exito: '✅' };
const COLOR: Record<string, string> = { alerta: '#b42318', info: '#16653f', exito: '#16653f' };

export function asunto(g: Grupo): string {
  const nombre = g.espacio.length > 60 ? `${g.espacio.slice(0, 57)}…` : g.espacio;
  if (g.avisos.length === 1) return `${g.avisos[0].titulo} · ${nombre}`;
  const vencidos = g.avisos.filter(a => a.tipo === 'alerta').length;
  return vencidos ? `${g.avisos.length} avisos (${vencidos} importantes) · ${nombre}` : `${g.avisos.length} avisos · ${nombre}`;
}

export function textoPlano(g: Grupo, url: string): string {
  const lineas = ordenar(g.avisos).map(a => `- ${a.titulo}: ${a.mensaje}`);
  return [`Hola, ${g.nombre}:`, '', `Novedades de ${g.espacio} en ÑandeFinanza:`, '', ...lineas, '', `Abrir ÑandeFinanza: ${url}`, '',
    `Recibís este correo porque sos integrante de ${g.espacio}.`].join('\n');
}

const ordenar = (avisos: Aviso[]) => [...avisos].sort((a, b) => (PRIORIDAD[a.tipo] ?? 9) - (PRIORIDAD[b.tipo] ?? 9) || a.creado.localeCompare(b.creado));

export function html(g: Grupo, url: string): string {
  const filas = ordenar(g.avisos).map(a => `
    <tr><td style="padding:14px 16px;border-bottom:1px solid #eef2ef;">
      <div style="font-size:13px;font-weight:700;color:${COLOR[a.tipo] ?? '#16653f'};margin-bottom:4px;">${ICONO[a.tipo] ?? '•'} ${escapar(a.titulo)}</div>
      <div style="font-size:15px;line-height:1.55;color:#1d2a23;">${escapar(a.mensaje)}</div>
    </td></tr>`).join('');
  const espacio = escapar(g.espacio);
  return `<!doctype html><html lang="es"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><meta name="color-scheme" content="light"></head>
<body style="margin:0;padding:0;background:#f3f5f2;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif;color:#1d2a23;">
<div style="display:none;max-height:0;overflow:hidden;opacity:0;">${escapar(ordenar(g.avisos).map(a => a.titulo).join(' · '))}</div>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#f3f5f2;padding:32px 12px;"><tr><td align="center">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:520px;">
  <tr><td style="padding:0 4px 20px;"><table role="presentation" cellpadding="0" cellspacing="0"><tr>
    <td style="width:44px;height:44px;border-radius:12px;background:#16653f;color:#ffffff;font-family:Georgia,'Times New Roman',serif;font-size:26px;line-height:44px;text-align:center;">Ñ</td>
    <td style="padding-left:12px;"><div style="font-family:Georgia,'Times New Roman',serif;font-size:20px;color:#16653f;line-height:1.2;">ÑandeFinanza</div>
      <div style="font-size:12px;color:#5f6f66;">${espacio}</div></td></tr></table></td></tr>
  <tr><td style="background:#ffffff;border:1px solid #e1e7e2;border-radius:16px;overflow:hidden;">
    <table role="presentation" width="100%" cellpadding="0" cellspacing="0"><tr>
      <td style="height:4px;background:#d52b1e;font-size:0;line-height:0;">&nbsp;</td><td style="height:4px;background:#ffffff;font-size:0;line-height:0;">&nbsp;</td><td style="height:4px;background:#0038a8;font-size:0;line-height:0;">&nbsp;</td></tr></table>
    <table role="presentation" width="100%" cellpadding="0" cellspacing="0">
      <tr><td style="padding:28px 28px 8px;"><h1 style="margin:0 0 8px;font-size:20px;line-height:1.3;color:#14231b;">Hola, ${escapar(g.nombre)}</h1>
        <p style="margin:0 0 8px;font-size:15px;line-height:1.6;color:#3d4c44;">${g.avisos.length === 1 ? 'Tenés un aviso' : `Tenés ${g.avisos.length} avisos`} de <strong style="color:#14231b;">${espacio}</strong>:</p></td></tr>
      <tr><td style="padding:0 12px;"><table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#fafbfa;border:1px solid #eef2ef;border-radius:12px;">${filas}</table></td></tr>
      <tr><td align="center" style="padding:24px 28px 28px;"><table role="presentation" cellpadding="0" cellspacing="0"><tr><td style="border-radius:12px;background:#16653f;">
        <a href="${escapar(url)}" style="display:inline-block;padding:14px 26px;font-size:15px;font-weight:700;color:#ffffff;text-decoration:none;border-radius:12px;">Abrir ÑandeFinanza</a></td></tr></table></td></tr>
    </table></td></tr>
  <tr><td align="center" style="padding:20px 8px 0;font-size:12px;line-height:1.6;color:#7a8a81;">
    Recibís este correo porque sos integrante de ${espacio}.<br>ÑandeFinanza · Sistema 100% paraguayo 🇵🇾 · Correo automático, no hace falta responderlo.</td></tr>
</table></td></tr></table></body></html>`;
}
