import test from 'node:test';
import assert from 'node:assert/strict';
import { agrupar, asunto, escapar, html, textoPlano } from '../functions/avisos-correo/correo.ts';

const aviso = (extra = {}) => ({
  aviso_id: 'a1', espacio_id: 'e1', espacio_nombre: 'Familia Medina', usuario_id: 'u1', email: 'edison@example.invalid',
  nombre: 'Edison', tipo: 'info', titulo: 'Cobro mañana', mensaje: 'Cliente Alfa · Soporte vence mañana', creado: '2026-12-02T10:00:00Z', ...extra,
});

test('agrupar: un correo por integrante y organización, sin mezclar organizaciones', () => {
  const grupos = agrupar([
    aviso(),
    aviso({ aviso_id: 'a2', titulo: 'Cuota vencida', tipo: 'alerta' }),
    aviso({ aviso_id: 'a3', espacio_id: 'e2', espacio_nombre: 'CaninDevs' }),
    aviso({ aviso_id: 'a1', usuario_id: 'u2', email: 'bianca@example.invalid', nombre: 'Bianca' }),
  ]);
  assert.equal(grupos.length, 3);
  const edisonFamilia = grupos.find(g => g.clave === 'u1:e1');
  assert.deepEqual(edisonFamilia.avisos.map(a => a.aviso_id), ['a1', 'a2']);
  assert.equal(grupos.find(g => g.clave === 'u1:e2').espacio, 'CaninDevs');
  assert.equal(grupos.find(g => g.clave === 'u2:e1').email, 'bianca@example.invalid');
});

test('asunto: un aviso usa su título; varios indican cuántos son importantes', () => {
  assert.equal(asunto(agrupar([aviso()])[0]), 'Cobro mañana · Familia Medina');
  assert.equal(asunto(agrupar([aviso(), aviso({ aviso_id: 'a2', tipo: 'alerta' })])[0]), '2 avisos (1 importantes) · Familia Medina');
  assert.equal(asunto(agrupar([aviso(), aviso({ aviso_id: 'a2' })])[0]), '2 avisos · Familia Medina');
});

test('html: escapa nombres cargados por usuarios y ordena lo vencido primero', () => {
  const g = agrupar([aviso(), aviso({ aviso_id: 'a2', tipo: 'alerta', titulo: 'Cobro vencido', mensaje: '<script>alert(1)</script> no pagó' })])[0];
  const cuerpo = html(g, 'https://app.example');
  assert.ok(!cuerpo.includes('<script>alert(1)</script>'));
  assert.ok(cuerpo.includes('&lt;script&gt;'));
  assert.ok(cuerpo.indexOf('Cobro vencido') < cuerpo.indexOf('Cobro mañana'));
  assert.ok(cuerpo.includes('href="https://app.example"'));
  assert.ok(cuerpo.includes('sos integrante de Familia Medina'));
});

test('texto plano y escapar', () => {
  assert.match(textoPlano(agrupar([aviso()])[0], 'https://app.example'), /Cobro mañana: Cliente Alfa/);
  assert.equal(escapar(`a&b"c'<d>`), 'a&amp;b&quot;c&#39;&lt;d&gt;');
});
