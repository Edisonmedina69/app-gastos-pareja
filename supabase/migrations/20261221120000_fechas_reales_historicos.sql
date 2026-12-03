begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

create index org_operaciones_cursor_idx on public.org_operaciones(espacio_id,created_at desc,id desc);
-- Fecha del dinero y período adeudado son independientes. Auditoría created_at/actor no cambia.
create table public.org_deuda_periodos_pagados (
  operacion_id uuid primary key references public.org_operaciones(id),
  espacio_id uuid not null references public.espacios(id),
  deuda_id uuid not null references public.org_deudas(id),
  vencimiento date not null
);
alter table public.org_deuda_periodos_pagados enable row level security;
create policy org_deuda_periodos_leer on public.org_deuda_periodos_pagados for select to authenticated
  using (espacio_id=public.mi_espacio_id() and public.tiene_permiso(espacio_id,'finanzas','ver'));
revoke all on public.org_deuda_periodos_pagados from public,anon,authenticated;
grant select on public.org_deuda_periodos_pagados to authenticated;
grant all on public.org_deuda_periodos_pagados to service_role;
create trigger tr_inmutable_org_deuda_periodos before update or delete on public.org_deuda_periodos_pagados
  for each row execute function public.proteger_inmutabilidad_libro_org();

create function public.validar_fecha_real_org(p_fecha date)
returns void language plpgsql stable set search_path = '' as $$
begin
  if p_fecha is not null and (not isfinite(p_fecha) or p_fecha > (now() at time zone 'America/Asuncion')::date) then
    raise exception 'La fecha real debe ser un día válido, hasta hoy' using errcode = '22023';
  end if;
end $$;
revoke all on function public.validar_fecha_real_org(date) from public, anon, authenticated;
grant execute on function public.validar_fecha_real_org(date) to service_role;

-- Una solicitud explícita paga el vencimiento pendiente, aunque se carguen varios meses hoy.
-- Los clientes anteriores sin fecha conservan su bloqueo mensual y sus hashes de reintento.
create function public.validar_periodo_historico_org(p_espacio uuid, p_ultimo uuid, p_vencimiento date, p_fecha date)
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if p_fecha is null then
    perform public.validar_pago_unico_periodo_org(p_espacio,p_ultimo);
  elsif exists(select 1 from public.org_operaciones o join public.org_deuda_periodos_pagados p on p.operacion_id=o.id
      where o.espacio_id=p_espacio and o.id=p_ultimo and p.vencimiento=p_vencimiento
      and not exists(select 1 from public.org_operaciones r where r.espacio_id=p_espacio and r.reversa_de=o.id)) then
    raise exception 'Este período ya está pagado' using errcode='23505';
  end if;
end $$;
revoke all on function public.validar_periodo_historico_org(uuid,uuid,date,date) from public,anon,authenticated;
grant execute on function public.validar_periodo_historico_org(uuid,uuid,date,date) to service_role;

