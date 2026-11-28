-- Etapa 1a de la unificación: tarjetas de crédito en organización.
-- Mismas reglas que la parte familiar: ciclo mensual con cierre, saldo no pagado + interés (tasa anual / 12)
-- arrastrado al ciclo siguiente, pago mínimo 10 %, vencimiento en día hábil y deshacer cierre sin pagos.
-- Cambios deliberados: el disponible se calcula (línea − saldo del ciclo abierto) y una compra no puede superarlo;
-- el pago de la tarjeta queda en el libro y se vincula a su ciclo (ajustable/anulable con motivo mientras esté abierto).
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

alter table public.org_deudas
  add column tipo text not null default 'fijo',
  add column linea_credito numeric(20,6),
  add column dia_cierre smallint,
  add column dia_vencimiento smallint,
  add column tasa_interes numeric(9,4) not null default 0,
  add column nro_tarjeta text,
  add constraint org_deudas_tipo_check check (tipo in ('fijo','tarjeta')),
  add constraint org_deudas_linea_check check (linea_credito is null or linea_credito > 0),
  add constraint org_deudas_dias_check check ((dia_cierre is null or dia_cierre between 1 and 31) and (dia_vencimiento is null or dia_vencimiento between 1 and 31)),
  add constraint org_deudas_tasa_check check (tasa_interes between 0 and 1000),
  add constraint org_deudas_nro_tarjeta_check check (nro_tarjeta is null or nro_tarjeta ~ '^[0-9]{4}$'),
  add constraint org_deudas_tarjeta_check check (tipo <> 'tarjeta' or (linea_credito is not null and dia_cierre is not null and dia_vencimiento is not null and not debito_automatico));

-- Cuota de una deuda; en tarjetas, cada cuota es un ciclo de facturación (total = saldo_inicial + compras).
create table public.org_deuda_cuotas (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null,
  deuda_id uuid not null,
  numero integer not null check (numero >= 1),
  saldo_inicial numeric(20,6) not null default 0 check (saldo_inicial >= 0),
  compras numeric(20,6) not null default 0 check (compras >= 0),
  abonado numeric(20,6) not null default 0 check (abonado >= 0),
  interes numeric(20,6) not null default 0 check (interes >= 0),
  fecha_cierre date,
  fecha_vencimiento date not null,
  estado text not null default 'pendiente' check (estado in ('pendiente','cerrada','pagada')),
  cerrada_at timestamptz,
  created_at timestamptz not null default now(),
  constraint org_deuda_cuotas_espacio_id_id_key unique (espacio_id, id),
  constraint org_deuda_cuotas_numero_key unique (deuda_id, numero),
  constraint org_deuda_cuotas_deuda_fkey foreign key (espacio_id, deuda_id) references public.org_deudas(espacio_id, id),
  constraint org_deuda_cuotas_abonado_total_check check (abonado <= saldo_inicial + compras)
);
create index org_deuda_cuotas_deuda_idx on public.org_deuda_cuotas(espacio_id, deuda_id, numero);

create table public.org_deuda_compras (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null,
  deuda_id uuid not null,
  cuota_id uuid not null,
  concepto text not null check (length(trim(concepto)) between 1 and 160),
  monto numeric(20,6) not null check (monto > 0),
  fecha date not null default current_date,
  persona_id uuid not null references public.perfiles(id),
  anulada boolean not null default false,
  auditoria jsonb not null default '[]'::jsonb check (jsonb_typeof(auditoria) = 'array'),
  created_at timestamptz not null default now(),
  constraint org_deuda_compras_deuda_fkey foreign key (espacio_id, deuda_id) references public.org_deudas(espacio_id, id),
  constraint org_deuda_compras_cuota_fkey foreign key (espacio_id, cuota_id) references public.org_deuda_cuotas(espacio_id, id)
);
create index org_deuda_compras_cuota_idx on public.org_deuda_compras(espacio_id, cuota_id);

