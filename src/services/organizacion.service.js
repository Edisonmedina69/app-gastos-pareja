import { leerHistorialCompleto } from '../features/organizacion/lib/historicos';
import { supabase } from './supabaseClient';

// Lecturas de la organización activa (RLS: finanzas.ver y cuentas.ver según la vista).
export const listarCajasOrg = espacioId => supabase.from('org_saldos_cuentas').select('*').eq('espacio_id', espacioId).eq('activa', true).order('created_at', { ascending: true });
export const listarMovimientosCajaOrg = espacioId => leerHistorialCompleto(cursor => {
  let consulta = supabase.from('org_movimientos_caja').select('*').eq('espacio_id', espacioId)
    .order('created_at', { ascending: false }).order('id', { ascending: false }).limit(500);
  if (cursor) consulta = consulta.or(`created_at.lt.${cursor.created_at},and(created_at.eq.${cursor.created_at},id.lt.${cursor.id})`);
  return consulta;
});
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
export const crearPlanCobroOrg = (espacioId, { cliente, concepto, monto, vencimiento, tipo, cantidad = null, moneda = 'PYG' }) =>
  supabase.rpc('crear_plan_cobro_org', { p_espacio_id_esperado: espacioId, p_cliente_nombre: cliente, p_concepto: concepto, p_monto: monto, p_fecha_vencimiento: vencimiento, p_tipo: tipo, p_cantidad: cantidad, p_moneda: moneda });
export const cancelarPlanCobroOrg = (espacioId, planId) =>
  supabase.rpc('cancelar_plan_cobro_org', { p_espacio_id_esperado: espacioId, p_plan_id: planId });
export const eliminarCuentaPorCobrarOrg = (espacioId, id) => supabase.rpc('eliminar_cuenta_por_cobrar_org', { p_espacio_id_esperado: espacioId, p_id: id });
export const cobrarCuentaPorCobrarOrg = (espacioId, { idempotencia, id, cuentaId = null, medio = 'transferencia', comprobante = null, tasaBase = null, fecha = null }) =>
  supabase.rpc('cobrar_cuenta_por_cobrar_org', { p_espacio_id_esperado: espacioId, p_idempotencia: idempotencia, p_id: id, p_cuenta_id: cuentaId, p_medio_codigo: medio, p_comprobante_nro: comprobante || null, p_tasa_base: tasaBase, p_fecha_efectiva: fecha });
export const cobrarMesesCuentaPorCobrarOrg = (espacioId, { idempotencia, id, cantidadMeses, cuentaId = null, medio = 'transferencia', comprobante = null, tasaBase = null, fecha = null }) =>
  supabase.rpc('cobrar_meses_cuenta_por_cobrar_org', { p_espacio_id_esperado: espacioId, p_idempotencia: idempotencia, p_id: id, p_cuenta_id: cuentaId, p_medio_codigo: medio, p_comprobante_nro: comprobante || null, p_tasa_base: tasaBase, p_cantidad_meses: cantidadMeses, p_fecha_efectiva: fecha });

// #43 Deudas con débito automático y reposición.
export const guardarDeudaOrg = (espacioId, { id = null, titulo, monto, vencimiento, debitoAutomatico = false, cajaDebitoId = null, frecuencia = 'mensual', moneda = 'PYG', comprobanteUrl = null }) =>
  supabase.rpc('guardar_deuda_con_comprobante_org', { p_espacio_id_esperado: espacioId, p_id: id, p_titulo: titulo, p_monto: monto, p_fecha_vencimiento: vencimiento, p_debito_automatico: debitoAutomatico, p_caja_debito_id: cajaDebitoId, p_frecuencia: frecuencia, p_moneda: moneda, p_comprobante_url: comprobanteUrl });
