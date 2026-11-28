-- Issues #41–#45: organización unificada (perfiles, cajas, gasto rápido), cuentas por cobrar,
-- débito automático con reposición, eventos con OK y auditoría con motivo obligatorio.
-- El libro (org_operaciones/org_apuntes) sigue inmutable: ajustar = revertir + reemplazar.
-- Las deudas de organización viven en org_deudas porque deudas_maestras es solo de hogar
-- (política restrictiva "Solo hogar activo" y trigger validar_escritura_hogar).
-- Decisión del producto: gasto rápido, cobros, reposiciones y transferencias de eventos
-- aceptan nro. de comprobante opcional; no exigen comprobante privado verificado.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

-- ---------------------------------------------------------------------------
-- #41 Perfiles, fotos y cajas múltiples
-- ---------------------------------------------------------------------------
create function public.foto_valida_org(p_foto text)
returns boolean language sql immutable set search_path = '' as $$
  select p_foto is null or (length(p_foto) <= 200000 and (
    p_foto ~ '^https://[^\s]+$' or p_foto ~ '^data:image/(png|jpeg|webp|gif);base64,[A-Za-z0-9+/=]+$'));
$$;

alter table public.perfiles
  add column apodo text,
  add column foto_url text,
  add constraint perfiles_apodo_check check (apodo is null or length(trim(apodo)) between 1 and 40),
  add constraint perfiles_foto_url_check check (public.foto_valida_org(foto_url));

alter table public.espacios
  add column foto_url text,
  add constraint espacios_foto_url_check check (public.foto_valida_org(foto_url));

alter table public.org_cuentas
  alter column moneda set default 'PYG',
  add column es_principal boolean not null default false,
  add column responsable_id uuid,
  add column tasa_base numeric(20,10) not null default 1,
  add constraint org_cuentas_tasa_base_check check (tasa_base > 0),
  add constraint org_cuentas_responsable_fkey foreign key (espacio_id, responsable_id)
    references public.espacio_miembros(espacio_id, id);
create unique index org_cuentas_una_principal on public.org_cuentas(espacio_id) where es_principal and activa;

-- Detalle legible de cada operación (se fija al insertar; el trigger de inmutabilidad lo protege).
alter table public.org_operaciones
  add column concepto text,
  add column medio_codigo text,
  add column comprobante_nro text,
  add column persona_id uuid references public.perfiles(id),
  add column reemplaza_a uuid,
  add column pedir_reposicion boolean not null default false,
  add constraint org_operaciones_concepto_check check (concepto is null or length(trim(concepto)) between 1 and 160),
  add constraint org_operaciones_comprobante_nro_check check (comprobante_nro is null or length(trim(comprobante_nro)) <= 60),
  add constraint org_operaciones_reemplaza_fkey foreign key (espacio_id, reemplaza_a) references public.org_operaciones(espacio_id, id);

create or replace view public.org_saldos_cuentas
with (security_invoker = true) as
select
  c.id,
  c.espacio_id,
  c.nombre,
  c.tipo,
  c.moneda,
  c.titular_miembro_id,
  p.nombre as titular_nombre,
  c.referencia,
  c.activa,
  c.created_at,
  coalesce(sum(a.importe_firmado), 0)::numeric(20,6) as saldo,
  coalesce(sum(a.importe_base_firmado), 0)::numeric(20,6) as saldo_base_historico,
  count(a.id)::integer as cantidad_movimientos,
  c.es_principal,
  c.responsable_id,
  mr.usuario_id as responsable_usuario_id,
  pr.nombre as responsable_nombre,
  c.tasa_base
from public.org_cuentas c
left join public.espacio_miembros m on m.espacio_id = c.espacio_id and m.id = c.titular_miembro_id
left join public.perfiles p on p.id = m.usuario_id
left join public.espacio_miembros mr on mr.espacio_id = c.espacio_id and mr.id = c.responsable_id
left join public.perfiles pr on pr.id = mr.usuario_id
left join public.org_apuntes a on a.espacio_id = c.espacio_id and a.cuenta_id = c.id
where c.espacio_id = public.mi_espacio_id()
  and public.tiene_permiso(c.espacio_id, 'finanzas', 'ver')
  and public.tiene_permiso(c.espacio_id, 'cuentas', 'ver')
group by c.id, p.nombre, mr.usuario_id, pr.nombre;

-- Un movimiento por operación: apunte principal (salida o único) y contrapartida si existe.
create view public.org_movimientos_caja
with (security_invoker = true) as
select
  o.id, o.espacio_id, o.tipo, o.fecha_efectiva, o.registrado_por, o.persona_id,
  pe.nombre as persona_nombre, o.concepto, o.medio_codigo, o.comprobante_nro, o.motivo,
  o.reversa_de, o.reemplaza_a, o.pedir_reposicion, o.created_at,
  ap.cuenta_id, ap.importe_firmado, ap.importe_base_firmado,
  dest.cuenta_id as cuenta_destino_id, dest.importe_firmado as importe_destino,
  exists(select 1 from public.org_operaciones r where r.espacio_id = o.espacio_id and r.reversa_de = o.id) as anulado
from public.org_operaciones o
left join public.perfiles pe on pe.id = coalesce(o.persona_id, o.registrado_por)
left join lateral (
  select a.cuenta_id, a.importe_firmado, a.importe_base_firmado from public.org_apuntes a
  where a.espacio_id = o.espacio_id and a.operacion_id = o.id
  order by (a.importe_firmado > 0), a.created_at, a.id limit 1
) ap on true
left join lateral (
  select a.cuenta_id, a.importe_firmado from public.org_apuntes a
  where a.espacio_id = o.espacio_id and a.operacion_id = o.id and a.importe_firmado > 0
    and o.tipo = 'transferencia' and a.cuenta_id is distinct from ap.cuenta_id
  order by a.created_at, a.id limit 1
) dest on true
where o.espacio_id = public.mi_espacio_id()
  and public.tiene_permiso(o.espacio_id, 'finanzas', 'ver');

-- ---------------------------------------------------------------------------
-- Ayudantes internos (sin EXECUTE para clientes)
-- ---------------------------------------------------------------------------
create function public.clave_derivada_org(p_clave uuid, p_sufijo text)
returns uuid language sql immutable set search_path = '' as $$
  select md5(p_clave::text || ':' || p_sufijo)::uuid;
$$;

create function public.validar_medio_org(p_codigo text)
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if p_codigo is null or not exists (
    select 1 from public.catalogos_sistema where grupo = 'medio_pago' and codigo = p_codigo and activo
  ) then raise exception 'Medio de pago no disponible' using errcode = '23514'; end if;
