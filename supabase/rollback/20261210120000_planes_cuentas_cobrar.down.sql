begin;

-- Cualquier mensualidad cancelada se deja como cobro único pendiente/cobrado;
-- así una reversión del código no la reactiva accidentalmente.
update public.cuentas_por_cobrar
set frecuencia = 'unica', updated_at = now()
where tipo_plan = 'mensual' and not plan_activo and frecuencia = 'mensual';

-- Restaura el comportamiento de cobro previo a los planes.
create or replace function public.cobrar_cuenta_por_cobrar_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_id uuid, p_cuenta_id uuid default null,
  p_medio_codigo text default 'transferencia', p_comprobante_nro text default null, p_tasa_base numeric default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_cc public.cuentas_por_cobrar%rowtype; v_caja uuid; v_op uuid; v_importe numeric; v_tasa numeric;
  v_hash text := encode(extensions.digest(jsonb_build_array('cobrar_cxc',p_id,p_cuenta_id,p_medio_codigo,nullif(trim(p_comprobante_nro),''),p_tasa_base)::text,'sha256'),'hex');
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not public.tiene_permiso(p_espacio_id_esperado,'ingresos','cobrar') then
    raise exception 'No tenés permiso para cobrar' using errcode = '42501';
  end if;
  v_op := public.reintento_operacion_org(p_espacio_id_esperado, p_idempotencia, v_hash);
  if v_op is not null then return v_op; end if;
  select * into v_cc from public.cuentas_por_cobrar where espacio_id = p_espacio_id_esperado and id = p_id for update;
  if not found then raise exception 'Cuenta por cobrar inexistente' using errcode = '22023'; end if;
  if v_cc.estado <> 'pendiente' then raise exception 'Esta cuenta ya fue cobrada' using errcode = '23505'; end if;
  perform public.validar_medio_org(p_medio_codigo);
  v_caja := coalesce(p_cuenta_id, public.caja_principal_org(p_espacio_id_esperado));
  if v_caja is null then raise exception 'Elegí la caja destino' using errcode = '22023'; end if;
  -- Importe a PYG con la tasa confirmada y luego a la unidad de la caja.
  v_tasa := case when v_cc.moneda = 'PYG' then 1 else p_tasa_base end;
  perform public.validar_importe_tasa_org(v_cc.moneda, v_cc.monto, v_tasa, 'manual_confirmada');
  v_importe := public.importe_en_caja_org(p_espacio_id_esperado, v_caja, v_cc.monto * v_tasa);
  v_op := public.asentar_operacion_org(p_espacio_id_esperado, 'cobro', p_idempotencia, v_hash, current_date,
    left(v_cc.cliente_nombre || ' · ' || v_cc.concepto, 160), p_medio_codigo, p_comprobante_nro);
  perform public.asentar_apunte_org(p_espacio_id_esperado, v_op, v_caja, v_importe);
  update public.cuentas_por_cobrar set estado = 'cobrado', movimiento_id = v_op, updated_at = now() where id = v_cc.id;
  if v_cc.frecuencia = 'mensual' then
    insert into public.cuentas_por_cobrar(espacio_id, cliente_nombre, concepto, monto, moneda, fecha_vencimiento, frecuencia, generada_por, creado_por)
      values(v_cc.espacio_id, v_cc.cliente_nombre, v_cc.concepto, v_cc.monto, v_cc.moneda, (v_cc.fecha_vencimiento + interval '1 month')::date, 'mensual', v_cc.id, auth.uid());
  end if;
  return v_op;
end $$;

drop function public.cancelar_plan_cobro_org(uuid,uuid);
drop function public.crear_plan_cobro_org(uuid,text,text,numeric,date,text,integer,text);
drop index public.cuentas_por_cobrar_plan_idx;
alter table public.cuentas_por_cobrar
  drop constraint cuentas_por_cobrar_plan_fkey,
  drop constraint cuentas_por_cobrar_cuota_check,
  drop column plan_id,
  drop column tipo_plan,
  drop column numero_cuota,
  drop column total_cuotas,
  drop column plan_activo;
drop table public.cuentas_por_cobrar_planes;

commit;