drop function public.cobrar_cuenta_por_cobrar_org(uuid,uuid,uuid,uuid,text,text,numeric);
create or replace function public.cobrar_cuenta_por_cobrar_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_id uuid, p_cuenta_id uuid default null,
  p_medio_codigo text default 'transferencia', p_comprobante_nro text default null, p_tasa_base numeric default null, p_fecha_efectiva date default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_cc public.cuentas_por_cobrar%rowtype; v_caja uuid; v_op uuid; v_importe numeric; v_tasa numeric; v_dia integer; v_mes date; v_proximo date;
  v_hash text := encode(extensions.digest((jsonb_build_array('cobrar_cxc',p_id,p_cuenta_id,p_medio_codigo,nullif(trim(p_comprobante_nro),''),p_tasa_base) || case when p_fecha_efectiva is null then '[]'::jsonb else jsonb_build_array(p_fecha_efectiva) end)::text,'sha256'),'hex');
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform public.validar_fecha_real_org(p_fecha_efectiva);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not public.tiene_permiso(p_espacio_id_esperado,'ingresos','cobrar') then raise exception 'No tenés permiso para cobrar' using errcode = '42501'; end if;
  v_op := public.reintento_operacion_org(p_espacio_id_esperado, p_idempotencia, v_hash);
  if v_op is not null then return v_op; end if;
  select * into v_cc from public.cuentas_por_cobrar where espacio_id = p_espacio_id_esperado and id = p_id for update;
  if not found then raise exception 'Cuenta por cobrar inexistente' using errcode = '22023'; end if;
  if v_cc.estado <> 'pendiente' then raise exception 'Esta cuenta ya fue cobrada' using errcode = '23505'; end if;
  perform public.validar_medio_org(p_medio_codigo);
  v_caja := coalesce(p_cuenta_id, public.caja_principal_org(p_espacio_id_esperado));
  if v_caja is null then raise exception 'Elegí la caja destino' using errcode = '22023'; end if;
  v_tasa := case when v_cc.moneda = 'PYG' then 1 else p_tasa_base end;
  perform public.validar_importe_tasa_org(v_cc.moneda, v_cc.monto, v_tasa, 'manual_confirmada');
  v_importe := public.importe_en_caja_org(p_espacio_id_esperado, v_caja, v_cc.monto * v_tasa);
  v_op := public.asentar_operacion_org(p_espacio_id_esperado, 'cobro', p_idempotencia, v_hash, coalesce(p_fecha_efectiva,(now() at time zone 'America/Asuncion')::date),
    left(v_cc.cliente_nombre || ' · ' || v_cc.concepto, 160), p_medio_codigo, p_comprobante_nro);
  perform public.asentar_apunte_org(p_espacio_id_esperado, v_op, v_caja, v_importe);
  update public.cuentas_por_cobrar set estado = 'cobrado', movimiento_id = v_op, updated_at = now() where id = v_cc.id;
  if v_cc.frecuencia = 'mensual' and (v_cc.plan_id is null or v_cc.plan_activo) then
    if v_cc.plan_id is not null then
      select dia_vencimiento into v_dia from public.cuentas_por_cobrar_planes where espacio_id = v_cc.espacio_id and id = v_cc.plan_id;
      v_mes := (date_trunc('month', v_cc.fecha_vencimiento)::date + interval '1 month')::date;
      v_proximo := v_mes + least(v_dia, extract(day from (v_mes + interval '1 month - 1 day'))::integer) - 1;
    else
      v_proximo := (v_cc.fecha_vencimiento + interval '1 month')::date;
    end if;
    insert into public.cuentas_por_cobrar(espacio_id, cliente_nombre, concepto, monto, moneda, fecha_vencimiento, frecuencia, generada_por, creado_por, plan_id, tipo_plan, plan_activo)
      values(v_cc.espacio_id, v_cc.cliente_nombre, v_cc.concepto, v_cc.monto, v_cc.moneda, v_proximo, 'mensual', v_cc.id, auth.uid(), v_cc.plan_id, v_cc.tipo_plan, v_cc.plan_activo);
  end if;
  return v_op;
end $$;
revoke all on function public.cobrar_cuenta_por_cobrar_org(uuid,uuid,uuid,uuid,text,text,numeric,date) from public,anon,authenticated;
grant execute on function public.cobrar_cuenta_por_cobrar_org(uuid,uuid,uuid,uuid,text,text,numeric,date) to authenticated,service_role;

