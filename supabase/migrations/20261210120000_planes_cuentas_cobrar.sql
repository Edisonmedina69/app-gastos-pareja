begin;

create table public.cuentas_por_cobrar_planes (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null references public.espacios(id),
  tipo text not null check (tipo in ('cuotas','mensual')),
  monto_total numeric(20,6) not null check (monto_total > 0),
  cantidad_cuotas integer,
  dia_vencimiento integer not null check (dia_vencimiento between 1 and 31),
  activo boolean not null default true,
  creado_por uuid not null references public.perfiles(id),
  created_at timestamptz not null default now(),
  canceled_at timestamptz,
  constraint cuentas_por_cobrar_planes_cantidad_check check (
    (tipo = 'cuotas' and cantidad_cuotas between 1 and 120) or (tipo = 'mensual' and cantidad_cuotas is null)
  ),
  constraint cuentas_por_cobrar_planes_espacio_id_id_key unique (espacio_id, id)
);

alter table public.cuentas_por_cobrar
  add column plan_id uuid,
  add column tipo_plan text check (tipo_plan in ('cuotas','mensual')),
  add column numero_cuota integer,
  add column total_cuotas integer,
  add column plan_activo boolean not null default true,
  add constraint cuentas_por_cobrar_plan_fkey foreign key (espacio_id, plan_id)
    references public.cuentas_por_cobrar_planes(espacio_id, id),
  add constraint cuentas_por_cobrar_cuota_check check (
    (tipo_plan = 'cuotas' and numero_cuota between 1 and total_cuotas and total_cuotas between 1 and 120)
    or (tipo_plan is distinct from 'cuotas' and numero_cuota is null and total_cuotas is null)
  );
create index cuentas_por_cobrar_plan_idx on public.cuentas_por_cobrar(espacio_id, plan_id, numero_cuota);
alter table public.cuentas_por_cobrar_planes enable row level security;
revoke all on public.cuentas_por_cobrar_planes from public, anon, authenticated;
grant all on public.cuentas_por_cobrar_planes to service_role;

-- Convierte cadenas mensuales existentes en planes cancelables y conserva las facturas.
insert into public.cuentas_por_cobrar_planes(id, espacio_id, tipo, monto_total, dia_vencimiento, creado_por)
select c.id, c.espacio_id, 'mensual', c.monto, extract(day from c.fecha_vencimiento)::integer, c.creado_por
from public.cuentas_por_cobrar c
where c.frecuencia = 'mensual' and c.generada_por is null;

with recursive arbol(espacio_id, id, plan_id) as (
  select c.espacio_id, c.id, c.id
  from public.cuentas_por_cobrar c
  join public.cuentas_por_cobrar_planes p on p.espacio_id = c.espacio_id and p.id = c.id
  union all
  select hijo.espacio_id, hijo.id, arbol.plan_id
  from public.cuentas_por_cobrar hijo
  join arbol on hijo.espacio_id = arbol.espacio_id and hijo.generada_por = arbol.id
)
update public.cuentas_por_cobrar c
set plan_id = a.plan_id, tipo_plan = 'mensual', plan_activo = true
from arbol a where c.espacio_id = a.espacio_id and c.id = a.id;