end $$;

create function public.saldo_cuenta_org(p_espacio uuid, p_cuenta uuid)
returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce(sum(importe_firmado), 0) from public.org_apuntes where espacio_id = p_espacio and cuenta_id = p_cuenta;
$$;

create function public.caja_principal_org(p_espacio uuid)
returns uuid language sql stable security definer set search_path = '' as $$
  select id from public.org_cuentas where espacio_id = p_espacio and es_principal and activa;
$$;

create function public.miembro_actual_org(p_espacio uuid)
returns uuid language sql stable security definer set search_path = '' as $$
  select id from public.espacio_miembros where espacio_id = p_espacio and usuario_id = auth.uid() and activo;
$$;

-- Inserta la cabecera; si la clave ya existe con el mismo hash devuelve la operación previa.
create function public.asentar_operacion_org(
  p_espacio uuid, p_tipo text, p_clave uuid, p_hash text, p_fecha date, p_concepto text,
  p_medio text default null, p_comprobante text default null, p_persona uuid default null,
  p_motivo text default null, p_reemplaza_a uuid default null, p_pedir_reposicion boolean default false
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  insert into public.org_operaciones(espacio_id, tipo, fecha_efectiva, registrado_por, idempotencia, solicitud_hash,
      motivo, concepto, medio_codigo, comprobante_nro, persona_id, reemplaza_a, pedir_reposicion)
    values(p_espacio, p_tipo, coalesce(p_fecha, current_date), auth.uid(), p_clave, p_hash,
      nullif(trim(p_motivo),''), nullif(trim(p_concepto),''), p_medio, nullif(trim(p_comprobante),''),
      coalesce(p_persona, auth.uid()), p_reemplaza_a, coalesce(p_pedir_reposicion,false))
    returning id into v_id;
  return v_id;
end $$;

-- Apunte en la moneda de la caja; la tasa sale de la caja salvo confirmación explícita.
create function public.asentar_apunte_org(p_espacio uuid, p_operacion uuid, p_cuenta uuid, p_importe_firmado numeric, p_tasa numeric default null)
returns void language plpgsql security definer set search_path = '' as $$
declare v_c public.org_cuentas%rowtype; v_tasa numeric;
begin
  select * into v_c from public.org_cuentas where espacio_id = p_espacio and id = p_cuenta;
  if not found then raise exception 'La caja no pertenece a la organización activa' using errcode = '23514'; end if;
  if not v_c.activa then raise exception 'La caja está desactivada' using errcode = '22023'; end if;
  if p_importe_firmado is null or p_importe_firmado = 0 then raise exception 'El importe debe ser mayor a cero' using errcode = '22023'; end if;
  v_tasa := case when v_c.moneda = 'PYG' then 1 else coalesce(p_tasa, v_c.tasa_base) end;
  perform public.validar_importe_tasa_org(v_c.moneda, abs(p_importe_firmado), v_tasa, 'tasa_caja');
  insert into public.org_apuntes(espacio_id, operacion_id, cuenta_id, importe_firmado, tasa_base, importe_base_firmado, fuente_tasa)
    values(p_espacio, p_operacion, p_cuenta, p_importe_firmado, v_tasa, round(p_importe_firmado * v_tasa, 6), 'tasa_caja');
end $$;

-- Convierte un importe en PYG a la unidad de la caja con su precisión.
create function public.importe_en_caja_org(p_espacio uuid, p_cuenta uuid, p_importe_pyg numeric)
returns numeric language plpgsql stable security definer set search_path = '' as $$
declare v_c public.org_cuentas%rowtype;
begin
  select * into v_c from public.org_cuentas where espacio_id = p_espacio and id = p_cuenta;
  if not found then raise exception 'La caja no pertenece a la organización activa' using errcode = '23514'; end if;
  if v_c.moneda = 'PYG' then return round(p_importe_pyg, 0); end if;
  if v_c.tasa_base <= 1 then raise exception 'Confirmá la cotización de la caja %', v_c.nombre using errcode = '22023'; end if;
  return round(p_importe_pyg / v_c.tasa_base, 2);
end $$;

create function public.revertir_operacion_caja_org(p_espacio uuid, p_clave uuid, p_operacion uuid, p_motivo text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_hash text := encode(extensions.digest(jsonb_build_array('revertir_caja',p_operacion,trim(p_motivo))::text,'sha256'),'hex');
begin
  v_id := public.reintento_operacion_org(p_espacio, p_clave, v_hash);
  if v_id is not null then return v_id; end if;
  if exists (select 1 from public.org_operaciones where espacio_id = p_espacio and reversa_de = p_operacion) then
    raise exception 'Este registro ya fue anulado' using errcode = '23505';
  end if;
  insert into public.org_operaciones(espacio_id, tipo, fecha_efectiva, registrado_por, idempotencia, solicitud_hash, reversa_de, motivo, concepto, persona_id)
    select p_espacio, 'reversion', current_date, auth.uid(), p_clave, v_hash, o.id, trim(p_motivo), o.concepto, auth.uid()
    from public.org_operaciones o where o.espacio_id = p_espacio and o.id = p_operacion
    returning id into v_id;
  insert into public.org_apuntes(espacio_id, operacion_id, cuenta_id, importe_firmado, tasa_base, importe_base_firmado, fuente_tasa, fecha_tasa)
    select espacio_id, v_id, cuenta_id, -importe_firmado, tasa_base, -importe_base_firmado, fuente_tasa, fecha_tasa
    from public.org_apuntes where espacio_id = p_espacio and operacion_id = p_operacion;
  return v_id;
end $$;

-- ---------------------------------------------------------------------------
-- #41 RPC: perfil, foto de organización, equipo y cajas
-- ---------------------------------------------------------------------------
create function public.actualizar_perfil_org(
  p_espacio_id_esperado uuid, p_nombre text, p_apodo text default null, p_foto_url text default null,
  p_foto_espacio_url text default null, p_cambiar_foto_espacio boolean default false
) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if nullif(trim(p_nombre),'') is null or length(trim(p_nombre)) > 80 then
    raise exception 'Ingresá tu nombre (hasta 80 caracteres)' using errcode = '22023';
  end if;
  if not public.foto_valida_org(nullif(p_foto_url,'')) or not public.foto_valida_org(nullif(p_foto_espacio_url,'')) then
    raise exception 'La foto no es válida o es muy pesada' using errcode = '22023';
  end if;
  update public.perfiles set nombre = trim(p_nombre), apodo = nullif(trim(p_apodo),''), foto_url = nullif(p_foto_url,'')
    where id = auth.uid();
  if coalesce(p_cambiar_foto_espacio,false) then
    if not public.es_admin_espacio(p_espacio_id_esperado) then
      raise exception 'Solo admin puede cambiar la foto de la organización' using errcode = '42501';
    end if;
    update public.espacios set foto_url = nullif(p_foto_espacio_url,'') where id = p_espacio_id_esperado;
  end if;
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'perfiles', auth.uid(), 'actualizar',
      jsonb_build_object('nombre', trim(p_nombre), 'apodo', nullif(trim(p_apodo),''), 'foto_espacio', coalesce(p_cambiar_foto_espacio,false)));
end $$;

create function public.listar_equipo_org(p_espacio_id uuid)
returns table(id uuid, usuario_id uuid, nombre text, apodo text, foto_url text, rol_plantilla text, activo boolean)
language sql stable security definer set search_path = '' as $$
  select m.id, m.usuario_id, p.nombre, p.apodo, p.foto_url, m.rol_plantilla, m.activo
  from public.espacio_miembros m join public.perfiles p on p.id = m.usuario_id
  where m.espacio_id = p_espacio_id and p_espacio_id = public.mi_espacio_id()
    and (public.tiene_permiso(p_espacio_id,'finanzas','ver') or public.es_admin_espacio(p_espacio_id))
    and (m.activo or public.es_admin_espacio(p_espacio_id))
  order by m.created_at, m.id;
$$;

create function public.obtener_foto_espacio_org(p_espacio_id uuid)
returns text language sql stable security definer set search_path = '' as $$
  select e.foto_url from public.espacios e
  where e.id = p_espacio_id and p_espacio_id = public.mi_espacio_id() and public.miembro_actual_org(p_espacio_id) is not null;
$$;

create function public.configurar_caja_org(
  p_espacio_id_esperado uuid, p_cuenta_id uuid, p_es_principal boolean default null,
  p_responsable_miembro_id uuid default null, p_quitar_responsable boolean default false, p_tasa_base numeric default null
) returns void language plpgsql security definer set search_path = '' as $$
declare v_c public.org_cuentas%rowtype;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not found or not (public.tiene_permiso(p_espacio_id_esperado,'cuentas','configurar') or public.tiene_permiso(p_espacio_id_esperado,'cuentas','crear')) then
    raise exception 'No tenés permiso para configurar cajas' using errcode = '42501';
  end if;
  select * into v_c from public.org_cuentas where espacio_id = p_espacio_id_esperado and id = p_cuenta_id for update;
  if not found then raise exception 'Caja inexistente en esta organización' using errcode = '22023'; end if;
  if p_responsable_miembro_id is not null and not exists (
    select 1 from public.espacio_miembros where espacio_id = p_espacio_id_esperado and id = p_responsable_miembro_id and activo
  ) then raise exception 'Elegí un integrante activo como responsable' using errcode = '22023'; end if;
  if p_tasa_base is not null then
    perform public.validar_importe_tasa_org(v_c.moneda, 1, p_tasa_base, 'manual_confirmada');
  end if;
  if coalesce(p_es_principal,false) then
    if not v_c.activa then raise exception 'Una caja desactivada no puede ser principal' using errcode = '22023'; end if;
    update public.org_cuentas set es_principal = false where espacio_id = p_espacio_id_esperado and es_principal and id <> p_cuenta_id;
  end if;
  update public.org_cuentas set
      es_principal = coalesce(p_es_principal, es_principal),
      responsable_id = case when coalesce(p_quitar_responsable,false) then null else coalesce(p_responsable_miembro_id, responsable_id) end,
      tasa_base = coalesce(p_tasa_base, tasa_base)
    where espacio_id = p_espacio_id_esperado and id = p_cuenta_id;
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'cuentas', p_cuenta_id, 'configurar',
      jsonb_build_object('es_principal', p_es_principal, 'responsable_id', p_responsable_miembro_id, 'tasa_base', p_tasa_base));