drop function public.cobrar_meses_cuenta_por_cobrar_org(uuid,uuid,uuid,uuid,text,text,numeric,integer);
create or replace function public.cobrar_meses_cuenta_por_cobrar_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_id uuid, p_cuenta_id uuid default null,
  p_medio_codigo text default 'transferencia', p_comprobante_nro text default null,
  p_tasa_base numeric default null, p_cantidad_meses integer default 2, p_fecha_efectiva date default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_cxc public.cuentas_por_cobrar%rowtype;
  v_plan public.cuentas_por_cobrar_planes%rowtype;
  v_periodo public.cuentas_por_cobrar%rowtype;
  v_ultimo public.cuentas_por_cobrar%rowtype;
  v_ids uuid[];
  v_plan_id uuid;
  v_anterior uuid;
  v_fecha date;
  v_mes date;
  v_proximo date;
  v_dia integer;
  v_existentes integer;
  v_cantidad integer := p_cantidad_meses;
  v_monto_total numeric := 0;
  v_moneda text;
  v_caja uuid;
  v_importe numeric;
  v_tasa numeric;
  v_operacion uuid;
  v_hash text;
  i integer;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform public.validar_fecha_real_org(p_fecha_efectiva);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  if v_cantidad is null or v_cantidad < 2 or v_cantidad > 12 then
    raise exception 'Elegí entre 2 y 12 mensualidades' using errcode = '22023';
  end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not public.tiene_permiso(p_espacio_id_esperado,'ingresos','cobrar') then
    raise exception 'No tenés permiso para cobrar' using errcode = '42501';
  end if;

  v_hash := encode(extensions.digest((jsonb_build_array('cobrar_cxc_meses',p_id,p_cuenta_id,
    coalesce(nullif(trim(p_medio_codigo),''),'transferencia'),nullif(trim(p_comprobante_nro),''),p_tasa_base,v_cantidad) || case when p_fecha_efectiva is null then '[]'::jsonb else jsonb_build_array(p_fecha_efectiva) end)::text,'sha256'),'hex');
  v_operacion := public.reintento_operacion_org(p_espacio_id_esperado,p_idempotencia,v_hash);
  if v_operacion is not null then return v_operacion; end if;

  select * into v_cxc from public.cuentas_por_cobrar
    where espacio_id = p_espacio_id_esperado and id = p_id for update;
  if not found then raise exception 'Cuenta por cobrar inexistente' using errcode = '22023'; end if;
  if v_cxc.estado <> 'pendiente' then raise exception 'Esta cuenta ya fue cobrada' using errcode = '23505'; end if;
  if v_cxc.frecuencia <> 'mensual' or v_cxc.tipo_plan is distinct from 'mensual' or v_cxc.plan_id is null or not v_cxc.plan_activo then
    raise exception 'Solo podés agrupar mensualidades activas' using errcode = '22023';
  end if;

  v_plan_id := v_cxc.plan_id;
  select * into v_plan from public.cuentas_por_cobrar_planes
    where espacio_id = p_espacio_id_esperado and id = v_plan_id for update;
  if not found or v_plan.tipo <> 'mensual' or not v_plan.activo then
    raise exception 'La mensualidad ya está cancelada' using errcode = '22023';
  end if;
  v_dia := v_plan.dia_vencimiento;

  perform public.validar_medio_org(coalesce(nullif(trim(p_medio_codigo),''),'transferencia'));
  v_ids := array[v_cxc.id];
  v_anterior := v_cxc.id;
  v_fecha := v_cxc.fecha_vencimiento;
  v_moneda := v_cxc.moneda;
  v_monto_total := v_cxc.monto;
  v_ultimo := v_cxc;

  -- Completa los períodos que se pagarán en la misma transacción. La fecha sigue el día
  -- del plan (por ejemplo, 31 vuelve a 31 tras un febrero corto).
  for i in 2..v_cantidad loop
    v_mes := (date_trunc('month',v_fecha)::date + interval '1 month')::date;
    v_proximo := v_mes + least(v_dia,extract(day from (v_mes + interval '1 month - 1 day'))::integer) - 1;

    select count(*) into v_existentes from public.cuentas_por_cobrar
      where espacio_id = p_espacio_id_esperado and plan_id = v_plan_id and fecha_vencimiento = v_proximo;
    if v_existentes > 1 then raise exception 'Hay más de una cuenta para el mismo período' using errcode = '23514'; end if;
    if v_existentes = 1 then
      select * into v_periodo from public.cuentas_por_cobrar
        where espacio_id = p_espacio_id_esperado and plan_id = v_plan_id
          and fecha_vencimiento = v_proximo for update;
      if v_periodo.estado <> 'pendiente' or not v_periodo.plan_activo then
        raise exception 'El período % ya no está disponible para cobrar',v_proximo using errcode = '23505';
      end if;
    else
      insert into public.cuentas_por_cobrar(espacio_id,cliente_nombre,concepto,monto,moneda,fecha_vencimiento,
        frecuencia,generada_por,creado_por,plan_id,tipo_plan,plan_activo)
      values(p_espacio_id_esperado,v_ultimo.cliente_nombre,v_ultimo.concepto,v_ultimo.monto,v_ultimo.moneda,v_proximo,
        'mensual',v_anterior,auth.uid(),v_plan_id,v_cxc.tipo_plan,true)
      returning * into v_periodo;
    end if;

    if v_periodo.moneda <> v_moneda then raise exception 'Los períodos tienen monedas distintas' using errcode = '23514'; end if;
    v_ids := array_append(v_ids,v_periodo.id);
    v_anterior := v_periodo.id;
    v_fecha := v_periodo.fecha_vencimiento;
    v_monto_total := v_monto_total + v_periodo.monto;
    v_ultimo := v_periodo;
  end loop;

  v_mes := (date_trunc('month',v_fecha)::date + interval '1 month')::date;
  v_proximo := v_mes + least(v_dia,extract(day from (v_mes + interval '1 month - 1 day'))::integer) - 1;

  select count(*) into v_existentes from public.cuentas_por_cobrar
    where espacio_id = p_espacio_id_esperado and plan_id = v_plan_id and fecha_vencimiento = v_proximo;
  if v_existentes > 1 then raise exception 'Hay más de una cuenta para el mismo período' using errcode = '23514'; end if;
  if v_existentes = 1 then
    select * into v_periodo from public.cuentas_por_cobrar
      where espacio_id = p_espacio_id_esperado and plan_id = v_plan_id
        and fecha_vencimiento = v_proximo for update;
    if v_periodo.estado <> 'pendiente' or not v_periodo.plan_activo then
      raise exception 'El siguiente período ya no está disponible' using errcode = '23505';
    end if;
  else
    insert into public.cuentas_por_cobrar(espacio_id,cliente_nombre,concepto,monto,moneda,fecha_vencimiento,
      frecuencia,generada_por,creado_por,plan_id,tipo_plan,plan_activo)
    values(p_espacio_id_esperado,v_ultimo.cliente_nombre,v_ultimo.concepto,v_ultimo.monto,v_ultimo.moneda,v_proximo,
      'mensual',v_anterior,auth.uid(),v_plan_id,v_ultimo.tipo_plan,v_ultimo.plan_activo);
  end if;

  v_caja := coalesce(p_cuenta_id,public.caja_principal_org(p_espacio_id_esperado));
  if v_caja is null then raise exception 'Elegí la caja destino' using errcode = '22023'; end if;
  v_tasa := case when v_moneda = 'PYG' then 1 else p_tasa_base end;
  perform public.validar_importe_tasa_org(v_moneda,v_monto_total,v_tasa,'manual_confirmada');
  v_importe := public.importe_en_caja_org(p_espacio_id_esperado,v_caja,v_monto_total * v_tasa);
  v_operacion := public.asentar_operacion_org(p_espacio_id_esperado,'cobro',p_idempotencia,v_hash,coalesce(p_fecha_efectiva,(now() at time zone 'America/Asuncion')::date),
    left(v_cxc.cliente_nombre || ' · ' || v_cxc.concepto || ' · ' || v_cantidad::text || ' meses',160),
    coalesce(nullif(trim(p_medio_codigo),''),'transferencia'),p_comprobante_nro);
  perform public.asentar_apunte_org(p_espacio_id_esperado,v_operacion,v_caja,v_importe);
  update public.cuentas_por_cobrar set estado = 'cobrado',movimiento_id = v_operacion,updated_at = now()
    where espacio_id = p_espacio_id_esperado and id = any(v_ids);
  return v_operacion;
