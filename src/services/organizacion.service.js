import { supabase } from './supabaseClient';

// Lecturas de la organización activa (RLS: finanzas.ver y cuentas.ver según la vista).
export const listarCajasOrg = espacioId => supabase.from('org_saldos_cuentas').select('*').eq('espacio_id', espacioId).eq('activa', true).order('created_at', { ascending: true });
export const listarMovimientosCajaOrg = (espacioId, limite = 500) => supabase.from('org_movimientos_caja').select('*').eq('espacio_id', espacioId).order('fecha_efectiva', { ascending: false }).order('created_at', { ascending: false }).limit(limite);
export const listarEquipoOrg = espacioId => supabase.rpc('listar_equipo_org', { p_espacio_id: espacioId });
export const obtenerFotoEspacioOrg = espacioId => supabase.rpc('obtener_foto_espacio_org', { p_espacio_id: espacioId });
export const listarCuentasPorCobrarOrg = espacioId => supabase.from('cuentas_por_cobrar').select('*').eq('espacio_id', espacioId).order('fecha_vencimiento', { ascending: true });
export const listarDeudasOrg = espacioId => supabase.from('org_deudas').select('*').eq('espacio_id', espacioId).order('fecha_vencimiento', { ascending: true });
export const listarEventosOrg = espacioId => supabase.from('org_eventos').select('*').eq('espacio_id', espacioId).is('eliminado_at', null).order('fecha', { ascending: false });
export const listarParticipantesEventosOrg = espacioId => supabase.from('org_evento_participantes').select('evento_id,usuario_id').eq('espacio_id', espacioId);
export const listarGastosEventosOrg = espacioId => supabase.from('org_evento_gastos').select('*').eq('espacio_id', espacioId).order('created_at', { ascending: true });

// #41 Perfil, foto de organización y cajas.
export const actualizarPerfilOrg = (espacioId, { nombre, apodo = null, fotoUrl = null, fotoEspacioUrl = null, cambiarFotoEspacio = false }) =>
  supabase.rpc('actualizar_perfil_org', { p_espacio_id_esperado: espacioId, p_nombre: nombre, p_apodo: apodo || null, p_foto_url: fotoUrl || null, p_foto_espacio_url: fotoEspacioUrl || null, p_cambiar_foto_espacio: cambiarFotoEspacio });
export const crearCajaOrg = (espacioId, { nombre, moneda = 'PYG', responsableMiembroId = null, esPrincipal = false, tasaBase = null }) =>
  supabase.rpc('crear_caja_org', { p_espacio_id_esperado: espacioId, p_nombre: nombre, p_moneda: moneda, p_responsable_miembro_id: responsableMiembroId || null, p_es_principal: esPrincipal, p_tasa_base: tasaBase });
export const configurarCajaOrg = (espacioId, cuentaId, { esPrincipal = null, responsableMiembroId = null, quitarResponsable = false, tasaBase = null }) =>
  supabase.rpc('configurar_caja_org', { p_espacio_id_esperado: espacioId, p_cuenta_id: cuentaId, p_es_principal: esPrincipal, p_responsable_miembro_id: responsableMiembroId, p_quitar_responsable: quitarResponsable, p_tasa_base: tasaBase });
export const registrarMovimientoCajaOrg = (espacioId, { idempotencia, tipo, cuentaId, importe, concepto, medio = 'transferencia', comprobante = null, tasaBase = null, fecha = null, pedirReposicion = false }) =>
  supabase.rpc('registrar_movimiento_caja_org', { p_espacio_id_esperado: espacioId, p_idempotencia: idempotencia, p_tipo: tipo, p_cuenta_id: cuentaId, p_importe: importe, p_concepto: concepto, p_medio_codigo: medio, p_comprobante_nro: comprobante || null, p_tasa_base: tasaBase, p_fecha_efectiva: fecha, p_pedir_reposicion: pedirReposicion });

// #42 Cuentas por cobrar.
export const guardarCuentaPorCobrarOrg = (espacioId, { id = null, cliente, concepto, monto, vencimiento, frecuencia = 'unica', moneda = 'PYG' }) =>
  supabase.rpc('guardar_cuenta_por_cobrar_org', { p_espacio_id_esperado: espacioId, p_id: id, p_cliente_nombre: cliente, p_concepto: concepto, p_monto: monto, p_fecha_vencimiento: vencimiento, p_frecuencia: frecuencia, p_moneda: moneda });
export const eliminarCuentaPorCobrarOrg = (espacioId, id) => supabase.rpc('eliminar_cuenta_por_cobrar_org', { p_espacio_id_esperado: espacioId, p_id: id });
export const cobrarCuentaPorCobrarOrg = (espacioId, { idempotencia, id, cuentaId = null, medio = 'transferencia', comprobante = null, tasaBase = null }) =>
  supabase.rpc('cobrar_cuenta_por_cobrar_org', { p_espacio_id_esperado: espacioId, p_idempotencia: idempotencia, p_id: id, p_cuenta_id: cuentaId, p_medio_codigo: medio, p_comprobante_nro: comprobante || null, p_tasa_base: tasaBase });

