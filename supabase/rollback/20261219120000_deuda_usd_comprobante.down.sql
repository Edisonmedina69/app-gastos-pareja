begin;

do $$
begin
  if exists(select 1 from public.org_deudas where comprobante_url is not null)
    or exists(select 1 from public.org_deuda_debitos) then
    raise exception 'El rollback dejaría huérfanos comprobantes o tasas. Migrá esos datos antes de revertir.';
  end if;
end $$;

drop function if exists public.guardar_deuda_con_comprobante_org(uuid,uuid,text,numeric,date,boolean,uuid,text,text,text);
drop function if exists public.debitar_deuda_org(uuid,uuid,uuid,numeric,text,timestamp);
drop table public.org_deuda_debitos;
alter table public.org_deudas drop column comprobante_url;

create or replace function public.puede_leer_adjunto_org(p_path text)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare v_espacio uuid;
begin
  if not public.org_adjunto_path_valido(p_path) or auth.uid() is null then return false; end if;
  v_espacio := split_part(p_path,'/',1)::uuid;
  return public.mi_espacio_id()=v_espacio and public.tiene_permiso(v_espacio,'finanzas','ver') and exists (
    select 1 from public.org_operaciones o where o.espacio_id=v_espacio and o.comprobante_url=p_path
    union all
    select 1 from public.org_evento_gastos g where g.espacio_id=v_espacio and g.comprobante_url=p_path
  );
exception when others then return false;
end $$;

create or replace function public.puede_borrar_adjunto_org(p_path text)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare v_espacio uuid; v_usuario uuid;
begin
  if not public.org_adjunto_path_valido(p_path) or auth.uid() is null then return false; end if;
  v_espacio := split_part(p_path,'/',1)::uuid;
  v_usuario := case when split_part(p_path,'/',2)='operaciones' then split_part(p_path,'/',3)::uuid else split_part(p_path,'/',4)::uuid end;
  return v_usuario=auth.uid() and public.mi_espacio_id()=v_espacio and not exists (select 1 from public.org_operaciones o where o.espacio_id=v_espacio and o.comprobante_url=p_path) and not exists (select 1 from public.org_evento_gastos g where g.espacio_id=v_espacio and g.comprobante_url=p_path);
exception when others then return false;
end $$;

create or replace function public.debitar_deuda_org(p_espacio_id_esperado uuid,p_idempotencia uuid,p_id uuid,p_tasa_base numeric default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_d public.org_deudas%rowtype; v_op uuid; v_tasa numeric;
  v_hash text := encode(extensions.digest(jsonb_build_array('debitar_deuda',p_id,p_tasa_base)::text,'sha256'),'hex');
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos','pagar') then raise exception 'No tenés permiso para debitar' using errcode = '42501'; end if;
  v_op := public.reintento_operacion_org(p_espacio_id_esperado, p_idempotencia, v_hash);
  if v_op is not null then return v_op; end if;
  select * into v_d from public.org_deudas where espacio_id = p_espacio_id_esperado and id = p_id and activa for update;
  if not found or not v_d.debito_automatico then raise exception 'La deuda no tiene débito automático' using errcode = '22023'; end if;
  if v_d.debito_movimiento_id is not null and v_d.estado_reposicion <> 'Recibido'
     and public.caja_principal_org(p_espacio_id_esperado) is distinct from v_d.caja_debito_id then
    raise exception 'Hay una reposición abierta para esta deuda' using errcode = '22023';
  end if;
  perform public.validar_pago_unico_periodo_org(p_espacio_id_esperado, v_d.debito_movimiento_id);
  v_tasa := case when v_d.moneda = 'PYG' then 1 else p_tasa_base end;
  perform public.validar_importe_tasa_org(v_d.moneda, v_d.monto, v_tasa, 'manual_confirmada');
  v_op := public.asentar_operacion_org(p_espacio_id_esperado, 'pago', p_idempotencia, v_hash, current_date, v_d.titulo, 'transferencia');
  perform public.asentar_apunte_org(p_espacio_id_esperado, v_op, v_d.caja_debito_id,
    -public.importe_en_caja_org(p_espacio_id_esperado, v_d.caja_debito_id, v_d.monto * v_tasa));
  update public.org_deudas set debito_movimiento_id = v_op, reposicion_movimiento_id = null, recepcion_movimiento_id = null,
      estado_reposicion = 'Pendiente',
      fecha_vencimiento = case when frecuencia = 'mensual' then (fecha_vencimiento + interval '1 month')::date else fecha_vencimiento end,
      activa = frecuencia = 'mensual'
    where id = v_d.id;
  return v_op;
end $$;

-- Las funciones restauradas conservan sus permisos (create or replace). Cuerpos idénticos a producción al 2/12/2026.

commit;