create table public.org_deuda_pagos (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null,
  deuda_id uuid not null,
  cuota_id uuid not null,
  operacion_id uuid not null,
  monto numeric(20,6) not null check (monto > 0),
  created_at timestamptz not null default now(),
  constraint org_deuda_pagos_operacion_key unique (operacion_id),
  constraint org_deuda_pagos_deuda_fkey foreign key (espacio_id, deuda_id) references public.org_deudas(espacio_id, id),
  constraint org_deuda_pagos_cuota_fkey foreign key (espacio_id, cuota_id) references public.org_deuda_cuotas(espacio_id, id),
  constraint org_deuda_pagos_operacion_fkey foreign key (espacio_id, operacion_id) references public.org_operaciones(espacio_id, id)
);

-- ---------------------------------------------------------------------------
-- Fechas del ciclo
-- ---------------------------------------------------------------------------
-- Próxima fecha con ese día del mes (recortado al último día) desde p_desde; estricto = posterior.
create function public.proximo_dia_mes_org(p_desde date, p_dia integer, p_estricto boolean default false)
returns date language plpgsql immutable set search_path = '' as $$
declare v_mes date := date_trunc('month', p_desde)::date; v_fecha date;
begin
  loop
    v_fecha := v_mes + (least(p_dia, extract(day from (v_mes + interval '1 month - 1 day'))::integer) - 1);
    if v_fecha > p_desde or (not p_estricto and v_fecha = p_desde) then return v_fecha; end if;
    v_mes := (v_mes + interval '1 month')::date;
  end loop;
end $$;

-- Sábado y domingo pasan al lunes siguiente (misma regla que ciclosTarjeta.ajustarDiaHabil).
create function public.dia_habil_org(p_fecha date)
returns date language sql immutable set search_path = '' as $$
  select case extract(dow from p_fecha)::integer when 6 then p_fecha + 2 when 0 then p_fecha + 1 else p_fecha end;
$$;