export const debitarDeudaOrg = (espacioId, { idempotencia, id, tasaBase = null, fuenteTasa = null, cotizacionActualizada = null, fecha = null }) => supabase.rpc('debitar_deuda_org', { p_espacio_id_esperado: espacioId, p_idempotencia: idempotencia, p_id: id, p_tasa_base: tasaBase, p_fuente_tasa: fuenteTasa, p_cotizacion_actualizada: cotizacionActualizada, p_fecha_efectiva: fecha });
export const listarDebitosDeudasOrg = espacioId => supabase.from('org_deuda_debitos').select('deuda_id,operacion_id,importe,moneda,tasa_base,fecha_tasa,fuente_tasa,cotizacion_actualizada').eq('espacio_id', espacioId).order('fecha_tasa', { ascending: false });
// Sin medio usa el habitual del gasto fijo; sin importe paga el monto estimado (etapa 1c: monto real de la factura).
export const pagarDeudaOrg = (espacioId, { idempotencia, id, cuentaId = null, medio = null, comprobante = null, tasaBase = null, importe = null, fecha = null }) =>
  supabase.rpc('pagar_deuda_org', { p_espacio_id_esperado: espacioId, p_idempotencia: idempotencia, p_id: id, p_cuenta_id: cuentaId, p_medio_codigo: medio, p_comprobante_nro: comprobante || null, p_tasa_base: tasaBase, p_importe: importe, p_fecha_efectiva: fecha });
export const archivarDeudaOrg = (espacioId, id) => supabase.rpc('archivar_deuda_org', { p_espacio_id_esperado: espacioId, p_id: id });
// La misma autorización efectiva que verifica reponer_deuda_org; nunca inferirla del rol.
export const puedeReponerDeudaOrg = espacioId => supabase.rpc('tiene_permiso', { p_espacio_id: espacioId, p_recurso: 'cuentas', p_accion: 'pagar' });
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

// Etapa 1a: tarjetas de crédito (cada cuota de una tarjeta es un ciclo de facturación).
export const listarCuotasDeudasOrg = espacioId => supabase.from('org_deuda_cuotas').select('*').eq('espacio_id', espacioId).order('numero', { ascending: true });
export const listarComprasTarjetaOrg = espacioId => supabase.from('org_deuda_compras').select('*').eq('espacio_id', espacioId).order('fecha', { ascending: false });
export const listarPagosDeudasOrg = espacioId => supabase.from('org_deuda_pagos').select('deuda_id,cuota_id,operacion_id,monto').eq('espacio_id', espacioId);
export const guardarTarjetaOrg = (espacioId, { id = null, titulo, linea, diaCierre, diaVencimiento, tasaInteres = 0, nroTarjeta = null, saldoInicial = 0, moneda = 'PYG' }) =>
  supabase.rpc('guardar_tarjeta_org', { p_espacio_id_esperado: espacioId, p_id: id, p_titulo: titulo, p_linea: linea, p_dia_cierre: diaCierre, p_dia_vencimiento: diaVencimiento, p_tasa_interes: tasaInteres, p_nro_tarjeta: nroTarjeta || null, p_saldo_inicial: saldoInicial, p_moneda: moneda });
export const registrarCompraTarjetaOrg = (espacioId, { deudaId, concepto, monto, fecha = null }) =>
  supabase.rpc('registrar_compra_tarjeta_org', { p_espacio_id_esperado: espacioId, p_deuda_id: deudaId, p_concepto: concepto, p_monto: monto, p_fecha: fecha });
export const ajustarCompraTarjetaOrg = (espacioId, { compraId, motivo, nuevoMonto = null }) =>
  supabase.rpc('ajustar_compra_tarjeta_org', { p_espacio_id_esperado: espacioId, p_compra_id: compraId, p_motivo: motivo, p_nuevo_monto: nuevoMonto });
export const pagarCuotaDeudaOrg = (espacioId, { idempotencia, cuotaId, importe, cuentaId = null, medio = 'transferencia', comprobante = null, tasaBase = null, fecha = null }) =>
  supabase.rpc('pagar_cuota_deuda_org', { p_espacio_id_esperado: espacioId, p_idempotencia: idempotencia, p_cuota_id: cuotaId, p_importe: importe, p_cuenta_id: cuentaId, p_medio_codigo: medio, p_comprobante_nro: comprobante || null, p_tasa_base: tasaBase, p_fecha_efectiva: fecha });
