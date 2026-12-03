begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

create or replace function public.registrar_movimiento_caja_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_tipo text, p_cuenta_id uuid, p_importe numeric,
  p_concepto text, p_medio_codigo text default 'transferencia', p_comprobante_nro text default null,
  p_tasa_base numeric default null, p_fecha_efectiva date default (now() at time zone 'America/Asuncion')::date, p_pedir_reposicion boolean default false
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid;
  v_hash text := encode(extensions.digest(jsonb_build_array('movimiento_caja',p_tipo,p_cuenta_id,p_importe,trim(p_concepto),p_medio_codigo,
    nullif(trim(p_comprobante_nro),''),p_tasa_base,coalesce(p_fecha_efectiva,(now() at time zone 'America/Asuncion')::date),coalesce(p_pedir_reposicion,false))::text,'sha256'),'hex');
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
  v_id := public.asentar_operacion_org(p_espacio_id_esperado, p_tipo, p_idempotencia, v_hash, coalesce(p_fecha_efectiva,(now() at time zone 'America/Asuncion')::date), p_concepto,
    p_medio_codigo, p_comprobante_nro, null, null, null, p_tipo = 'pago' and coalesce(p_pedir_reposicion,false));
  perform public.asentar_apunte_org(p_espacio_id_esperado, v_id, p_cuenta_id, case when p_tipo = 'pago' then -p_importe else p_importe end, p_tasa_base);
  return v_id;
end $$;
revoke all on function public.registrar_movimiento_caja_org(uuid,uuid,text,uuid,numeric,text,text,text,numeric,date,boolean) from public,anon,authenticated;
grant execute on function public.registrar_movimiento_caja_org(uuid,uuid,text,uuid,numeric,text,text,text,numeric,date,boolean) to authenticated,service_role;

notify pgrst, 'reload schema';
commit;
