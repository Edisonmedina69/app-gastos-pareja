begin;

-- Cobra varios períodos de una mensualidad en una única operación contable.
create or replace function public.cobrar_meses_cuenta_por_cobrar_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_id uuid, p_cuenta_id uuid default null,
  p_medio_codigo text default 'transferencia', p_comprobante_nro text default null,
  p_tasa_base numeric default null, p_cantidad_meses integer default 2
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
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  if v_cantidad is null or v_cantidad < 2 or v_cantidad > 12 then
    raise exception 'Elegí entre 2 y 12 mensualidades' using errcode = '22023';
  end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not public.tiene_permiso(p_espacio_id_esperado,'ingresos','cobrar') then
    raise exception 'No tenés permiso para cobrar' using errcode = '42501';
  end if;

  v_hash := encode(extensions.digest(jsonb_build_array('cobrar_cxc_meses',p_id,p_cuenta_id,
    coalesce(nullif(trim(p_medio_codigo),''),'transferencia'),nullif(trim(p_comprobante_nro),''),p_tasa_base,v_cantidad)::text,'sha256'),'hex');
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
  v_operacion := public.asentar_operacion_org(p_espacio_id_esperado,'cobro',p_idempotencia,v_hash,current_date,
    left(v_cxc.cliente_nombre || ' · ' || v_cxc.concepto || ' · ' || v_cantidad::text || ' meses',160),
    coalesce(nullif(trim(p_medio_codigo),''),'transferencia'),p_comprobante_nro);
  perform public.asentar_apunte_org(p_espacio_id_esperado,v_operacion,v_caja,v_importe);
  update public.cuentas_por_cobrar set estado = 'cobrado',movimiento_id = v_operacion,updated_at = now()
    where espacio_id = p_espacio_id_esperado and id = any(v_ids);
  return v_operacion;
end $$;

revoke all on function public.cobrar_meses_cuenta_por_cobrar_org(uuid,uuid,uuid,uuid,text,text,numeric,integer) from public,anon;
grant execute on function public.cobrar_meses_cuenta_por_cobrar_org(uuid,uuid,uuid,uuid,text,text,numeric,integer) to authenticated,service_role;

commit;
