begin;

-- El respaldo pertenece a la deuda, aunque todavía no exista un pago/movimiento.
alter table public.org_deudas add column comprobante_url text
  check (comprobante_url is null or (length(comprobante_url) <= 2048 and public.org_adjunto_path_valido(comprobante_url)));
create unique index org_deudas_comprobante_url_key on public.org_deudas(comprobante_url) where comprobante_url is not null;

create or replace function public.puede_leer_adjunto_org(p_path text)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare v_espacio uuid;
begin
  if not public.org_adjunto_path_valido(p_path) or auth.uid() is null then return false; end if;
  v_espacio := split_part(p_path,'/',1)::uuid;
  return public.mi_espacio_id()=v_espacio and public.tiene_permiso(v_espacio,'finanzas','ver') and (
    exists (select 1 from public.org_operaciones o where o.espacio_id=v_espacio and o.comprobante_url=p_path)
    or exists (select 1 from public.org_evento_gastos g where g.espacio_id=v_espacio and g.comprobante_url=p_path)
    or exists (select 1 from public.org_deudas d where d.espacio_id=v_espacio and d.comprobante_url=p_path)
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
  return v_usuario=auth.uid() and public.mi_espacio_id()=v_espacio
    and not exists (select 1 from public.org_operaciones o where o.espacio_id=v_espacio and o.comprobante_url=p_path)
    and not exists (select 1 from public.org_evento_gastos g where g.espacio_id=v_espacio and g.comprobante_url=p_path)
    and not exists (select 1 from public.org_deudas d where d.espacio_id=v_espacio and d.comprobante_url=p_path);
exception when others then return false;
end $$;

create function public.guardar_deuda_con_comprobante_org(
  p_espacio_id_esperado uuid, p_id uuid, p_titulo text, p_monto numeric, p_fecha_vencimiento date,
  p_debito_automatico boolean default false, p_caja_debito_id uuid default null,
  p_frecuencia text default 'mensual', p_moneda text default 'PYG', p_comprobante_url text default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_ruta text := nullif(trim(p_comprobante_url),'');
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos',case when p_id is null then 'crear' else 'editar' end) then
    raise exception 'No tenés permiso para gestionar deudas' using errcode='42501';
  end if;
  if nullif(trim(p_titulo),'') is null or length(trim(p_titulo))>120 then raise exception 'Indicá un concepto de hasta 120 caracteres' using errcode='22023'; end if;
  if p_fecha_vencimiento is null or p_frecuencia not in ('unica','mensual') then raise exception 'Fecha o frecuencia inválida' using errcode='22023'; end if;
  perform public.validar_importe_tasa_org(p_moneda,p_monto,case when p_moneda='PYG' then 1 else 2 end,'deuda');
  if coalesce(p_debito_automatico,false) and not exists (
    select 1 from public.org_cuentas where espacio_id=p_espacio_id_esperado and id=p_caja_debito_id and activa
  ) then raise exception '¿De qué caja se debita? Elegí una caja activa' using errcode='22023'; end if;
  if v_ruta is not null and (
    not public.org_adjunto_path_valido(v_ruta)
    or split_part(v_ruta,'/',1)<>p_espacio_id_esperado::text
    or split_part(v_ruta,'/',2)<>'operaciones'
    or split_part(v_ruta,'/',3)<>auth.uid()::text
    or not public.puede_subir_adjunto_org(v_ruta)
    or not exists(select 1 from storage.objects where bucket_id='org-adjuntos' and name=v_ruta)
  ) then raise exception 'El comprobante no existe o no tenés permiso para adjuntarlo' using errcode='42501'; end if;
  if v_ruta is not null and (
    exists(select 1 from public.org_operaciones where comprobante_url=v_ruta)
    or exists(select 1 from public.org_evento_gastos where comprobante_url=v_ruta)
    or exists(select 1 from public.org_deudas where comprobante_url=v_ruta and id is distinct from p_id)
  ) then raise exception 'Ese archivo ya está adjunto a otro registro' using errcode='23505'; end if;
  if p_id is null then
    insert into public.org_deudas(espacio_id,titulo,monto,moneda,fecha_vencimiento,frecuencia,debito_automatico,caja_debito_id,creado_por,comprobante_url)
      values(p_espacio_id_esperado,trim(p_titulo),p_monto,p_moneda,p_fecha_vencimiento,p_frecuencia,
        coalesce(p_debito_automatico,false),case when p_debito_automatico then p_caja_debito_id end,auth.uid(),v_ruta)
      returning id into v_id;
  else
    update public.org_deudas set titulo=trim(p_titulo),monto=p_monto,moneda=p_moneda,fecha_vencimiento=p_fecha_vencimiento,
      frecuencia=p_frecuencia,debito_automatico=coalesce(p_debito_automatico,false),
      caja_debito_id=case when p_debito_automatico then p_caja_debito_id end,
      comprobante_url=coalesce(v_ruta,comprobante_url)
      where espacio_id=p_espacio_id_esperado and id=p_id and activa returning id into v_id;
    if v_id is null then raise exception 'Deuda inexistente' using errcode='22023'; end if;
  end if;
  return v_id;
end $$;

-- El tipo y tasa originales de cada débito quedan guardados, aunque la caja se lleve en PYG.
create table public.org_deuda_debitos (
  espacio_id uuid not null,
  deuda_id uuid not null,
  operacion_id uuid not null,
  importe numeric(20,6) not null check (importe > 0),
  moneda text not null check (moneda in ('PYG','USD','BRL')),
  tasa_base numeric(20,8) not null check (tasa_base > 0),
  fecha_tasa date not null,
  created_at timestamptz not null default now(),
  primary key (espacio_id,operacion_id),
  foreign key (espacio_id,deuda_id) references public.org_deudas(espacio_id,id),
  foreign key (espacio_id,operacion_id) references public.org_operaciones(espacio_id,id)
);
create index org_deuda_debitos_deuda_fecha_idx on public.org_deuda_debitos(espacio_id,deuda_id,fecha_tasa desc);
alter table public.org_deuda_debitos add column fuente_tasa text not null default 'Manual' check (fuente_tasa in ('MaxiCambios','Manual'));
-- Fecha y hora que informa el proveedor (dolar.melizeche.com), interpretada en hora de Paraguay.
alter table public.org_deuda_debitos add column cotizacion_actualizada timestamptz;
alter table public.org_deuda_debitos add constraint org_deuda_debitos_fuente_actualizada_check
  check ((fuente_tasa='MaxiCambios') = (cotizacion_actualizada is not null));
alter table public.org_deuda_debitos enable row level security;
create policy org_deuda_debitos_leer on public.org_deuda_debitos for select to authenticated
  using (espacio_id=public.mi_espacio_id() and public.tiene_permiso(espacio_id,'finanzas','ver'));
revoke all on table public.org_deuda_debitos from public,anon,authenticated;
grant select on table public.org_deuda_debitos to authenticated;
-- Explícito: en producción service_role ya lo tenía por los privilegios predeterminados de Supabase.
grant all on table public.org_deuda_debitos to service_role;

create or replace function public.debitar_deuda_org(p_espacio_id_esperado uuid,p_idempotencia uuid,p_id uuid,p_tasa_base numeric default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_d public.org_deudas%rowtype; v_op uuid; v_tasa numeric;
  v_hash text := encode(extensions.digest(jsonb_build_array('debitar_deuda',p_id,p_tasa_base)::text,'sha256'),'hex');
begin
  perform public.validar_contexto(p_espacio_id_esperado);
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
  perform public.validar_pago_unico_periodo_org(p_espacio_id_esperado,v_d.debito_movimiento_id);
  v_tasa:=case when v_d.moneda='PYG' then 1 else p_tasa_base end;
  perform public.validar_importe_tasa_org(v_d.moneda,v_d.monto,v_tasa,'manual_confirmada');
  v_op:=public.asentar_operacion_org(p_espacio_id_esperado,'pago',p_idempotencia,v_hash,(now() at time zone 'America/Asuncion')::date,v_d.titulo,'transferencia');
  perform public.asentar_apunte_org(p_espacio_id_esperado,v_op,v_d.caja_debito_id,
    -public.importe_en_caja_org(p_espacio_id_esperado,v_d.caja_debito_id,v_d.monto*v_tasa));
  insert into public.org_deuda_debitos(espacio_id,deuda_id,operacion_id,importe,moneda,tasa_base,fecha_tasa)
    values(p_espacio_id_esperado,v_d.id,v_op,v_d.monto,v_d.moneda,v_tasa,(now() at time zone 'America/Asuncion')::date);
  update public.org_deudas set debito_movimiento_id=v_op,reposicion_movimiento_id=null,recepcion_movimiento_id=null,
      estado_reposicion='Pendiente',
      fecha_vencimiento=case when frecuencia='mensual' then (fecha_vencimiento+interval '1 month')::date else fecha_vencimiento end,
      activa=frecuencia='mensual'
    where id=v_d.id;
  return v_op;
end $$;

-- Variante para el cliente nuevo: conserva el proveedor y la fecha/hora de la cotización junto a la tasa fijada.
-- La fuente (dolar.melizeche.com) informa un único valor de MaxiCambios, sin sucursal.
create or replace function public.debitar_deuda_org(
  p_espacio_id_esperado uuid,p_idempotencia uuid,p_id uuid,p_tasa_base numeric,
  p_fuente_tasa text,p_cotizacion_actualizada timestamp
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
  v_hash:=encode(extensions.digest(jsonb_build_array('debitar_deuda',p_id,p_tasa_base,v_fuente,v_actualizada)::text,'sha256'),'hex');
  perform public.validar_contexto(p_espacio_id_esperado);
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
  perform public.validar_pago_unico_periodo_org(p_espacio_id_esperado,v_d.debito_movimiento_id);
  v_tasa:=case when v_d.moneda='PYG' then 1 else p_tasa_base end;
  perform public.validar_importe_tasa_org(v_d.moneda,v_d.monto,v_tasa,'manual_confirmada');
  v_op:=public.asentar_operacion_org(p_espacio_id_esperado,'pago',p_idempotencia,v_hash,(now() at time zone 'America/Asuncion')::date,v_d.titulo,'transferencia');
  perform public.asentar_apunte_org(p_espacio_id_esperado,v_op,v_d.caja_debito_id,
    -public.importe_en_caja_org(p_espacio_id_esperado,v_d.caja_debito_id,v_d.monto*v_tasa));
  insert into public.org_deuda_debitos(espacio_id,deuda_id,operacion_id,importe,moneda,tasa_base,fecha_tasa,fuente_tasa,cotizacion_actualizada)
    values(p_espacio_id_esperado,v_d.id,v_op,v_d.monto,v_d.moneda,v_tasa,(now() at time zone 'America/Asuncion')::date,
      case when v_d.moneda='PYG' then 'Manual' else v_fuente end,case when v_d.moneda='PYG' then null else v_actualizada end);
  update public.org_deudas set debito_movimiento_id=v_op,reposicion_movimiento_id=null,recepcion_movimiento_id=null,
      estado_reposicion='Pendiente',
      fecha_vencimiento=case when frecuencia='mensual' then (fecha_vencimiento+interval '1 month')::date else fecha_vencimiento end,
      activa=frecuencia='mensual'
    where id=v_d.id;
  return v_op;
end $$;

revoke all on function public.guardar_deuda_con_comprobante_org(uuid,uuid,text,numeric,date,boolean,uuid,text,text,text) from public,anon,authenticated;
grant execute on function public.guardar_deuda_con_comprobante_org(uuid,uuid,text,numeric,date,boolean,uuid,text,text,text) to authenticated,service_role;
revoke all on function public.debitar_deuda_org(uuid,uuid,uuid,numeric,text,timestamp) from public,anon,authenticated;
grant execute on function public.debitar_deuda_org(uuid,uuid,uuid,numeric,text,timestamp) to authenticated,service_role;

-- puede_leer_adjunto_org, puede_borrar_adjunto_org y debitar_deuda_org(4 args) conservan sus permisos (create or replace).

commit;
