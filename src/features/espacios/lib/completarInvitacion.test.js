import test from 'node:test';
import assert from 'node:assert/strict';
import { completarInvitacion } from './completarInvitacion.js';

const entrada = { token: 'invitacion', perfil: { nombre: ' Ana ', apodo: ' Ani ', foto: 'foto' } };
function escenario(cambios = {}) {
  const llamadas = [];
  const acciones = {
    vigente: () => true,
    aceptar: async token => { llamadas.push(['aceptar', token]); return { data: { espacio_id: 'organizacion-invitante' } }; },
    alAceptar: id => llamadas.push(['aceptada', id]),
    seleccionar: async id => { llamadas.push(['seleccionar', id]); return true; },
    guardarPerfil: async (id, perfil) => { llamadas.push(['perfil', id, perfil]); return {}; },
    refrescar: async () => { llamadas.push(['refrescar']); return true; },
    ...cambios,
  };
  return { llamadas, acciones };
}

test('la organización proviene del token y el perfil se guarda antes de terminar el acceso', async () => {
  const { llamadas, acciones } = escenario();
  assert.equal(await completarInvitacion(entrada, acciones), 'organizacion-invitante');
  assert.deepEqual(llamadas, [
    ['aceptar', 'invitacion'], ['aceptada', 'organizacion-invitante'], ['seleccionar', 'organizacion-invitante'],
    ['perfil', 'organizacion-invitante', { nombre: 'Ana', apodo: 'Ani', fotoUrl: 'foto' }], ['refrescar'],
  ]);
});

test('nombre y apodo se validan antes de consumir la invitación', async () => {
  for (const perfil of [{ nombre: ' ', apodo: 'Ani' }, { nombre: 'Ana', apodo: '' }, { nombre: 'x'.repeat(81), apodo: 'Ani' }, { nombre: 'Ana', apodo: 'x'.repeat(41) }]) {
    const { llamadas, acciones } = escenario();
    await assert.rejects(completarInvitacion({ ...entrada, perfil }, acciones));
    assert.deepEqual(llamadas, []);
  }
});

test('una invitación revocada, vencida o sin cupo no selecciona otro espacio', async () => {
  const { llamadas, acciones } = escenario({ aceptar: async () => ({ data: { error: 'La invitación venció' } }) });
  await assert.rejects(completarInvitacion(entrada, acciones), /venció/);
  assert.deepEqual(llamadas, []);
});

test('si falla la selección no guarda el perfil ni permite continuar', async () => {
  const { llamadas, acciones } = escenario({ seleccionar: async () => false });
  await assert.rejects(completarInvitacion(entrada, acciones), /No se pudo abrir/);
  assert.equal(llamadas.some(c => c[0] === 'perfil'), false);
});

test('un fallo al guardar perfil se puede reintentar sin consumir otra invitación', async () => {
  let aceptada;
  const primero = escenario({ alAceptar: id => { aceptada = id; }, guardarPerfil: async () => ({ error: new Error('Sin conexión') }) });
  await assert.rejects(completarInvitacion(entrada, primero.acciones), /Sin conexión/);
  const segundo = escenario({ aceptar: async () => assert.fail('No debe volver a aceptar') });
  await completarInvitacion({ ...entrada, espacioAceptado: aceptada }, segundo.acciones);
  assert.equal(segundo.llamadas[0][1], 'organizacion-invitante');
});

test('un cambio de cuenta durante la aceptación impide continuar con la sesión nueva', async () => {
  let vigente = true;
  const { llamadas, acciones } = escenario({ vigente: () => vigente, aceptar: async () => { vigente = false; return { data: { espacio_id: 'otro' } }; } });
  await assert.rejects(completarInvitacion(entrada, acciones), /sesión cambió/);
  assert.deepEqual(llamadas, []);
});

test('si falla la recarga del contexto, no se completa el acceso', async () => {
  const { acciones } = escenario({ refrescar: async () => false });
  await assert.rejects(completarInvitacion(entrada, acciones), /No se pudo cargar/);
});