end $$;
revoke all on function public.cobrar_meses_cuenta_por_cobrar_org(uuid,uuid,uuid,uuid,text,text,numeric,integer,date) from public,anon,authenticated;
grant execute on function public.cobrar_meses_cuenta_por_cobrar_org(uuid,uuid,uuid,uuid,text,text,numeric,integer,date) to authenticated,service_role;

drop function public.pagar_deuda_org(uuid,uuid,uuid,uuid,text,text,numeric,numeric);
create or replace function public.pagar_deuda_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_id uuid, p_cuenta_id uuid default null,
  p_medio_codigo text default null, p_comprobante_nro text default null, p_tasa_base numeric default null,
  p_importe numeric default null, p_fecha_efectiva date default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_d public.org_deudas%rowtype; v_op uuid; v_tasa numeric; v_caja uuid; v_importe numeric; v_medio text;
  v_hash text := encode(extensions.digest((jsonb_build_array('pagar_deuda',p_id,p_cuenta_id,p_medio_codigo,nullif(trim(p_comprobante_nro),''),p_tasa_base,p_importe) || case when p_fecha_efectiva is null then '[]'::jsonb else jsonb_build_array(p_fecha_efectiva) end)::text,'sha256'),'hex');
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform public.validar_fecha_real_org(p_fecha_efectiva);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos','pagar') then raise exception 'No tenés permiso para pagar' using errcode = '42501'; end if;
  v_op := public.reintento_operacion_org(p_espacio_id_esperado, p_idempotencia, v_hash);
  if v_op is not null then return v_op; end if;
  select * into v_d from public.org_deudas where espacio_id = p_espacio_id_esperado and id = p_id and activa and tipo = 'fijo' for update;
  if not found then raise exception 'Deuda inexistente o archivada' using errcode = '22023'; end if;
  if v_d.debito_automatico then raise exception 'Esta deuda se paga por débito automático' using errcode = '22023'; end if;
  perform public.validar_periodo_historico_org(p_espacio_id_esperado,v_d.debito_movimiento_id,v_d.fecha_vencimiento,p_fecha_efectiva);
  -- Sin medio indicado se usa el habitual del gasto fijo.
  v_medio := coalesce(nullif(trim(p_medio_codigo),''), v_d.medio_codigo);
  perform public.validar_medio_org(v_medio);
  v_caja := coalesce(p_cuenta_id, public.caja_principal_org(p_espacio_id_esperado));
  if v_caja is null then raise exception 'Elegí la caja de pago' using errcode = '22023'; end if;
  v_tasa := case when v_d.moneda = 'PYG' then 1 else p_tasa_base end;
  -- Monto real de la factura del mes (por defecto, el monto estimado).
  v_importe := coalesce(p_importe, v_d.monto);
  perform public.validar_importe_tasa_org(v_d.moneda, v_importe, v_tasa, 'manual_confirmada');
  v_op := public.asentar_operacion_org(p_espacio_id_esperado, 'pago', p_idempotencia, v_hash, coalesce(p_fecha_efectiva,(now() at time zone 'America/Asuncion')::date), v_d.titulo, v_medio, p_comprobante_nro);
  perform public.asentar_apunte_org(p_espacio_id_esperado, v_op, v_caja, -public.importe_en_caja_org(p_espacio_id_esperado, v_caja, v_importe * v_tasa));
  insert into public.org_deuda_periodos_pagados(operacion_id,espacio_id,deuda_id,vencimiento) values(v_op,p_espacio_id_esperado,v_d.id,v_d.fecha_vencimiento);
  update public.org_deudas set debito_movimiento_id = v_op,
      fecha_vencimiento = case when frecuencia = 'mensual' then (fecha_vencimiento + interval '1 month')::date else fecha_vencimiento end,
      activa = frecuencia = 'mensual'
    where id = v_d.id;
  return v_op;
