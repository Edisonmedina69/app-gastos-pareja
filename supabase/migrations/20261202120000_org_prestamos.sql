-- Etapa 1b de la unificación: préstamos de cuota fija y flexibles en organización.
-- Mismas reglas que la parte familiar: N cuotas mensuales con vencimiento en día hábil, cuotas ya pagadas al registrar,
-- tasa anual y seguros/cargos por cuota (tabla de amortización), cuota fija por el monto exacto y flexible con abonos parciales.
-- Cambios deliberados: cada pago queda en el libro y se vincula a su cuota (ajustable/anulable con motivo), las cuotas
-- se pagan en orden (la más antigua primero) y la mora se calcula con las cuotas pendientes ya vencidas.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

alter table public.org_deudas
  drop constraint org_deudas_tipo_check,
  add constraint org_deudas_tipo_check check (tipo in ('fijo','tarjeta','prestamo_fijo','prestamo_flexible')),
  add constraint org_deudas_prestamo_check check (tipo not in ('prestamo_fijo','prestamo_flexible') or (not debito_automatico and dia_vencimiento is not null));

-- Seguros/cargos incluidos en cada cuota del préstamo (solo informativos para la tabla de amortización).
alter table public.org_deuda_cuotas
  add column cargos numeric(20,6) not null default 0,
  add constraint org_deuda_cuotas_cargos_check check (cargos >= 0 and cargos <= saldo_inicial + compras);

