// Exclusivo del modo de QA «foco». No hay transporte HTTP, storage ni credenciales reales.
import { semillasCatalogos } from 'virtual:qa-catalogos';
const ok = data => ({ data, error: null });
const oyentes = new Set();
const q = window.qa = {
  usuario: 'u1', usuarios: ['u1', 'u2'], espacio: 'org1', permiso: true, rol: 'admin', demora: 0, fallo: null,
  llamadas: [], subidas: [], rechazarReposicion: false, estado: 'Pendiente',
  sesion: () => q.usuario ? { user: { id: q.usuario }, access_token: 'sintetico' } : null,
  emitir(evento, usuario = q.usuario) {
    q.usuario = usuario;
    oyentes.forEach(fn => fn(evento, q.sesion()));
  },
};
const parametros = new URLSearchParams(location.search);
q.rol = parametros.get('rol') || 'admin';
q.permiso = parametros.get('permiso') !== 'no';
q.errores = [];
window.addEventListener('error', e => q.errores.push(e.message));
const equipo = () => [
  { id: 'm1', usuario_id: q.usuarios[0], nombre: 'Fernando', activo: true, rol_plantilla: q.rol },
  { id: 'm2', usuario_id: q.usuarios[1], nombre: 'Edison', activo: true, rol_plantilla: 'miembro' },
];
const cajas = () => [
  { id: 'c1', nombre: 'Caja Fernando', es_principal: true, responsable_usuario_id: 'u1', responsable_id: 'm1', activa: true, moneda: 'PYG', saldo: 2000000 },
  { id: 'c2', nombre: 'Caja Edison', es_principal: false, responsable_usuario_id: 'u2', responsable_id: 'm2', activa: true, moneda: 'PYG', saldo: 500000 },
];
function tabla(nombre) {
  if (nombre === 'espacios') return [{ id: q.espacio, tipo: 'organizacion', nombre: 'Organización QA' }];
  if (nombre === 'perfiles') return equipo().map(m => ({ id: m.usuario_id, nombre: m.nombre, rol: 'miembro' }));
  if (nombre === 'espacio_miembros') return q.sinMembresia ? [] : equipo().map(m => ({ ...m, espacio_id: q.espacio }));
  if (nombre === 'org_saldos_cuentas') return cajas();
  if (nombre === 'org_deudas') return [{ id: 'd1', titulo: 'Servidor contabo', monto: 111062, moneda: 'PYG', tipo: 'fijo', activa: true, debito_automatico: true, debito_movimiento_id: 'op1', caja_debito_id: 'c2', estado_reposicion: q.estado, fecha_vencimiento: '2026-12-03', medio_pago: 'transferencia' }];
  if (nombre === 'org_movimientos_caja') return [{ id: 'op1', tipo: 'pago', cuenta_id: 'c2', importe_firmado: -111062, importe_base_firmado: -111062, fecha_efectiva: '2026-12-03', created_at: '2026-12-03T10:00:00Z', concepto: 'Servidor contabo', moneda: 'PYG' }];
  if (nombre === 'catalogos_sistema') return semillasCatalogos.filter(c => c.activo);
  return [];
}
export function createClient() {
  return {
    auth: {
      onAuthStateChange(fn) { oyentes.add(fn); queueMicrotask(() => fn('INITIAL_SESSION', q.sesion())); return { data: { subscription: { unsubscribe: () => oyentes.delete(fn) } } }; },
      getSession: async () => ({ data: { session: q.sesion() } }),
      getUser: async () => ({ data: { user: q.sesion()?.user }, error: null }),
      signOut: async () => { q.emitir('SIGNED_OUT', null); return ok(null); },
    },
    async rpc(nombre, args) {
      q.llamadas.push({ nombre, args });
      const espacio = q.espacio, usuario = q.usuario, fallo = q.fallo;
      if (nombre === 'listar_mis_espacios' && q.demora) await new Promise(r => setTimeout(r, q.demora));
      if (nombre === 'listar_mis_espacios' && fallo) return { error: fallo };
      if (nombre === 'listar_mis_espacios') return ok(usuario ? [{ id: espacio, tipo: 'organizacion', nombre: 'Organización QA' }] : []);
      if (nombre === 'mi_espacio_id') return ok(espacio);
      if (nombre === 'seleccionar_espacio') { q.espacio = args.p_espacio_id; return ok(null); }
      if (nombre === 'listar_equipo_org') return ok(equipo());
      if (nombre === 'obtener_foto_espacio_org') return ok(null);
      if (nombre === 'tiene_permiso') return ok(q.permiso);
      if (nombre === 'reponer_deuda_org') {
        if (!q.permiso || q.rechazarReposicion) return { error: { code: '42501', message: 'Solo quien administra la Caja Principal puede reponer' } };
        q.estado = 'Enviado';
        return ok('reposicion-qa');
      }
      return ok([]);
    },
    from(nombre) {
      const filtros = [];
      let unico = false;
      let paginaSiguiente = false;
      const query = {
        headers: new Headers(),
        select() { return query; }, eq(k, v) { filtros.push([k, v]); return query; },
        is() { return query; }, order() { return query; }, limit() { return query; }, or() { paginaSiguiente = nombre === 'org_movimientos_caja'; return query; },
        maybeSingle() { unico = true; return query; },
        then(resolve, reject) {
          const filas = (paginaSiguiente ? [] : tabla(nombre)).filter(f => filtros.every(([k, v]) => !(k in f) || f[k] === v));
          return Promise.resolve(ok(unico ? filas[0] || null : filas)).then(resolve, reject);
        },
      };
      return query;
    },
    storage: { from: bucket => ({ upload: async (ruta, archivo) => { q.subidas.push({ bucket, ruta, nombre: archivo.name }); return ok({ path: ruta }); } }) },
  };
}
