-- Revierte 20261203120000_org_fijos_medio_pago.sql. El medio y los datos de cuenta guardados se pierden
-- (no afectan saldos); los pagos ya asentados quedan en el libro con su medio.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';
drop function public.pagar_deuda_org(uuid,uuid,uuid,uuid,text,text,numeric,numeric);
drop function public.actualizar_medio_pago_deuda_org(uuid,uuid,text,text,text,text,text,text);
create function public.pagar_deuda_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_id uuid, p_cuenta_id uuid default null,
  p_medio_codigo text default 'transferencia', p_comprobante_nro text default null, p_tasa_base numeric default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_d public.org_deudas%rowtype; v_op uuid; v_tasa numeric; v_caja uuid;
  v_hash text := encode(extensions.digest(jsonb_build_array('pagar_deuda',p_id,p_cuenta_id,p_medio_codigo,nullif(trim(p_comprobante_nro),''),p_tasa_base)::text,'sha256'),'hex');
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos','pagar') then raise exception 'No tenés permiso para pagar' using errcode = '42501'; end if;
  v_op := public.reintento_operacion_org(p_espacio_id_esperado, p_idempotencia, v_hash);
  if v_op is not null then return v_op; end if;
  select * into v_d from public.org_deudas where espacio_id = p_espacio_id_esperado and id = p_id and activa and tipo = 'fijo' for update;
  if not found then raise exception 'Deuda inexistente o archivada' using errcode = '22023'; end if;
  if v_d.debito_automatico then raise exception 'Esta deuda se paga por débito automático' using errcode = '22023'; end if;
  perform public.validar_pago_unico_periodo_org(p_espacio_id_esperado, v_d.debito_movimiento_id);
  perform public.validar_medio_org(p_medio_codigo);
  v_caja := coalesce(p_cuenta_id, public.caja_principal_org(p_espacio_id_esperado));
  if v_caja is null then raise exception 'Elegí la caja de pago' using errcode = '22023'; end if;
  v_tasa := case when v_d.moneda = 'PYG' then 1 else p_tasa_base end;
  perform public.validar_importe_tasa_org(v_d.moneda, v_d.monto, v_tasa, 'manual_confirmada');
  v_op := public.asentar_operacion_org(p_espacio_id_esperado, 'pago', p_idempotencia, v_hash, current_date, v_d.titulo, p_medio_codigo, p_comprobante_nro);
  perform public.asentar_apunte_org(p_espacio_id_esperado, v_op, v_caja, -public.importe_en_caja_org(p_espacio_id_esperado, v_caja, v_d.monto * v_tasa));
  update public.org_deudas set debito_movimiento_id = v_op,
      fecha_vencimiento = case when frecuencia = 'mensual' then (fecha_vencimiento + interval '1 month')::date else fecha_vencimiento end,
      activa = frecuencia = 'mensual'
    where id = v_d.id;
  return v_op;
end $$;

revoke all on function public.pagar_deuda_org(uuid,uuid,uuid,uuid,text,text,numeric) from public, anon, authenticated;
grant execute on function public.pagar_deuda_org(uuid,uuid,uuid,uuid,text,text,numeric) to authenticated, service_role;
alter table public.org_deudas
  drop constraint org_deudas_datos_cuenta_check,
  drop constraint org_deudas_tipo_cuenta_check,
  drop column ci_titular, drop column nombre_titular, drop column nro_cuenta,
  drop column alias_cuenta, drop column tipo_cuenta, drop column medio_codigo;
commit;