export const cerrarCicloTarjetaOrg = (espacioId, deudaId) => supabase.rpc('cerrar_ciclo_tarjeta_org', { p_espacio_id_esperado: espacioId, p_deuda_id: deudaId });
export const cerrarCiclosVencidosOrg = espacioId => supabase.rpc('cerrar_ciclos_vencidos_org', { p_espacio_id_esperado: espacioId });
export const deshacerCierreTarjetaOrg = (espacioId, deudaId) => supabase.rpc('deshacer_cierre_tarjeta_org', { p_espacio_id_esperado: espacioId, p_deuda_id: deudaId });

// Etapa 1b: préstamos de cuota fija y flexibles (las cuotas se pagan con pagarCuotaDeudaOrg).
export const guardarPrestamoOrg = (espacioId, { id = null, titulo, flexible, montoCuota, cantidadCuotas, primerVencimiento, cuotasPagadas = 0, tasaInteres = 0, cargos = 0, moneda = 'PYG' }) =>
  supabase.rpc('guardar_prestamo_org', { p_espacio_id_esperado: espacioId, p_id: id, p_titulo: titulo, p_flexible: flexible, p_monto_cuota: montoCuota, p_cantidad_cuotas: cantidadCuotas, p_primer_vencimiento: primerVencimiento, p_cuotas_pagadas: cuotasPagadas, p_tasa_interes: tasaInteres, p_cargos: cargos, p_moneda: moneda });

// Etapa 1c: medio de pago habitual y datos de cuenta de un gasto fijo, préstamo o tarjeta.
export const actualizarMedioPagoDeudaOrg = (espacioId, { id, medio, tipoCuenta = null, alias = null, nroCuenta = null, nombreTitular = null, ciTitular = null }) =>
  supabase.rpc('actualizar_medio_pago_deuda_org', { p_espacio_id_esperado: espacioId, p_id: id, p_medio_codigo: medio, p_tipo_cuenta: tipoCuenta, p_alias: alias, p_nro_cuenta: nroCuenta, p_nombre_titular: nombreTitular, p_ci_titular: ciTitular });

// Etapa 1d: previsiones (topes de gasto mensuales, en PYG) y gastos imputados a ellas.
export const listarPrevisionesOrg = espacioId => supabase.from('org_previsiones').select('id,nombre,monto,responsable_usuario_id,created_at').eq('espacio_id', espacioId).eq('activa', true).order('nombre');
export const listarGastosPrevisionOrg = espacioId => supabase.from('org_prevision_gastos').select('operacion_id,prevision_id').eq('espacio_id', espacioId);
export const guardarPrevisionOrg = (espacioId, { id = null, nombre, monto, responsableUsuarioId = null }) =>
  supabase.rpc('guardar_prevision_org', { p_espacio_id_esperado: espacioId, p_id: id, p_nombre: nombre, p_monto: monto, p_responsable_usuario_id: responsableUsuarioId });
export const archivarPrevisionOrg = (espacioId, id) => supabase.rpc('archivar_prevision_org', { p_espacio_id_esperado: espacioId, p_id: id });
export const registrarGastoPrevisionOrg = (espacioId, { idempotencia, previsionId, cuentaId, importe, concepto, medio = 'transferencia', comprobante = null, tasaBase = null, pedirReposicion = false, fecha = null }) =>
  supabase.rpc('registrar_gasto_prevision_org', { p_espacio_id_esperado: espacioId, p_idempotencia: idempotencia, p_prevision_id: previsionId, p_cuenta_id: cuentaId, p_importe: importe, p_concepto: concepto, p_medio_codigo: medio, p_comprobante_nro: comprobante || null, p_tasa_base: tasaBase, p_pedir_reposicion: pedirReposicion, p_fecha_efectiva: fecha });

