-- Etapa 1e de la unificación: sueldos e ingresos programados con acreditación por día hábil e historial salarial.
-- Igual que la parte familiar: monto, día de cobro (recortado a fin de mes) con ajuste a día hábil anterior o siguiente,
-- descuento automático opcional (retención o pago de cuenta), acreditación automática del mes al abrir la app y
-- registro de cada cambio de monto (aumento o ajuste salarial).
-- Cambios deliberados: el ingreso entra como cobro en una caja (y el descuento como pago), una sola vez por mes
-- garantizado por la base; anular la acreditación no la repite sola: se vuelve a cobrar a mano.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

create table public.org_ingresos_programados (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null references public.espacios(id),
  descripcion text not null check (length(trim(descripcion)) between 1 and 120),
  monto numeric(20,6) not null check (monto > 0),
  moneda text not null default 'PYG' check (moneda in ('PYG','USD','BRL')),
  dia_recurrencia smallint not null check (dia_recurrencia between 1 and 31),
  solo_dias_habiles boolean not null default true,
  ajuste_dia_habil text not null default 'anterior' check (ajuste_dia_habil in ('anterior','siguiente')),
  categoria text not null default 'Sueldo' check (length(trim(categoria)) between 1 and 60),
  caja_id uuid not null,
  beneficiario_usuario_id uuid references public.perfiles(id),
  monto_descuento numeric(20,6) not null default 0,
  concepto_descuento text check (concepto_descuento is null or length(trim(concepto_descuento)) between 1 and 120),
  activo boolean not null default true,
  creado_por uuid references public.perfiles(id),
  created_at timestamptz not null default now(),
  constraint org_ingresos_programados_espacio_id_id_key unique (espacio_id, id),
  constraint org_ingresos_programados_caja_fkey foreign key (espacio_id, caja_id) references public.org_cuentas(espacio_id, id),
  constraint org_ingresos_programados_descuento_check check (monto_descuento >= 0 and monto_descuento < monto
    and (monto_descuento = 0 or concepto_descuento is not null))
);
create index org_ingresos_programados_espacio_idx on public.org_ingresos_programados(espacio_id, activo, dia_recurrencia);

-- Una acreditación por ingreso y mes (periodo = primer día del mes).
create table public.org_ingreso_acreditaciones (
  espacio_id uuid not null,
  ingreso_programado_id uuid not null,
  periodo date not null check (periodo = date_trunc('month', periodo)::date),
  operacion_id uuid not null,
  operacion_descuento_id uuid,
  created_at timestamptz not null default now(),
  constraint org_ingreso_acreditaciones_pkey primary key (ingreso_programado_id, periodo),
  constraint org_ingreso_acreditaciones_programado_fkey foreign key (espacio_id, ingreso_programado_id) references public.org_ingresos_programados(espacio_id, id),
  constraint org_ingreso_acreditaciones_operacion_fkey foreign key (espacio_id, operacion_id) references public.org_operaciones(espacio_id, id),
  constraint org_ingreso_acreditaciones_descuento_fkey foreign key (espacio_id, operacion_descuento_id) references public.org_operaciones(espacio_id, id)
);

create table public.org_historial_salarios (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null,
  ingreso_programado_id uuid not null,
  monto_anterior numeric(20,6) not null,
  monto_nuevo numeric(20,6) not null,
  moneda text not null,
  motivo text not null,
  actor_id uuid references public.perfiles(id),
  created_at timestamptz not null default now(),
  constraint org_historial_salarios_programado_fkey foreign key (espacio_id, ingreso_programado_id) references public.org_ingresos_programados(espacio_id, id)
);
create index org_historial_salarios_espacio_idx on public.org_historial_salarios(espacio_id, created_at desc);

-- Fecha real de cobro: día recortado a fin de mes; sábado y domingo pasan al viernes anterior o al lunes siguiente
-- (misma regla que calcularFechaCobroReal).
create function public.fecha_cobro_org(p_anio integer, p_mes integer, p_dia integer, p_solo_habiles boolean, p_ajuste text)
returns date language plpgsql immutable set search_path = '' as $$
declare v_mes date := make_date(p_anio, p_mes, 1); v_fecha date;
begin
  v_fecha := v_mes + (least(p_dia, extract(day from (v_mes + interval '1 month - 1 day'))::integer) - 1);
  if coalesce(p_solo_habiles, true) then
    v_fecha := case extract(dow from v_fecha)::integer
      when 6 then v_fecha + case when p_ajuste = 'siguiente' then 2 else -1 end
      when 0 then v_fecha + case when p_ajuste = 'siguiente' then 1 else -2 end
      else v_fecha end;
  end if;
  return v_fecha;