-- Cierra el ciclo abierto: saldo no pagado + interés pasa a un ciclo nuevo un mes después.
create function public.cerrar_ciclo_interno_org(p_espacio uuid, p_deuda uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_d public.org_deudas%rowtype; v_c public.org_deuda_cuotas%rowtype; v_pendiente numeric; v_interes numeric; v_cierre date; v_id uuid;
begin
  select * into v_d from public.org_deudas where espacio_id = p_espacio and id = p_deuda and tipo = 'tarjeta' and activa;
  if not found then raise exception 'Tarjeta inexistente' using errcode = '22023'; end if;
  select * into v_c from public.org_deuda_cuotas where deuda_id = p_deuda and estado = 'pendiente' order by numero desc limit 1 for update;
  if not found then raise exception 'La tarjeta no tiene un ciclo abierto' using errcode = '22023'; end if;
  v_pendiente := v_c.saldo_inicial + v_c.compras - v_c.abonado;
  v_interes := case when v_pendiente > 0 and v_d.tasa_interes > 0 then round(v_pendiente * v_d.tasa_interes / 100 / 12, case when v_d.moneda = 'PYG' then 0 else 2 end) else 0 end;
  update public.org_deuda_cuotas set estado = 'cerrada', interes = v_interes, cerrada_at = now() where id = v_c.id;
  v_cierre := public.proximo_dia_mes_org(coalesce(v_c.fecha_cierre, current_date), v_d.dia_cierre, true);
  insert into public.org_deuda_cuotas(espacio_id, deuda_id, numero, saldo_inicial, fecha_cierre, fecha_vencimiento)
    values(p_espacio, p_deuda, v_c.numero + 1, v_pendiente + v_interes, v_cierre,
      public.dia_habil_org(public.proximo_dia_mes_org(v_cierre, v_d.dia_vencimiento, true)))
    returning id into v_id;
  update public.org_deudas set fecha_vencimiento = (select fecha_vencimiento from public.org_deuda_cuotas where id = v_id) where id = p_deuda;
  return v_id;
end $$;

-- ---------------------------------------------------------------------------
-- RPC de tarjetas
-- ---------------------------------------------------------------------------
create function public.guardar_tarjeta_org(
  p_espacio_id_esperado uuid, p_id uuid, p_titulo text, p_linea numeric, p_dia_cierre integer, p_dia_vencimiento integer,
  p_tasa_interes numeric default 0, p_nro_tarjeta text default null, p_saldo_inicial numeric default 0, p_moneda text default 'PYG'
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_cierre date; v_pendiente numeric;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos', case when p_id is null then 'crear' else 'editar' end) then
    raise exception 'No tenés permiso para gestionar tarjetas' using errcode = '42501';
  end if;
  if nullif(trim(p_titulo),'') is null or length(trim(p_titulo)) > 120 then raise exception 'Ingresá el nombre de la tarjeta' using errcode = '22023'; end if;
  perform public.validar_importe_tasa_org(p_moneda, p_linea, case when p_moneda = 'PYG' then 1 else 2 end, 'linea_credito');
  if p_dia_cierre is null or p_dia_cierre not between 1 and 31 or p_dia_vencimiento is null or p_dia_vencimiento not between 1 and 31 then
    raise exception 'Indicá días de cierre y vencimiento entre 1 y 31' using errcode = '22023';
  end if;
  if p_tasa_interes is null or p_tasa_interes < 0 or p_tasa_interes > 1000 then raise exception 'Tasa de interés inválida' using errcode = '22023'; end if;
  if nullif(trim(p_nro_tarjeta),'') is not null and trim(p_nro_tarjeta) !~ '^[0-9]{4}$' then
    raise exception 'Indicá solo los últimos 4 dígitos de la tarjeta' using errcode = '22023';
  end if;
  if p_id is null then
    if coalesce(p_saldo_inicial,0) < 0 or coalesce(p_saldo_inicial,0) > p_linea then
      raise exception 'El saldo actual debe estar entre cero y la línea de crédito' using errcode = '22023';
    end if;
    v_cierre := public.proximo_dia_mes_org(current_date, p_dia_cierre);
    insert into public.org_deudas(espacio_id, titulo, monto, moneda, fecha_vencimiento, frecuencia, tipo, linea_credito, dia_cierre, dia_vencimiento, tasa_interes, nro_tarjeta, creado_por)
      values(p_espacio_id_esperado, trim(p_titulo), p_linea, p_moneda, public.dia_habil_org(public.proximo_dia_mes_org(v_cierre, p_dia_vencimiento, true)),
        'mensual', 'tarjeta', p_linea, p_dia_cierre, p_dia_vencimiento, p_tasa_interes, nullif(trim(p_nro_tarjeta),''), auth.uid())
      returning id into v_id;
    insert into public.org_deuda_cuotas(espacio_id, deuda_id, numero, saldo_inicial, fecha_cierre, fecha_vencimiento)
      select p_espacio_id_esperado, v_id, 1, coalesce(p_saldo_inicial,0), v_cierre, fecha_vencimiento from public.org_deudas where id = v_id;
  else
    perform 1 from public.org_deudas where espacio_id = p_espacio_id_esperado and id = p_id and tipo = 'tarjeta' and activa for update;
    if not found then raise exception 'Tarjeta inexistente' using errcode = '22023'; end if;
    select coalesce(sum(saldo_inicial + compras - abonado),0) into v_pendiente from public.org_deuda_cuotas where deuda_id = p_id and estado = 'pendiente';
    if p_linea < v_pendiente then raise exception 'La línea no puede ser menor al saldo actual de la tarjeta' using errcode = '22023'; end if;
    -- Los días nuevos rigen desde el próximo ciclo; la moneda no cambia con saldo.
    update public.org_deudas set titulo = trim(p_titulo), monto = p_linea, linea_credito = p_linea, dia_cierre = p_dia_cierre,
        dia_vencimiento = p_dia_vencimiento, tasa_interes = p_tasa_interes, nro_tarjeta = nullif(trim(p_nro_tarjeta),'')
      where id = p_id returning id into v_id;
  end if;
  return v_id;
end $$;

create function public.registrar_compra_tarjeta_org(p_espacio_id_esperado uuid, p_deuda_id uuid, p_concepto text, p_monto numeric, p_fecha date default current_date)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_d public.org_deudas%rowtype; v_c public.org_deuda_cuotas%rowtype; v_id uuid;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos','crear') then raise exception 'No tenés permiso para cargar compras' using errcode = '42501'; end if;
  select * into v_d from public.org_deudas where espacio_id = p_espacio_id_esperado and id = p_deuda_id and tipo = 'tarjeta' and activa for update;
  if not found then raise exception 'Tarjeta inexistente' using errcode = '22023'; end if;
  if nullif(trim(p_concepto),'') is null then raise exception 'Ingresá el concepto' using errcode = '22023'; end if;
  perform public.validar_importe_tasa_org(v_d.moneda, p_monto, case when v_d.moneda = 'PYG' then 1 else 2 end, 'compra_tarjeta');
  select * into v_c from public.org_deuda_cuotas where deuda_id = p_deuda_id and estado = 'pendiente' order by numero desc limit 1 for update;
  if not found then raise exception 'La tarjeta no tiene un ciclo abierto' using errcode = '22023'; end if;
  if v_c.saldo_inicial + v_c.compras - v_c.abonado + p_monto > v_d.linea_credito then
    raise exception 'La compra supera el disponible de la tarjeta' using errcode = '22023';
  end if;
  insert into public.org_deuda_compras(espacio_id, deuda_id, cuota_id, concepto, monto, fecha, persona_id)
    values(p_espacio_id_esperado, p_deuda_id, v_c.id, left(trim(p_concepto),160), p_monto, coalesce(p_fecha, current_date), auth.uid())
    returning id into v_id;
  update public.org_deuda_cuotas set compras = compras + p_monto where id = v_c.id;
  return v_id;
end $$;

-- Ajusta (p_nuevo_monto) o anula (null) una compra mientras su ciclo esté abierto; motivo obligatorio.
create function public.ajustar_compra_tarjeta_org(p_espacio_id_esperado uuid, p_compra_id uuid, p_motivo text, p_nuevo_monto numeric default null)
returns void language plpgsql security definer set search_path = '' as $$
declare v_k public.org_deuda_compras%rowtype; v_c public.org_deuda_cuotas%rowtype; v_d public.org_deudas%rowtype; v_delta numeric;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos','anular') then raise exception 'No tenés permiso para ajustar o anular este registro' using errcode = '42501'; end if;
  if nullif(trim(p_motivo),'') is null then raise exception 'Indicá el motivo.' using errcode = '22023'; end if;
  select * into v_k from public.org_deuda_compras where espacio_id = p_espacio_id_esperado and id = p_compra_id for update;
  if not found then raise exception 'Compra inexistente' using errcode = '22023'; end if;
  if v_k.anulada then raise exception 'Este registro ya fue anulado' using errcode = '23505'; end if;
  select * into v_d from public.org_deudas where id = v_k.deuda_id for update;
  select * into v_c from public.org_deuda_cuotas where id = v_k.cuota_id for update;
  if v_c.estado <> 'pendiente' then raise exception 'El ciclo de esta compra ya cerró; deshacé el cierre antes de ajustarla' using errcode = '22023'; end if;
  if p_nuevo_monto is not null then
    perform public.validar_importe_tasa_org(v_d.moneda, p_nuevo_monto, case when v_d.moneda = 'PYG' then 1 else 2 end, 'compra_tarjeta');
    if p_nuevo_monto = v_k.monto then raise exception 'Ingresá un monto válido.' using errcode = '22023'; end if;
  end if;
  v_delta := coalesce(p_nuevo_monto, 0) - v_k.monto;
  if v_c.compras + v_delta + v_c.saldo_inicial < v_c.abonado then
    raise exception 'El ciclo ya tiene pagos por encima del nuevo total' using errcode = '22023';
  end if;
  if v_delta > 0 and v_c.saldo_inicial + v_c.compras - v_c.abonado + v_delta > v_d.linea_credito then
    raise exception 'La compra supera el disponible de la tarjeta' using errcode = '22023';
  end if;
  update public.org_deuda_cuotas set compras = compras + v_delta where id = v_c.id;
  update public.org_deuda_compras set monto = coalesce(p_nuevo_monto, monto), anulada = p_nuevo_monto is null,
      auditoria = auditoria || jsonb_build_array(jsonb_build_object('accion', case when p_nuevo_monto is null then 'Anulado' else 'Ajustado' end,
        'actor', auth.uid(), 'motivo', trim(p_motivo), 'fecha', now(), 'montoAnterior', v_k.monto, 'montoNuevo', coalesce(p_nuevo_monto, 0)))
    where id = v_k.id;
end $$;

-- Pago de una cuota (en tarjetas, del ciclo abierto) desde una caja; queda en el libro.
create function public.pagar_cuota_deuda_org(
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
  perform public.validar_medio_org(p_medio_codigo);
  v_caja := coalesce(p_cuenta_id,
    (select c.id from public.org_cuentas c join public.espacio_miembros m on m.espacio_id = c.espacio_id and m.id = c.responsable_id
      where c.espacio_id = p_espacio_id_esperado and m.usuario_id = auth.uid() and c.activa order by c.created_at limit 1),
    public.caja_principal_org(p_espacio_id_esperado));
  if v_caja is null then raise exception 'Elegí la caja de pago' using errcode = '22023'; end if;
  v_tasa := case when v_d.moneda = 'PYG' then 1 else p_tasa_base end;
  perform public.validar_importe_tasa_org(v_d.moneda, p_importe, v_tasa, 'manual_confirmada');
  v_op := public.asentar_operacion_org(p_espacio_id_esperado, 'pago', p_idempotencia, v_hash, current_date,
    left(case when v_d.tipo = 'tarjeta' then 'Pago tarjeta · ' else 'Pago deuda · ' end || v_d.titulo, 160), p_medio_codigo, p_comprobante_nro);
  perform public.asentar_apunte_org(p_espacio_id_esperado, v_op, v_caja, -public.importe_en_caja_org(p_espacio_id_esperado, v_caja, p_importe * v_tasa));
  insert into public.org_deuda_pagos(espacio_id, deuda_id, cuota_id, operacion_id, monto) values(p_espacio_id_esperado, v_d.id, v_c.id, v_op, p_importe);
  update public.org_deuda_cuotas set abonado = abonado + p_importe where id = v_c.id;
  return v_op;
end $$;

create function public.cerrar_ciclo_tarjeta_org(p_espacio_id_esperado uuid, p_deuda_id uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos','editar') then raise exception 'No tenés permiso para cerrar el ciclo' using errcode = '42501'; end if;
  perform 1 from public.org_deudas where espacio_id = p_espacio_id_esperado and id = p_deuda_id for update;
  return public.cerrar_ciclo_interno_org(p_espacio_id_esperado, p_deuda_id);
end $$;

-- Cierre automático al cargar la pantalla: cierra todos los ciclos cuya fecha de cierre ya llegó.
-- Sin permiso de edición no hace nada (Solo ver no muta datos).
create function public.cerrar_ciclos_vencidos_org(p_espacio_id_esperado uuid)
returns integer language plpgsql security definer set search_path = '' as $$
declare v_deuda uuid; v_total integer := 0; v_vueltas integer := 0;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos','editar') then return 0; end if;
  loop
    select c.deuda_id into v_deuda from public.org_deuda_cuotas c join public.org_deudas d on d.id = c.deuda_id
      where c.espacio_id = p_espacio_id_esperado and c.estado = 'pendiente' and d.tipo = 'tarjeta' and d.activa and c.fecha_cierre <= current_date
      order by c.fecha_cierre limit 1;
    exit when v_deuda is null or v_vueltas >= 240;
    perform 1 from public.org_deudas where id = v_deuda for update;
    perform public.cerrar_ciclo_interno_org(p_espacio_id_esperado, v_deuda);
    v_total := v_total + 1; v_vueltas := v_vueltas + 1; v_deuda := null;
  end loop;
  return v_total;
end $$;

-- Reabre el último ciclo cerrado si el ciclo nuevo no tiene pagos; sus compras vuelven al ciclo reabierto.
create function public.deshacer_cierre_tarjeta_org(p_espacio_id_esperado uuid, p_deuda_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_abierto public.org_deuda_cuotas%rowtype; v_cerrado public.org_deuda_cuotas%rowtype;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos','editar') then raise exception 'No tenés permiso para deshacer el cierre' using errcode = '42501'; end if;
  perform 1 from public.org_deudas where espacio_id = p_espacio_id_esperado and id = p_deuda_id and tipo = 'tarjeta' and activa for update;
  if not found then raise exception 'Tarjeta inexistente' using errcode = '22023'; end if;
  select * into v_abierto from public.org_deuda_cuotas where deuda_id = p_deuda_id and estado = 'pendiente' order by numero desc limit 1 for update;
  select * into v_cerrado from public.org_deuda_cuotas where deuda_id = p_deuda_id and numero = v_abierto.numero - 1 and estado = 'cerrada' for update;
  if v_abierto.id is null or v_cerrado.id is null then raise exception 'No hay un cierre para deshacer' using errcode = '22023'; end if;
  if v_abierto.abonado > 0 then raise exception 'No se puede deshacer el cierre: el ciclo actual ya tiene pagos' using errcode = '22023'; end if;
  update public.org_deuda_compras set cuota_id = v_cerrado.id where cuota_id = v_abierto.id;
  update public.org_deuda_cuotas set estado = 'pendiente', interes = 0, cerrada_at = null, compras = compras + v_abierto.compras where id = v_cerrado.id;
  delete from public.org_deuda_cuotas where id = v_abierto.id;
  update public.org_deudas set fecha_vencimiento = v_cerrado.fecha_vencimiento where id = p_deuda_id;
end $$;

-- Las deudas fijas no operan tarjetas: pago y edición propios de cada tipo.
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
      where espacio_id = p_espacio_id_esperado and id = p_id and activa and tipo = 'fijo' returning id into v_id;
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
  if v_d.tipo = 'tarjeta' and exists (select 1 from public.org_deuda_cuotas where deuda_id = v_d.id and estado = 'pendiente' and saldo_inicial + compras - abonado > 0) then
    raise exception 'Pagá el saldo de la tarjeta antes de eliminarla' using errcode = '22023';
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
  if exists (select 1 from public.org_deuda_pagos pg join public.org_deuda_cuotas cu on cu.id = pg.cuota_id
      where pg.espacio_id = p_espacio_id_esperado and pg.operacion_id = v_o.id and cu.estado <> 'pendiente') then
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
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'operaciones', v_o.id, 'ajustar',
      jsonb_build_object('motivo', trim(p_motivo), 'monto_anterior', v_anterior, 'monto_nuevo', p_nuevo_importe, 'reemplazo', v_nueva));
  return v_nueva;
end $$;

-- ---------------------------------------------------------------------------
-- RLS y privilegios
-- ---------------------------------------------------------------------------
do $$ declare t text; begin
  foreach t in array array['org_deuda_cuotas','org_deuda_compras','org_deuda_pagos'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant all on public.%I to service_role', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('create policy "Sesión vigente %s" on public.%I as restrictive for all to authenticated using (public.sesion_auth_id() is not null) with check (public.sesion_auth_id() is not null)', t, t);
    execute format('create policy "Ver %s org" on public.%I for select to authenticated using (espacio_id = public.mi_espacio_id() and public.tiene_permiso(espacio_id, ''finanzas'', ''ver''))', t, t);
  end loop;
end $$;

revoke all on function
  public.proximo_dia_mes_org(date,integer,boolean), public.dia_habil_org(date), public.cerrar_ciclo_interno_org(uuid,uuid),
  public.guardar_tarjeta_org(uuid,uuid,text,numeric,integer,integer,numeric,text,numeric,text),
  public.registrar_compra_tarjeta_org(uuid,uuid,text,numeric,date), public.ajustar_compra_tarjeta_org(uuid,uuid,text,numeric),
  public.pagar_cuota_deuda_org(uuid,uuid,uuid,numeric,uuid,text,text,numeric),
  public.cerrar_ciclo_tarjeta_org(uuid,uuid), public.cerrar_ciclos_vencidos_org(uuid), public.deshacer_cierre_tarjeta_org(uuid,uuid)
from public, anon, authenticated;
grant execute on function
  public.guardar_tarjeta_org(uuid,uuid,text,numeric,integer,integer,numeric,text,numeric,text),
  public.registrar_compra_tarjeta_org(uuid,uuid,text,numeric,date), public.ajustar_compra_tarjeta_org(uuid,uuid,text,numeric),
  public.pagar_cuota_deuda_org(uuid,uuid,uuid,numeric,uuid,text,text,numeric),
  public.cerrar_ciclo_tarjeta_org(uuid,uuid), public.cerrar_ciclos_vencidos_org(uuid), public.deshacer_cierre_tarjeta_org(uuid,uuid)
to authenticated, service_role;
grant execute on function public.proximo_dia_mes_org(date,integer,boolean), public.dia_habil_org(date), public.cerrar_ciclo_interno_org(uuid,uuid) to service_role;
commit;