// #43 Deudas con débito automático y reposición.
export const guardarDeudaOrg = (espacioId, { id = null, titulo, monto, vencimiento, debitoAutomatico = false, cajaDebitoId = null, frecuencia = 'mensual', moneda = 'PYG' }) =>
  supabase.rpc('guardar_deuda_org', { p_espacio_id_esperado: espacioId, p_id: id, p_titulo: titulo, p_monto: monto, p_fecha_vencimiento: vencimiento, p_debito_automatico: debitoAutomatico, p_caja_debito_id: cajaDebitoId, p_frecuencia: frecuencia, p_moneda: moneda });
export const debitarDeudaOrg = (espacioId, { idempotencia, id, tasaBase = null }) => supabase.rpc('debitar_deuda_org', { p_espacio_id_esperado: espacioId, p_idempotencia: idempotencia, p_id: id, p_tasa_base: tasaBase });
export const pagarDeudaOrg = (espacioId, { idempotencia, id, cuentaId = null, medio = 'transferencia', comprobante = null, tasaBase = null }) =>
  supabase.rpc('pagar_deuda_org', { p_espacio_id_esperado: espacioId, p_idempotencia: idempotencia, p_id: id, p_cuenta_id: cuentaId, p_medio_codigo: medio, p_comprobante_nro: comprobante || null, p_tasa_base: tasaBase });
export const archivarDeudaOrg = (espacioId, id) => supabase.rpc('archivar_deuda_org', { p_espacio_id_esperado: espacioId, p_id: id });
export const reponerDeudaOrg = (espacioId, { idempotencia, id, medio = 'transferencia', comprobante = null }) =>
  supabase.rpc('reponer_deuda_org', { p_espacio_id_esperado: espacioId, p_idempotencia: idempotencia, p_id: id, p_medio_codigo: medio, p_comprobante_nro: comprobante || null });
export const confirmarRecepcionDeudaOrg = (espacioId, { idempotencia, id }) => supabase.rpc('confirmar_recepcion_deuda_org', { p_espacio_id_esperado: espacioId, p_idempotencia: idempotencia, p_id: id });

// #44 Eventos.
export const crearEventoOrg = (espacioId, { nombre, tipo, fecha, participantes }) =>
  supabase.rpc('crear_evento_org', { p_espacio_id_esperado: espacioId, p_nombre: nombre, p_tipo_codigo: tipo, p_fecha: fecha, p_participantes: participantes });
export const registrarGastoEventoOrg = (espacioId, { eventoId, concepto, monto, moneda = 'PYG', tasa = 1, cajaId = null, medio = 'transferencia', comprobante = null, comprobanteUrl = null }) =>
  supabase.rpc('registrar_gasto_evento_org', { p_espacio_id_esperado: espacioId, p_evento_id: eventoId, p_concepto: concepto, p_monto: monto, p_moneda: moneda, p_tasa: tasa, p_caja_id: cajaId, p_medio_codigo: medio, p_comprobante_nro: comprobante || null, p_comprobante_url: comprobanteUrl });
export const editarGastoEventoOrg = (espacioId, { id, concepto = null, monto = null, eliminar = false }) =>
  supabase.rpc('editar_gasto_evento_org', { p_espacio_id_esperado: espacioId, p_gasto_id: id, p_concepto: concepto, p_monto: monto, p_eliminar: eliminar });
export const aprobarGastosEventoOrg = (espacioId, eventoId, ids) => supabase.rpc('aprobar_gastos_evento_org', { p_espacio_id_esperado: espacioId, p_evento_id: eventoId, p_gasto_ids: ids });
export const transferirGastosEventoOrg = (espacioId, { idempotencia, eventoId, ids }) =>
  supabase.rpc('transferir_gastos_evento_org', { p_espacio_id_esperado: espacioId, p_idempotencia: idempotencia, p_evento_id: eventoId, p_gasto_ids: ids });
export const eliminarEventoOrg = (espacioId, { idempotencia, eventoId, motivo = null }) =>
  supabase.rpc('eliminar_evento_org', { p_espacio_id_esperado: espacioId, p_idempotencia: idempotencia, p_evento_id: eventoId, p_motivo: motivo });

// #45 Ajuste o anulación con motivo obligatorio (nuevoImporte null = anular).
export const ajustarMovimientoCajaOrg = (espacioId, { idempotencia, operacionId, motivo, nuevoImporte = null }) =>
  supabase.rpc('ajustar_movimiento_caja_org', { p_espacio_id_esperado: espacioId, p_idempotencia: idempotencia, p_operacion_id: operacionId, p_motivo: motivo, p_nuevo_importe: nuevoImporte });