end $$;
revoke all on function public.pagar_deuda_org(uuid,uuid,uuid,uuid,text,text,numeric,numeric,date) from public,anon,authenticated;
grant execute on function public.pagar_deuda_org(uuid,uuid,uuid,uuid,text,text,numeric,numeric,date) to authenticated,service_role;

drop function public.pagar_cuota_deuda_org(uuid,uuid,uuid,numeric,uuid,text,text,numeric);
create or replace function public.pagar_cuota_deuda_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_cuota_id uuid, p_importe numeric, p_cuenta_id uuid default null,
  p_medio_codigo text default 'transferencia', p_comprobante_nro text default null, p_tasa_base numeric default null, p_fecha_efectiva date default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_c public.org_deuda_cuotas%rowtype; v_d public.org_deudas%rowtype; v_op uuid; v_caja uuid; v_tasa numeric;
  v_hash text := encode(extensions.digest((jsonb_build_array('pagar_cuota',p_cuota_id,p_importe,p_cuenta_id,p_medio_codigo,nullif(trim(p_comprobante_nro),''),p_tasa_base) || case when p_fecha_efectiva is null then '[]'::jsonb else jsonb_build_array(p_fecha_efectiva) end)::text,'sha256'),'hex');
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform public.validar_fecha_real_org(p_fecha_efectiva);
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
  v_op := public.asentar_operacion_org(p_espacio_id_esperado, 'pago', p_idempotencia, v_hash, coalesce(p_fecha_efectiva,(now() at time zone 'America/Asuncion')::date),
    left(case when v_d.tipo = 'tarjeta' then 'Pago tarjeta · ' || v_d.titulo
      when v_d.tipo like 'prestamo%' then 'Pago cuota ' || v_c.numero || ' · ' || v_d.titulo else 'Pago deuda · ' || v_d.titulo end, 160), p_medio_codigo, p_comprobante_nro);
  perform public.asentar_apunte_org(p_espacio_id_esperado, v_op, v_caja, -public.importe_en_caja_org(p_espacio_id_esperado, v_caja, p_importe * v_tasa));
  insert into public.org_deuda_pagos(espacio_id, deuda_id, cuota_id, operacion_id, monto) values(p_espacio_id_esperado, v_d.id, v_c.id, v_op, p_importe);
  update public.org_deuda_cuotas set abonado = abonado + p_importe where id = v_c.id;
  if v_d.tipo like 'prestamo%' then perform public.recalcular_prestamo_org(v_d.id); end if;
  return v_op;