create function public.crear_plan_cobro_org(
  p_espacio_id_esperado uuid, p_cliente_nombre text, p_concepto text, p_monto numeric,
  p_fecha_vencimiento date, p_tipo text, p_cantidad integer default null, p_moneda text default 'PYG'
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_plan uuid := gen_random_uuid(); v_base numeric; v_decimales integer; v_cuota numeric; v_dia integer;
  v_mes date; v_fecha date; i integer;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'ingresos','crear') then
    raise exception 'No tenés permiso para gestionar cuentas por cobrar' using errcode = '42501';
  end if;
  if p_tipo not in ('cuotas','mensual') then raise exception 'Tipo de plan inválido' using errcode = '22023'; end if;
  if p_fecha_vencimiento is null then raise exception 'Indicá el primer vencimiento' using errcode = '22023'; end if;
  if nullif(trim(p_cliente_nombre),'') is null then raise exception 'Ingresá la persona o cliente' using errcode = '22023'; end if;
  if nullif(trim(p_concepto),'') is null then raise exception 'Ingresá el concepto' using errcode = '22023'; end if;
  if p_tipo = 'cuotas' and (p_cantidad is null or p_cantidad < 1 or p_cantidad > 120) then
    raise exception 'La cantidad debe estar entre 1 y 120 cuotas' using errcode = '22023';
  end if;
  if p_tipo = 'mensual' and p_cantidad is not null then raise exception 'La mensualidad no lleva cantidad de cuotas' using errcode = '22023'; end if;
  v_decimales := case when p_moneda = 'PYG' then 0 else 2 end;
  perform public.validar_importe_tasa_org(p_moneda, p_monto, case when p_moneda = 'PYG' then 1 else 2 end, 'cuenta_por_cobrar');
  insert into public.cuentas_por_cobrar_planes(id, espacio_id, tipo, monto_total, cantidad_cuotas, dia_vencimiento, creado_por)
    values(v_plan, p_espacio_id_esperado, p_tipo, p_monto, p_cantidad, extract(day from p_fecha_vencimiento)::integer, auth.uid());
  if p_tipo = 'mensual' then
    insert into public.cuentas_por_cobrar(espacio_id, cliente_nombre, concepto, monto, moneda, fecha_vencimiento, frecuencia, creado_por, plan_id, tipo_plan)
      values(p_espacio_id_esperado, trim(p_cliente_nombre), trim(p_concepto), p_monto, p_moneda, p_fecha_vencimiento, 'mensual', auth.uid(), v_plan, 'mensual');
  else
    v_base := trunc(p_monto / p_cantidad, v_decimales);
    if v_base <= 0 then raise exception 'El total no alcanza para dividirlo en esa cantidad de cuotas' using errcode = '22023'; end if;
    v_dia := extract(day from p_fecha_vencimiento)::integer;
    for i in 1..p_cantidad loop
      v_mes := (date_trunc('month', p_fecha_vencimiento)::date + make_interval(months => i - 1));
      v_fecha := v_mes + least(v_dia, extract(day from (v_mes + interval '1 month - 1 day'))::integer) - 1;
      v_cuota := case when i = p_cantidad then p_monto - v_base * (p_cantidad - 1) else v_base end;
      insert into public.cuentas_por_cobrar(espacio_id, cliente_nombre, concepto, monto, moneda, fecha_vencimiento, frecuencia, creado_por, plan_id, tipo_plan, numero_cuota, total_cuotas)
        values(p_espacio_id_esperado, trim(p_cliente_nombre), trim(p_concepto), v_cuota, p_moneda, v_fecha, 'unica', auth.uid(), v_plan, 'cuotas', i, p_cantidad);
    end loop;
  end if;
  return v_plan;
end $$;

create function public.cancelar_plan_cobro_org(p_espacio_id_esperado uuid, p_plan_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'ingresos','editar') then
    raise exception 'No tenés permiso para cancelar mensualidades' using errcode = '42501';
  end if;
  update public.cuentas_por_cobrar_planes set activo = false, canceled_at = now()
  where espacio_id = p_espacio_id_esperado and id = p_plan_id and tipo = 'mensual' and activo;
  if not found then raise exception 'La mensualidad no existe o ya fue cancelada' using errcode = '22023'; end if;
  update public.cuentas_por_cobrar set plan_activo = false, updated_at = now()
  where espacio_id = p_espacio_id_esperado and plan_id = p_plan_id;
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'cuentas_por_cobrar_planes', p_plan_id, 'cancelar', '{}'::jsonb);
end $$;

-- Mantiene el cobro legado y evita crear otro mes cuando el plan nuevo fue cancelado.
create or replace function public.cobrar_cuenta_por_cobrar_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_id uuid, p_cuenta_id uuid default null,
  p_medio_codigo text default 'transferencia', p_comprobante_nro text default null, p_tasa_base numeric default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_cc public.cuentas_por_cobrar%rowtype; v_caja uuid; v_op uuid; v_importe numeric; v_tasa numeric; v_dia integer; v_mes date; v_proximo date;
  v_hash text := encode(extensions.digest(jsonb_build_array('cobrar_cxc',p_id,p_cuenta_id,p_medio_codigo,nullif(trim(p_comprobante_nro),''),p_tasa_base)::text,'sha256'),'hex');
begin
  perform public.validar_contexto(p_espacio_id_esperado);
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
  v_op := public.asentar_operacion_org(p_espacio_id_esperado, 'cobro', p_idempotencia, v_hash, current_date,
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

revoke all on function public.crear_plan_cobro_org(uuid,text,text,numeric,date,text,integer,text) from public, anon;
revoke all on function public.cancelar_plan_cobro_org(uuid,uuid) from public, anon;
grant execute on function public.crear_plan_cobro_org(uuid,text,text,numeric,date,text,integer,text) to authenticated, service_role;
grant execute on function public.cancelar_plan_cobro_org(uuid,uuid) to authenticated, service_role;

commit;
