-- Revierte 20261201120000_org_tarjetas_credito.sql. Aborta si ya hay tarjetas o pagos de cuota.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';
do $$ begin
  if exists (select 1 from public.org_deudas where tipo <> 'fijo') or exists (select 1 from public.org_deuda_pagos) then
    raise exception 'Hay tarjetas o pagos de cuota registrados; exportalos antes de revertir' using errcode = '55000';
  end if;
end $$;
drop function public.deshacer_cierre_tarjeta_org(uuid,uuid);
drop function public.cerrar_ciclos_vencidos_org(uuid);
drop function public.cerrar_ciclo_tarjeta_org(uuid,uuid);
drop function public.pagar_cuota_deuda_org(uuid,uuid,uuid,numeric,uuid,text,text,numeric);
drop function public.ajustar_compra_tarjeta_org(uuid,uuid,text,numeric);
drop function public.registrar_compra_tarjeta_org(uuid,uuid,text,numeric,date);
drop function public.guardar_tarjeta_org(uuid,uuid,text,numeric,integer,integer,numeric,text,numeric,text);
drop function public.cerrar_ciclo_interno_org(uuid,uuid);
drop function public.dia_habil_org(date);
drop function public.proximo_dia_mes_org(date,integer,boolean);
create or replace function public.pagar_deuda_org(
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
  select * into v_d from public.org_deudas where espacio_id = p_espacio_id_esperado and id = p_id and activa for update;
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

create or replace function public.guardar_deuda_org(
  p_espacio_id_esperado uuid, p_id uuid, p_titulo text, p_monto numeric, p_fecha_vencimiento date,
  p_debito_automatico boolean default false, p_caja_debito_id uuid default null,
  p_frecuencia text default 'mensual', p_moneda text default 'PYG'
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos', case when p_id is null then 'crear' else 'editar' end) then
    raise exception 'No tenés permiso para gestionar deudas' using errcode = '42501';
  end if;
  perform public.validar_importe_tasa_org(p_moneda, p_monto, case when p_moneda = 'PYG' then 1 else 2 end, 'deuda');
  if coalesce(p_debito_automatico,false) and not exists (
    select 1 from public.org_cuentas where espacio_id = p_espacio_id_esperado and id = p_caja_debito_id and activa
  ) then raise exception '¿De qué caja se debita? Elegí una caja activa' using errcode = '22023'; end if;
  if p_id is null then
    insert into public.org_deudas(espacio_id, titulo, monto, moneda, fecha_vencimiento, frecuencia, debito_automatico, caja_debito_id, creado_por)
      values(p_espacio_id_esperado, trim(p_titulo), p_monto, p_moneda, p_fecha_vencimiento, p_frecuencia,
        coalesce(p_debito_automatico,false), case when p_debito_automatico then p_caja_debito_id end, auth.uid())
      returning id into v_id;
  else
    update public.org_deudas set titulo = trim(p_titulo), monto = p_monto, moneda = p_moneda, fecha_vencimiento = p_fecha_vencimiento,
        frecuencia = p_frecuencia, debito_automatico = coalesce(p_debito_automatico,false),
        caja_debito_id = case when p_debito_automatico then p_caja_debito_id end
      where espacio_id = p_espacio_id_esperado and id = p_id and activa returning id into v_id;
    if v_id is null then raise exception 'Deuda inexistente' using errcode = '22023'; end if;
  end if;
  return v_id;
end $$;

create or replace function public.archivar_deuda_org(p_espacio_id_esperado uuid, p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_d public.org_deudas%rowtype;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos','editar') then raise exception 'No tenés permiso para eliminar deudas' using errcode = '42501'; end if;
  select * into v_d from public.org_deudas where espacio_id = p_espacio_id_esperado and id = p_id and activa for update;
  if not found then raise exception 'Deuda inexistente o archivada' using errcode = '22023'; end if;
  if v_d.debito_automatico and v_d.debito_movimiento_id is not null and v_d.estado_reposicion <> 'Recibido'
     and public.caja_principal_org(p_espacio_id_esperado) is distinct from v_d.caja_debito_id then
    raise exception 'Cerrá la reposición pendiente antes de eliminar la deuda' using errcode = '22023';
  end if;
  update public.org_deudas set activa = false where id = v_d.id;
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'deudas', p_id, 'archivar', jsonb_build_object('titulo', v_d.titulo));
end $$;

create or replace function public.ajustar_movimiento_caja_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_operacion_id uuid, p_motivo text, p_nuevo_importe numeric default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_o public.org_operaciones%rowtype; v_rev uuid; v_nueva uuid; v_anterior numeric; v_factor numeric; v_a record; v_moneda text;
  v_hash text := encode(extensions.digest(jsonb_build_array('ajustar_caja',p_operacion_id,trim(p_motivo),p_nuevo_importe)::text,'sha256'),'hex');
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  if nullif(trim(p_motivo),'') is null then raise exception 'Indicá el motivo.' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  select * into v_o from public.org_operaciones where espacio_id = p_espacio_id_esperado and id = p_operacion_id for update;
  if not found then raise exception 'Movimiento inexistente' using errcode = '22023'; end if;
  if v_o.tipo not in ('pago','cobro','transferencia') then raise exception 'Este registro no se ajusta desde Movimientos' using errcode = '22023'; end if;
  if not public.tiene_permiso(p_espacio_id_esperado,
      case v_o.tipo when 'pago' then 'gastos' when 'cobro' then 'ingresos' else 'cuentas' end, 'anular') then
    raise exception 'No tenés permiso para ajustar o anular este registro' using errcode = '42501';
  end if;
  -- Reintento exacto: la reversión derivada ya existe.
  v_rev := public.reintento_operacion_org(p_espacio_id_esperado, public.clave_derivada_org(p_idempotencia,'reversion'),
    encode(extensions.digest(jsonb_build_array('revertir_caja',p_operacion_id,trim(p_motivo))::text,'sha256'),'hex'));
  if v_rev is not null then
    return coalesce(public.reintento_operacion_org(p_espacio_id_esperado, p_idempotencia, v_hash), v_rev);
  end if;
  select abs(importe_firmado) into v_anterior from public.org_apuntes where espacio_id = p_espacio_id_esperado and operacion_id = v_o.id
    order by (importe_firmado > 0), created_at, id limit 1;
  if p_nuevo_importe is not null and (p_nuevo_importe <= 0 or p_nuevo_importe = v_anterior) then
    raise exception 'Ingresá un monto válido.' using errcode = '22023';
  end if;
  if p_nuevo_importe is null then
    -- Anular en orden inverso: recepción → reposición → débito/pago; y la cuota siguiente antes que el cobro.
    if exists (select 1 from public.org_deudas where espacio_id = p_espacio_id_esperado and reposicion_movimiento_id = v_o.id and recepcion_movimiento_id is not null) then
      raise exception 'Primero anulá la recepción de esta reposición' using errcode = '22023';
    end if;
    if exists (select 1 from public.org_deudas where espacio_id = p_espacio_id_esperado and debito_movimiento_id = v_o.id and reposicion_movimiento_id is not null) then
      raise exception 'Primero anulá la reposición de este débito' using errcode = '22023';
    end if;
    if exists (select 1 from public.cuentas_por_cobrar s join public.cuentas_por_cobrar c on c.espacio_id = s.espacio_id and c.id = s.generada_por
        where c.espacio_id = p_espacio_id_esperado and c.movimiento_id = v_o.id and s.estado = 'cobrado') then
      raise exception 'Primero anulá el cobro de la cuota siguiente' using errcode = '22023';
    end if;
  end if;
  v_rev := public.revertir_operacion_caja_org(p_espacio_id_esperado, public.clave_derivada_org(p_idempotencia,'reversion'), v_o.id, p_motivo);
  if p_nuevo_importe is null then
    update public.org_evento_gastos set estado = 'anulado',
        auditoria = auditoria || jsonb_build_array(jsonb_build_object('accion','Anulado','actor',auth.uid(),'motivo',trim(p_motivo),'fecha',now()))
      where espacio_id = p_espacio_id_esperado and movimiento_id = v_o.id;
    delete from public.cuentas_por_cobrar s using public.cuentas_por_cobrar c
      where s.espacio_id = p_espacio_id_esperado and c.espacio_id = s.espacio_id and s.generada_por = c.id
        and c.movimiento_id = v_o.id and s.estado = 'pendiente';
    update public.cuentas_por_cobrar set estado = 'pendiente', movimiento_id = null, updated_at = now()
      where espacio_id = p_espacio_id_esperado and movimiento_id = v_o.id;
    -- Pago o débito anulado: la deuda vuelve al período y vencimiento anteriores.
    update public.org_deudas set debito_movimiento_id = null, estado_reposicion = 'Pendiente', activa = true,
        fecha_vencimiento = case when frecuencia = 'mensual' then (fecha_vencimiento - interval '1 month')::date else fecha_vencimiento end
      where espacio_id = p_espacio_id_esperado and debito_movimiento_id = v_o.id;
    update public.org_deudas set estado_reposicion = 'Pendiente', reposicion_movimiento_id = null
      where espacio_id = p_espacio_id_esperado and reposicion_movimiento_id = v_o.id;
    update public.org_deudas set estado_reposicion = 'Enviado', recepcion_movimiento_id = null
      where espacio_id = p_espacio_id_esperado and recepcion_movimiento_id = v_o.id;
    insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
      values(p_espacio_id_esperado, auth.uid(), 'operaciones', v_o.id, 'anular', jsonb_build_object('motivo', trim(p_motivo)));
    return v_rev;
  end if;
  v_factor := p_nuevo_importe / v_anterior;
  v_nueva := public.asentar_operacion_org(p_espacio_id_esperado, v_o.tipo, p_idempotencia, v_hash, v_o.fecha_efectiva, v_o.concepto,
    v_o.medio_codigo, v_o.comprobante_nro, v_o.persona_id, p_motivo, v_o.id, v_o.pedir_reposicion);
  for v_a in select cuenta_id, importe_firmado, tasa_base from public.org_apuntes where espacio_id = p_espacio_id_esperado and operacion_id = v_o.id loop
    select moneda into v_moneda from public.org_cuentas where espacio_id = p_espacio_id_esperado and id = v_a.cuenta_id;
    perform public.asentar_apunte_org(p_espacio_id_esperado, v_nueva, v_a.cuenta_id,
      round(v_a.importe_firmado * v_factor, case when v_moneda = 'PYG' then 0 else 2 end), v_a.tasa_base);
  end loop;
  update public.org_evento_gastos set movimiento_id = v_nueva, monto = round(monto * v_factor, 0),
      auditoria = auditoria || jsonb_build_array(jsonb_build_object('accion','Ajustado','actor',auth.uid(),'motivo',trim(p_motivo),'fecha',now()))
    where espacio_id = p_espacio_id_esperado and movimiento_id = v_o.id;
  update public.cuentas_por_cobrar set movimiento_id = v_nueva, updated_at = now() where espacio_id = p_espacio_id_esperado and movimiento_id = v_o.id;
  update public.org_deudas set reposicion_movimiento_id = v_nueva where espacio_id = p_espacio_id_esperado and reposicion_movimiento_id = v_o.id;
  update public.org_deudas set recepcion_movimiento_id = v_nueva where espacio_id = p_espacio_id_esperado and recepcion_movimiento_id = v_o.id;
  update public.org_deudas set debito_movimiento_id = v_nueva where espacio_id = p_espacio_id_esperado and debito_movimiento_id = v_o.id;
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'operaciones', v_o.id, 'ajustar',
      jsonb_build_object('motivo', trim(p_motivo), 'monto_anterior', v_anterior, 'monto_nuevo', p_nuevo_importe, 'reemplazo', v_nueva));
  return v_nueva;
end $$;

drop table public.org_deuda_pagos;
drop table public.org_deuda_compras;
drop table public.org_deuda_cuotas;
alter table public.org_deudas
  drop constraint org_deudas_tarjeta_check, drop constraint org_deudas_nro_tarjeta_check, drop constraint org_deudas_tasa_check,
  drop constraint org_deudas_dias_check, drop constraint org_deudas_linea_check, drop constraint org_deudas_tipo_check,
  drop column nro_tarjeta, drop column tasa_interes, drop column dia_vencimiento, drop column dia_cierre, drop column linea_credito, drop column tipo;
commit;