end $$;
revoke all on function public.pagar_cuota_deuda_org(uuid,uuid,uuid,numeric,uuid,text,text,numeric,date) from public,anon,authenticated;
grant execute on function public.pagar_cuota_deuda_org(uuid,uuid,uuid,numeric,uuid,text,text,numeric,date) to authenticated,service_role;

drop function public.registrar_gasto_prevision_org(uuid,uuid,uuid,uuid,numeric,text,text,text,numeric,boolean);
create or replace function public.registrar_gasto_prevision_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_prevision_id uuid, p_cuenta_id uuid, p_importe numeric, p_concepto text,
  p_medio_codigo text default 'transferencia', p_comprobante_nro text default null, p_tasa_base numeric default null,
  p_pedir_reposicion boolean default false, p_fecha_efectiva date default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_op uuid; v_vinculada uuid;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform public.validar_fecha_real_org(p_fecha_efectiva);
  perform 1 from public.org_previsiones where espacio_id = p_espacio_id_esperado and id = p_prevision_id and activa;
  if not found then raise exception 'Previsión inexistente' using errcode = '22023'; end if;
  v_op := public.registrar_movimiento_caja_org(p_espacio_id_esperado, p_idempotencia, 'pago', p_cuenta_id, p_importe, p_concepto,
    p_medio_codigo, p_comprobante_nro, p_tasa_base, p_fecha_efectiva, p_pedir_reposicion);
  select prevision_id into v_vinculada from public.org_prevision_gastos where operacion_id = v_op;
  if v_vinculada is not null and v_vinculada <> p_prevision_id then
    raise exception 'La clave de idempotencia ya se usó con otra previsión' using errcode = '22023';
  end if;
  insert into public.org_prevision_gastos(operacion_id, espacio_id, prevision_id) values(v_op, p_espacio_id_esperado, p_prevision_id)
    on conflict (operacion_id) do nothing;
  return v_op;