end $$;

-- Alta o edición. Cambiar el monto deja constancia en el historial salarial.
create function public.guardar_ingreso_programado_org(
  p_espacio_id_esperado uuid, p_id uuid, p_descripcion text, p_monto numeric, p_dia integer, p_caja_id uuid,
  p_beneficiario_usuario_id uuid default null, p_categoria text default 'Sueldo', p_solo_dias_habiles boolean default true,
  p_ajuste_dia_habil text default 'anterior', p_monto_descuento numeric default 0, p_concepto_descuento text default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_moneda text; v_p public.org_ingresos_programados%rowtype; v_desc numeric := coalesce(p_monto_descuento, 0);
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'ingresos', case when p_id is null then 'crear' else 'editar' end) then
    raise exception 'No tenés permiso para programar ingresos' using errcode = '42501';
  end if;
  if nullif(trim(p_descripcion),'') is null or length(trim(p_descripcion)) > 120 then raise exception 'Ingresá la descripción del ingreso' using errcode = '22023'; end if;
  select moneda into v_moneda from public.org_cuentas where espacio_id = p_espacio_id_esperado and id = p_caja_id and activa;
  if v_moneda is null then raise exception 'Elegí una caja activa de destino' using errcode = '22023'; end if;
  perform public.validar_importe_tasa_org(v_moneda, p_monto, case when v_moneda = 'PYG' then 1 else 2 end, 'ingreso_programado');
  if p_dia is null or p_dia not between 1 and 31 then raise exception 'Indicá un día de cobro entre 1 y 31' using errcode = '22023'; end if;
  if coalesce(p_ajuste_dia_habil,'anterior') not in ('anterior','siguiente') then raise exception 'Ajuste de día hábil inválido' using errcode = '22023'; end if;
  if p_beneficiario_usuario_id is not null and not exists (
    select 1 from public.espacio_miembros where espacio_id = p_espacio_id_esperado and usuario_id = p_beneficiario_usuario_id and activo
  ) then raise exception 'El beneficiario no integra la organización' using errcode = '22023'; end if;
  if v_desc < 0 or v_desc >= p_monto then raise exception 'El descuento debe ser menor al monto' using errcode = '22023'; end if;
  if v_desc > 0 then
    perform public.validar_importe_tasa_org(v_moneda, v_desc, case when v_moneda = 'PYG' then 1 else 2 end, 'descuento_programado');
    if nullif(trim(p_concepto_descuento),'') is null then raise exception 'Indicá el concepto del descuento' using errcode = '22023'; end if;
  end if;
  if p_id is null then
    insert into public.org_ingresos_programados(espacio_id, descripcion, monto, moneda, dia_recurrencia, solo_dias_habiles, ajuste_dia_habil,
        categoria, caja_id, beneficiario_usuario_id, monto_descuento, concepto_descuento, creado_por)
      values(p_espacio_id_esperado, trim(p_descripcion), p_monto, v_moneda, p_dia, coalesce(p_solo_dias_habiles,true), coalesce(p_ajuste_dia_habil,'anterior'),
        coalesce(nullif(trim(p_categoria),''),'Sueldo'), p_caja_id, p_beneficiario_usuario_id, v_desc,
        case when v_desc > 0 then trim(p_concepto_descuento) end, auth.uid())
      returning id into v_id;
  else
    select * into v_p from public.org_ingresos_programados where espacio_id = p_espacio_id_esperado and id = p_id and activo for update;
    if not found then raise exception 'Ingreso programado inexistente' using errcode = '22023'; end if;
    update public.org_ingresos_programados set descripcion = trim(p_descripcion), monto = p_monto, moneda = v_moneda, dia_recurrencia = p_dia,
        solo_dias_habiles = coalesce(p_solo_dias_habiles,true), ajuste_dia_habil = coalesce(p_ajuste_dia_habil,'anterior'),
        categoria = coalesce(nullif(trim(p_categoria),''),'Sueldo'), caja_id = p_caja_id, beneficiario_usuario_id = p_beneficiario_usuario_id,
        monto_descuento = v_desc, concepto_descuento = case when v_desc > 0 then trim(p_concepto_descuento) end
      where id = p_id returning id into v_id;
    if p_monto <> v_p.monto then
      insert into public.org_historial_salarios(espacio_id, ingreso_programado_id, monto_anterior, monto_nuevo, moneda, motivo, actor_id)
        values(p_espacio_id_esperado, p_id, v_p.monto, p_monto, v_moneda,
          case when p_monto > v_p.monto then 'Aumento Salarial' else 'Ajuste Salarial' end, auth.uid());
    end if;
  end if;
  return v_id;