-- Estado de cada cuota según lo abonado y próximo vencimiento del préstamo (la primera cuota pendiente).
create function public.recalcular_prestamo_org(p_deuda uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.org_deuda_cuotas set estado = case when abonado >= saldo_inicial + compras then 'pagada' else 'pendiente' end
    where deuda_id = p_deuda;
  update public.org_deudas d set fecha_vencimiento = coalesce(
      (select min(fecha_vencimiento) from public.org_deuda_cuotas where deuda_id = d.id and estado = 'pendiente'),
      (select max(fecha_vencimiento) from public.org_deuda_cuotas where deuda_id = d.id), d.fecha_vencimiento)
    where d.id = p_deuda and d.tipo in ('prestamo_fijo','prestamo_flexible');
end $$;

-- Alta o edición de un préstamo. Con pagos registrados solo cambia el nombre (los pagos y sus importes se conservan).
create function public.guardar_prestamo_org(
  p_espacio_id_esperado uuid, p_id uuid, p_titulo text, p_flexible boolean, p_monto_cuota numeric, p_cantidad_cuotas integer,
  p_primer_vencimiento date, p_cuotas_pagadas integer default 0, p_tasa_interes numeric default 0, p_cargos numeric default 0,
  p_moneda text default 'PYG'
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_d public.org_deudas%rowtype; v_tasa numeric; v_cargos numeric;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos', case when p_id is null then 'crear' else 'editar' end) then
    raise exception 'No tenés permiso para gestionar préstamos' using errcode = '42501';
  end if;
  if nullif(trim(p_titulo),'') is null or length(trim(p_titulo)) > 120 then raise exception 'Ingresá el nombre del préstamo' using errcode = '22023'; end if;
  if p_id is not null then
    select * into v_d from public.org_deudas where espacio_id = p_espacio_id_esperado and id = p_id and tipo in ('prestamo_fijo','prestamo_flexible') and activa for update;
    if not found then raise exception 'Préstamo inexistente' using errcode = '22023'; end if;
    if exists (select 1 from public.org_deuda_pagos where deuda_id = p_id) then
      update public.org_deudas set titulo = trim(p_titulo) where id = p_id;
      return p_id;
    end if;
  end if;
  perform public.validar_importe_tasa_org(p_moneda, p_monto_cuota, case when p_moneda = 'PYG' then 1 else 2 end, 'cuota_prestamo');
  if p_cantidad_cuotas is null or p_cantidad_cuotas not between 1 and 600 then raise exception 'Indicá entre 1 y 600 cuotas' using errcode = '22023'; end if;
  if coalesce(p_cuotas_pagadas,0) < 0 or coalesce(p_cuotas_pagadas,0) >= p_cantidad_cuotas then
    raise exception 'Las cuotas ya pagadas deben ser menos que el total' using errcode = '22023';
  end if;
  if p_primer_vencimiento is null then raise exception 'Indicá la fecha del primer vencimiento' using errcode = '22023'; end if;
  -- Los créditos flexibles no llevan interés ni cargos (igual que en la parte familiar).
  v_tasa := case when coalesce(p_flexible,false) then 0 else coalesce(p_tasa_interes,0) end;
  v_cargos := case when coalesce(p_flexible,false) then 0 else coalesce(p_cargos,0) end;
  if v_tasa < 0 or v_tasa > 1000 then raise exception 'Tasa de interés inválida' using errcode = '22023'; end if;
  if v_cargos < 0 or v_cargos >= p_monto_cuota then raise exception 'Los cargos deben ser menores a la cuota' using errcode = '22023'; end if;
  if v_cargos <> trunc(v_cargos, case when p_moneda = 'PYG' then 0 else 2 end) then raise exception 'Cargos con decimales inválidos' using errcode = '22023'; end if;
  if p_id is null then
    insert into public.org_deudas(espacio_id, titulo, monto, moneda, fecha_vencimiento, frecuencia, tipo, dia_vencimiento, tasa_interes, creado_por)
      values(p_espacio_id_esperado, trim(p_titulo), p_monto_cuota, p_moneda, p_primer_vencimiento, 'mensual',
        case when p_flexible then 'prestamo_flexible' else 'prestamo_fijo' end, extract(day from p_primer_vencimiento)::smallint, v_tasa, auth.uid())
      returning id into v_id;
  else
    delete from public.org_deuda_cuotas where deuda_id = p_id;
    update public.org_deudas set titulo = trim(p_titulo), monto = p_monto_cuota, moneda = p_moneda,
        tipo = case when p_flexible then 'prestamo_flexible' else 'prestamo_fijo' end,
        dia_vencimiento = extract(day from p_primer_vencimiento)::smallint, tasa_interes = v_tasa
      where id = p_id returning id into v_id;
  end if;
  -- Cuota i: mismo día del mes que la primera (recortado a fin de mes) y pasada al día hábil siguiente.
  insert into public.org_deuda_cuotas(espacio_id, deuda_id, numero, saldo_inicial, abonado, cargos, fecha_vencimiento, estado)
    select p_espacio_id_esperado, v_id, i, p_monto_cuota, case when i <= coalesce(p_cuotas_pagadas,0) then p_monto_cuota else 0 end, v_cargos,
      public.dia_habil_org((p_primer_vencimiento + make_interval(months => i - 1))::date),
      case when i <= coalesce(p_cuotas_pagadas,0) then 'pagada' else 'pendiente' end
    from generate_series(1, p_cantidad_cuotas) i;
  perform public.recalcular_prestamo_org(v_id);
  return v_id;
end $$;

-- Pago de una cuota: en préstamos, en orden y (cuota fija) por el monto exacto; la cuota saldada pasa a pagada.
create or replace function public.pagar_cuota_deuda_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_cuota_id uuid, p_importe numeric, p_cuenta_id uuid default null,
  p_medio_codigo text default 'transferencia', p_comprobante_nro text default null, p_tasa_base numeric default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_c public.org_deuda_cuotas%rowtype; v_d public.org_deudas%rowtype; v_op uuid; v_caja uuid; v_tasa numeric;
  v_hash text := encode(extensions.digest(jsonb_build_array('pagar_cuota',p_cuota_id,p_importe,p_cuenta_id,p_medio_codigo,nullif(trim(p_comprobante_nro),''),p_tasa_base)::text,'sha256'),'hex');
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos','pagar') then raise exception 'No tenés permiso para pagar' using errcode = '42501'; end if;
  v_op := public.reintento_operacion_org(p_espacio_id_esperado, p_idempotencia, v_hash);
  if v_op is not null then return v_op; end if;
  select * into v_c from public.org_deuda_cuotas where espacio_id = p_espacio_id_esperado and id = p_cuota_id for update;
  if not found then raise exception 'Cuota inexistente' using errcode = '22023'; end if;
  if v_c.estado <> 'pendiente' then raise exception 'Esta cuota ya no admite pagos' using errcode = '22023'; end if;
  select * into v_d from public.org_deudas where id = v_c.deuda_id and activa for update;
  if not found then raise exception 'Deuda archivada' using errcode = '22023'; end if;
  perform public.validar_importe_tasa_org(v_d.moneda, p_importe, case when v_d.moneda = 'PYG' then 1 else 2 end, 'pago_cuota');
  if p_importe > v_c.saldo_inicial + v_c.compras - v_c.abonado then raise exception 'El pago supera el saldo de la cuota' using errcode = '22023'; end if;
  if v_d.tipo like 'prestamo%' then
    if exists (select 1 from public.org_deuda_cuotas where deuda_id = v_d.id and estado = 'pendiente' and numero < v_c.numero) then
      raise exception 'Pagá primero la cuota más antigua' using errcode = '22023';
    end if;
    if v_d.tipo = 'prestamo_fijo' and p_importe <> v_c.saldo_inicial - v_c.abonado then
      raise exception 'Las cuotas fijas se pagan por el monto exacto de la cuota' using errcode = '22023';
    end if;
  end if;
  perform public.validar_medio_org(p_medio_codigo);
  v_caja := coalesce(p_cuenta_id,
    (select c.id from public.org_cuentas c join public.espacio_miembros m on m.espacio_id = c.espacio_id and m.id = c.responsable_id
      where c.espacio_id = p_espacio_id_esperado and m.usuario_id = auth.uid() and c.activa order by c.created_at limit 1),
    public.caja_principal_org(p_espacio_id_esperado));
  if v_caja is null then raise exception 'Elegí la caja de pago' using errcode = '22023'; end if;
  v_tasa := case when v_d.moneda = 'PYG' then 1 else p_tasa_base end;
  perform public.validar_importe_tasa_org(v_d.moneda, p_importe, v_tasa, 'manual_confirmada');
  v_op := public.asentar_operacion_org(p_espacio_id_esperado, 'pago', p_idempotencia, v_hash, current_date,
    left(case when v_d.tipo = 'tarjeta' then 'Pago tarjeta · ' || v_d.titulo
      when v_d.tipo like 'prestamo%' then 'Pago cuota ' || v_c.numero || ' · ' || v_d.titulo else 'Pago deuda · ' || v_d.titulo end, 160), p_medio_codigo, p_comprobante_nro);
  perform public.asentar_apunte_org(p_espacio_id_esperado, v_op, v_caja, -public.importe_en_caja_org(p_espacio_id_esperado, v_caja, p_importe * v_tasa));
  insert into public.org_deuda_pagos(espacio_id, deuda_id, cuota_id, operacion_id, monto) values(p_espacio_id_esperado, v_d.id, v_c.id, v_op, p_importe);
  update public.org_deuda_cuotas set abonado = abonado + p_importe where id = v_c.id;
  if v_d.tipo like 'prestamo%' then perform public.recalcular_prestamo_org(v_d.id); end if;
  return v_op;
end $$;

-- Préstamos: los pagos de cuotas ya saldadas también se ajustan o anulan (la cuota se recalcula).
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

revoke all on function public.recalcular_prestamo_org(uuid),
  public.guardar_prestamo_org(uuid,uuid,text,boolean,numeric,integer,date,integer,numeric,numeric,text)
from public, anon, authenticated;
grant execute on function public.guardar_prestamo_org(uuid,uuid,text,boolean,numeric,integer,date,integer,numeric,numeric,text) to authenticated, service_role;
grant execute on function public.recalcular_prestamo_org(uuid) to service_role;
commit;