end $$;
revoke all on function public.registrar_gasto_prevision_org(uuid,uuid,uuid,uuid,numeric,text,text,text,numeric,boolean,date) from public,anon,authenticated;
grant execute on function public.registrar_gasto_prevision_org(uuid,uuid,uuid,uuid,numeric,text,text,text,numeric,boolean,date) to authenticated,service_role;

drop function public.debitar_deuda_org(uuid,uuid,uuid,numeric,text,timestamp);
create or replace function public.debitar_deuda_org(
  p_espacio_id_esperado uuid,p_idempotencia uuid,p_id uuid,p_tasa_base numeric,
  p_fuente_tasa text,p_cotizacion_actualizada timestamp, p_fecha_efectiva date default null
)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_d public.org_deudas%rowtype; v_op uuid; v_tasa numeric; v_fuente text; v_actualizada timestamptz;
  v_hash text;
begin
  v_fuente:=coalesce(nullif(trim(p_fuente_tasa),''),'Manual');
  if v_fuente not in ('MaxiCambios','Manual') then raise exception 'Fuente de cotización inválida' using errcode='22023'; end if;
  v_actualizada:=case when v_fuente='MaxiCambios' then p_cotizacion_actualizada at time zone 'America/Asuncion' end;
  if v_fuente='MaxiCambios' and (v_actualizada is null or v_actualizada>now()+interval '1 hour') then
    raise exception 'Falta la fecha de actualización de la cotización de MaxiCambios' using errcode='22023';
  end if;
  v_hash:=encode(extensions.digest((jsonb_build_array('debitar_deuda',p_id,p_tasa_base,v_fuente,v_actualizada) || case when p_fecha_efectiva is null then '[]'::jsonb else jsonb_build_array(p_fecha_efectiva) end)::text,'sha256'),'hex');
  perform public.validar_contexto(p_espacio_id_esperado);
  perform public.validar_fecha_real_org(p_fecha_efectiva);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode='22023'; end if;
  perform 1 from public.espacios where id=p_espacio_id_esperado and tipo='organizacion' for update;
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos','pagar') then raise exception 'No tenés permiso para debitar' using errcode='42501'; end if;
  v_op:=public.reintento_operacion_org(p_espacio_id_esperado,p_idempotencia,v_hash);
  if v_op is not null then return v_op; end if;
  select * into v_d from public.org_deudas where espacio_id=p_espacio_id_esperado and id=p_id and activa for update;
  if not found or not v_d.debito_automatico then raise exception 'La deuda no tiene débito automático' using errcode='22023'; end if;
  if v_d.debito_movimiento_id is not null and v_d.estado_reposicion<>'Recibido'
     and public.caja_principal_org(p_espacio_id_esperado) is distinct from v_d.caja_debito_id then
    raise exception 'Hay una reposición abierta para esta deuda' using errcode='22023';
  end if;
  perform public.validar_periodo_historico_org(p_espacio_id_esperado,v_d.debito_movimiento_id,v_d.fecha_vencimiento,p_fecha_efectiva);
  v_tasa:=case when v_d.moneda='PYG' then 1 else p_tasa_base end;
  perform public.validar_importe_tasa_org(v_d.moneda,v_d.monto,v_tasa,'manual_confirmada');
  v_op:=public.asentar_operacion_org(p_espacio_id_esperado,'pago',p_idempotencia,v_hash,coalesce(p_fecha_efectiva,(now() at time zone 'America/Asuncion')::date),v_d.titulo,'transferencia');
  perform public.asentar_apunte_org(p_espacio_id_esperado,v_op,v_d.caja_debito_id,
    -public.importe_en_caja_org(p_espacio_id_esperado,v_d.caja_debito_id,v_d.monto*v_tasa));
  insert into public.org_deuda_debitos(espacio_id,deuda_id,operacion_id,importe,moneda,tasa_base,fecha_tasa,fuente_tasa,cotizacion_actualizada)
    values(p_espacio_id_esperado,v_d.id,v_op,v_d.monto,v_d.moneda,v_tasa,(now() at time zone 'America/Asuncion')::date,
      case when v_d.moneda='PYG' then 'Manual' else v_fuente end,case when v_d.moneda='PYG' then null else v_actualizada end);
  insert into public.org_deuda_periodos_pagados(operacion_id,espacio_id,deuda_id,vencimiento) values(v_op,p_espacio_id_esperado,v_d.id,v_d.fecha_vencimiento);
  update public.org_deudas set debito_movimiento_id=v_op,reposicion_movimiento_id=null,recepcion_movimiento_id=null,
      estado_reposicion='Pendiente',
      fecha_vencimiento=case when frecuencia='mensual' then (fecha_vencimiento+interval '1 month')::date else fecha_vencimiento end,
      activa=frecuencia='mensual'
    where id=v_d.id;
  return v_op;
