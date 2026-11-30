-- Revierte 20261209120000_migracion_hogares.sql (solo las herramientas). Aborta si ya se migró algún hogar:
-- el libro de organización es inmutable y el respaldo de esos hogares debe conservarse.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';
do $$ begin
  if exists (select 1 from public.org_migraciones) then
    raise exception 'Ya hay hogares migrados; no se revierten las herramientas ni el respaldo' using errcode = '55000';
  end if;
end $$;
drop function public.migrar_hogar_org(uuid);
drop function public.verificar_migracion_hogar_org(uuid);
drop function public.migracion_medio_org(text);
drop function public.migracion_asentar_org(uuid,text,text,date,text,text,uuid,uuid,numeric,text);
drop function public.migracion_clave_org(text);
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
  if exists (select 1 from public.org_deuda_pagos pg join public.org_deuda_cuotas cu on cu.id = pg.cuota_id
      where pg.espacio_id = p_espacio_id_esperado and pg.operacion_id = v_o.id and cu.estado = 'cerrada') then
    raise exception 'El ciclo de este pago ya cerró; deshacé el cierre antes de ajustarlo' using errcode = '22023';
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
    update public.org_deuda_cuotas cu set abonado = cu.abonado - pg.monto
      from public.org_deuda_pagos pg where pg.espacio_id = p_espacio_id_esperado and pg.operacion_id = v_o.id and cu.id = pg.cuota_id;
    -- Préstamos: la cuota vuelve a pendiente si el pago anulado la había saldado.
    perform public.recalcular_prestamo_org(pg.deuda_id) from public.org_deuda_pagos pg
      join public.org_deudas d on d.id = pg.deuda_id and d.tipo like 'prestamo%'
      where pg.espacio_id = p_espacio_id_esperado and pg.operacion_id = v_o.id;
    delete from public.org_deuda_pagos where espacio_id = p_espacio_id_esperado and operacion_id = v_o.id;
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
  -- El gasto ajustado sigue imputado a su previsión.
  update public.org_prevision_gastos set operacion_id = v_nueva where espacio_id = p_espacio_id_esperado and operacion_id = v_o.id;
  -- El sueldo (o su descuento) ajustado sigue acreditado en su mes.
  update public.org_ingreso_acreditaciones set operacion_id = v_nueva where espacio_id = p_espacio_id_esperado and operacion_id = v_o.id;
  update public.org_ingreso_acreditaciones set operacion_descuento_id = v_nueva where espacio_id = p_espacio_id_esperado and operacion_descuento_id = v_o.id;
  if exists (select 1 from public.org_deuda_cuotas cu join public.org_deuda_pagos pg on pg.cuota_id = cu.id
      where pg.operacion_id = v_o.id and cu.abonado + round(pg.monto * v_factor, 6) - pg.monto > cu.saldo_inicial + cu.compras) then
    raise exception 'El pago supera el saldo de la cuota' using errcode = '22023';
  end if;
  update public.org_deuda_cuotas cu set abonado = cu.abonado + round(pg.monto * v_factor, 6) - pg.monto
    from public.org_deuda_pagos pg where pg.espacio_id = p_espacio_id_esperado and pg.operacion_id = v_o.id and cu.id = pg.cuota_id;
  update public.org_deuda_pagos set operacion_id = v_nueva, monto = round(monto * v_factor, 6) where espacio_id = p_espacio_id_esperado and operacion_id = v_o.id;
  perform public.recalcular_prestamo_org(pg.deuda_id) from public.org_deuda_pagos pg
    join public.org_deudas d on d.id = pg.deuda_id and d.tipo like 'prestamo%'
    where pg.espacio_id = p_espacio_id_esperado and pg.operacion_id = v_nueva;
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'operaciones', v_o.id, 'ajustar',
      jsonb_build_object('motivo', trim(p_motivo), 'monto_anterior', v_anterior, 'monto_nuevo', p_nuevo_importe, 'reemplazo', v_nueva));
  return v_nueva;
end $$;
drop table public.org_migracion_origen;
drop table public.org_migraciones;
drop schema respaldo cascade;
commit;
