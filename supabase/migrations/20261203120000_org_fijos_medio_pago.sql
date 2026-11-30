-- Etapa 1c de la unificación: medio de pago y datos de cuenta en deudas, y pago del mes con el monto real.
-- Igual que la parte familiar: cada gasto fijo, préstamo o tarjeta guarda su medio habitual y, si es transferencia,
-- el alias o el número de cuenta con titular y CI; el pago del mes registra el monto real de la factura.
-- Cambio deliberado: el pago sale de la caja elegida y queda en el libro (un pago por período, como hasta ahora).
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

alter table public.org_deudas
  add column medio_codigo text not null default 'transferencia',
  add column tipo_cuenta text,
  add column alias_cuenta text,
  add column nro_cuenta text,
  add column nombre_titular text,
  add column ci_titular text,
  add constraint org_deudas_tipo_cuenta_check check (tipo_cuenta is null or tipo_cuenta in ('alias','nro_cuenta')),
  add constraint org_deudas_datos_cuenta_check check (
    coalesce(length(alias_cuenta),0) <= 120 and coalesce(length(nro_cuenta),0) <= 60
    and coalesce(length(nombre_titular),0) <= 120 and coalesce(length(ci_titular),0) <= 30);

-- Medio habitual y datos de cuenta; fuera de transferencia no se guardan datos de cuenta.
create function public.actualizar_medio_pago_deuda_org(
  p_espacio_id_esperado uuid, p_id uuid, p_medio_codigo text, p_tipo_cuenta text default null, p_alias text default null,
  p_nro_cuenta text default null, p_nombre_titular text default null, p_ci_titular text default null
) returns void language plpgsql security definer set search_path = '' as $$
declare v_tipo text; v_titulo text;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos','editar') then raise exception 'No tenés permiso para editar el medio de pago' using errcode = '42501'; end if;
  perform public.validar_medio_org(p_medio_codigo);
  v_tipo := case when p_medio_codigo = 'transferencia' then nullif(trim(p_tipo_cuenta),'') end;
  if v_tipo is not null and v_tipo not in ('alias','nro_cuenta') then raise exception 'Tipo de cuenta inválido' using errcode = '22023'; end if;
  if length(trim(coalesce(p_alias,''))) > 120 or length(trim(coalesce(p_nro_cuenta,''))) > 60
     or length(trim(coalesce(p_nombre_titular,''))) > 120 or length(trim(coalesce(p_ci_titular,''))) > 30 then
    raise exception 'Datos de cuenta demasiado largos' using errcode = '22023';
  end if;
  update public.org_deudas set medio_codigo = p_medio_codigo, tipo_cuenta = v_tipo,
      alias_cuenta = case when v_tipo = 'alias' then nullif(trim(p_alias),'') end,
      nro_cuenta = case when v_tipo = 'nro_cuenta' then nullif(trim(p_nro_cuenta),'') end,
      nombre_titular = case when v_tipo = 'nro_cuenta' then nullif(trim(p_nombre_titular),'') end,
      ci_titular = case when v_tipo = 'nro_cuenta' then nullif(trim(p_ci_titular),'') end
    where espacio_id = p_espacio_id_esperado and id = p_id and activa returning titulo into v_titulo;
  if v_titulo is null then raise exception 'Deuda inexistente o archivada' using errcode = '22023'; end if;
end $$;

-- Pago del mes de un gasto fijo: monto real (por defecto el estimado), caja y medio elegidos.
drop function public.pagar_deuda_org(uuid,uuid,uuid,uuid,text,text,numeric);
create function public.pagar_deuda_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_id uuid, p_cuenta_id uuid default null,
  p_medio_codigo text default null, p_comprobante_nro text default null, p_tasa_base numeric default null,
  p_importe numeric default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_d public.org_deudas%rowtype; v_op uuid; v_tasa numeric; v_caja uuid; v_importe numeric; v_medio text;
  v_hash text := encode(extensions.digest(jsonb_build_array('pagar_deuda',p_id,p_cuenta_id,p_medio_codigo,nullif(trim(p_comprobante_nro),''),p_tasa_base,p_importe)::text,'sha256'),'hex');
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
  -- Sin medio indicado se usa el habitual del gasto fijo.
  v_medio := coalesce(nullif(trim(p_medio_codigo),''), v_d.medio_codigo);
  perform public.validar_medio_org(v_medio);
  v_caja := coalesce(p_cuenta_id, public.caja_principal_org(p_espacio_id_esperado));
  if v_caja is null then raise exception 'Elegí la caja de pago' using errcode = '22023'; end if;
  v_tasa := case when v_d.moneda = 'PYG' then 1 else p_tasa_base end;
  -- Monto real de la factura del mes (por defecto, el monto estimado).
  v_importe := coalesce(p_importe, v_d.monto);
  perform public.validar_importe_tasa_org(v_d.moneda, v_importe, v_tasa, 'manual_confirmada');
  v_op := public.asentar_operacion_org(p_espacio_id_esperado, 'pago', p_idempotencia, v_hash, current_date, v_d.titulo, v_medio, p_comprobante_nro);
  perform public.asentar_apunte_org(p_espacio_id_esperado, v_op, v_caja, -public.importe_en_caja_org(p_espacio_id_esperado, v_caja, v_importe * v_tasa));
  update public.org_deudas set debito_movimiento_id = v_op,
      fecha_vencimiento = case when frecuencia = 'mensual' then (fecha_vencimiento + interval '1 month')::date else fecha_vencimiento end,
      activa = frecuencia = 'mensual'
    where id = v_d.id;
  return v_op;
end $$;

revoke all on function public.pagar_deuda_org(uuid,uuid,uuid,uuid,text,text,numeric,numeric), public.actualizar_medio_pago_deuda_org(uuid,uuid,text,text,text,text,text,text) from public, anon, authenticated;
grant execute on function public.pagar_deuda_org(uuid,uuid,uuid,uuid,text,text,numeric,numeric), public.actualizar_medio_pago_deuda_org(uuid,uuid,text,text,text,text,text,text) to authenticated, service_role;
commit;