end $$;
revoke all on function public.debitar_deuda_org(uuid,uuid,uuid,numeric,text,timestamp,date) from public,anon,authenticated;
grant execute on function public.debitar_deuda_org(uuid,uuid,uuid,numeric,text,timestamp,date) to authenticated,service_role;
create or replace function public.registrar_movimiento_caja_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_tipo text, p_cuenta_id uuid, p_importe numeric,
  p_concepto text, p_medio_codigo text default 'transferencia', p_comprobante_nro text default null,
  p_tasa_base numeric default null, p_fecha_efectiva date default current_date, p_pedir_reposicion boolean default false
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid;
  v_hash text := encode(extensions.digest(jsonb_build_array('movimiento_caja',p_tipo,p_cuenta_id,p_importe,trim(p_concepto),p_medio_codigo,
    nullif(trim(p_comprobante_nro),''),p_tasa_base,coalesce(p_fecha_efectiva,current_date),coalesce(p_pedir_reposicion,false))::text,'sha256'),'hex');
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform public.validar_fecha_real_org(p_fecha_efectiva);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not found then raise exception 'Organización inválida' using errcode = '42501'; end if;
  if p_tipo not in ('pago','cobro') then raise exception 'Tipo de movimiento inválido' using errcode = '22023'; end if;
  if not public.tiene_permiso(p_espacio_id_esperado, case when p_tipo = 'pago' then 'gastos' else 'ingresos' end,
      case when p_tipo = 'pago' then 'pagar' else 'cobrar' end) then
    raise exception 'No tenés permiso para registrar este movimiento' using errcode = '42501';
  end if;
  v_id := public.reintento_operacion_org(p_espacio_id_esperado, p_idempotencia, v_hash);
  if v_id is not null then return v_id; end if;
  if nullif(trim(p_concepto),'') is null then raise exception 'Ingresá el concepto' using errcode = '22023'; end if;
  if p_importe is null or p_importe <= 0 then raise exception 'El importe debe ser mayor a cero' using errcode = '22023'; end if;
  perform public.validar_medio_org(p_medio_codigo);
  perform 1 from public.org_cuentas where espacio_id = p_espacio_id_esperado and id = p_cuenta_id for update;
  v_id := public.asentar_operacion_org(p_espacio_id_esperado, p_tipo, p_idempotencia, v_hash, p_fecha_efectiva, p_concepto,
    p_medio_codigo, p_comprobante_nro, null, null, null, p_tipo = 'pago' and coalesce(p_pedir_reposicion,false));
  perform public.asentar_apunte_org(p_espacio_id_esperado, v_id, p_cuenta_id, case when p_tipo = 'pago' then -p_importe else p_importe end, p_tasa_base);
  return v_id;
end $$;
revoke all on function public.registrar_movimiento_caja_org(uuid,uuid,text,uuid,numeric,text,text,text,numeric,date,boolean) from public,anon,authenticated;
grant execute on function public.registrar_movimiento_caja_org(uuid,uuid,text,uuid,numeric,text,text,text,numeric,date,boolean) to authenticated,service_role;

notify pgrst, 'reload schema';
commit;