end $$;

create function public.crear_caja_org(
  p_espacio_id_esperado uuid, p_nombre text, p_moneda text default 'PYG', p_responsable_miembro_id uuid default null,
  p_es_principal boolean default false, p_tasa_base numeric default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if p_moneda <> 'PYG' and p_tasa_base is null then
    raise exception 'Confirmá la cotización de la caja en moneda extranjera' using errcode = '22023';
  end if;
  v_id := public.crear_cuenta_org(p_espacio_id_esperado, p_nombre, 'efectivo', p_moneda, null, null);
  perform public.configurar_caja_org(p_espacio_id_esperado, v_id, coalesce(p_es_principal,false), p_responsable_miembro_id, false,
    case when p_moneda = 'PYG' then null else p_tasa_base end);
  return v_id;
end $$;

-- Gasto rápido / ingreso directo: un único apunte en la caja (en su moneda).
create function public.registrar_movimiento_caja_org(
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

-- ---------------------------------------------------------------------------
-- #42 Cuentas por cobrar
-- ---------------------------------------------------------------------------
create table public.cuentas_por_cobrar (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null references public.espacios(id),
  cliente_nombre text not null check (length(trim(cliente_nombre)) between 1 and 120),
  concepto text not null check (length(trim(concepto)) between 1 and 160),
  monto numeric(20,6) not null check (monto > 0),
  moneda text not null default 'PYG' check (moneda in ('PYG','USD','BRL')),
  fecha_vencimiento date not null,
  frecuencia text not null default 'unica' check (frecuencia in ('unica','mensual')),
  estado text not null default 'pendiente' check (estado in ('pendiente','cobrado')),
  movimiento_id uuid,
  generada_por uuid,
  creado_por uuid not null references public.perfiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint cuentas_por_cobrar_espacio_id_id_key unique (espacio_id, id),
  constraint cuentas_por_cobrar_generada_fkey foreign key (espacio_id, generada_por) references public.cuentas_por_cobrar(espacio_id, id) on delete cascade,
  constraint cuentas_por_cobrar_movimiento_fkey foreign key (espacio_id, movimiento_id) references public.org_operaciones(espacio_id, id),
  constraint cuentas_por_cobrar_estado_movimiento_check check ((estado = 'cobrado') = (movimiento_id is not null))
);
create index cuentas_por_cobrar_espacio_idx on public.cuentas_por_cobrar(espacio_id, estado, fecha_vencimiento);

create function public.guardar_cuenta_por_cobrar_org(
  p_espacio_id_esperado uuid, p_id uuid, p_cliente_nombre text, p_concepto text, p_monto numeric,
  p_fecha_vencimiento date, p_frecuencia text default 'unica', p_moneda text default 'PYG'
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_estado text;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'ingresos', case when p_id is null then 'crear' else 'editar' end) then
    raise exception 'No tenés permiso para gestionar cuentas por cobrar' using errcode = '42501';
  end if;
  if p_frecuencia not in ('unica','mensual') then raise exception 'Frecuencia inválida' using errcode = '22023'; end if;
  if p_fecha_vencimiento is null then raise exception 'Indicá el vencimiento' using errcode = '22023'; end if;
  perform public.validar_importe_tasa_org(p_moneda, p_monto, case when p_moneda = 'PYG' then 1 else 2 end, 'cuenta_por_cobrar');
  if p_id is null then
    insert into public.cuentas_por_cobrar(espacio_id, cliente_nombre, concepto, monto, moneda, fecha_vencimiento, frecuencia, creado_por)
      values(p_espacio_id_esperado, trim(p_cliente_nombre), trim(p_concepto), p_monto, p_moneda, p_fecha_vencimiento, p_frecuencia, auth.uid())
      returning id into v_id;
  else
    select estado into v_estado from public.cuentas_por_cobrar where espacio_id = p_espacio_id_esperado and id = p_id for update;
    if not found then raise exception 'Cuenta por cobrar inexistente' using errcode = '22023'; end if;
    if v_estado <> 'pendiente' then raise exception 'Una cuenta ya cobrada se ajusta desde Movimientos' using errcode = '22023'; end if;
    update public.cuentas_por_cobrar set cliente_nombre = trim(p_cliente_nombre), concepto = trim(p_concepto), monto = p_monto,
        moneda = p_moneda, fecha_vencimiento = p_fecha_vencimiento, frecuencia = p_frecuencia, updated_at = now()
      where espacio_id = p_espacio_id_esperado and id = p_id returning id into v_id;
  end if;
  return v_id;
end $$;

create function public.eliminar_cuenta_por_cobrar_org(p_espacio_id_esperado uuid, p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'ingresos','editar') then
    raise exception 'No tenés permiso para eliminar cuentas por cobrar' using errcode = '42501';
  end if;
  delete from public.cuentas_por_cobrar where espacio_id = p_espacio_id_esperado and id = p_id and estado = 'pendiente';
  if not found then raise exception 'Solo se eliminan cuentas pendientes' using errcode = '22023'; end if;
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'cuentas_por_cobrar', p_id, 'eliminar', '{}'::jsonb);
end $$;

create function public.cobrar_cuenta_por_cobrar_org(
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

-- ---------------------------------------------------------------------------
-- #43 Deudas de organización con débito automático y reposición
-- ---------------------------------------------------------------------------
create table public.org_deudas (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null references public.espacios(id),
  titulo text not null check (length(trim(titulo)) between 1 and 120),
  monto numeric(20,6) not null check (monto > 0),
  moneda text not null default 'PYG' check (moneda in ('PYG','USD','BRL')),
  fecha_vencimiento date not null,
  frecuencia text not null default 'mensual' check (frecuencia in ('unica','mensual')),
  debito_automatico boolean not null default false,
  caja_debito_id uuid,
  estado_reposicion text not null default 'Pendiente' check (estado_reposicion in ('Pendiente','Enviado','Recibido')),
  debito_movimiento_id uuid,
  reposicion_movimiento_id uuid,
  recepcion_movimiento_id uuid,
  activa boolean not null default true,
  creado_por uuid not null references public.perfiles(id),
  created_at timestamptz not null default now(),
  constraint org_deudas_espacio_id_id_key unique (espacio_id, id),
  constraint org_deudas_caja_fkey foreign key (espacio_id, caja_debito_id) references public.org_cuentas(espacio_id, id),
  constraint org_deudas_debito_fkey foreign key (espacio_id, debito_movimiento_id) references public.org_operaciones(espacio_id, id),
  constraint org_deudas_reposicion_fkey foreign key (espacio_id, reposicion_movimiento_id) references public.org_operaciones(espacio_id, id),
  constraint org_deudas_recepcion_fkey foreign key (espacio_id, recepcion_movimiento_id) references public.org_operaciones(espacio_id, id),
  constraint org_deudas_debito_check check (not debito_automatico or caja_debito_id is not null)
);
create index org_deudas_espacio_idx on public.org_deudas(espacio_id, activa, fecha_vencimiento);

create function public.guardar_deuda_org(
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
      where espacio_id = p_espacio_id_esperado and id = p_id and activa returning id into v_id;
    if v_id is null then raise exception 'Deuda inexistente' using errcode = '22023'; end if;
  end if;
  return v_id;
end $$;

-- Un pago por período: rechaza si el último pago vigente de la deuda es del mes en curso.
create function public.validar_pago_unico_periodo_org(p_espacio uuid, p_ultimo uuid)
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if p_ultimo is not null and exists (
    select 1 from public.org_operaciones o where o.espacio_id = p_espacio and o.id = p_ultimo
      and date_trunc('month', o.fecha_efectiva) = date_trunc('month', current_date)
      and not exists (select 1 from public.org_operaciones r where r.espacio_id = p_espacio and r.reversa_de = o.id)
  ) then raise exception 'Esta deuda ya se pagó este mes' using errcode = '23505'; end if;
end $$;

-- Pago de una deuda sin débito automático desde la caja elegida (por defecto la principal).
create function public.pagar_deuda_org(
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
  select * into v_d from public.org_deudas where espacio_id = p_espacio_id_esperado and id = p_id and activa for update;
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

-- Baja de una deuda: queda archivada con su historial; no se archiva con una reposición abierta.
create function public.archivar_deuda_org(p_espacio_id_esperado uuid, p_id uuid)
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
  update public.org_deudas set activa = false where id = v_d.id;
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'deudas', p_id, 'archivar', jsonb_build_object('titulo', v_d.titulo));
end $$;

-- Ejecuta el débito en la caja asignada (en la fecha de pago o manualmente) y abre la reposición.
create function public.debitar_deuda_org(p_espacio_id_esperado uuid, p_idempotencia uuid, p_id uuid, p_tasa_base numeric default null)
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

-- Paso 2: la Caja Principal envía el importe debitado.
create function public.reponer_deuda_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_id uuid, p_medio_codigo text default 'transferencia', p_comprobante_nro text default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_d public.org_deudas%rowtype; v_principal uuid; v_op uuid; v_base numeric;
  v_hash text := encode(extensions.digest(jsonb_build_array('reponer_deuda',p_id,p_medio_codigo,nullif(trim(p_comprobante_nro),''))::text,'sha256'),'hex');
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not public.tiene_permiso(p_espacio_id_esperado,'cuentas','pagar') then
    raise exception 'Solo quien administra la Caja Principal puede reponer' using errcode = '42501';
  end if;
  v_op := public.reintento_operacion_org(p_espacio_id_esperado, p_idempotencia, v_hash);
  if v_op is not null then return v_op; end if;
  select * into v_d from public.org_deudas where espacio_id = p_espacio_id_esperado and id = p_id for update;
  if not found or v_d.debito_movimiento_id is null then raise exception 'Todavía no hay un débito para reponer' using errcode = '22023'; end if;
  if v_d.estado_reposicion <> 'Pendiente' then raise exception 'La reposición ya fue enviada' using errcode = '23505'; end if;
  perform public.validar_medio_org(p_medio_codigo);
  v_principal := public.caja_principal_org(p_espacio_id_esperado);
  if v_principal is null then raise exception 'Marcá una Caja Principal' using errcode = '22023'; end if;
  if v_principal = v_d.caja_debito_id then raise exception 'El débito salió de la Caja Principal; no requiere reposición' using errcode = '22023'; end if;
  select -importe_base_firmado into v_base from public.org_apuntes where espacio_id = p_espacio_id_esperado and operacion_id = v_d.debito_movimiento_id limit 1;
  v_op := public.asentar_operacion_org(p_espacio_id_esperado, 'pago', p_idempotencia, v_hash, current_date,
    left('Reposición · ' || v_d.titulo, 160), p_medio_codigo, p_comprobante_nro);
  perform public.asentar_apunte_org(p_espacio_id_esperado, v_op, v_principal, -public.importe_en_caja_org(p_espacio_id_esperado, v_principal, v_base));
  update public.org_deudas set estado_reposicion = 'Enviado', reposicion_movimiento_id = v_op where id = v_d.id;
  return v_op;
end $$;

-- Paso 3: el titular de la caja debitada confirma y se acredita en su caja.
create function public.confirmar_recepcion_deuda_org(p_espacio_id_esperado uuid, p_idempotencia uuid, p_id uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_d public.org_deudas%rowtype; v_op uuid; v_base numeric;
  v_hash text := encode(extensions.digest(jsonb_build_array('recibir_reposicion',p_id)::text,'sha256'),'hex');
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  v_op := public.reintento_operacion_org(p_espacio_id_esperado, p_idempotencia, v_hash);
  if v_op is not null then return v_op; end if;
  select * into v_d from public.org_deudas where espacio_id = p_espacio_id_esperado and id = p_id for update;
  if not found or v_d.estado_reposicion <> 'Enviado' then raise exception 'No hay una reposición enviada para confirmar' using errcode = '22023'; end if;
  -- El titular confirma; si la caja no tiene responsable activo, puede hacerlo un admin.
  if not exists (
    select 1 from public.org_cuentas c join public.espacio_miembros m on m.espacio_id = c.espacio_id and m.id = c.responsable_id
    where c.espacio_id = p_espacio_id_esperado and c.id = v_d.caja_debito_id and m.usuario_id = auth.uid() and m.activo
  ) and not (public.es_admin_espacio(p_espacio_id_esperado) and not exists (
    select 1 from public.org_cuentas c join public.espacio_miembros m on m.espacio_id = c.espacio_id and m.id = c.responsable_id
    where c.espacio_id = p_espacio_id_esperado and c.id = v_d.caja_debito_id and m.activo
  )) then raise exception 'Solo el titular de la caja debitada confirma la recepción' using errcode = '42501'; end if;
  select importe_base_firmado into v_base from public.org_apuntes where espacio_id = p_espacio_id_esperado and operacion_id = v_d.reposicion_movimiento_id limit 1;
  v_op := public.asentar_operacion_org(p_espacio_id_esperado, 'cobro', p_idempotencia, v_hash, current_date,
    left('Reposición recibida · ' || v_d.titulo, 160), 'transferencia');
  perform public.asentar_apunte_org(p_espacio_id_esperado, v_op, v_d.caja_debito_id, public.importe_en_caja_org(p_espacio_id_esperado, v_d.caja_debito_id, -v_base));
  update public.org_deudas set estado_reposicion = 'Recibido', recepcion_movimiento_id = v_op where id = v_d.id;
  return v_op;
end $$;

-- ---------------------------------------------------------------------------
-- #44 Eventos con gastos, OK y transferencia desde Caja Principal
-- ---------------------------------------------------------------------------
create table public.org_eventos (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null references public.espacios(id),
  nombre text not null check (length(trim(nombre)) between 1 and 120),
  tipo_codigo text not null,
  fecha date not null,
  creado_por uuid not null references public.perfiles(id),
  eliminado_at timestamptz,
  eliminado_motivo text,
  created_at timestamptz not null default now(),
  constraint org_eventos_espacio_id_id_key unique (espacio_id, id)
);
create index org_eventos_espacio_idx on public.org_eventos(espacio_id, fecha desc) where eliminado_at is null;

create table public.org_evento_participantes (
  espacio_id uuid not null,
  evento_id uuid not null,
  usuario_id uuid not null references public.perfiles(id),
  primary key (evento_id, usuario_id),
  constraint org_evento_participantes_evento_fkey foreign key (espacio_id, evento_id) references public.org_eventos(espacio_id, id) on delete cascade
);

create table public.org_evento_gastos (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null,
  evento_id uuid not null,
  concepto text not null check (length(trim(concepto)) between 1 and 160),
  monto numeric(20,6) not null check (monto > 0),
  moneda text not null default 'PYG' check (moneda in ('PYG','USD','BRL')),
  tasa numeric(20,10) not null default 1 check (tasa > 0),
  pagador_id uuid not null references public.perfiles(id),
  caja_id uuid,
  medio_codigo text not null default 'transferencia',
  comprobante_nro text check (comprobante_nro is null or length(trim(comprobante_nro)) <= 60),
  comprobante_url text check (comprobante_url is null or length(comprobante_url) <= 2048),
  estado text not null default 'pendiente_ok' check (estado in ('pendiente_ok','aprobado','transferido','anulado')),
  aprobado_por uuid references public.perfiles(id),
  aprobado_at timestamptz,
  movimiento_id uuid,
  auditoria jsonb not null default '[]'::jsonb check (jsonb_typeof(auditoria) = 'array'),
  created_at timestamptz not null default now(),
  constraint org_evento_gastos_evento_fkey foreign key (espacio_id, evento_id) references public.org_eventos(espacio_id, id),
  constraint org_evento_gastos_caja_fkey foreign key (espacio_id, caja_id) references public.org_cuentas(espacio_id, id),
  constraint org_evento_gastos_movimiento_fkey foreign key (espacio_id, movimiento_id) references public.org_operaciones(espacio_id, id),
  constraint org_evento_gastos_transferido_check check ((estado = 'transferido') <= (movimiento_id is not null))
);
create index org_evento_gastos_evento_idx on public.org_evento_gastos(espacio_id, evento_id, created_at);

create function public.crear_evento_org(p_espacio_id_esperado uuid, p_nombre text, p_tipo_codigo text, p_fecha date, p_participantes uuid[])
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos','crear') then raise exception 'No tenés permiso para crear eventos' using errcode = '42501'; end if;
  if not exists (select 1 from public.catalogos_sistema where grupo = 'tipo_evento' and codigo = p_tipo_codigo and activo) then
    raise exception 'Tipo de evento no disponible' using errcode = '23514';
  end if;
  if coalesce(cardinality(p_participantes),0) = 0 then raise exception 'Agregá al menos un participante' using errcode = '22023'; end if;
  if exists (select 1 from unnest(p_participantes) u where not exists (
    select 1 from public.espacio_miembros m where m.espacio_id = p_espacio_id_esperado and m.usuario_id = u and m.activo)) then
    raise exception 'Los participantes deben ser integrantes activos' using errcode = '22023';
  end if;
  insert into public.org_eventos(espacio_id, nombre, tipo_codigo, fecha, creado_por)
    values(p_espacio_id_esperado, trim(p_nombre), p_tipo_codigo, coalesce(p_fecha, current_date), auth.uid()) returning id into v_id;
  insert into public.org_evento_participantes(espacio_id, evento_id, usuario_id)
    select distinct p_espacio_id_esperado, v_id, u from unnest(p_participantes) u;
  return v_id;
end $$;

create function public.registrar_gasto_evento_org(
  p_espacio_id_esperado uuid, p_evento_id uuid, p_concepto text, p_monto numeric, p_moneda text default 'PYG',
  p_tasa numeric default 1, p_caja_id uuid default null, p_medio_codigo text default 'transferencia',
  p_comprobante_nro text default null, p_comprobante_url text default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_tasa numeric := case when p_moneda = 'PYG' then 1 else p_tasa end;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos','crear') then raise exception 'No tenés permiso para cargar gastos' using errcode = '42501'; end if;
  if not exists (select 1 from public.org_eventos where espacio_id = p_espacio_id_esperado and id = p_evento_id and eliminado_at is null) then
    raise exception 'Evento inexistente' using errcode = '22023';
  end if;
  perform public.validar_importe_tasa_org(p_moneda, p_monto, v_tasa, 'manual_confirmada');
  perform public.validar_medio_org(p_medio_codigo);
  if p_caja_id is not null and not exists (select 1 from public.org_cuentas where espacio_id = p_espacio_id_esperado and id = p_caja_id) then
    raise exception 'La caja no pertenece a la organización activa' using errcode = '23514';
  end if;
  -- El monto queda en PYG (base), la moneda y tasa originales quedan como referencia.
  insert into public.org_evento_gastos(espacio_id, evento_id, concepto, monto, moneda, tasa, pagador_id, caja_id, medio_codigo, comprobante_nro, comprobante_url)
    values(p_espacio_id_esperado, p_evento_id, trim(p_concepto), round(p_monto * v_tasa, 0), p_moneda, v_tasa, auth.uid(), p_caja_id,
      p_medio_codigo, nullif(trim(p_comprobante_nro),''), nullif(trim(p_comprobante_url),''))
    returning id into v_id;
  return v_id;
end $$;

-- Gastos todavía sin impacto en caja: edición o borrado directos (vuelven a esperar OK).
create function public.editar_gasto_evento_org(p_espacio_id_esperado uuid, p_gasto_id uuid, p_concepto text, p_monto numeric, p_eliminar boolean default false)
returns void language plpgsql security definer set search_path = '' as $$
declare v_g public.org_evento_gastos%rowtype;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  select * into v_g from public.org_evento_gastos where espacio_id = p_espacio_id_esperado and id = p_gasto_id for update;
  if not found then raise exception 'Gasto inexistente' using errcode = '22023'; end if;
  if v_g.pagador_id <> auth.uid() and not public.tiene_permiso(p_espacio_id_esperado,'gastos','editar') then
    raise exception 'No tenés permiso para modificar este gasto' using errcode = '42501';
  end if;
  if v_g.estado not in ('pendiente_ok','aprobado') then
    raise exception 'Este gasto ya impactó en una caja; ajustalo con motivo desde Movimientos' using errcode = '22023';
  end if;
  if coalesce(p_eliminar,false) then
    delete from public.org_evento_gastos where id = v_g.id;
  else
    perform public.validar_importe_tasa_org('PYG', p_monto, 1, 'manual_confirmada');
    update public.org_evento_gastos set concepto = trim(p_concepto), monto = p_monto, estado = 'pendiente_ok', aprobado_por = null, aprobado_at = null,
        auditoria = auditoria || jsonb_build_array(jsonb_build_object('accion','Editado','actor',auth.uid(),'fecha',now(),'montoAnterior',v_g.monto,'montoNuevo',p_monto))
      where id = v_g.id;
  end if;
end $$;

create function public.aprobar_gastos_evento_org(p_espacio_id_esperado uuid, p_evento_id uuid, p_gasto_ids uuid[])
returns integer language plpgsql security definer set search_path = '' as $$
declare v_total integer;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos','editar') then raise exception 'No tenés permiso para aprobar' using errcode = '42501'; end if;
  if exists (select 1 from public.org_evento_participantes where evento_id = p_evento_id and usuario_id = auth.uid()) then
    raise exception 'Los involucrados en el evento no pueden darse el OK' using errcode = '42501';
  end if;
  if exists (select 1 from public.org_evento_gastos where evento_id = p_evento_id and id = any(p_gasto_ids) and pagador_id = auth.uid()) then
    raise exception 'No podés aprobar tus propios gastos' using errcode = '42501';
  end if;
  update public.org_evento_gastos set estado = 'aprobado', aprobado_por = auth.uid(), aprobado_at = now(),
      auditoria = auditoria || jsonb_build_array(jsonb_build_object('accion','OK','actor',auth.uid(),'fecha',now()))
    where espacio_id = p_espacio_id_esperado and evento_id = p_evento_id and id = any(p_gasto_ids) and estado = 'pendiente_ok';
  get diagnostics v_total = row_count;
  return v_total;
end $$;

-- Una transferencia por gasto: Caja Principal → caja de quien pagó (la del gasto o la que administra).
create function public.transferir_gastos_evento_org(p_espacio_id_esperado uuid, p_idempotencia uuid, p_evento_id uuid, p_gasto_ids uuid[])
returns integer language plpgsql security definer set search_path = '' as $$
declare v_g public.org_evento_gastos%rowtype; v_principal uuid; v_destino uuid; v_op uuid; v_clave uuid; v_total numeric := 0; v_hechos integer := 0; v_hash text;
  v_nombre text;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos','pagar') then raise exception 'No tenés permiso para transferir' using errcode = '42501'; end if;
  if exists (select 1 from public.org_evento_participantes where evento_id = p_evento_id and usuario_id = auth.uid()) then
    raise exception 'Los involucrados en el evento no pueden transferirse' using errcode = '42501';
  end if;
  v_principal := public.caja_principal_org(p_espacio_id_esperado);
  if v_principal is null then raise exception 'Marcá una Caja Principal' using errcode = '22023'; end if;
  select nombre into v_nombre from public.org_eventos where espacio_id = p_espacio_id_esperado and id = p_evento_id and eliminado_at is null;
  if not found then raise exception 'Evento inexistente' using errcode = '22023'; end if;
  perform 1 from public.org_cuentas where espacio_id = p_espacio_id_esperado and id = v_principal for update;
  select coalesce(sum(monto),0) into v_total from public.org_evento_gastos
    where espacio_id = p_espacio_id_esperado and evento_id = p_evento_id and id = any(p_gasto_ids) and estado = 'aprobado';
  if exists (select 1 from public.org_evento_gastos where espacio_id = p_espacio_id_esperado and evento_id = p_evento_id
      and id = any(p_gasto_ids) and estado not in ('aprobado','transferido')) then
    raise exception 'Solo se transfieren gastos con OK' using errcode = '22023';
  end if;
  if v_total > 0 and public.saldo_cuenta_org(p_espacio_id_esperado, v_principal)
      < public.importe_en_caja_org(p_espacio_id_esperado, v_principal, v_total) then
    raise exception 'Saldo insuficiente en la Caja Principal' using errcode = '22023';
  end if;
  for v_g in select * from public.org_evento_gastos where espacio_id = p_espacio_id_esperado and evento_id = p_evento_id
      and id = any(p_gasto_ids) and estado = 'aprobado' order by id for update loop
    v_clave := public.clave_derivada_org(p_idempotencia, v_g.id::text);
    v_hash := encode(extensions.digest(jsonb_build_array('transferir_gasto_evento',v_g.id)::text,'sha256'),'hex');
    v_destino := coalesce(
      (select c.id from public.org_cuentas c where c.espacio_id = p_espacio_id_esperado and c.id = v_g.caja_id and c.id <> v_principal and c.activa),
      (select c.id from public.org_cuentas c join public.espacio_miembros m on m.espacio_id = c.espacio_id and m.id = c.responsable_id
        where c.espacio_id = p_espacio_id_esperado and m.usuario_id = v_g.pagador_id and c.activa and c.id <> v_principal order by c.created_at limit 1));
    if v_destino is null then raise exception 'El integrante que pagó % no tiene una caja asignada', v_g.concepto using errcode = '22023'; end if;
    v_op := public.asentar_operacion_org(p_espacio_id_esperado, 'transferencia', v_clave, v_hash, current_date,
      left('Reposición · ' || v_g.concepto, 160), 'transferencia', null, v_g.pagador_id, v_nombre);
    perform public.asentar_apunte_org(p_espacio_id_esperado, v_op, v_principal, -public.importe_en_caja_org(p_espacio_id_esperado, v_principal, v_g.monto));
    perform public.asentar_apunte_org(p_espacio_id_esperado, v_op, v_destino, public.importe_en_caja_org(p_espacio_id_esperado, v_destino, v_g.monto));
    update public.org_evento_gastos set estado = 'transferido', movimiento_id = v_op,
        auditoria = auditoria || jsonb_build_array(jsonb_build_object('accion','Transferido','actor',auth.uid(),'fecha',now()))
      where id = v_g.id;
    v_hechos := v_hechos + 1;
  end loop;
  return v_hechos;
end $$;

-- Eliminar evento: con transferencias exige motivo y revierte cada una; el evento queda archivado.
create function public.eliminar_evento_org(p_espacio_id_esperado uuid, p_idempotencia uuid, p_evento_id uuid, p_motivo text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare v_g public.org_evento_gastos%rowtype; v_con_impacto boolean;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  perform 1 from public.org_eventos where espacio_id = p_espacio_id_esperado and id = p_evento_id and eliminado_at is null for update;
  if not found then raise exception 'Evento inexistente' using errcode = '22023'; end if;
  select exists(select 1 from public.org_evento_gastos where evento_id = p_evento_id and estado = 'transferido') into v_con_impacto;
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos', case when v_con_impacto then 'anular' else 'editar' end)
     or (v_con_impacto and not public.tiene_permiso(p_espacio_id_esperado,'cuentas','anular')) then
    raise exception 'No tenés permiso para eliminar este evento' using errcode = '42501';
  end if;
  if v_con_impacto and nullif(trim(p_motivo),'') is null then
    raise exception 'Indicá el motivo para revertir las transferencias' using errcode = '22023';
  end if;
  for v_g in select * from public.org_evento_gastos where evento_id = p_evento_id and estado = 'transferido' order by id for update loop
    perform public.revertir_operacion_caja_org(p_espacio_id_esperado, public.clave_derivada_org(p_idempotencia, v_g.id::text), v_g.movimiento_id, p_motivo);
    update public.org_evento_gastos set estado = 'anulado',
        auditoria = auditoria || jsonb_build_array(jsonb_build_object('accion','Anulado','actor',auth.uid(),'motivo',trim(p_motivo),'fecha',now()))
      where id = v_g.id;
  end loop;
  update public.org_eventos set eliminado_at = now(), eliminado_motivo = nullif(trim(p_motivo),'') where id = p_evento_id;
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'eventos', p_evento_id, 'eliminar', jsonb_build_object('motivo', nullif(trim(p_motivo),''), 'revertido', v_con_impacto));
end $$;

-- ---------------------------------------------------------------------------
-- #45 Ajuste / anulación con motivo obligatorio sobre el libro inmutable
-- ---------------------------------------------------------------------------
create function public.ajustar_movimiento_caja_org(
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
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'operaciones', v_o.id, 'ajustar',
      jsonb_build_object('motivo', trim(p_motivo), 'monto_anterior', v_anterior, 'monto_nuevo', p_nuevo_importe, 'reemplazo', v_nueva));
  return v_nueva;
end $$;

-- ---------------------------------------------------------------------------
-- RLS, grants y privilegios de funciones
-- ---------------------------------------------------------------------------
do $$ declare t text; begin
  foreach t in array array['cuentas_por_cobrar','org_deudas','org_eventos','org_evento_participantes','org_evento_gastos'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant all on public.%I to service_role', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('create policy "Sesión vigente %s" on public.%I as restrictive for all to authenticated using (public.sesion_auth_id() is not null) with check (public.sesion_auth_id() is not null)', t, t);
    execute format('create policy "Ver %s org" on public.%I for select to authenticated using (espacio_id = public.mi_espacio_id() and public.tiene_permiso(espacio_id, ''finanzas'', ''ver''))', t, t);
  end loop;
end $$;

revoke all on table public.org_movimientos_caja from public, anon, authenticated, service_role;
grant select on table public.org_movimientos_caja, public.org_saldos_cuentas to authenticated, service_role;

revoke all on function
  public.foto_valida_org(text), public.clave_derivada_org(uuid,text), public.validar_medio_org(text),
  public.saldo_cuenta_org(uuid,uuid), public.caja_principal_org(uuid), public.miembro_actual_org(uuid),
  public.asentar_operacion_org(uuid,text,uuid,text,date,text,text,text,uuid,text,uuid,boolean),
  public.asentar_apunte_org(uuid,uuid,uuid,numeric,numeric), public.importe_en_caja_org(uuid,uuid,numeric),
  public.revertir_operacion_caja_org(uuid,uuid,uuid,text), public.validar_pago_unico_periodo_org(uuid,uuid),
  public.actualizar_perfil_org(uuid,text,text,text,text,boolean), public.listar_equipo_org(uuid), public.obtener_foto_espacio_org(uuid),
  public.configurar_caja_org(uuid,uuid,boolean,uuid,boolean,numeric), public.crear_caja_org(uuid,text,text,uuid,boolean,numeric),
  public.registrar_movimiento_caja_org(uuid,uuid,text,uuid,numeric,text,text,text,numeric,date,boolean),
  public.guardar_cuenta_por_cobrar_org(uuid,uuid,text,text,numeric,date,text,text), public.eliminar_cuenta_por_cobrar_org(uuid,uuid),
  public.cobrar_cuenta_por_cobrar_org(uuid,uuid,uuid,uuid,text,text,numeric),
  public.guardar_deuda_org(uuid,uuid,text,numeric,date,boolean,uuid,text,text), public.debitar_deuda_org(uuid,uuid,uuid,numeric),
  public.pagar_deuda_org(uuid,uuid,uuid,uuid,text,text,numeric), public.archivar_deuda_org(uuid,uuid),
  public.reponer_deuda_org(uuid,uuid,uuid,text,text), public.confirmar_recepcion_deuda_org(uuid,uuid,uuid),
  public.crear_evento_org(uuid,text,text,date,uuid[]),
  public.registrar_gasto_evento_org(uuid,uuid,text,numeric,text,numeric,uuid,text,text,text),
  public.editar_gasto_evento_org(uuid,uuid,text,numeric,boolean), public.aprobar_gastos_evento_org(uuid,uuid,uuid[]),
  public.transferir_gastos_evento_org(uuid,uuid,uuid,uuid[]), public.eliminar_evento_org(uuid,uuid,uuid,text),
  public.ajustar_movimiento_caja_org(uuid,uuid,uuid,text,numeric)
from public, anon, authenticated;

-- foto_valida_org es inmutable y la usan los CHECK: lectura pública sin riesgo.
grant execute on function public.foto_valida_org(text) to authenticated, service_role;
grant execute on function
  public.actualizar_perfil_org(uuid,text,text,text,text,boolean), public.listar_equipo_org(uuid), public.obtener_foto_espacio_org(uuid),
  public.configurar_caja_org(uuid,uuid,boolean,uuid,boolean,numeric), public.crear_caja_org(uuid,text,text,uuid,boolean,numeric),
  public.registrar_movimiento_caja_org(uuid,uuid,text,uuid,numeric,text,text,text,numeric,date,boolean),
  public.guardar_cuenta_por_cobrar_org(uuid,uuid,text,text,numeric,date,text,text), public.eliminar_cuenta_por_cobrar_org(uuid,uuid),
  public.cobrar_cuenta_por_cobrar_org(uuid,uuid,uuid,uuid,text,text,numeric),
  public.guardar_deuda_org(uuid,uuid,text,numeric,date,boolean,uuid,text,text), public.debitar_deuda_org(uuid,uuid,uuid,numeric),
  public.pagar_deuda_org(uuid,uuid,uuid,uuid,text,text,numeric), public.archivar_deuda_org(uuid,uuid),
  public.reponer_deuda_org(uuid,uuid,uuid,text,text), public.confirmar_recepcion_deuda_org(uuid,uuid,uuid),
  public.crear_evento_org(uuid,text,text,date,uuid[]),
  public.registrar_gasto_evento_org(uuid,uuid,text,numeric,text,numeric,uuid,text,text,text),
  public.editar_gasto_evento_org(uuid,uuid,text,numeric,boolean), public.aprobar_gastos_evento_org(uuid,uuid,uuid[]),
  public.transferir_gastos_evento_org(uuid,uuid,uuid,uuid[]), public.eliminar_evento_org(uuid,uuid,uuid,text),
  public.ajustar_movimiento_caja_org(uuid,uuid,uuid,text,numeric)
to authenticated, service_role;
grant execute on function
  public.clave_derivada_org(uuid,text), public.validar_medio_org(text), public.saldo_cuenta_org(uuid,uuid),
  public.caja_principal_org(uuid), public.miembro_actual_org(uuid),
  public.asentar_operacion_org(uuid,text,uuid,text,date,text,text,text,uuid,text,uuid,boolean),
  public.asentar_apunte_org(uuid,uuid,uuid,numeric,numeric), public.importe_en_caja_org(uuid,uuid,numeric),
  public.revertir_operacion_caja_org(uuid,uuid,uuid,text), public.validar_pago_unico_periodo_org(uuid,uuid)
to service_role;
commit;