end $$;

create function public.archivar_ingreso_programado_org(p_espacio_id_esperado uuid, p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_desc text;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'ingresos','editar') then raise exception 'No tenés permiso para eliminar ingresos programados' using errcode = '42501'; end if;
  update public.org_ingresos_programados set activo = false where espacio_id = p_espacio_id_esperado and id = p_id and activo returning descripcion into v_desc;
  if v_desc is null then raise exception 'Ingreso programado inexistente' using errcode = '22023'; end if;
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'ingresos_programados', p_id, 'archivar', jsonb_build_object('descripcion', v_desc));
end $$;

-- Acredita el mes en curso: cobro en la caja (fecha efectiva = día hábil de cobro) y, si corresponde, el descuento.
-- Rechaza si ya está acreditado y vigente; una acreditación anulada se puede repetir.
create function public.acreditar_ingreso_interno_org(p_espacio uuid, p_id uuid, p_idempotencia uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_p public.org_ingresos_programados%rowtype; v_periodo date := date_trunc('month', current_date)::date; v_fecha date;
  v_a public.org_ingreso_acreditaciones%rowtype; v_op uuid; v_desc uuid; v_tasa numeric;
begin
  -- Bloquear el programado primero serializa acreditaciones simultáneas del mismo ingreso.
  select * into v_p from public.org_ingresos_programados where espacio_id = p_espacio and id = p_id and activo for update;
  if not found then raise exception 'Ingreso programado inexistente' using errcode = '22023'; end if;
  v_fecha := public.fecha_cobro_org(extract(year from v_periodo)::integer, extract(month from v_periodo)::integer, v_p.dia_recurrencia, v_p.solo_dias_habiles, v_p.ajuste_dia_habil);
  if v_fecha > current_date then raise exception 'Todavía no llegó el día de cobro' using errcode = '22023'; end if;
  select * into v_a from public.org_ingreso_acreditaciones where ingreso_programado_id = p_id and periodo = v_periodo;
  if found then
    if not exists (select 1 from public.org_operaciones where reversa_de = v_a.operacion_id) then
      raise exception 'Este ingreso ya se acreditó este mes' using errcode = '23505';
    end if;
    delete from public.org_ingreso_acreditaciones where ingreso_programado_id = p_id and periodo = v_periodo;
  end if;
  select case when moneda = 'PYG' then null else tasa_base end into v_tasa from public.org_cuentas where espacio_id = p_espacio and id = v_p.caja_id;
  v_op := public.registrar_movimiento_caja_org(p_espacio, p_idempotencia, 'cobro', v_p.caja_id, v_p.monto, v_p.descripcion,
    'transferencia', null, v_tasa, v_fecha, false);
  if v_p.monto_descuento > 0 then
    v_desc := public.registrar_movimiento_caja_org(p_espacio, public.clave_derivada_org(p_idempotencia,'descuento'), 'pago', v_p.caja_id,
      v_p.monto_descuento, left('Descuento automático · ' || v_p.concepto_descuento, 160), 'transferencia', null, v_tasa, v_fecha, false);
  end if;
  insert into public.org_ingreso_acreditaciones(espacio_id, ingreso_programado_id, periodo, operacion_id, operacion_descuento_id)
    values(p_espacio, p_id, v_periodo, v_op, v_desc);
  return v_op;
end $$;

-- Cobro manual del mes ("COBRAR"), también para repetir una acreditación anulada.
create function public.acreditar_ingreso_programado_org(p_espacio_id_esperado uuid, p_idempotencia uuid, p_id uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_op uuid;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  if not public.tiene_permiso(p_espacio_id_esperado,'ingresos','cobrar') then raise exception 'No tenés permiso para acreditar ingresos' using errcode = '42501'; end if;
  -- Reintento exacto: la acreditación ya hecha con esta clave.
  select a.operacion_id into v_op from public.org_ingreso_acreditaciones a join public.org_operaciones o on o.id = a.operacion_id
    where a.espacio_id = p_espacio_id_esperado and a.ingreso_programado_id = p_id and o.idempotencia = p_idempotencia;
  if v_op is not null then return v_op; end if;
  return public.acreditar_ingreso_interno_org(p_espacio_id_esperado, p_id, p_idempotencia);
end $$;

-- Acreditación automática al cargar la pantalla: ingresos cuyo día de cobro del mes ya llegó y que todavía no tienen
-- acreditación este mes (una anulada no se repite sola) y que ya existían ese día. Sin permiso de cobro no hace nada.
create function public.acreditar_ingresos_programados_org(p_espacio_id_esperado uuid)
returns integer language plpgsql security definer set search_path = '' as $$
declare v_p record; v_total integer := 0; v_periodo date := date_trunc('month', current_date)::date;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'ingresos','cobrar') then return 0; end if;
  for v_p in select p.id, p.monto_descuento from public.org_ingresos_programados p
      where p.espacio_id = p_espacio_id_esperado and p.activo
        and public.fecha_cobro_org(extract(year from v_periodo)::integer, extract(month from v_periodo)::integer, p.dia_recurrencia, p.solo_dias_habiles, p.ajuste_dia_habil) <= current_date
        -- Un ingreso programado después de su día de cobro empieza el mes siguiente (este mes se cobra a mano si corresponde).
        and p.created_at::date <= public.fecha_cobro_org(extract(year from v_periodo)::integer, extract(month from v_periodo)::integer, p.dia_recurrencia, p.solo_dias_habiles, p.ajuste_dia_habil)
        and not exists (select 1 from public.org_ingreso_acreditaciones a where a.ingreso_programado_id = p.id and a.periodo = v_periodo)
      order by p.dia_recurrencia, p.created_at loop
    -- El descuento es un pago: sin permiso de pago se deja para el cobro manual de quien lo tenga.
    continue when v_p.monto_descuento > 0 and not public.tiene_permiso(p_espacio_id_esperado,'gastos','pagar');
    perform 1 from public.org_ingresos_programados where id = v_p.id for update;
    -- Otra sesión pudo acreditarlo mientras esperábamos el bloqueo.
    continue when exists (select 1 from public.org_ingreso_acreditaciones where ingreso_programado_id = v_p.id and periodo = v_periodo);
    perform public.acreditar_ingreso_interno_org(p_espacio_id_esperado, v_p.id, gen_random_uuid());
    v_total := v_total + 1;
  end loop;
  return v_total;
end $$;

-- Ajustar un sueldo acreditado (o su descuento) mantiene la acreditación del mes.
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

do $$ declare t text; begin
  foreach t in array array['org_ingresos_programados','org_ingreso_acreditaciones','org_historial_salarios'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant all on public.%I to service_role', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('create policy "Sesión vigente %s" on public.%I as restrictive for all to authenticated using (public.sesion_auth_id() is not null) with check (public.sesion_auth_id() is not null)', t, t);
    execute format('create policy "Ver %s org" on public.%I for select to authenticated using (espacio_id = public.mi_espacio_id() and public.tiene_permiso(espacio_id, ''finanzas'', ''ver''))', t, t);
  end loop;
end $$;

revoke all on function public.fecha_cobro_org(integer,integer,integer,boolean,text), public.guardar_ingreso_programado_org(uuid,uuid,text,numeric,integer,uuid,uuid,text,boolean,text,numeric,text), public.archivar_ingreso_programado_org(uuid,uuid), public.acreditar_ingreso_interno_org(uuid,uuid,uuid), public.acreditar_ingreso_programado_org(uuid,uuid,uuid), public.acreditar_ingresos_programados_org(uuid) from public, anon, authenticated;
-- fecha_cobro_org es un cálculo puro (sin datos): se expone para consultas y pruebas.
grant execute on function public.fecha_cobro_org(integer,integer,integer,boolean,text), public.guardar_ingreso_programado_org(uuid,uuid,text,numeric,integer,uuid,uuid,text,boolean,text,numeric,text), public.archivar_ingreso_programado_org(uuid,uuid), public.acreditar_ingreso_programado_org(uuid,uuid,uuid), public.acreditar_ingresos_programados_org(uuid) to authenticated, service_role;
grant execute on function public.acreditar_ingreso_interno_org(uuid,uuid,uuid) to service_role;
commit;