// Etapa 1e: sueldos e ingresos programados (acreditación por día hábil) e historial salarial.
export const listarIngresosProgramadosOrg = espacioId => supabase.from('org_ingresos_programados').select('*').eq('espacio_id', espacioId).eq('activo', true).order('dia_recurrencia');
export const listarAcreditacionesOrg = espacioId => supabase.from('org_ingreso_acreditaciones').select('ingreso_programado_id,periodo,operacion_id,operacion_descuento_id').eq('espacio_id', espacioId);
export const listarHistorialSalariosOrg = espacioId => supabase.from('org_historial_salarios').select('*').eq('espacio_id', espacioId).order('created_at', { ascending: false });
export const guardarIngresoProgramadoOrg = (espacioId, { id = null, descripcion, monto, dia, cajaId, beneficiarioUsuarioId = null, categoria = 'Sueldo', soloDiasHabiles = true, ajusteDiaHabil = 'anterior', montoDescuento = 0, conceptoDescuento = null }) =>
  supabase.rpc('guardar_ingreso_programado_org', { p_espacio_id_esperado: espacioId, p_id: id, p_descripcion: descripcion, p_monto: monto, p_dia: dia, p_caja_id: cajaId, p_beneficiario_usuario_id: beneficiarioUsuarioId, p_categoria: categoria, p_solo_dias_habiles: soloDiasHabiles, p_ajuste_dia_habil: ajusteDiaHabil, p_monto_descuento: montoDescuento, p_concepto_descuento: conceptoDescuento || null });
export const archivarIngresoProgramadoOrg = (espacioId, id) => supabase.rpc('archivar_ingreso_programado_org', { p_espacio_id_esperado: espacioId, p_id: id });
export const acreditarIngresoProgramadoOrg = (espacioId, { idempotencia, id }) => supabase.rpc('acreditar_ingreso_programado_org', { p_espacio_id_esperado: espacioId, p_idempotencia: idempotencia, p_id: id });
export const acreditarIngresosProgramadosOrg = espacioId => supabase.rpc('acreditar_ingresos_programados_org', { p_espacio_id_esperado: espacioId });

// Etapa 1h: avisos persistentes (generados en el servidor; leído por persona).
export const generarAvisosOrg = espacioId => supabase.rpc('generar_avisos_org', { p_espacio_id_esperado: espacioId });
export const listarAvisosOrg = espacioId => supabase.from('org_avisos').select('id,tipo,titulo,mensaje,created_at').eq('espacio_id', espacioId).order('created_at', { ascending: false }).limit(30);
export const listarLecturasAvisosOrg = espacioId => supabase.from('org_aviso_lecturas').select('aviso_id').eq('espacio_id', espacioId);
export const marcarAvisosLeidosOrg = (espacioId, ids = null) => supabase.rpc('marcar_avisos_leidos_org', { p_espacio_id_esperado: espacioId, p_ids: ids });

// Etapa 1i: superadmin sobre organizaciones (cada RPC exige es_superadmin() y deja auditoría).
export const listarOrganizacionesSuperadmin = () => supabase.rpc('superadmin_organizaciones_org');
export const listarMiembrosSuperadmin = espacioId => supabase.rpc('superadmin_miembros_org', { p_espacio: espacioId });
export const cambiarPlantillaSuperadmin = (espacioId, miembroId, plantilla) => supabase.rpc('superadmin_cambiar_plantilla_org', { p_espacio: espacioId, p_miembro_id: miembroId, p_plantilla: plantilla });
export const desactivarMiembroSuperadmin = (espacioId, miembroId, motivo) => supabase.rpc('superadmin_desactivar_miembro_org', { p_espacio: espacioId, p_miembro_id: miembroId, p_motivo: motivo });
export const renombrarOrganizacionSuperadmin = (espacioId, nombre) => supabase.rpc('superadmin_renombrar_org', { p_espacio: espacioId, p_nombre: nombre });
export const listarCajasSuperadmin = espacioId => supabase.rpc('superadmin_listar_cajas_org', { p_espacio: espacioId });
export const desactivarCajaVaciaSuperadmin = (espacioId, cuentaId, motivo) => supabase.rpc('superadmin_desactivar_caja_vacia_org', { p_espacio: espacioId, p_cuenta_id: cuentaId, p_motivo: motivo });
export const cambiarLimiteSuperadmin = (espacioId, limite) => supabase.rpc('superadmin_cambiar_limite_org', { p_espacio: espacioId, p_limite: limite });

// Etapa 1j: el admin renombra la organización (la salida usa salir_de_espacio, que protege al último admin).
export const renombrarOrganizacionOrg = (espacioId, nombre) => supabase.rpc('renombrar_organizacion_org', { p_espacio_id_esperado: espacioId, p_nombre: nombre });
