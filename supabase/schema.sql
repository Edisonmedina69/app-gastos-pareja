-- ÑandeFinanza · esquema consolidado: etapa 2 + correcciones/M6 + tesorería, comprobantes, catálogos del sistema
-- organización unificada (#41–#45: perfiles, cajas, cuentas por cobrar, débito automático, eventos)
-- y tarjetas de crédito de organización (etapa 1a de la unificación).
-- Baseline vivo 2026-11-27: baseline/catalogo_vivo_2026-11-27.md.
-- Public: 13 tablas, 168 columnas, 52 constraints, 14 índices PK/UNIQUE,
-- 9 funciones, 2 triggers, 21 políticas; coincide con la P0 aplicada.
-- Storage: bucket privado org-comprobantes y políticas/triggers propios al final; internos administrados
-- por Supabase (no se reproducen aquí). Sin tablas en publicaciones.
-- El historial de migraciones YA existe; verificar sus versiones antes de usar CLI.
-- Este archivo documenta el resultado; no ejecutar sobre producción.

CREATE TABLE public.espacios (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  nombre_familia text NOT NULL,
  moneda_principal text DEFAULT 'PYG'::text,
  tokens_ia_disponibles integer DEFAULT 10000,
  codigo_invitacion text,
  created_at timestamp with time zone DEFAULT now(),
  limite_usuarios integer DEFAULT 2,
  tipo text NOT NULL DEFAULT 'hogar',
  CONSTRAINT espacios_tipo_check CHECK (tipo IN ('hogar', 'organizacion')),
  CONSTRAINT espacios_codigo_invitacion_key UNIQUE (codigo_invitacion),
  CONSTRAINT espacios_pkey PRIMARY KEY (id)
);

CREATE TABLE public.perfiles (
  id uuid NOT NULL,
  espacio_id uuid,
  nombre text NOT NULL,
  rol text DEFAULT 'miembro'::text,
  created_at timestamp with time zone DEFAULT now(),
  CONSTRAINT perfiles_pkey PRIMARY KEY (id),
  CONSTRAINT perfiles_espacio_id_fkey FOREIGN KEY (espacio_id) REFERENCES espacios(id) ON DELETE CASCADE,
  CONSTRAINT perfiles_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE,
  CONSTRAINT perfiles_rol_check CHECK ((rol = ANY (ARRAY['superadmin'::text, 'admin_hogar'::text, 'miembro'::text])))
);

CREATE TABLE public.gastos (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  espacio_id uuid,
  usuario_id uuid,
  pagador_id uuid,
  monto numeric NOT NULL,
  moneda text NOT NULL,
  tasa_cambio numeric DEFAULT 1,
  concepto text NOT NULL,
  categoria text,
  para_quien text DEFAULT 'Ambos'::text,
  porcentaje_pagador integer DEFAULT 100,
  fecha timestamp with time zone DEFAULT now(),
  medio_pago text NOT NULL DEFAULT 'transferencia'::text,
  tipo_cuenta text,
  alias_cuenta text,
  nro_cuenta text,
  nombre_titular text,
  ci_titular text,
  CONSTRAINT gastos_pkey PRIMARY KEY (id),
  CONSTRAINT gastos_espacio_id_fkey FOREIGN KEY (espacio_id) REFERENCES espacios(id) ON DELETE CASCADE,
  CONSTRAINT gastos_pagador_id_fkey FOREIGN KEY (pagador_id) REFERENCES auth.users(id) ON DELETE SET NULL,
  CONSTRAINT gastos_usuario_id_fkey FOREIGN KEY (usuario_id) REFERENCES auth.users(id) ON DELETE SET NULL,
  CONSTRAINT gastos_medio_pago_check CHECK ((medio_pago = ANY (ARRAY['transferencia'::text, 'efectivo'::text]))),
  CONSTRAINT gastos_tipo_cuenta_check CHECK (((tipo_cuenta IS NULL) OR (tipo_cuenta = ANY (ARRAY['alias'::text, 'nro_cuenta'::text]))))
);

CREATE TABLE public.gastos_programados (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  espacio_id uuid NOT NULL,
  usuario_id uuid,
  concepto text NOT NULL,
  monto numeric NOT NULL,
  moneda text NOT NULL DEFAULT 'PYG'::text,
  dia_recurrencia integer NOT NULL DEFAULT 5,
  categoria text NOT NULL DEFAULT 'Casa'::text,
  para_quien text NOT NULL DEFAULT 'Ambos'::text,
  activo boolean NOT NULL DEFAULT true,
  created_at timestamp with time zone NOT NULL DEFAULT timezone('utc'::text, now()),
  medio_pago text NOT NULL DEFAULT 'transferencia'::text,
  tipo_cuenta text,
  alias_cuenta text,
  nro_cuenta text,
  nombre_titular text,
  ci_titular text,
  CONSTRAINT gastos_programados_pkey PRIMARY KEY (id),
  CONSTRAINT gastos_programados_espacio_id_fkey FOREIGN KEY (espacio_id) REFERENCES espacios(id) ON DELETE CASCADE,
  CONSTRAINT gastos_programados_usuario_id_fkey FOREIGN KEY (usuario_id) REFERENCES perfiles(id) ON DELETE SET NULL,
  CONSTRAINT gastos_programados_dia_recurrencia_check CHECK (((dia_recurrencia >= 1) AND (dia_recurrencia <= 31))),
  CONSTRAINT gastos_programados_medio_pago_check CHECK ((medio_pago = ANY (ARRAY['transferencia'::text, 'efectivo'::text]))),
  CONSTRAINT gastos_programados_para_quien_check CHECK ((para_quien = ANY (ARRAY['Ambos'::text, 'Yo'::text, 'Pareja'::text]))),
  CONSTRAINT gastos_programados_tipo_cuenta_check CHECK (((tipo_cuenta IS NULL) OR (tipo_cuenta = ANY (ARRAY['alias'::text, 'nro_cuenta'::text]))))
);

CREATE TABLE public.ingresos_mensuales (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  espacio_id uuid,
  usuario_id uuid,
  monto numeric NOT NULL,
  moneda text NOT NULL,
  tasa_cambio numeric DEFAULT 1,
  concepto text NOT NULL,
  mes integer,
  anio integer,
  fecha timestamp with time zone DEFAULT now(),
  tipo_ingreso text DEFAULT 'salario_mensual'::text,
  fecha_efectiva date DEFAULT CURRENT_DATE,
  CONSTRAINT ingresos_mensuales_pkey PRIMARY KEY (id),
  CONSTRAINT ingresos_mensuales_espacio_id_fkey FOREIGN KEY (espacio_id) REFERENCES espacios(id) ON DELETE CASCADE,
  CONSTRAINT ingresos_mensuales_usuario_id_fkey FOREIGN KEY (usuario_id) REFERENCES auth.users(id) ON DELETE SET NULL
);

CREATE TABLE public.ingresos_programados (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  espacio_id uuid,
  usuario_id uuid,
  descripcion text NOT NULL,
  monto numeric NOT NULL,
  moneda text DEFAULT 'PYG'::text,
  dia_recurrencia integer NOT NULL,
  categoria text DEFAULT 'Sueldo'::text,
  activo boolean DEFAULT true,
  created_at timestamp with time zone DEFAULT now(),
  solo_dias_habiles boolean DEFAULT true,
  ajuste_dia_habil text DEFAULT 'anterior'::text,
  monto_descuento numeric DEFAULT 0,
  concepto_descuento text DEFAULT ''::text,
  CONSTRAINT ingresos_programados_pkey PRIMARY KEY (id),
  CONSTRAINT ingresos_programados_espacio_id_fkey FOREIGN KEY (espacio_id) REFERENCES espacios(id) ON DELETE CASCADE,
  CONSTRAINT ingresos_programados_usuario_id_fkey FOREIGN KEY (usuario_id) REFERENCES auth.users(id) ON DELETE SET NULL,
  CONSTRAINT ingresos_programados_dia_recurrencia_check CHECK (((dia_recurrencia >= 1) AND (dia_recurrencia <= 31))),
  CONSTRAINT ingresos_programados_moneda_check CHECK ((moneda = ANY (ARRAY['PYG'::text, 'BRL'::text, 'USD'::text])))
);

CREATE TABLE public.historial_salarios (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  espacio_id uuid,
  usuario_id uuid,
  ingreso_programado_id uuid,
  monto_anterior numeric NOT NULL,
  monto_nuevo numeric NOT NULL,
  moneda text NOT NULL,
  motivo text DEFAULT 'Aumento Salarial'::text,
  created_at timestamp with time zone DEFAULT now(),
  CONSTRAINT historial_salarios_pkey PRIMARY KEY (id),
  CONSTRAINT historial_salarios_espacio_id_fkey FOREIGN KEY (espacio_id) REFERENCES espacios(id) ON DELETE CASCADE,
  CONSTRAINT historial_salarios_ingreso_programado_id_fkey FOREIGN KEY (ingreso_programado_id) REFERENCES ingresos_programados(id) ON DELETE CASCADE,
  CONSTRAINT historial_salarios_usuario_id_fkey FOREIGN KEY (usuario_id) REFERENCES auth.users(id) ON DELETE SET NULL
);

CREATE TABLE public.deudas_maestras (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  espacio_id uuid,
  creador_id uuid,
  titulo text NOT NULL,
  tipo text,
  permite_pago_parcial boolean DEFAULT false,
  moneda text DEFAULT 'PYG'::text,
  tasa_cambio numeric DEFAULT 1,
  created_at timestamp with time zone DEFAULT now(),
  linea_credito_total numeric DEFAULT 0,
  linea_credito_disponible numeric DEFAULT 0,
  alcance text DEFAULT 'familiar'::text,
  estado text DEFAULT 'activa'::text,
  nro_tarjeta text,
  fecha_cierre_tarjeta integer,
  tasa_interes numeric DEFAULT 0,
  medio_pago text NOT NULL DEFAULT 'transferencia'::text,
  tipo_cuenta text,
  alias_cuenta text,
  nro_cuenta text,
  nombre_titular text,
  ci_titular text,
  CONSTRAINT deudas_maestras_pkey PRIMARY KEY (id),
  CONSTRAINT deudas_maestras_creador_id_fkey FOREIGN KEY (creador_id) REFERENCES auth.users(id),
  CONSTRAINT deudas_maestras_espacio_id_fkey FOREIGN KEY (espacio_id) REFERENCES espacios(id) ON DELETE CASCADE,
  CONSTRAINT deudas_maestras_alcance_check CHECK ((alcance = ANY (ARRAY['individual'::text, 'familiar'::text]))),
  CONSTRAINT deudas_maestras_estado_check CHECK ((estado = ANY (ARRAY['activa'::text, 'cerrada'::text]))),
  CONSTRAINT deudas_maestras_medio_pago_check CHECK ((medio_pago = ANY (ARRAY['transferencia'::text, 'efectivo'::text]))),
  CONSTRAINT deudas_maestras_tipo_check CHECK ((tipo = ANY (ARRAY['fija'::text, 'flexible'::text, 'tarjeta_credito'::text]))),
  CONSTRAINT deudas_maestras_tipo_cuenta_check CHECK (((tipo_cuenta IS NULL) OR (tipo_cuenta = ANY (ARRAY['alias'::text, 'nro_cuenta'::text]))))
);

CREATE TABLE public.cuotas_detalle (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  deuda_maestra_id uuid,
  espacio_id uuid,
  numero_cuota integer,
  monto_cuota numeric NOT NULL,
  monto_abonado numeric DEFAULT 0,
  fecha_vencimiento date,
  estado text DEFAULT 'pendiente'::text,
  fecha_pago timestamp with time zone,
  pagador_id uuid,
  pago_minimo numeric DEFAULT 0,
  cargos numeric DEFAULT 0,
  CONSTRAINT cuotas_detalle_pkey PRIMARY KEY (id),
  CONSTRAINT cuotas_detalle_deuda_maestra_id_fkey FOREIGN KEY (deuda_maestra_id) REFERENCES deudas_maestras(id) ON DELETE CASCADE,
  CONSTRAINT cuotas_detalle_espacio_id_fkey FOREIGN KEY (espacio_id) REFERENCES espacios(id) ON DELETE CASCADE,
  CONSTRAINT cuotas_detalle_pagador_id_fkey FOREIGN KEY (pagador_id) REFERENCES auth.users(id),
  CONSTRAINT cuotas_detalle_estado_check CHECK ((estado = ANY (ARRAY['pendiente'::text, 'pagado'::text])))
);

CREATE TABLE public.notificaciones (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  espacio_id uuid,
  usuario_id uuid,
  titulo text NOT NULL,
  mensaje text NOT NULL,
  tipo text DEFAULT 'info'::text,
  leida boolean DEFAULT false,
  link text,
  created_at timestamp with time zone DEFAULT now(),
  metadata jsonb,
  CONSTRAINT notificaciones_pkey PRIMARY KEY (id),
  CONSTRAINT notificaciones_espacio_id_fkey FOREIGN KEY (espacio_id) REFERENCES espacios(id) ON DELETE CASCADE,
  CONSTRAINT notificaciones_usuario_id_fkey FOREIGN KEY (usuario_id) REFERENCES auth.users(id) ON DELETE CASCADE,
  CONSTRAINT notificaciones_tipo_check CHECK ((tipo = ANY (ARRAY['info'::text, 'alerta'::text, 'exito'::text])))
);

-- Tablas heredadas (la app actual no las usa) ---------------------------------

CREATE TABLE public.cuentas_maestras (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  espacio_id uuid,
  creador_id uuid,
  titulo text NOT NULL,
  monto_total numeric(15,2) NOT NULL,
  cantidad_cuotas integer NOT NULL,
  permite_pago_parcial boolean DEFAULT false,
  fecha_creacion timestamp with time zone DEFAULT timezone('utc'::text, now()),
  CONSTRAINT cuentas_maestras_pkey PRIMARY KEY (id)
);

CREATE TABLE public.cuentas_pendientes (
  id bigint NOT NULL,
  descripcion text NOT NULL,
  monto numeric NOT NULL,
  estado text DEFAULT 'Pendiente'::text,
  pagador_id bigint,
  fecha_creacion timestamp with time zone DEFAULT timezone('utc'::text, now()),
  fecha_pagado timestamp with time zone,
  fecha_vencimiento date,
  es_recurrente boolean DEFAULT true,
  dia_vencimiento integer,
  total_cuotas integer,
  cuotas_pagadas integer DEFAULT 0,
  responsable text DEFAULT 'Ambos'::text,
  fecha_ultimo_pago timestamp with time zone,
  pago_solicitado_a bigint,
  moneda text DEFAULT 'PYG'::text,
  espacio_id uuid,
  deuda_padre_id uuid,
  porcentaje_mora numeric DEFAULT 0,
  numero_cuota_actual integer,
  maestra_id uuid,
  monto_pagado_parcial numeric(15,2) DEFAULT 0,
  tasa_cambio numeric DEFAULT 1,
  CONSTRAINT cuentas_pendientes_pkey PRIMARY KEY (id),
  CONSTRAINT cuentas_pendientes_maestra_id_fkey FOREIGN KEY (maestra_id) REFERENCES cuentas_maestras(id) ON DELETE CASCADE
);

CREATE TABLE public.prestamos_personales (
  id bigint NOT NULL,
  deudor_id bigint,
  acreedor_id bigint,
  monto_total numeric NOT NULL,
  monto_pagado numeric DEFAULT 0,
  concepto text,
  estado text DEFAULT 'Pendiente'::text,
  moneda text DEFAULT 'PYG'::text,
  fecha_creacion timestamp with time zone DEFAULT timezone('utc'::text, now()),
  espacio_id uuid,
  tasa_cambio numeric DEFAULT 1,
  CONSTRAINT prestamos_personales_pkey PRIMARY KEY (id)
);


create table public.espacio_miembros (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null references public.espacios(id) on delete cascade,
  usuario_id uuid not null references public.perfiles(id) on delete cascade,
  rol_plantilla text not null default 'miembro'
    check (rol_plantilla in ('admin', 'miembro', 'contador', 'lectura')),
  activo boolean not null default true,
  created_at timestamptz not null default now(),
  constraint espacio_miembros_espacio_usuario_key unique (espacio_id, usuario_id),
  constraint espacio_miembros_espacio_id_id_key unique (espacio_id, id)
);
-- Guarda temporal de etapa 1: retirar SOLO cuando selector/helpers/RLS estén listos.
create unique index espacio_miembros_un_activo_por_usuario
  on public.espacio_miembros(usuario_id) where activo;
create index espacio_miembros_usuario_activo_idx on public.espacio_miembros(usuario_id, activo);
create index espacio_miembros_espacio_activo_idx on public.espacio_miembros(espacio_id) where activo;


-- -----------------------------------------------------------------------------
-- Row Level Security (habilitada en todas las tablas)
-- -----------------------------------------------------------------------------

ALTER TABLE public.cuentas_maestras ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cuentas_pendientes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.cuotas_detalle ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.deudas_maestras ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.espacios ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.gastos ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.gastos_programados ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.historial_salarios ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ingresos_mensuales ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ingresos_programados ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notificaciones ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.perfiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.prestamos_personales ENABLE ROW LEVEL SECURITY;


-- -----------------------------------------------------------------------------
-- Funciones (versión de la migración P0 20261126120000)
-- -----------------------------------------------------------------------------

create or replace function public.mi_espacio_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select p.espacio_id from public.perfiles p where p.id = auth.uid() limit 1;
$$;

create or replace function public.es_superadmin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select p.rol = 'superadmin' from public.perfiles p where p.id = auth.uid()),
    false
  );
$$;

create or replace function public.mis_espacios()
returns setof uuid
language sql
stable
security definer
set search_path = ''
as $$
  select p.espacio_id from public.perfiles p
  where p.id = auth.uid() and p.espacio_id is not null;
$$;

create or replace function public.verificar_espacio_disponible(p_espacio_id uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_limite integer;
  v_actual integer;
begin
  -- Solo responde por el espacio propio (o para el superadmin).
  if p_espacio_id is distinct from public.mi_espacio_id() and not public.es_superadmin() then
    return null;
  end if;
  select e.limite_usuarios into v_limite from public.espacios e where e.id = p_espacio_id;
  select count(*) into v_actual from public.espacio_miembros p where p.espacio_id = p_espacio_id and p.activo;
  return v_limite is null or v_actual < v_limite;
end;
$$;

create or replace function public.validar_limite_usuarios()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_limite integer;
  v_actual integer;
begin
  if tg_op = 'UPDATE' and old.espacio_id is not distinct from new.espacio_id then
    return new;
  end if;
  if new.espacio_id is null then
    return new;
  end if;

  if exists (select 1 from public.espacios where id = new.espacio_id and tipo <> 'hogar') then
    raise exception 'El circuito familiar solo admite hogares' using errcode = '42501';
  end if;

  -- Bloquea la fila del espacio para que dos altas concurrentes no superen el límite.
  select e.limite_usuarios into v_limite
  from public.espacios e where e.id = new.espacio_id
  for update;

  if v_limite is null then
    return new;
  end if;

  select count(*)::integer into v_actual
  from public.espacio_miembros p
  where p.espacio_id = new.espacio_id and p.usuario_id <> new.id and p.activo;

  if v_actual >= v_limite then
    raise exception 'Límite de usuarios alcanzado para este espacio (%)', v_limite
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;

create or replace function public.proteger_perfil()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if current_user not in ('anon', 'authenticated') or public.es_superadmin() then
    return new;
  end if;

  if tg_op = 'INSERT' then
    if new.espacio_id is not null then
      raise exception 'Para unirte a un espacio usá un código de invitación'
        using errcode = '42501';
    end if;
    if coalesce(new.rol, 'miembro') <> 'miembro' then
      raise exception 'No podés asignarte ese rol' using errcode = '42501';
    end if;
  else
    if new.id is distinct from old.id then
      raise exception 'No se puede cambiar el id del perfil' using errcode = '42501';
    end if;
    -- Salir del espacio (NULL) sí se permite; cambiar a otro, no.
    if new.espacio_id is distinct from old.espacio_id and new.espacio_id is not null then
      raise exception 'Para unirte a un espacio usá un código de invitación'
        using errcode = '42501';
    end if;
    if new.rol is distinct from old.rol then
      raise exception 'No podés cambiar tu rol' using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

create or replace function public.unirse_a_espacio(p_codigo text, p_nombre text default null)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid    uuid := auth.uid();
  v_esp    public.espacios%rowtype;
  v_perfil public.perfiles%rowtype;
  v_actual integer;
  v_nombre text;
begin
  if v_uid is null then
    raise exception 'Necesitás iniciar sesión' using errcode = '28000';
  end if;
  -- Auth siempre existe, incluso antes del primer perfil. Orden: usuario → espacio → perfil.
  perform 1 from auth.users where id = v_uid for update;
  if p_codigo is null or length(trim(p_codigo)) < 6 then
    raise exception 'Código de invitación inválido' using errcode = '22023';
  end if;

  select * into v_esp from public.espacios e
  where upper(e.codigo_invitacion) = upper(trim(p_codigo))
  for update;
  if not found then
    raise exception 'Código de invitación inválido' using errcode = '22023';
  end if;

  if v_esp.tipo <> 'hogar' then
    raise exception 'El código familiar solo admite hogares' using errcode = '42501';
  end if;

  select * into v_perfil from public.perfiles p where p.id = v_uid for update;
  if found and v_perfil.espacio_id = v_esp.id then
    return v_esp.id;                       -- ya es miembro: idempotente
  end if;
  if found and v_perfil.espacio_id is not null then
    raise exception 'Ya pertenecés a otro espacio' using errcode = '42501';
  end if;

  select count(*) into v_actual from public.espacio_miembros p where p.espacio_id = v_esp.id and p.activo;
  if v_esp.limite_usuarios is not null and v_actual >= v_esp.limite_usuarios then
    raise exception 'Límite de usuarios alcanzado para este espacio (%)', v_esp.limite_usuarios
      using errcode = 'P0001';
  end if;

  v_nombre := coalesce(
    nullif(trim(p_nombre), ''),
    v_perfil.nombre,
    nullif(split_part((select u.email from auth.users u where u.id = v_uid), '@', 1), ''),
    'Miembro'
  );

  insert into public.perfiles (id, espacio_id, nombre, rol)
  values (v_uid, v_esp.id, v_nombre, 'miembro')
  on conflict (id) do update
    set espacio_id = excluded.espacio_id,
        nombre     = excluded.nombre,
        rol        = case when public.perfiles.rol = 'superadmin' then 'superadmin' else 'miembro' end;

  return v_esp.id;
end;
$$;

create or replace function public.crear_espacio(p_nombre_espacio text, p_nombre text default null)
returns uuid
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid       uuid := auth.uid();
  v_perfil    public.perfiles%rowtype;
  v_espacio   uuid;
  v_codigo    text;
  v_alfabeto  constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_bytes     bytea;
  v_intentos  integer := 0;
  i           integer;
begin
  if v_uid is null then
    raise exception 'Necesitás iniciar sesión' using errcode = '28000';
  end if;
  -- Auth siempre existe, incluso antes del primer perfil. Orden: usuario → espacio → perfil.
  perform 1 from auth.users where id = v_uid for update;
  if p_nombre_espacio is null or length(trim(p_nombre_espacio)) = 0 then
    raise exception 'El nombre del espacio es obligatorio' using errcode = '22023';
  end if;

  select * into v_perfil from public.perfiles p where p.id = v_uid for update;
  if found and v_perfil.espacio_id is not null then
    raise exception 'Ya pertenecés a otro espacio' using errcode = '42501';
  end if;

  -- Código de 8 caracteres (32^8 ≈ 1,1·10^12 combinaciones) generado en el servidor.
  loop
    v_bytes := extensions.gen_random_bytes(8);
    v_codigo := '';
    for i in 0..7 loop
      v_codigo := v_codigo || substr(v_alfabeto, (get_byte(v_bytes, i) % 32) + 1, 1);
    end loop;
    exit when not exists (select 1 from public.espacios e where e.codigo_invitacion = v_codigo);
    v_intentos := v_intentos + 1;
    if v_intentos > 10 then
      raise exception 'No se pudo generar un código único';
    end if;
  end loop;

  insert into public.espacios (nombre_familia, codigo_invitacion)
  values (trim(p_nombre_espacio), v_codigo)
  returning id into v_espacio;

  insert into public.perfiles (id, espacio_id, nombre, rol)
  values (
    v_uid, v_espacio,
    coalesce(nullif(trim(p_nombre), ''), v_perfil.nombre,
             nullif(split_part((select u.email from auth.users u where u.id = v_uid), '@', 1), ''),
             'Admin'),
    'admin_hogar'
  )
  on conflict (id) do update
    set espacio_id = excluded.espacio_id,
        nombre     = excluded.nombre,
        rol        = case when public.perfiles.rol = 'superadmin' then 'superadmin' else 'admin_hogar' end;

  return v_espacio;
end;
$$;

-- Heredada: genera cuotas en `cuentas_pendientes`.
CREATE OR REPLACE FUNCTION public.generar_cuotas(p_descripcion text, p_monto_mensual numeric, p_moneda text, p_cantidad_cuotas integer, p_fecha_inicio date, p_porcentaje_mora numeric, p_pagador_id bigint, p_espacio_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
DECLARE
  v_deuda_padre_id uuid;
  i integer;
  v_fecha_vencimiento date;
BEGIN
  -- Generar un ID único para agrupar todas estas cuotas
  v_deuda_padre_id := gen_random_uuid();
  v_fecha_vencimiento := p_fecha_inicio;

  FOR i IN 1..p_cantidad_cuotas LOOP
    INSERT INTO cuentas_pendientes (
      descripcion, monto, moneda, estado, pagador_id,
      fecha_vencimiento, total_cuotas, numero_cuota_actual,
      deuda_padre_id, porcentaje_mora, espacio_id
    ) VALUES (
      p_descripcion || ' (Cuota ' || i || '/' || p_cantidad_cuotas || ')',
      p_monto_mensual,
      p_moneda,
      'Pendiente',
      p_pagador_id,
      v_fecha_vencimiento,
      p_cantidad_cuotas,
      i,
      v_deuda_padre_id,
      p_porcentaje_mora,
      p_espacio_id
    );

    -- Sumar un mes para la próxima cuota
    v_fecha_vencimiento := v_fecha_vencimiento + interval '1 month';
  END LOOP;
END;
$function$;


-- -----------------------------------------------------------------------------
-- Triggers
-- -----------------------------------------------------------------------------

CREATE TRIGGER tr_validar_limite_usuarios BEFORE INSERT OR UPDATE OF espacio_id ON public.perfiles FOR EACH ROW EXECUTE FUNCTION validar_limite_usuarios();
CREATE TRIGGER tr_proteger_perfil BEFORE INSERT OR UPDATE ON public.perfiles FOR EACH ROW EXECUTE FUNCTION proteger_perfil();


-- -----------------------------------------------------------------------------
-- Permisos de ejecución (anon no ejecuta ninguna función)
-- -----------------------------------------------------------------------------

revoke execute on function public.mi_espacio_id()                      from public, anon;
revoke execute on function public.es_superadmin()                      from public, anon;
revoke execute on function public.mis_espacios()                       from public, anon;
revoke execute on function public.verificar_espacio_disponible(uuid)   from public, anon;
revoke execute on function public.unirse_a_espacio(text, text)         from public, anon;
revoke execute on function public.crear_espacio(text, text)            from public, anon;
revoke execute on function public.generar_cuotas(text, numeric, text, integer, date, numeric, bigint, uuid) from public, anon;
revoke execute on function public.validar_limite_usuarios()            from public, anon, authenticated;
revoke execute on function public.proteger_perfil()                    from public, anon, authenticated;
grant execute on function public.mi_espacio_id()                       to authenticated, service_role;
grant execute on function public.es_superadmin()                       to authenticated, service_role;
grant execute on function public.mis_espacios()                        to authenticated, service_role;
grant execute on function public.verificar_espacio_disponible(uuid)    to authenticated, service_role;
grant execute on function public.unirse_a_espacio(text, text)          to authenticated, service_role;
grant execute on function public.crear_espacio(text, text)             to authenticated, service_role;
grant execute on function public.generar_cuotas(text, numeric, text, integer, date, numeric, bigint, uuid) to authenticated, service_role;


-- -----------------------------------------------------------------------------
-- Políticas
-- -----------------------------------------------------------------------------

-- espacios: sólo el propio (o superadmin). El alta es por RPC crear_espacio.
CREATE POLICY "Ver mi propio espacio" ON public.espacios AS PERMISSIVE FOR SELECT TO authenticated
  USING ((id = ( SELECT mi_espacio_id())));
CREATE POLICY "Superadmin gestiona todo espacios" ON public.espacios AS PERMISSIVE FOR ALL TO authenticated
  USING (( SELECT es_superadmin()))
  WITH CHECK (( SELECT es_superadmin()));

-- perfiles: espacio_id y rol los protege el trigger tr_proteger_perfil.
CREATE POLICY "Ver perfiles de mi espacio" ON public.perfiles AS PERMISSIVE FOR SELECT TO authenticated
  USING (((id = ( SELECT auth.uid())) OR (espacio_id = ( SELECT mi_espacio_id()))));
CREATE POLICY "Insertar perfil propio" ON public.perfiles AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK ((id = ( SELECT auth.uid())));
CREATE POLICY "Actualizar perfil propio" ON public.perfiles AS PERMISSIVE FOR UPDATE TO authenticated
  USING ((id = ( SELECT auth.uid())))
  WITH CHECK ((id = ( SELECT auth.uid())));
CREATE POLICY "Borrar perfil propio" ON public.perfiles AS PERMISSIVE FOR DELETE TO authenticated
  USING ((id = ( SELECT auth.uid())));
CREATE POLICY "Superadmin gestiona todo perfiles" ON public.perfiles AS PERMISSIVE FOR ALL TO authenticated
  USING (( SELECT es_superadmin()))
  WITH CHECK (( SELECT es_superadmin()));

-- tablas de datos (incluidas las heredadas)
CREATE POLICY "Gestionar gastos" ON public.gastos AS PERMISSIVE FOR ALL TO authenticated
  USING ((espacio_id = ( SELECT mi_espacio_id())))
  WITH CHECK ((espacio_id = ( SELECT mi_espacio_id())));
CREATE POLICY "Gestionar ingresos" ON public.ingresos_mensuales AS PERMISSIVE FOR ALL TO authenticated
  USING ((espacio_id = ( SELECT mi_espacio_id())))
  WITH CHECK ((espacio_id = ( SELECT mi_espacio_id())));
CREATE POLICY "Gestionar mis notificaciones" ON public.notificaciones AS PERMISSIVE FOR ALL TO authenticated
  USING ((espacio_id = ( SELECT mi_espacio_id())))
  WITH CHECK ((espacio_id = ( SELECT mi_espacio_id())));
CREATE POLICY "Gestionar deudas" ON public.deudas_maestras AS PERMISSIVE FOR ALL TO authenticated
  USING ((espacio_id = ( SELECT mi_espacio_id())))
  WITH CHECK ((espacio_id = ( SELECT mi_espacio_id())));
CREATE POLICY "Gestionar cuotas" ON public.cuotas_detalle AS PERMISSIVE FOR ALL TO authenticated
  USING ((espacio_id = ( SELECT mi_espacio_id())))
  WITH CHECK ((espacio_id = ( SELECT mi_espacio_id())));
CREATE POLICY "Gestionar mis ingresos programados" ON public.ingresos_programados AS PERMISSIVE FOR ALL TO authenticated
  USING ((espacio_id = ( SELECT mi_espacio_id())))
  WITH CHECK ((espacio_id = ( SELECT mi_espacio_id())));
CREATE POLICY "Ver mi historial de salarios" ON public.historial_salarios AS PERMISSIVE FOR ALL TO authenticated
  USING ((espacio_id = ( SELECT mi_espacio_id())))
  WITH CHECK ((espacio_id = ( SELECT mi_espacio_id())));
CREATE POLICY "Cuentas Maestras: Acceso a mi espacio" ON public.cuentas_maestras AS PERMISSIVE FOR ALL TO authenticated
  USING ((espacio_id = ( SELECT mi_espacio_id())))
  WITH CHECK ((espacio_id = ( SELECT mi_espacio_id())));
CREATE POLICY "Cuentas: Acceso a mi espacio" ON public.cuentas_pendientes AS PERMISSIVE FOR ALL TO authenticated
  USING ((espacio_id = ( SELECT mi_espacio_id())))
  WITH CHECK ((espacio_id = ( SELECT mi_espacio_id())));
CREATE POLICY "Prestamos: Acceso a mi espacio" ON public.prestamos_personales AS PERMISSIVE FOR ALL TO authenticated
  USING ((espacio_id = ( SELECT mi_espacio_id())))
  WITH CHECK ((espacio_id = ( SELECT mi_espacio_id())));

-- gastos_programados (los nombres están truncados a 63 caracteres por Postgres)
CREATE POLICY "Permitir actualización de gastos programados a miembros del ho" ON public.gastos_programados AS PERMISSIVE FOR UPDATE TO authenticated
  USING ((espacio_id = mi_espacio_id()))
  WITH CHECK ((espacio_id = mi_espacio_id()));
CREATE POLICY "Permitir eliminación de gastos programados a miembros del hoga" ON public.gastos_programados AS PERMISSIVE FOR DELETE TO authenticated
  USING ((espacio_id = mi_espacio_id()));
CREATE POLICY "Permitir inserción de gastos programados a miembros del hogar" ON public.gastos_programados AS PERMISSIVE FOR INSERT TO authenticated
  WITH CHECK ((espacio_id = mi_espacio_id()));
CREATE POLICY "Permitir lectura de gastos programados a miembros del hogar" ON public.gastos_programados AS PERMISSIVE FOR SELECT TO authenticated
  USING ((espacio_id = mi_espacio_id()));

-- Membresías compatibles (etapa 1).
alter table public.espacio_miembros enable row level security;
revoke all on public.espacio_miembros from public, anon, authenticated;
grant select on public.espacio_miembros to authenticated;
grant all on public.espacio_miembros to service_role;
-- Solo información propia; no revela otras pertenencias de compañeros.
create policy "Leer membresías propias" on public.espacio_miembros
  for select to authenticated using (usuario_id = (select auth.uid()));

create or replace function public.sincronizar_membresia_perfil()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and old.espacio_id is distinct from new.espacio_id then
    update public.espacio_miembros set activo = false
      where usuario_id = new.id and espacio_id = old.espacio_id and activo;
  end if;
  if new.espacio_id is not null then
    insert into public.espacio_miembros (espacio_id, usuario_id, rol_plantilla, activo)
    values (new.espacio_id, new.id,
      case when new.rol = 'admin_hogar' then 'admin' else 'miembro' end, true)
    on conflict (espacio_id, usuario_id) do update
      set activo = true, rol_plantilla = excluded.rol_plantilla;
  end if;
  return new;
end;
$$;

-- Defensa también para escrituras privilegiadas a membresías: no habilitar un
-- segundo contexto ni unirse a organizaciones por el circuito familiar.
create or replace function public.validar_membresia_compatible()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  v_limite integer;
  v_tipo text;
begin
  if not new.activo then return new; end if;
  select limite_usuarios, tipo into v_limite, v_tipo
    from public.espacios where id = new.espacio_id for update;
  if v_tipo <> 'hogar' or not exists (
    select 1 from public.perfiles where id = new.usuario_id and espacio_id = new.espacio_id
  ) then
    raise exception 'La membresía debe coincidir con el hogar del perfil en etapa 1'
      using errcode = '23514';
  end if;
  -- Un backfill repetido no debe rechazar miembros históricos si el límite
  -- fue reducido después del alta: el INSERT no agrega una membresía activa.
  if tg_op = 'INSERT' and exists (
    select 1 from public.espacio_miembros
    where espacio_id = new.espacio_id and usuario_id = new.usuario_id and activo
  ) then return new; end if;
  if tg_op = 'UPDATE' and old.activo and old.espacio_id = new.espacio_id
      and old.usuario_id = new.usuario_id then
    return new;
  end if;
  if v_limite is not null and (
    select count(*) from public.espacio_miembros
    where espacio_id = new.espacio_id and activo and usuario_id <> new.usuario_id
  ) >= v_limite then
    raise exception 'Límite de usuarios alcanzado para este espacio (%)', v_limite
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;

create trigger tr_sincronizar_membresia_perfil
  after insert or update of espacio_id, rol on public.perfiles
  for each row execute function public.sincronizar_membresia_perfil();
create trigger tr_validar_membresia_compatible
  before insert or update on public.espacio_miembros
  for each row execute function public.validar_membresia_compatible();


revoke execute on function public.sincronizar_membresia_perfil(), public.validar_membresia_compatible() from public, anon, authenticated;

-- ACL heredadas de public: RLS restringe el acceso efectivo.
grant all on public.cuentas_maestras, public.cuentas_pendientes, public.cuotas_detalle,
  public.deudas_maestras, public.espacios, public.gastos, public.gastos_programados,
  public.historial_salarios, public.ingresos_mensuales, public.ingresos_programados,
  public.notificaciones, public.perfiles, public.prestamos_personales
  to anon, authenticated, service_role;
revoke all on public.espacio_miembros from public, anon, authenticated;
grant select on public.espacio_miembros to authenticated;

-- ACL de triggers explícitas, incluso en un esquema local recién creado.
grant execute on function public.proteger_perfil(), public.validar_limite_usuarios(),
  public.sincronizar_membresia_perfil(), public.validar_membresia_compatible() to service_role;
-- Etapa 2 aprobada: ejecutar solo esta migración, nunca el historial.
-- Requiere etapa 1. Desplegar cliente compatible antes de habilitar el piloto.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';
lock table public.espacios, public.perfiles, public.espacio_miembros in share row exclusive mode;

create table public.sesiones_espacio (
  session_id uuid not null references auth.sessions(id) on delete cascade,
  usuario_id uuid not null references auth.users(id) on delete cascade,
  espacio_id uuid references public.espacios(id),
  updated_at timestamptz not null default now(),
  primary key (session_id, usuario_id)
);
create index sesiones_espacio_espacio_idx on public.sesiones_espacio(espacio_id);
create table public.miembro_permisos (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null references public.espacios(id),
  miembro_id uuid not null,
  recurso text not null check (recurso in ('finanzas','gastos','ingresos','cuentas','socios','catalogos','recurrencias','integrantes')),
  accion text not null check (accion in ('ver','crear','editar','anular','pagar','cobrar','configurar','invitar')),
  permitido boolean not null default false,
  actualizado_por uuid references public.perfiles(id),
  created_at timestamptz not null default now(),
  foreign key (espacio_id, miembro_id) references public.espacio_miembros(espacio_id,id),
  unique (espacio_id, miembro_id, recurso, accion)
);
create table public.org_invitaciones (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null references public.espacios(id),
  token_hash text not null unique,
  rol text not null check (rol in ('admin','miembro','contador','lectura')),
  vence_at timestamptz not null default (now() + interval '7 days'),
  max_usos integer not null default 1 check (max_usos between 1 and 10),
  usos integer not null default 0 check (usos >= 0 and usos <= max_usos),
  revocada_at timestamptz,
  creada_por uuid not null references public.perfiles(id),
  created_at timestamptz not null default now()
);
create index org_invitaciones_espacio_idx on public.org_invitaciones(espacio_id);
create table public.org_auditoria (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null references public.espacios(id),
  actor_id uuid references public.perfiles(id),
  entidad text not null,
  entidad_id uuid not null,
  accion text not null,
  cambios jsonb not null default '{}',
  created_at timestamptz not null default now()
);
create index org_auditoria_espacio_idx on public.org_auditoria(espacio_id,created_at);
-- Piloto explícito, vacío al aplicar; ninguna familia se convierte automáticamente.
create table public.org_piloto_usuarios (
  usuario_id uuid primary key references auth.users(id) on delete cascade
);
-- Contador persistente: retornar error como dato para no revertir el rate limit.
create table public.org_intentos_invitacion (
  usuario_id uuid primary key references auth.users(id) on delete cascade,
  ventana timestamptz not null default now(),
  intentos integer not null default 0
);
alter table public.espacios add constraint espacios_org_base_check
  check (tipo <> 'organizacion' or (moneda_principal = 'PYG' and limite_usuarios between 1 and 10));

drop index public.espacio_miembros_un_activo_por_usuario;

create or replace function public.sesion_auth_id()
returns uuid language plpgsql stable security definer set search_path = '' as $$
declare v_text text := auth.jwt()->>'session_id'; v_sid uuid;
begin
  if v_text is null or v_text !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then return null; end if;
  v_sid := v_text::uuid;
  if exists (select 1 from auth.sessions where id = v_sid and user_id = auth.uid()) then return v_sid; end if;
  return null;
end $$;

create or replace function public.mi_espacio_id()
returns uuid language plpgsql stable security definer set search_path = '' as $$
declare v_sid uuid := public.sesion_auth_id(); v_eid uuid;
begin
  if v_sid is null then return null; end if;
  select espacio_id into v_eid from public.sesiones_espacio where session_id = v_sid and usuario_id = auth.uid();
  if found then
    return (select espacio_id from public.espacio_miembros where usuario_id = auth.uid() and espacio_id = v_eid and activo);
  end if;
  -- Compatibilidad de clientes familiares con una sola membresía. Nunca perfiles.
  select min(espacio_id::text)::uuid into v_eid from public.espacio_miembros
    where usuario_id = auth.uid() and activo having count(*) = 1;
  return v_eid;
end $$;

create or replace function public.mis_espacios()
returns setof uuid language sql stable security definer set search_path = '' as $$
  select espacio_id from public.espacio_miembros
  where usuario_id = auth.uid() and activo and public.sesion_auth_id() is not null;
$$;

create or replace function public.listar_mis_espacios()
returns table(id uuid, nombre text, tipo text) language sql stable security definer set search_path = '' as $$
  select e.id, e.nombre_familia, e.tipo from public.espacios e
  join public.espacio_miembros m on m.espacio_id = e.id
  where m.usuario_id = auth.uid() and m.activo and public.sesion_auth_id() is not null
  order by e.created_at, e.id;
$$;

create or replace function public.seleccionar_espacio(p_espacio_id uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_sid uuid := public.sesion_auth_id();
begin
  if v_sid is null then raise exception 'Sesión inválida o cerrada' using errcode = '28000'; end if;
  -- Lock compartido con todas las mutaciones; revalidar tras tomarlo.
  insert into public.sesiones_espacio(session_id, usuario_id) values(v_sid, auth.uid()) on conflict do nothing;
  perform 1 from public.sesiones_espacio where session_id = v_sid and usuario_id = auth.uid() for update;
  if not exists (select 1 from public.espacio_miembros where espacio_id = p_espacio_id and usuario_id = auth.uid() and activo) then
    raise exception 'No pertenecés a ese espacio' using errcode = '42501';
  end if;
  update public.sesiones_espacio set espacio_id = p_espacio_id, updated_at = clock_timestamp()
    where session_id = v_sid and usuario_id = auth.uid();
  return p_espacio_id;
end $$;

create or replace function public.validar_contexto(p_espacio_id_esperado uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_sid uuid := public.sesion_auth_id();
begin
  if v_sid is null then raise exception 'Sesión inválida o cerrada' using errcode = '28000'; end if;
  insert into public.sesiones_espacio(session_id, usuario_id, espacio_id)
    values(v_sid, auth.uid(), public.mi_espacio_id()) on conflict do nothing;
  perform 1 from public.sesiones_espacio where session_id = v_sid and usuario_id = auth.uid() for update;
  if p_espacio_id_esperado is null or p_espacio_id_esperado is distinct from public.mi_espacio_id() then
    raise exception 'El espacio cambió; volvé a seleccionarlo' using errcode = '42501';
  end if;
end $$;

create or replace function public.es_admin_espacio(p_espacio_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(p_espacio_id = public.mi_espacio_id() and exists (
    select 1 from public.espacio_miembros where espacio_id = p_espacio_id and usuario_id = auth.uid() and activo and rol_plantilla = 'admin'
  ), false);
$$;

create or replace function public.tiene_permiso(p_espacio_id uuid, p_recurso text, p_accion text)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(p_espacio_id = public.mi_espacio_id() and exists (
    select 1 from public.miembro_permisos p join public.espacio_miembros m on m.id = p.miembro_id and m.espacio_id = p.espacio_id
    join public.espacios e on e.id = m.espacio_id
    where m.usuario_id = auth.uid() and m.activo and e.tipo = 'organizacion'
      and p.espacio_id = p_espacio_id and p.recurso = p_recurso and p.accion = p_accion and p.permitido
  ), false);
$$;

-- Copiar filas efectivas, nunca inferir autorización financiera desde el nombre del rol.
create or replace function public.aplicar_plantilla_miembro(p_miembro_id uuid, p_rol text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_rol not in ('admin','miembro','contador','lectura') or p_rol is null then raise exception 'Plantilla inválida' using errcode = '22023'; end if;
  insert into public.miembro_permisos(espacio_id, miembro_id, recurso, accion, permitido, actualizado_por)
  select m.espacio_id, m.id, r, a,
    case when p_rol = 'admin' then true
      when a = 'ver' and r <> 'integrantes' then true
      when p_rol in ('miembro','contador') and r in ('gastos','ingresos') and a in ('crear','editar') then true
      when p_rol in ('miembro','contador') and ((r = 'gastos' and a = 'pagar') or (r = 'ingresos' and a = 'cobrar')) then true
      when p_rol = 'contador' and ((r in ('gastos','ingresos') and a = 'anular') or (r in ('catalogos','cuentas','recurrencias') and a in ('crear','editar','configurar'))) then true
      else false end, auth.uid()
  from public.espacio_miembros m
  cross join unnest(array['finanzas','gastos','ingresos','cuentas','socios','catalogos','recurrencias','integrantes']) r
  cross join unnest(array['ver','crear','editar','anular','pagar','cobrar','configurar','invitar']) a
  where m.id = p_miembro_id
  on conflict (espacio_id,miembro_id,recurso,accion) do update set permitido = excluded.permitido, actualizado_por = excluded.actualizado_por;
end $$;

create or replace function public.validar_membresia_compatible()
returns trigger language plpgsql security definer set search_path = '' as $$
declare v_limite integer; v_tipo text; v_eid uuid;
begin
  v_eid := case when tg_op = 'DELETE' then old.espacio_id else new.espacio_id end;
  select limite_usuarios, tipo into v_limite,v_tipo from public.espacios where id = v_eid for update;
  if tg_op = 'UPDATE' and (new.espacio_id <> old.espacio_id or new.usuario_id <> old.usuario_id) then
    raise exception 'La identidad de una membresía es inmutable' using errcode = '23514';
  end if;
  if v_tipo = 'organizacion' and tg_op in ('UPDATE','DELETE') and old.activo and old.rol_plantilla = 'admin' then
    if (tg_op = 'DELETE' or not new.activo or new.rol_plantilla <> 'admin') and not exists (
      select 1 from public.espacio_miembros where espacio_id = v_eid and activo and rol_plantilla = 'admin' and id <> old.id
    ) then raise exception 'No se puede quitar al último admin' using errcode = '23514'; end if;
  end if;
  if tg_op = 'DELETE' then return old; end if;
  if not new.activo then return new; end if;
  if tg_op = 'UPDATE' and old.activo then return new; end if;
  if exists (select 1 from public.espacio_miembros where espacio_id = v_eid and usuario_id = new.usuario_id and activo) then return new; end if;
  if (select count(*) from public.espacio_miembros where espacio_id = v_eid and activo) >= v_limite then
    raise exception 'Límite de usuarios alcanzado para este espacio (%)', v_limite using errcode = 'P0001';
  end if;
  return new;
end $$;
drop trigger tr_validar_membresia_compatible on public.espacio_miembros;
create trigger tr_validar_membresia_compatible before insert or update or delete on public.espacio_miembros
  for each row execute function public.validar_membresia_compatible();

create or replace function public.sincronizar_membresia_perfil()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  -- Compatibilidad administrativa SOLO para el hogar legado; nunca toca organizaciones.
  if tg_op = 'UPDATE' and old.espacio_id is distinct from new.espacio_id then
    update public.espacio_miembros set activo = false where usuario_id = new.id and espacio_id = old.espacio_id and activo;
  end if;
  if new.espacio_id is not null then
    insert into public.espacio_miembros(espacio_id,usuario_id,rol_plantilla)
    values(new.espacio_id,new.id,case when new.rol = 'admin_hogar' then 'admin' else 'miembro' end)
    on conflict(espacio_id,usuario_id) do update set activo = true, rol_plantilla = excluded.rol_plantilla;
  end if;
  return new;
end $$;

create or replace function public.crear_organizacion(p_nombre text, p_version integer)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_eid uuid; v_mid uuid;
begin
  if public.sesion_auth_id() is null then raise exception 'Sesión inválida o cerrada' using errcode = '28000'; end if;
  if p_version is distinct from 2 then raise exception 'Recargá la app para usar varios espacios' using errcode = '22023'; end if;
  perform 1 from auth.users where id = v_uid for update;
  if not exists (select 1 from public.org_piloto_usuarios where usuario_id = v_uid) then
    raise exception 'La creación de organizaciones está en piloto cerrado' using errcode = '42501';
  end if;
  if nullif(trim(p_nombre),'') is null or length(trim(p_nombre)) > 100 then raise exception 'Ingresá un nombre de hasta 100 caracteres' using errcode = '22023'; end if;
  insert into public.perfiles(id,nombre) values(v_uid,'Integrante') on conflict do nothing;
  insert into public.espacios(nombre_familia,tipo,moneda_principal,limite_usuarios)
    values(trim(p_nombre),'organizacion','PYG',10) returning id into v_eid;
  insert into public.espacio_miembros(espacio_id,usuario_id,rol_plantilla) values(v_eid,v_uid,'admin') returning id into v_mid;
  perform public.aplicar_plantilla_miembro(v_mid,'admin');
  insert into public.org_auditoria(espacio_id,actor_id,entidad,entidad_id,accion) values(v_eid,v_uid,'espacios',v_eid,'crear');
  return v_eid;
end $$;

create or replace function public.crear_invitacion_org(p_espacio_id_esperado uuid, p_rol text default 'lectura', p_max_usos integer default 1)
returns table(id uuid, token text, vence_at timestamptz) language plpgsql security definer set search_path = '' as $$
declare v_token text; v_id uuid; v_vence timestamptz;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'integrantes','invitar') then raise exception 'No tenés permiso para invitar' using errcode = '42501'; end if;
  if not public.es_admin_espacio(p_espacio_id_esperado) and p_rol is distinct from 'lectura' then
    raise exception 'Una invitación delegada solo puede conceder lectura' using errcode = '42501';
  end if;
  v_token := encode(extensions.gen_random_bytes(24),'hex');
  insert into public.org_invitaciones(espacio_id,token_hash,rol,max_usos,creada_por)
    values(p_espacio_id_esperado,encode(extensions.digest(v_token,'sha256'),'hex'),p_rol,p_max_usos,auth.uid())
    returning org_invitaciones.id,org_invitaciones.vence_at into v_id,v_vence;
  insert into public.org_auditoria(espacio_id,actor_id,entidad,entidad_id,accion,cambios)
    values(p_espacio_id_esperado,auth.uid(),'invitaciones',v_id,'crear',jsonb_build_object('rol',p_rol,'max_usos',p_max_usos));
  return query select v_id,v_token,v_vence;
end $$;

create or replace function public.aceptar_invitacion_org(p_token text, p_version integer)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_i public.org_invitaciones%rowtype; v_mid uuid; v_intentos integer; v_eid uuid;
begin
  if public.sesion_auth_id() is null then raise exception 'Sesión inválida o cerrada' using errcode = '28000'; end if;
  if p_version is distinct from 2 then raise exception 'Recargá la app para usar varios espacios' using errcode = '22023'; end if;
  perform 1 from auth.users where id = auth.uid() for update;
  insert into public.org_intentos_invitacion(usuario_id,intentos) values(auth.uid(),1)
  on conflict(usuario_id) do update set
    intentos = case when org_intentos_invitacion.ventana < now() - interval '15 minutes' then 1 else org_intentos_invitacion.intentos + 1 end,
    ventana = case when org_intentos_invitacion.ventana < now() - interval '15 minutes' then now() else org_intentos_invitacion.ventana end
  returning intentos into v_intentos;
  if v_intentos > 20 then return jsonb_build_object('error','Demasiados intentos; reintentá en 15 minutos'); end if;
  -- Orden único: usuario → espacio → invitación → membresía. Nunca invertirlo.
  select espacio_id into v_eid from public.org_invitaciones where token_hash = encode(extensions.digest(trim(p_token),'sha256'),'hex');
  perform 1 from public.espacios where id = v_eid and tipo = 'organizacion' for update;
  select * into v_i from public.org_invitaciones where espacio_id = v_eid and token_hash = encode(extensions.digest(trim(p_token),'sha256'),'hex') for update;
  if not found or v_i.revocada_at is not null or v_i.vence_at <= now() then return jsonb_build_object('error','Invitación inválida, vencida o revocada'); end if;
  select id into v_mid from public.espacio_miembros where espacio_id = v_i.espacio_id and usuario_id = auth.uid() and activo;
  if found then return jsonb_build_object('espacio_id',v_i.espacio_id); end if;
  if v_i.usos >= v_i.max_usos then return jsonb_build_object('error','La invitación agotó sus usos'); end if;
  if (select count(*) from public.espacio_miembros where espacio_id = v_i.espacio_id and activo) >=
    (select limite_usuarios from public.espacios where id = v_i.espacio_id) then return jsonb_build_object('error','Límite de usuarios alcanzado'); end if;
  insert into public.perfiles(id,nombre) values(auth.uid(),'Integrante') on conflict do nothing;
  insert into public.espacio_miembros(espacio_id,usuario_id,rol_plantilla) values(v_i.espacio_id,auth.uid(),v_i.rol)
    on conflict(espacio_id,usuario_id) do update set activo = true, rol_plantilla = excluded.rol_plantilla returning id into v_mid;
  perform public.aplicar_plantilla_miembro(v_mid,v_i.rol);
  update public.org_invitaciones set usos = usos + 1 where org_invitaciones.id = v_i.id;
  insert into public.org_auditoria(espacio_id,actor_id,entidad,entidad_id,accion) values(v_i.espacio_id,auth.uid(),'miembros',v_mid,'unirse');
  return jsonb_build_object('espacio_id',v_i.espacio_id);
end $$;

create or replace function public.revocar_invitacion_org(p_espacio_id_esperado uuid, p_invitacion_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform 1 from public.espacios where id = p_espacio_id_esperado for update;
  if not public.es_admin_espacio(p_espacio_id_esperado) then raise exception 'Solo admin puede revocar invitaciones' using errcode = '42501'; end if;
  update public.org_invitaciones set revocada_at = now() where id = p_invitacion_id and espacio_id = p_espacio_id_esperado;
  if not found then raise exception 'Invitación inexistente' using errcode = '22023'; end if;
  insert into public.org_auditoria(espacio_id,actor_id,entidad,entidad_id,accion) values(p_espacio_id_esperado,auth.uid(),'invitaciones',p_invitacion_id,'revocar');
end $$;

create or replace function public.actualizar_permisos_miembro(p_espacio_id_esperado uuid, p_miembro_id uuid, p_permisos jsonb default '[]', p_plantilla text default null, p_activo boolean default null)
returns void language plpgsql security definer set search_path = '' as $$
declare v_m public.espacio_miembros%rowtype; v_item jsonb;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not found or not public.es_admin_espacio(p_espacio_id_esperado) then raise exception 'Solo admin puede gestionar integrantes' using errcode = '42501'; end if;
  select * into v_m from public.espacio_miembros where id = p_miembro_id and espacio_id = p_espacio_id_esperado for update;
  if not found then raise exception 'Integrante inexistente' using errcode = '22023'; end if;
  if p_plantilla is not null then
    perform public.aplicar_plantilla_miembro(p_miembro_id,p_plantilla);
  end if;
  update public.espacio_miembros set rol_plantilla = coalesce(p_plantilla,rol_plantilla), activo = coalesce(p_activo,activo) where id = p_miembro_id;
  if jsonb_typeof(p_permisos) <> 'array' or jsonb_array_length(p_permisos) > 64 then raise exception 'Permisos inválidos' using errcode = '22023'; end if;
  for v_item in select value from jsonb_array_elements(p_permisos) loop
    if jsonb_typeof(v_item->'permitido') <> 'boolean' or not (v_item ? 'permitido') then raise exception 'Permiso inválido' using errcode = '22023'; end if;
    insert into public.miembro_permisos(espacio_id,miembro_id,recurso,accion,permitido,actualizado_por)
      values(p_espacio_id_esperado,p_miembro_id,v_item->>'recurso',v_item->>'accion',(v_item->>'permitido')::boolean,auth.uid())
      on conflict(espacio_id,miembro_id,recurso,accion) do update set permitido = excluded.permitido, actualizado_por = auth.uid();
  end loop;
  -- Contextos conservan el ID revocado y mi_espacio_id lo deniega; no hay fallback.
  insert into public.org_auditoria(espacio_id,actor_id,entidad,entidad_id,accion,cambios)
    values(p_espacio_id_esperado,auth.uid(),'miembros',p_miembro_id,'actualizar',jsonb_build_object('plantilla',p_plantilla,'activo',p_activo,'permisos',p_permisos));
end $$;

create or replace function public.listar_integrantes_org(p_espacio_id uuid)
returns table(id uuid, usuario_id uuid, nombre text, rol_plantilla text, activo boolean)
language sql stable security definer set search_path = '' as $$
  select m.id,m.usuario_id,p.nombre,m.rol_plantilla,m.activo from public.espacio_miembros m join public.perfiles p on p.id = m.usuario_id
  where m.espacio_id = p_espacio_id and p_espacio_id = public.mi_espacio_id()
    and (public.tiene_permiso(p_espacio_id,'finanzas','ver') or public.es_admin_espacio(p_espacio_id))
    and (m.activo or public.es_admin_espacio(p_espacio_id)) order by m.created_at,m.id;
$$;

-- RPC familiares: firmas compatibles, membresías explícitas; el legado no decide contexto.
create or replace function public.validar_cliente_multi()
returns void language plpgsql security definer set search_path = '' as $$
begin
  if public.sesion_auth_id() is null then raise exception 'Sesión inválida o cerrada' using errcode = '28000'; end if;
  if exists(select 1 from public.espacio_miembros where usuario_id = auth.uid() and activo)
    and coalesce(nullif(current_setting('request.headers',true),'')::jsonb->>'x-app-version','') <> '2' then
    raise exception 'Recargá la app para usar varios espacios' using errcode = '42501';
  end if;
end $$;

create or replace function public.crear_espacio(p_nombre_espacio text, p_nombre text default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_eid uuid; v_codigo text := ''; v_bytes bytea; i integer;
begin
  if auth.uid() is null then raise exception 'Necesitás iniciar sesión' using errcode = '28000'; end if;
  perform 1 from auth.users where id = auth.uid() for update;
  perform public.validar_cliente_multi();
  if nullif(trim(p_nombre_espacio),'') is null then raise exception 'El nombre del espacio es obligatorio' using errcode = '22023'; end if;
  v_bytes := extensions.gen_random_bytes(8);
  for i in 0..7 loop
    v_codigo := v_codigo || substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', (get_byte(v_bytes,i) % 32) + 1, 1);
  end loop;
  insert into public.espacios(nombre_familia,codigo_invitacion) values(trim(p_nombre_espacio),v_codigo) returning id into v_eid;
  insert into public.perfiles(id,nombre,espacio_id,rol) values(auth.uid(),coalesce(nullif(trim(p_nombre),''),'Admin'),v_eid,'admin_hogar')
    on conflict(id) do nothing;
  insert into public.espacio_miembros(espacio_id,usuario_id,rol_plantilla) values(v_eid,auth.uid(),'admin')
    on conflict(espacio_id,usuario_id) do update set activo = true, rol_plantilla = 'admin';
  -- Solo completa legado vacío; no modifica hogar o rol anterior.
  update public.perfiles set espacio_id = v_eid, rol = case when rol = 'superadmin' then rol else 'admin_hogar' end
    where id = auth.uid() and espacio_id is null;
  return v_eid;
end $$;

create or replace function public.unirse_a_espacio(p_codigo text, p_nombre text default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_e public.espacios%rowtype;
begin
  if auth.uid() is null then raise exception 'Necesitás iniciar sesión' using errcode = '28000'; end if;
  perform 1 from auth.users where id = auth.uid() for update;
  if p_codigo is null or length(trim(p_codigo)) < 6 then raise exception 'Código de invitación inválido' using errcode = '22023'; end if;
  select * into v_e from public.espacios where upper(codigo_invitacion) = upper(trim(p_codigo)) for update;
  if not found then raise exception 'Código de invitación inválido' using errcode = '22023'; end if;
  if v_e.tipo <> 'hogar' then raise exception 'El código familiar solo admite hogares' using errcode = '42501'; end if;
  if exists(select 1 from public.espacio_miembros where espacio_id = v_e.id and usuario_id = auth.uid() and activo) then return v_e.id; end if;
  perform public.validar_cliente_multi();
  if (select count(*) from public.espacio_miembros where espacio_id = v_e.id and activo) >= v_e.limite_usuarios then
    raise exception 'Límite de usuarios alcanzado para este espacio (%)',v_e.limite_usuarios using errcode = 'P0001';
  end if;
  insert into public.perfiles(id,nombre,espacio_id) values(auth.uid(),coalesce(nullif(trim(p_nombre),''),'Miembro'),v_e.id) on conflict do nothing;
  insert into public.espacio_miembros(espacio_id,usuario_id) values(v_e.id,auth.uid())
    on conflict(espacio_id,usuario_id) do update set activo = true;
  update public.perfiles set espacio_id = v_e.id where id = auth.uid() and espacio_id is null;
  return v_e.id;
end $$;

create or replace function public.salir_de_espacio(p_espacio_id_esperado uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform 1 from public.espacios where id = p_espacio_id_esperado for update;
  update public.espacio_miembros set activo = false where espacio_id = p_espacio_id_esperado and usuario_id = auth.uid() and activo;
  update public.perfiles set espacio_id = null where id = auth.uid() and espacio_id = p_espacio_id_esperado;
end $$;

-- No usar perfiles para leer compañeros de otras membresías.
create or replace function public.es_companero_activo(p_usuario_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
 select exists(select 1 from public.espacio_miembros m join public.espacios e on e.id = m.espacio_id
   where m.usuario_id = p_usuario_id and m.activo and m.espacio_id = public.mi_espacio_id()
     and (e.tipo = 'hogar' or public.tiene_permiso(e.id,'finanzas','ver') or public.es_admin_espacio(e.id)));
$$;
alter policy "Ver perfiles de mi espacio" on public.perfiles using (id = auth.uid() or public.es_companero_activo(id));
-- No borrado de identidad si conserva historial/membresías empresariales.
create or replace function public.proteger_baja_perfil_org()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
 if exists(select 1 from public.espacio_miembros m join public.espacios e on e.id = m.espacio_id where m.usuario_id = old.id and e.tipo = 'organizacion') then
   raise exception 'Desactivá la membresía; la identidad conserva historial' using errcode = '23514';
 end if;
 return old;
end $$;
create trigger tr_proteger_baja_perfil_org before delete on public.perfiles for each row execute function public.proteger_baja_perfil_org();

-- Prohibir que políticas permisivas legadas o superadmin habiliten finanzas familiares en org.
create or replace function public.es_hogar(p_espacio_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
 select exists(select 1 from public.espacios where id = p_espacio_id and tipo = 'hogar');
$$;
create policy "Organizaciones solo por RPC" on public.espacios as restrictive for all to authenticated
 using (tipo = 'hogar' or (id = public.mi_espacio_id() and (public.tiene_permiso(id,'finanzas','ver') or public.es_admin_espacio(id))))
 with check (tipo = 'hogar');
-- En organización la lectura del nombre mínimo es listar_mis_espacios, no SELECT *.
create policy "Membresías de compañeros" on public.espacio_miembros for select to authenticated
 using (espacio_id = public.mi_espacio_id() and public.es_admin_espacio(espacio_id));
create policy "Permisos propios o admin" on public.miembro_permisos for select to authenticated
 using (espacio_id = public.mi_espacio_id() and (public.es_admin_espacio(espacio_id) or exists(
   select 1 from public.espacio_miembros m where m.id = miembro_id and m.usuario_id = auth.uid() and m.activo)));
create policy "Invitaciones de admin" on public.org_invitaciones for select to authenticated
 using (espacio_id = public.mi_espacio_id() and public.es_admin_espacio(espacio_id));
create policy "Auditoría de admin" on public.org_auditoria for select to authenticated
 using (espacio_id = public.mi_espacio_id() and public.es_admin_espacio(espacio_id));

-- Escrituras familiares: serializar con selector y comparar el espacio capturado
-- al iniciar el request. Clientes viejos solo funcionan con una membresía.
create or replace function public.validar_escritura_hogar()
returns trigger language plpgsql security definer set search_path = '' as $$
declare v_eid uuid; v_esperado text;
begin
  if current_setting('role',true) not in ('authenticated','anon') then
    if tg_op = 'DELETE' then return old; else return new; end if;
  end if;
  v_eid := case when tg_op = 'DELETE' then old.espacio_id else new.espacio_id end;
  v_esperado := nullif(current_setting('request.headers',true),'')::jsonb->>'x-espacio-id-esperado';
  if v_esperado is null and (select count(*) from public.espacio_miembros where usuario_id = auth.uid() and activo) > 1 then
    raise exception 'Recargá la app y seleccioná un espacio' using errcode = '42501';
  end if;
  perform public.validar_contexto(coalesce(v_esperado::uuid,v_eid));
  if v_eid is distinct from public.mi_espacio_id() or not public.es_hogar(v_eid) then raise exception 'Espacio familiar inválido' using errcode = '42501'; end if;
  if tg_op = 'UPDATE' and old.espacio_id is distinct from new.espacio_id then raise exception 'No se puede mover un registro entre espacios' using errcode = '42501'; end if;
  if tg_table_name = 'cuotas_detalle' and tg_op <> 'DELETE' then
   if not exists(select 1 from public.deudas_maestras where id = new.deuda_maestra_id and espacio_id = v_eid) then
    raise exception 'Deuda de otro espacio' using errcode = '23514';
   end if;
  end if;
  if tg_table_name = 'historial_salarios' and tg_op <> 'DELETE' then
   if new.ingreso_programado_id is not null and not exists(select 1 from public.ingresos_programados where id = new.ingreso_programado_id and espacio_id = v_eid) then
    raise exception 'Salario de otro espacio' using errcode = '23514';
   end if;
  end if;
  if tg_op = 'DELETE' then return old; else return new; end if;
end $$;
do $$ declare t text; begin
 foreach t in array array['gastos','gastos_programados','ingresos_mensuales','ingresos_programados','historial_salarios','deudas_maestras','cuotas_detalle','notificaciones','cuentas_maestras','cuentas_pendientes','prestamos_personales'] loop
  execute format('create policy "Solo hogar activo" on public.%I as restrictive for all to authenticated using (espacio_id = public.mi_espacio_id() and public.es_hogar(espacio_id)) with check (espacio_id = public.mi_espacio_id() and public.es_hogar(espacio_id))',t);
  execute format('create trigger tr_validar_escritura_hogar before insert or update or delete on public.%I for each row execute function public.validar_escritura_hogar()',t);
 end loop;
 foreach t in array array['sesiones_espacio','miembro_permisos','org_invitaciones','org_auditoria','org_piloto_usuarios','org_intentos_invitacion'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('revoke all on public.%I from public, anon, authenticated',t);
  execute format('grant all on public.%I to service_role',t);
 end loop;
end $$;
grant select on public.miembro_permisos, public.org_auditoria to authenticated;
-- Nunca exponer token_hash; se entrega token claro una sola vez desde la RPC.
grant select(id,espacio_id,rol,vence_at,max_usos,usos,revocada_at,creada_por,created_at) on public.org_invitaciones to authenticated;

-- ACL explícitas para todos los helpers nuevos y RPC. Funciones internas sin EXECUTE cliente.
revoke all on function public.sesion_auth_id(), public.seleccionar_espacio(uuid), public.listar_mis_espacios(),
 public.validar_contexto(uuid), public.es_admin_espacio(uuid), public.tiene_permiso(uuid,text,text),
 public.aplicar_plantilla_miembro(uuid,text), public.crear_organizacion(text,integer),
 public.crear_invitacion_org(uuid,text,integer), public.aceptar_invitacion_org(text,integer),
 public.revocar_invitacion_org(uuid,uuid), public.actualizar_permisos_miembro(uuid,uuid,jsonb,text,boolean),
 public.listar_integrantes_org(uuid), public.validar_cliente_multi(), public.es_companero_activo(uuid),
 public.es_hogar(uuid), public.validar_escritura_hogar(), public.proteger_baja_perfil_org(), public.salir_de_espacio(uuid)
 from public, anon, authenticated;
grant execute on function public.sesion_auth_id(), public.seleccionar_espacio(uuid), public.listar_mis_espacios(),
 public.validar_contexto(uuid), public.es_admin_espacio(uuid), public.tiene_permiso(uuid,text,text),
 public.aplicar_plantilla_miembro(uuid,text), public.crear_organizacion(text,integer),
 public.crear_invitacion_org(uuid,text,integer), public.aceptar_invitacion_org(text,integer),
 public.revocar_invitacion_org(uuid,uuid), public.actualizar_permisos_miembro(uuid,uuid,jsonb,text,boolean),
 public.listar_integrantes_org(uuid), public.validar_cliente_multi(), public.es_companero_activo(uuid),
 public.es_hogar(uuid), public.validar_escritura_hogar(), public.proteger_baja_perfil_org(), public.salir_de_espacio(uuid)
 to service_role;
grant execute on function public.sesion_auth_id(), public.seleccionar_espacio(uuid), public.listar_mis_espacios(),
 public.es_admin_espacio(uuid), public.tiene_permiso(uuid,text,text), public.crear_organizacion(text,integer),
 public.crear_invitacion_org(uuid,text,integer), public.aceptar_invitacion_org(text,integer),
 public.revocar_invitacion_org(uuid,uuid), public.actualizar_permisos_miembro(uuid,uuid,jsonb,text,boolean),
 public.listar_integrantes_org(uuid), public.es_companero_activo(uuid), public.es_hogar(uuid), public.salir_de_espacio(uuid)
 to authenticated;

-- Un JWT de sesión cerrada tampoco conserva vías de superadmin heredadas.
create or replace function public.es_superadmin()
returns boolean language sql stable security definer set search_path = '' as $$
 select public.sesion_auth_id() is not null and coalesce((select rol = 'superadmin' from public.perfiles where id = auth.uid()),false);
$$;
create policy "Sesión vigente perfiles" on public.perfiles as restrictive for all to authenticated
 using (public.sesion_auth_id() is not null) with check (public.sesion_auth_id() is not null);
create policy "Sesión vigente membresías" on public.espacio_miembros as restrictive for all to authenticated
 using (public.sesion_auth_id() is not null) with check (public.sesion_auth_id() is not null);
create policy "No editar org directamente" on public.espacios as restrictive for update to authenticated
 using (tipo = 'hogar') with check (tipo = 'hogar');
create policy "No borrar org directamente" on public.espacios as restrictive for delete to authenticated using (tipo = 'hogar');
create or replace function public.listar_miembros_hogar(p_espacio_id uuid)
returns table(id uuid, espacio_id uuid, nombre text, rol text, created_at timestamptz)
language sql stable security definer set search_path = '' as $$
 select p.id,m.espacio_id,p.nombre,case when p.rol = 'superadmin' then p.rol when m.rol_plantilla = 'admin' then 'admin_hogar' else 'miembro' end,p.created_at
 from public.espacio_miembros m join public.perfiles p on p.id = m.usuario_id
 where m.espacio_id = p_espacio_id and m.activo and p_espacio_id = public.mi_espacio_id() and public.es_hogar(p_espacio_id);
$$;
revoke all on function public.listar_miembros_hogar(uuid) from public,anon;
grant execute on function public.listar_miembros_hogar(uuid) to authenticated,service_role;
commit;

-- Correcciones de la revisión de seguridad de etapa 2 (docs/REVIEW_ETAPA2.md).
-- Requiere etapa 2. NO aplicada en producción: necesita OK explícito del dueño.
-- 1. ALTO: una invitación vale solo mientras su creador conserve la autoridad
--    que tenía al emitirla. Bajas y degradaciones revocan lo pendiente.
-- 2. MEDIO: salir de un espacio borra los contextos de sesión que lo apuntaban.
-- 3. MEDIO: el borrado en cascada de un hogar (superadmin) no choca con la
--    guarda de escrituras familiares ni con contextos de sesión que lo apuntan.
-- 4. MEDIO (M6, decisión del dueño): quien fue dado de baja no reingresa con
--    una invitación emitida antes de su baja. Vuelve solo si un admin lo
--    reactiva o le envía una invitación nueva.

-- Un contexto no es historial: si el espacio desaparece, la sesión vuelve a elegir.
alter table public.sesiones_espacio drop constraint sesiones_espacio_espacio_id_fkey,
  add constraint sesiones_espacio_espacio_id_fkey foreign key (espacio_id) references public.espacios(id) on delete cascade;

-- Sello de baja: lo escribe solo el servidor (authenticated no tiene UPDATE).
alter table public.espacio_miembros add column desactivado_at timestamptz;
-- Bajas previas en organizaciones: fecha desconocida, tomar el momento de migrar
-- para que ningún link anterior las reabra. Hogares no usan invitaciones org.
update public.espacio_miembros m set desactivado_at = now()
  from public.espacios e
  where e.id = m.espacio_id and e.tipo = 'organizacion' and not m.activo;
create or replace function public.sellar_baja_membresia()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    new.desactivado_at := case when new.activo then null else clock_timestamp() end;
  elsif old.activo and not new.activo then
    new.desactivado_at := clock_timestamp();
  else
    new.desactivado_at := old.desactivado_at;
  end if;
  return new;
end $$;
-- Comparar emisión y baja con el mismo reloj, aun dentro de una transacción.
alter table public.org_invitaciones alter column created_at set default clock_timestamp();
create trigger tr_sellar_baja_membresia before insert or update on public.espacio_miembros
  for each row execute function public.sellar_baja_membresia();

-- Autoridad vigente del creador. Se evalúa con el lock del espacio tomado.
create or replace function public.invitacion_vigente(p_invitacion_id uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.org_invitaciones i
    join public.espacio_miembros m on m.espacio_id = i.espacio_id and m.usuario_id = i.creada_por and m.activo
    where i.id = p_invitacion_id
      and (m.rol_plantilla = 'admin' or (i.rol = 'lectura' and exists (
        select 1 from public.miembro_permisos p
        where p.espacio_id = m.espacio_id and p.miembro_id = m.id
          and p.recurso = 'integrantes' and p.accion = 'invitar' and p.permitido)))
  );
$$;

create or replace function public.aceptar_invitacion_org(p_token text, p_version integer)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_i public.org_invitaciones%rowtype; v_mid uuid; v_intentos integer; v_eid uuid; v_baja timestamptz;
begin
  if public.sesion_auth_id() is null then raise exception 'Sesión inválida o cerrada' using errcode = '28000'; end if;
  if p_version is distinct from 2 then raise exception 'Recargá la app para usar varios espacios' using errcode = '22023'; end if;
  perform 1 from auth.users where id = auth.uid() for update;
  insert into public.org_intentos_invitacion(usuario_id,intentos) values(auth.uid(),1)
  on conflict(usuario_id) do update set
    intentos = case when org_intentos_invitacion.ventana < now() - interval '15 minutes' then 1 else org_intentos_invitacion.intentos + 1 end,
    ventana = case when org_intentos_invitacion.ventana < now() - interval '15 minutes' then now() else org_intentos_invitacion.ventana end
  returning intentos into v_intentos;
  if v_intentos > 20 then return jsonb_build_object('error','Demasiados intentos; reintentá en 15 minutos'); end if;
  -- Orden único: usuario → espacio → invitación → membresía. Nunca invertirlo.
  select espacio_id into v_eid from public.org_invitaciones where token_hash = encode(extensions.digest(trim(p_token),'sha256'),'hex');
  perform 1 from public.espacios where id = v_eid and tipo = 'organizacion' for update;
  select * into v_i from public.org_invitaciones where espacio_id = v_eid and token_hash = encode(extensions.digest(trim(p_token),'sha256'),'hex') for update;
  if not found or v_i.revocada_at is not null or v_i.vence_at <= now() then return jsonb_build_object('error','Invitación inválida, vencida o revocada'); end if;
  select id into v_mid from public.espacio_miembros where espacio_id = v_i.espacio_id and usuario_id = auth.uid() and activo;
  if found then return jsonb_build_object('espacio_id',v_i.espacio_id); end if;
  -- El creador pudo ser dado de baja o degradado después de emitirla.
  if not public.invitacion_vigente(v_i.id) then
    update public.org_invitaciones set revocada_at = now() where org_invitaciones.id = v_i.id;
    return jsonb_build_object('error','Invitación inválida, vencida o revocada');
  end if;
  -- M6: una baja no se revierte con un link previo, ni siquiera multiuso.
  select desactivado_at into v_baja from public.espacio_miembros
    where espacio_id = v_i.espacio_id and usuario_id = auth.uid() and not activo;
  if v_baja is not null and v_i.created_at <= v_baja then
    return jsonb_build_object('error','Fuiste dado de baja: pedí a un admin que te reactive o te envíe una invitación nueva');
  end if;
  if v_i.usos >= v_i.max_usos then return jsonb_build_object('error','La invitación agotó sus usos'); end if;
  if (select count(*) from public.espacio_miembros where espacio_id = v_i.espacio_id and activo) >=
    (select limite_usuarios from public.espacios where id = v_i.espacio_id) then return jsonb_build_object('error','Límite de usuarios alcanzado'); end if;
  insert into public.perfiles(id,nombre) values(auth.uid(),'Integrante') on conflict do nothing;
  insert into public.espacio_miembros(espacio_id,usuario_id,rol_plantilla) values(v_i.espacio_id,auth.uid(),v_i.rol)
    on conflict(espacio_id,usuario_id) do update set activo = true, rol_plantilla = excluded.rol_plantilla returning id into v_mid;
  perform public.aplicar_plantilla_miembro(v_mid,v_i.rol);
  update public.org_invitaciones set usos = usos + 1 where org_invitaciones.id = v_i.id;
  insert into public.org_auditoria(espacio_id,actor_id,entidad,entidad_id,accion) values(v_i.espacio_id,auth.uid(),'miembros',v_mid,'unirse');
  return jsonb_build_object('espacio_id',v_i.espacio_id);
end $$;

-- Defensa en profundidad y visibilidad en la UI: al dar de baja o quitar admin,
-- revocar lo pendiente. Corre con el lock del espacio que toma el trigger BEFORE.
create or replace function public.revocar_invitaciones_de_baja()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.activo and not new.activo then
    update public.org_invitaciones set revocada_at = now()
      where espacio_id = new.espacio_id and creada_por = new.usuario_id and revocada_at is null;
  elsif old.rol_plantilla = 'admin' and new.rol_plantilla <> 'admin' then
    update public.org_invitaciones set revocada_at = now()
      where espacio_id = new.espacio_id and creada_por = new.usuario_id and revocada_at is null and rol <> 'lectura';
  end if;
  return new;
end $$;
create trigger tr_revocar_invitaciones_de_baja after update of activo, rol_plantilla on public.espacio_miembros
  for each row execute function public.revocar_invitaciones_de_baja();

create or replace function public.salir_de_espacio(p_espacio_id_esperado uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform 1 from public.espacios where id = p_espacio_id_esperado for update;
  update public.espacio_miembros set activo = false where espacio_id = p_espacio_id_esperado and usuario_id = auth.uid() and activo;
  update public.perfiles set espacio_id = null where id = auth.uid() and espacio_id = p_espacio_id_esperado;
  -- Sin esto, un hogar creado o unido después queda inaccesible hasta reelegirlo.
  delete from public.sesiones_espacio where usuario_id = auth.uid() and espacio_id = p_espacio_id_esperado;
end $$;

create or replace function public.validar_escritura_hogar()
returns trigger language plpgsql security definer set search_path = '' as $$
declare v_eid uuid; v_esperado text;
begin
  if current_setting('role',true) not in ('authenticated','anon') then
    if tg_op = 'DELETE' then return old; else return new; end if;
  end if;
  v_eid := case when tg_op = 'DELETE' then old.espacio_id else new.espacio_id end;
  -- Cascada de un espacio ya borrado (solo superadmin borra espacios por RLS):
  -- la acción referencial no es una escritura de la sesión y no tiene contexto.
  if tg_op <> 'INSERT' and old.espacio_id is not distinct from v_eid
     and not exists (select 1 from public.espacios where id = old.espacio_id) then
    if tg_op = 'DELETE' then return old; else return new; end if;
  end if;
  v_esperado := nullif(current_setting('request.headers',true),'')::jsonb->>'x-espacio-id-esperado';
  if v_esperado is null and (select count(*) from public.espacio_miembros where usuario_id = auth.uid() and activo) > 1 then
    raise exception 'Recargá la app y seleccioná un espacio' using errcode = '42501';
  end if;
  perform public.validar_contexto(coalesce(v_esperado::uuid,v_eid));
  if v_eid is distinct from public.mi_espacio_id() or not public.es_hogar(v_eid) then raise exception 'Espacio familiar inválido' using errcode = '42501'; end if;
  if tg_op = 'UPDATE' and old.espacio_id is distinct from new.espacio_id then raise exception 'No se puede mover un registro entre espacios' using errcode = '42501'; end if;
  if tg_table_name = 'cuotas_detalle' and tg_op <> 'DELETE' then
   if not exists(select 1 from public.deudas_maestras where id = new.deuda_maestra_id and espacio_id = v_eid) then
    raise exception 'Deuda de otro espacio' using errcode = '23514';
   end if;
  end if;
  if tg_table_name = 'historial_salarios' and tg_op <> 'DELETE' then
   if new.ingreso_programado_id is not null and not exists(select 1 from public.ingresos_programados where id = new.ingreso_programado_id and espacio_id = v_eid) then
    raise exception 'Salario de otro espacio' using errcode = '23514';
   end if;
  end if;
  if tg_op = 'DELETE' then return old; else return new; end if;
end $$;

revoke all on function public.invitacion_vigente(uuid), public.revocar_invitaciones_de_baja(), public.sellar_baja_membresia() from public, anon, authenticated;
grant execute on function public.invitacion_vigente(uuid), public.revocar_invitaciones_de_baja(), public.sellar_baja_membresia() to service_role;


-- Etapa 3 aprobada: Tesorería mínima (cuentas en cero, operaciones, apuntes,
-- movimientos de socios, reporte por socio y reversión referenciada).
-- Requiere etapa 2, correcciones de revisión y M6 incremental (20261128130000).
-- Preparación local: no habilitar flujos de socios sin comprobantes verificados.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';
lock table public.espacios, public.espacio_miembros, public.miembro_permisos in share row exclusive mode;

create table public.org_cuentas (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null references public.espacios(id),
  nombre text not null check (length(trim(nombre)) between 1 and 100),
  tipo text not null check (tipo in ('banco','billetera','efectivo','socio')),
  moneda text not null check (moneda in ('PYG','USD','BRL')),
  titular_miembro_id uuid,
  referencia text check (referencia is null or length(trim(referencia)) <= 160),
  activa boolean not null default true,
  created_at timestamptz not null default now(),
  constraint org_cuentas_espacio_id_id_key unique (espacio_id, id),
  constraint org_cuentas_titular_fkey foreign key (espacio_id, titular_miembro_id) references public.espacio_miembros(espacio_id, id),
  constraint org_cuentas_titular_check check ((tipo = 'socio' and titular_miembro_id is not null) or (tipo <> 'socio' and titular_miembro_id is null)),
  constraint org_cuentas_nombre_moneda_key unique (espacio_id, nombre, moneda)
);
create index org_cuentas_espacio_idx on public.org_cuentas(espacio_id, activa);
create index org_cuentas_titular_idx on public.org_cuentas(espacio_id, titular_miembro_id) where titular_miembro_id is not null;

create table public.org_operaciones (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null references public.espacios(id),
  tipo text not null check (tipo in ('pago','cobro','transferencia','financiacion_socio','reembolso_socio','retiro_socio','ajuste','reversion')),
  fecha_efectiva date not null,
  registrado_por uuid not null references public.perfiles(id),
  idempotencia uuid not null,
  solicitud_hash text not null check (solicitud_hash ~ '^[0-9a-f]{64}$'),
  reversa_de uuid,
  motivo text check (motivo is null or length(trim(motivo)) <= 300),
  comprobante_id uuid,
  created_at timestamptz not null default now(),
  constraint org_operaciones_espacio_id_id_key unique (espacio_id, id),
  constraint org_operaciones_espacio_idempotencia_key unique (espacio_id, idempotencia),
  constraint org_operaciones_reversa_de_key unique (reversa_de),
  constraint org_operaciones_comprobante_id_key unique (comprobante_id),
  constraint org_operaciones_reversa_fkey foreign key (espacio_id, reversa_de) references public.org_operaciones(espacio_id, id),
  constraint org_operaciones_reversion_check check ((tipo = 'reversion' and reversa_de is not null and nullif(trim(motivo),'') is not null) or (tipo <> 'reversion' and reversa_de is null))
);
create index org_operaciones_espacio_fecha_idx on public.org_operaciones(espacio_id, fecha_efectiva desc, created_at desc);

-- Se llama con el lock de espacios tomado: serializa reintentos concurrentes.
-- Una clave no confirma otra solicitud ni revela la operación de otro actor.
create or replace function public.reintento_operacion_org(p_espacio uuid, p_clave uuid, p_hash text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_op public.org_operaciones%rowtype;
begin
  select * into v_op from public.org_operaciones
    where espacio_id = p_espacio and idempotencia = p_clave;
  if not found then return null; end if;
  if v_op.registrado_por is distinct from auth.uid() or v_op.solicitud_hash is distinct from p_hash then
    raise exception 'La clave de idempotencia ya pertenece a otra solicitud' using errcode = '22023';
  end if;
  return v_op.id;
end $$;
revoke all on function public.reintento_operacion_org(uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.reintento_operacion_org(uuid,uuid,text) to service_role;

create table public.org_apuntes (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null references public.espacios(id),
  operacion_id uuid not null,
  cuenta_id uuid not null,
  importe_firmado numeric(20,6) not null check (importe_firmado <> 0),
  tasa_base numeric(20,10) not null check (tasa_base > 0),
  importe_base_firmado numeric(20,6) not null check (importe_base_firmado <> 0 and (importe_firmado > 0) = (importe_base_firmado > 0)),
  fuente_tasa text not null check (length(trim(fuente_tasa)) between 1 and 80),
  fecha_tasa timestamptz not null default now(),
  created_at timestamptz not null default now(),
  constraint org_apuntes_operacion_fkey foreign key (espacio_id, operacion_id) references public.org_operaciones(espacio_id, id),
  constraint org_apuntes_cuenta_fkey foreign key (espacio_id, cuenta_id) references public.org_cuentas(espacio_id, id)
);
create index org_apuntes_espacio_cuenta_idx on public.org_apuntes(espacio_id, cuenta_id, created_at desc);
create index org_apuntes_espacio_operacion_idx on public.org_apuntes(espacio_id, operacion_id);

create table public.org_movimientos_socios (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null references public.espacios(id),
  operacion_id uuid not null,
  miembro_id uuid not null,
  clase text not null check (clase in ('prestamo','reembolso','retiro','devolucion','ajuste')),
  moneda text not null check (moneda in ('PYG','USD','BRL')),
  importe_deuda_firmado numeric(20,6) not null check (importe_deuda_firmado <> 0),
  tasa_base numeric(20,10) not null check (tasa_base > 0),
  importe_base_firmado numeric(20,6) not null check (importe_base_firmado <> 0 and (importe_deuda_firmado > 0) = (importe_base_firmado > 0)),
  created_at timestamptz not null default now(),
  constraint org_movimientos_socios_operacion_fkey foreign key (espacio_id, operacion_id) references public.org_operaciones(espacio_id, id),
  constraint org_movimientos_socios_miembro_fkey foreign key (espacio_id, miembro_id) references public.espacio_miembros(espacio_id, id)
);
create index org_movimientos_socios_espacio_miembro_idx on public.org_movimientos_socios(espacio_id, miembro_id, created_at desc);
create index org_movimientos_socios_espacio_operacion_idx on public.org_movimientos_socios(espacio_id, operacion_id);

-- Ningún registro contabilizado se edita ni se borra, ni siquiera con privilegios elevados.
create or replace function public.proteger_inmutabilidad_libro_org()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  raise exception 'Los registros contabilizados son inmutables; usá reversión referenciada' using errcode = '23514';
end $$;

create trigger tr_inmutable_org_operaciones before update or delete on public.org_operaciones
  for each row execute function public.proteger_inmutabilidad_libro_org();
create trigger tr_inmutable_org_apuntes before update or delete on public.org_apuntes
  for each row execute function public.proteger_inmutabilidad_libro_org();
create trigger tr_inmutable_org_movimientos_socios before update or delete on public.org_movimientos_socios
  for each row execute function public.proteger_inmutabilidad_libro_org();

create or replace function public.proteger_cuenta_org()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'Las cuentas no se eliminan; podés desactivarlas' using errcode = '23514';
  end if;
  if new.espacio_id is distinct from old.espacio_id or new.moneda is distinct from old.moneda
     or new.tipo is distinct from old.tipo or new.titular_miembro_id is distinct from old.titular_miembro_id then
    raise exception 'La moneda, tipo y titular de una cuenta son inmutables' using errcode = '23514';
  end if;
  return new;
end $$;
create trigger tr_proteger_cuenta_org before update or delete on public.org_cuentas
  for each row execute function public.proteger_cuenta_org();

create or replace function public.proteger_moneda_base_org()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.tipo = 'organizacion' and new.moneda_principal is distinct from old.moneda_principal
     and exists (select 1 from public.org_apuntes where espacio_id = old.id) then
    raise exception 'La moneda base es inmutable después del primer asiento' using errcode = '23514';
  end if;
  return new;
end $$;
create trigger tr_proteger_moneda_base_org before update of moneda_principal on public.espacios
  for each row execute function public.proteger_moneda_base_org();

-- Validación de precisión y tasa contra la moneda base PYG (nunca usar 1 como fallback en USD/BRL).
create or replace function public.validar_importe_tasa_org(
  p_moneda text, p_importe numeric, p_tasa numeric, p_fuente text
) returns void language plpgsql immutable security definer set search_path = '' as $$
begin
  if p_moneda is null or p_moneda not in ('PYG','USD','BRL') then
    raise exception 'Moneda inválida: %', p_moneda using errcode = '22023';
  end if;
  if p_importe is null or p_importe::text in ('NaN','Infinity','-Infinity') or p_importe <= 0 then
    raise exception 'El importe debe ser mayor a cero' using errcode = '22023';
  end if;
  if p_moneda = 'PYG' and p_importe <> trunc(p_importe, 0) then
    raise exception 'Los importes en PYG no admiten decimales' using errcode = '22023';
  end if;
  if p_moneda in ('USD','BRL') and p_importe <> trunc(p_importe, 2) then
    raise exception 'Los importes en % admiten hasta 2 decimales', p_moneda using errcode = '22023';
  end if;
  if p_tasa is null or p_tasa::text in ('NaN','Infinity','-Infinity') or p_tasa <= 0 or p_tasa <> trunc(p_tasa,10) then
    raise exception 'La tasa de cambio es obligatoria y debe ser mayor a cero' using errcode = '22023';
  end if;
  if p_moneda = 'PYG' and p_tasa <> 1 then
    raise exception 'La tasa para la moneda base PYG debe ser exactamente 1' using errcode = '22023';
  end if;
  if p_moneda in ('USD','BRL') and p_tasa <= 1 then
    raise exception 'Confirmá una tasa manual real en PYG por 1 % (prohibido usar 1 como fallback)', p_moneda using errcode = '22023';
  end if;
  if nullif(trim(p_fuente),'') is null or length(trim(p_fuente)) > 80 then
    raise exception 'Indicá la fuente de la tasa' using errcode = '22023';
  end if;
end $$;

-- Vistas calculadas con permisos del invocador (security_invoker = true).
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
  count(a.id)::integer as cantidad_movimientos
from public.org_cuentas c
left join public.espacio_miembros m on m.espacio_id = c.espacio_id and m.id = c.titular_miembro_id
left join public.perfiles p on p.id = m.usuario_id
left join public.org_apuntes a on a.espacio_id = c.espacio_id and a.cuenta_id = c.id
where c.espacio_id = public.mi_espacio_id()
  and public.tiene_permiso(c.espacio_id, 'finanzas', 'ver')
  and public.tiene_permiso(c.espacio_id, 'cuentas', 'ver')
group by c.id, p.nombre;

-- Reporte por socio con tres columnas separadas: custodia, empresa le debe y socio debe a empresa.
-- Parte de cero y nunca compensa custodia contra deuda silenciosamente.
create or replace view public.org_reporte_socios
with (security_invoker = true) as
with monedas as (
  select unnest(array['PYG','USD','BRL']::text[]) as moneda
),
custodia as (
  select c.espacio_id, c.titular_miembro_id as miembro_id, c.moneda,
    coalesce(sum(a.importe_firmado), 0)::numeric(20,6) as custodia,
    coalesce(sum(a.importe_base_firmado), 0)::numeric(20,6) as custodia_base
  from public.org_cuentas c
  left join public.org_apuntes a on a.espacio_id = c.espacio_id and a.cuenta_id = c.id
  where c.tipo = 'socio' and c.titular_miembro_id is not null
  group by c.espacio_id, c.titular_miembro_id, c.moneda
),
deuda as (
  select ms.espacio_id, ms.miembro_id, ms.moneda,
    coalesce(sum(ms.importe_deuda_firmado), 0)::numeric(20,6) as neto,
    coalesce(sum(ms.importe_base_firmado), 0)::numeric(20,6) as neto_base,
    count(ms.id)::integer as movimientos_deuda
  from public.org_movimientos_socios ms
  group by ms.espacio_id, ms.miembro_id, ms.moneda
)
select
  m.espacio_id,
  m.id as miembro_id,
  m.usuario_id,
  p.nombre as socio_nombre,
  m.rol_plantilla,
  m.activo,
  mo.moneda,
  coalesce(cu.custodia, 0)::numeric(20,6) as custodia,
  coalesce(cu.custodia_base, 0)::numeric(20,6) as custodia_base,
  greatest(coalesce(de.neto, 0), 0)::numeric(20,6) as empresa_debe_al_socio,
  greatest(coalesce(de.neto_base, 0), 0)::numeric(20,6) as empresa_debe_al_socio_base,
  greatest(-coalesce(de.neto, 0), 0)::numeric(20,6) as socio_debe_a_empresa,
  greatest(-coalesce(de.neto_base, 0), 0)::numeric(20,6) as socio_debe_a_empresa_base,
  coalesce(de.movimientos_deuda, 0)::integer as movimientos_deuda
from public.espacio_miembros m
join public.perfiles p on p.id = m.usuario_id
cross join monedas mo
left join custodia cu on cu.espacio_id = m.espacio_id and cu.miembro_id = m.id and cu.moneda = mo.moneda
left join deuda de on de.espacio_id = m.espacio_id and de.miembro_id = m.id and de.moneda = mo.moneda
where m.espacio_id = public.mi_espacio_id()
  and public.tiene_permiso(m.espacio_id, 'finanzas', 'ver')
  and public.tiene_permiso(m.espacio_id, 'socios', 'ver')
  and (
    mo.moneda = 'PYG'
    or coalesce(cu.custodia, 0) <> 0
    or coalesce(de.neto, 0) <> 0
    or exists (
      select 1 from public.org_cuentas c2
      where c2.espacio_id = m.espacio_id and c2.titular_miembro_id = m.id and c2.moneda = mo.moneda
    )
  );

-- Crear cuenta siempre en cero (sin saldo inicial ni operación de apertura).
create or replace function public.crear_cuenta_org(
  p_espacio_id_esperado uuid,
  p_nombre text,
  p_tipo text,
  p_moneda text default 'PYG',
  p_titular_miembro_id uuid default null,
  p_referencia text default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not found or not public.tiene_permiso(p_espacio_id_esperado, 'cuentas', 'crear') then
    raise exception 'No tenés permiso para crear cuentas' using errcode = '42501';
  end if;
  if nullif(trim(p_nombre),'') is null or length(trim(p_nombre)) > 100 then
    raise exception 'Ingresá un nombre de cuenta de hasta 100 caracteres' using errcode = '22023';
  end if;
  if p_tipo not in ('banco','billetera','efectivo','socio') then
    raise exception 'Tipo de cuenta inválido' using errcode = '22023';
  end if;
  if p_moneda is null or p_moneda not in ('PYG','USD','BRL') then
    raise exception 'Moneda inválida' using errcode = '22023';
  end if;
  if p_tipo = 'socio' then
    if p_titular_miembro_id is null or not exists (
      select 1 from public.espacio_miembros
      where espacio_id = p_espacio_id_esperado and id = p_titular_miembro_id and activo
    ) then
      raise exception 'Seleccioná un socio activo como titular de la cuenta' using errcode = '22023';
    end if;
  elsif p_titular_miembro_id is not null then
    raise exception 'Solo las cuentas de custodia de socio llevan titular' using errcode = '22023';
  end if;
  insert into public.org_cuentas(espacio_id, nombre, tipo, moneda, titular_miembro_id, referencia)
    values(p_espacio_id_esperado, trim(p_nombre), p_tipo, p_moneda, p_titular_miembro_id, nullif(trim(p_referencia),''))
    returning id into v_id;
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'cuentas', v_id, 'crear',
      jsonb_build_object('nombre', trim(p_nombre), 'tipo', p_tipo, 'moneda', p_moneda, 'titular_miembro_id', p_titular_miembro_id));
  return v_id;
end $$;

create or replace function public.actualizar_cuenta_org(
  p_espacio_id_esperado uuid,
  p_cuenta_id uuid,
  p_nombre text default null,
  p_referencia text default null,
  p_activa boolean default null
) returns void language plpgsql security definer set search_path = '' as $$
declare v_c public.org_cuentas%rowtype;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not found or not (
    public.tiene_permiso(p_espacio_id_esperado, 'cuentas', 'editar')
    or public.tiene_permiso(p_espacio_id_esperado, 'cuentas', 'configurar')
  ) then
    raise exception 'No tenés permiso para editar cuentas' using errcode = '42501';
  end if;
  select * into v_c from public.org_cuentas where id = p_cuenta_id and espacio_id = p_espacio_id_esperado for update;
  if not found then raise exception 'Cuenta inexistente en esta organización' using errcode = '22023'; end if;
  if p_nombre is not null and (nullif(trim(p_nombre),'') is null or length(trim(p_nombre)) > 100) then
    raise exception 'Nombre de cuenta inválido' using errcode = '22023';
  end if;
  update public.org_cuentas
    set nombre = coalesce(nullif(trim(p_nombre),''), nombre),
        referencia = case when p_referencia is null then referencia else nullif(trim(p_referencia),'') end,
        activa = coalesce(p_activa, activa)
    where id = p_cuenta_id and espacio_id = p_espacio_id_esperado;
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'cuentas', p_cuenta_id, 'actualizar',
      jsonb_build_object('nombre', coalesce(nullif(trim(p_nombre),''), v_c.nombre), 'activa', coalesce(p_activa, v_c.activa)));
end $$;

-- Transferencia entre cuentas de misma moneda o cambio PYG/USD/BRL con tasa manual confirmada.
-- Requiere cuentas.pagar (salida) y cuentas.cobrar (entrada).
create or replace function public.transferir_org(
  p_espacio_id_esperado uuid,
  p_idempotencia uuid,
  p_cuenta_origen_id uuid,
  p_cuenta_destino_id uuid,
  p_importe_origen numeric,
  p_importe_destino numeric default null,
  p_fecha_efectiva date default current_date,
  p_tasa_origen_base numeric default null,
  p_tasa_destino_base numeric default null,
  p_fuente_tasa text default 'manual_confirmada',
  p_motivo text default null,
  p_confirmar_saldo_insuficiente boolean default false
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_op_id uuid;
  v_hash text := encode(extensions.digest(jsonb_build_array('transferir_org',p_cuenta_origen_id,p_cuenta_destino_id,p_importe_origen,p_importe_destino,coalesce(p_fecha_efectiva,current_date),p_tasa_origen_base,p_tasa_destino_base,trim(p_fuente_tasa),nullif(trim(p_motivo),''),coalesce(p_confirmar_saldo_insuficiente,false))::text,'sha256'),'hex');
  v_origen public.org_cuentas%rowtype;
  v_destino public.org_cuentas%rowtype;
  v_imp_dest numeric;
  v_tasa_orig numeric;
  v_tasa_dest numeric;
  v_base_orig numeric(20,6);
  v_base_dest numeric(20,6);
  v_saldo_actual numeric(20,6);
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not found then raise exception 'Organización inválida' using errcode = '42501'; end if;
  if not (
    public.tiene_permiso(p_espacio_id_esperado, 'cuentas', 'pagar')
    and public.tiene_permiso(p_espacio_id_esperado, 'cuentas', 'cobrar')
  ) then
    raise exception 'Se requieren los permisos cuentas.pagar y cuentas.cobrar para transferir' using errcode = '42501';
  end if;

  v_op_id := public.reintento_operacion_org(p_espacio_id_esperado,p_idempotencia,v_hash);
  if v_op_id is not null then return v_op_id; end if;

  if p_cuenta_origen_id is null or p_cuenta_destino_id is null or p_cuenta_origen_id = p_cuenta_destino_id then
    raise exception 'Elegí dos cuentas distintas para transferir' using errcode = '22023';
  end if;

  -- Orden determinístico de bloqueo de cuentas.
  perform 1 from public.org_cuentas
    where espacio_id = p_espacio_id_esperado and id in (p_cuenta_origen_id, p_cuenta_destino_id)
    order by id for update;

  select * into v_origen from public.org_cuentas where espacio_id = p_espacio_id_esperado and id = p_cuenta_origen_id;
  select * into v_destino from public.org_cuentas where espacio_id = p_espacio_id_esperado and id = p_cuenta_destino_id;
  if v_origen.id is null or v_destino.id is null then
    raise exception 'Las cuentas deben pertenecer a la organización activa' using errcode = '23514';
  end if;
  if not v_origen.activa or not v_destino.activa then
    raise exception 'Ambas cuentas deben estar activas para transferir' using errcode = '22023';
  end if;

  v_tasa_orig := case when v_origen.moneda = 'PYG' then coalesce(p_tasa_origen_base, 1) else p_tasa_origen_base end;
  perform public.validar_importe_tasa_org(v_origen.moneda, p_importe_origen, v_tasa_orig, p_fuente_tasa);

  if v_origen.moneda = v_destino.moneda then
    v_imp_dest := coalesce(p_importe_destino, p_importe_origen);
    if v_imp_dest <> p_importe_origen then
      raise exception 'En transferencias de la misma moneda el importe de salida y entrada deben coincidir' using errcode = '22023';
    end if;
    v_tasa_dest := v_tasa_orig;
  else
    if p_importe_destino is null then
      raise exception 'En cambios de moneda debés indicar el importe acreditado en la cuenta destino' using errcode = '22023';
    end if;
    v_imp_dest := p_importe_destino;
    if v_destino.moneda = 'PYG' then
      v_tasa_dest := coalesce(p_tasa_destino_base, 1);
    elsif v_origen.moneda = 'PYG' and p_tasa_destino_base is null then
      raise exception 'Confirmá la tasa manual en PYG por 1 %', v_destino.moneda using errcode = '22023';
    else
      v_tasa_dest := p_tasa_destino_base;
    end if;
    perform public.validar_importe_tasa_org(v_destino.moneda, v_imp_dest, v_tasa_dest, p_fuente_tasa);
  end if;

  select coalesce(sum(importe_firmado), 0) into v_saldo_actual
    from public.org_apuntes where espacio_id = p_espacio_id_esperado and cuenta_id = v_origen.id;
  if v_saldo_actual < p_importe_origen then
    if not coalesce(p_confirmar_saldo_insuficiente, false) or nullif(trim(p_motivo),'') is null then
      raise exception 'Saldo insuficiente en % (disponible: %). Confirmá la excepción e indicá el motivo', v_origen.nombre, v_saldo_actual using errcode = '22023';
    end if;
  end if;

  v_base_orig := round(p_importe_origen * v_tasa_orig, 6);
  v_base_dest := round(v_imp_dest * v_tasa_dest, 6);

  insert into public.org_operaciones(espacio_id, tipo, fecha_efectiva, registrado_por, idempotencia, solicitud_hash, motivo)
    values(p_espacio_id_esperado, 'transferencia', coalesce(p_fecha_efectiva, current_date), auth.uid(), p_idempotencia, v_hash, nullif(trim(p_motivo),''))
    returning id into v_op_id;

  insert into public.org_apuntes(espacio_id, operacion_id, cuenta_id, importe_firmado, tasa_base, importe_base_firmado, fuente_tasa)
    values
      (p_espacio_id_esperado, v_op_id, v_origen.id, -p_importe_origen, v_tasa_orig, -v_base_orig, trim(p_fuente_tasa)),
      (p_espacio_id_esperado, v_op_id, v_destino.id, v_imp_dest, v_tasa_dest, v_base_dest, trim(p_fuente_tasa));

  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'operaciones', v_op_id, 'transferir',
      jsonb_build_object(
        'cuenta_origen_id', v_origen.id, 'moneda_origen', v_origen.moneda, 'importe_origen', p_importe_origen, 'tasa_origen', v_tasa_orig,
        'cuenta_destino_id', v_destino.id, 'moneda_destino', v_destino.moneda, 'importe_destino', v_imp_dest, 'tasa_destino', v_tasa_dest,
        'diferencia_valoracion_base', (v_base_dest - v_base_orig)
      ));
  return v_op_id;
end $$;

-- Pago personal de un socio: registra financiación (+importe en cuenta de socio y +importe de deuda a favor del socio)
-- y la salida del gasto (−importe en cuenta de socio) bajo una sola operación atómica.
-- Quien tenga gastos.pagar puede registrar su propio pago personal; para otro socio se requiere además socios.crear o socios.pagar.
create or replace function public.registrar_pago_personal_socio_org(
  p_espacio_id_esperado uuid,
  p_idempotencia uuid,
  p_miembro_id uuid,
  p_cuenta_socio_id uuid,
  p_importe numeric,
  p_tasa_base numeric default null,
  p_fuente_tasa text default 'manual_confirmada',
  p_fecha_efectiva date default current_date,
  p_motivo text default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_op_id uuid;
  v_hash text := encode(extensions.digest(jsonb_build_array('registrar_pago_personal_socio_org',p_miembro_id,p_cuenta_socio_id,p_importe,p_tasa_base,trim(p_fuente_tasa),coalesce(p_fecha_efectiva,current_date),trim(p_motivo))::text,'sha256'),'hex');
  v_cuenta public.org_cuentas%rowtype;
  v_miembro public.espacio_miembros%rowtype;
  v_tasa numeric;
  v_base numeric(20,6);
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not found then raise exception 'Organización inválida' using errcode = '42501'; end if;

  if not public.tiene_permiso(p_espacio_id_esperado, 'gastos', 'pagar') then
    raise exception 'No tenés permiso para registrar pagos' using errcode = '42501';
  end if;

  v_op_id := public.reintento_operacion_org(p_espacio_id_esperado,p_idempotencia,v_hash);
  if v_op_id is not null then return v_op_id; end if;

  select * into v_miembro from public.espacio_miembros
    where espacio_id = p_espacio_id_esperado and id = p_miembro_id and activo for update;
  if not found then raise exception 'Socio inexistente o inactivo en esta organización' using errcode = '23514'; end if;

  if v_miembro.usuario_id <> auth.uid()
     and not (public.tiene_permiso(p_espacio_id_esperado, 'socios', 'crear') or public.tiene_permiso(p_espacio_id_esperado, 'socios', 'pagar')) then
    raise exception 'Solo podés registrar pagos personales propios o tener permiso en socios' using errcode = '42501';
  end if;

  select * into v_cuenta from public.org_cuentas
    where espacio_id = p_espacio_id_esperado and id = p_cuenta_socio_id for update;
  if not found or v_cuenta.tipo <> 'socio' or v_cuenta.titular_miembro_id is distinct from v_miembro.id then
    raise exception 'La cuenta debe ser una cuenta de socio cuyo titular sea ese integrante' using errcode = '23514';
  end if;
  if not v_cuenta.activa then
    raise exception 'La cuenta del socio está inactiva' using errcode = '22023';
  end if;
  if nullif(trim(p_motivo),'') is null then
    raise exception 'Indicá el concepto o motivo del pago personal del socio' using errcode = '22023';
  end if;

  v_tasa := case when v_cuenta.moneda = 'PYG' then coalesce(p_tasa_base, 1) else p_tasa_base end;
  perform public.validar_importe_tasa_org(v_cuenta.moneda, p_importe, v_tasa, p_fuente_tasa);
  v_base := round(p_importe * v_tasa, 6);

  insert into public.org_operaciones(espacio_id, tipo, fecha_efectiva, registrado_por, idempotencia, solicitud_hash, motivo)
    values(p_espacio_id_esperado, 'financiacion_socio', coalesce(p_fecha_efectiva, current_date), auth.uid(), p_idempotencia, v_hash, trim(p_motivo))
    returning id into v_op_id;

  -- Dos apuntes en la cuenta del socio (+financiación y −gasto) que dejan custodia neta sin cambio.
  insert into public.org_apuntes(espacio_id, operacion_id, cuenta_id, importe_firmado, tasa_base, importe_base_firmado, fuente_tasa)
    values
      (p_espacio_id_esperado, v_op_id, v_cuenta.id, p_importe, v_tasa, v_base, trim(p_fuente_tasa)),
      (p_espacio_id_esperado, v_op_id, v_cuenta.id, -p_importe, v_tasa, -v_base, trim(p_fuente_tasa));

  -- Deuda positiva: la empresa le debe al socio.
  insert into public.org_movimientos_socios(espacio_id, operacion_id, miembro_id, clase, moneda, importe_deuda_firmado, tasa_base, importe_base_firmado)
    values(p_espacio_id_esperado, v_op_id, v_miembro.id, 'prestamo', v_cuenta.moneda, p_importe, v_tasa, v_base);

  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'operaciones', v_op_id, 'pago_personal_socio',
      jsonb_build_object('miembro_id', v_miembro.id, 'cuenta_id', v_cuenta.id, 'moneda', v_cuenta.moneda, 'importe', p_importe, 'tasa_base', v_tasa));
  return v_op_id;
end $$;

-- Reembolso de la empresa al socio o retiro personal del socio desde una cuenta empresarial.
-- Reembolso: reduce caja empresarial (−importe) y reduce lo que la empresa debe al socio (−importe en deuda), sin repetir gasto.
-- Retiro: reduce caja empresarial (−importe) y aumenta lo que el socio debe a la empresa (−importe en deuda), sin clasificarlo como gasto operativo.
create or replace function public.registrar_movimiento_socio_org(
  p_espacio_id_esperado uuid,
  p_idempotencia uuid,
  p_tipo text,
  p_miembro_id uuid,
  p_cuenta_id uuid,
  p_importe numeric,
  p_tasa_base numeric default null,
  p_fuente_tasa text default 'manual_confirmada',
  p_fecha_efectiva date default current_date,
  p_motivo text default null,
  p_confirmar_saldo_insuficiente boolean default false
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_op_id uuid;
  v_hash text := encode(extensions.digest(jsonb_build_array('registrar_movimiento_socio_org',p_tipo,p_miembro_id,p_cuenta_id,p_importe,p_tasa_base,trim(p_fuente_tasa),coalesce(p_fecha_efectiva,current_date),trim(p_motivo),coalesce(p_confirmar_saldo_insuficiente,false))::text,'sha256'),'hex');
  v_cuenta public.org_cuentas%rowtype;
  v_miembro public.espacio_miembros%rowtype;
  v_clase text;
  v_tasa numeric;
  v_base numeric(20,6);
  v_saldo_actual numeric(20,6);
  v_deuda_a_favor numeric(20,6);
  v_deuda_base numeric(20,6);
  v_base_deuda numeric(20,6);
  v_tasa_deuda numeric(20,10);
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not found then raise exception 'Organización inválida' using errcode = '42501'; end if;

  if p_tipo not in ('reembolso_socio','retiro_socio') then
    raise exception 'Tipo de movimiento de socio inválido' using errcode = '22023';
  end if;
  if not (
    public.tiene_permiso(p_espacio_id_esperado, 'cuentas', 'pagar')
    and public.tiene_permiso(p_espacio_id_esperado, 'socios', 'pagar')
  ) then
    raise exception 'Se requieren los permisos cuentas.pagar y socios.pagar' using errcode = '42501';
  end if;

  v_op_id := public.reintento_operacion_org(p_espacio_id_esperado,p_idempotencia,v_hash);
  if v_op_id is not null then return v_op_id; end if;

  select * into v_miembro from public.espacio_miembros
    where espacio_id = p_espacio_id_esperado and id = p_miembro_id and activo for update;
  if not found then raise exception 'Socio inexistente o inactivo en esta organización' using errcode = '23514'; end if;

  select * into v_cuenta from public.org_cuentas
    where espacio_id = p_espacio_id_esperado and id = p_cuenta_id for update;
  if not found then raise exception 'Cuenta inexistente en esta organización' using errcode = '23514'; end if;
  if not v_cuenta.activa then raise exception 'La cuenta seleccionada está inactiva' using errcode = '22023'; end if;
  if nullif(trim(p_motivo),'') is null then
    raise exception 'Indicá el motivo del movimiento con el socio' using errcode = '22023';
  end if;

  v_tasa := case when v_cuenta.moneda = 'PYG' then coalesce(p_tasa_base, 1) else p_tasa_base end;
  perform public.validar_importe_tasa_org(v_cuenta.moneda, p_importe, v_tasa, p_fuente_tasa);
  v_base := round(p_importe * v_tasa, 6);
  v_base_deuda := v_base;
  v_tasa_deuda := v_tasa;

  select coalesce(sum(importe_firmado), 0) into v_saldo_actual
    from public.org_apuntes where espacio_id = p_espacio_id_esperado and cuenta_id = v_cuenta.id;
  if v_saldo_actual < p_importe then
    if not coalesce(p_confirmar_saldo_insuficiente, false) then
      raise exception 'Saldo insuficiente en % (disponible: %). Confirmá la excepción para continuar', v_cuenta.nombre, v_saldo_actual using errcode = '22023';
    end if;
  end if;

  if p_tipo = 'reembolso_socio' then
    select coalesce(sum(importe_deuda_firmado), 0), coalesce(sum(importe_base_firmado), 0)
      into v_deuda_a_favor, v_deuda_base
      from public.org_movimientos_socios
      where espacio_id = p_espacio_id_esperado and miembro_id = v_miembro.id and moneda = v_cuenta.moneda;
    if v_deuda_a_favor < p_importe then
      raise exception 'El reembolso (%) supera lo que la empresa le debe al socio en % (%)', p_importe, v_cuenta.moneda, greatest(v_deuda_a_favor, 0) using errcode = '22023';
    end if;
    -- Cancela la valoración histórica de la deuda, no la de la caja de hoy.
    -- El último reembolso absorbe el residuo de redondeo y salda ambas monedas.
    v_base_deuda := case when p_importe = v_deuda_a_favor then v_deuda_base
      else round(v_deuda_base * p_importe / v_deuda_a_favor,6) end;
    v_tasa_deuda := round(v_base_deuda / p_importe,10);
    v_clase := 'reembolso';
  else
    v_clase := 'retiro';
  end if;

  insert into public.org_operaciones(espacio_id, tipo, fecha_efectiva, registrado_por, idempotencia, solicitud_hash, motivo)
    values(p_espacio_id_esperado, p_tipo, coalesce(p_fecha_efectiva, current_date), auth.uid(), p_idempotencia, v_hash, trim(p_motivo))
    returning id into v_op_id;

  insert into public.org_apuntes(espacio_id, operacion_id, cuenta_id, importe_firmado, tasa_base, importe_base_firmado, fuente_tasa)
    values(p_espacio_id_esperado, v_op_id, v_cuenta.id, -p_importe, v_tasa, -v_base, trim(p_fuente_tasa));

  insert into public.org_movimientos_socios(espacio_id, operacion_id, miembro_id, clase, moneda, importe_deuda_firmado, tasa_base, importe_base_firmado)
    values(p_espacio_id_esperado, v_op_id, v_miembro.id, v_clase, v_cuenta.moneda, -p_importe, v_tasa_deuda, -v_base_deuda);

  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'operaciones', v_op_id, p_tipo,
      jsonb_build_object('miembro_id', v_miembro.id, 'cuenta_id', v_cuenta.id, 'moneda', v_cuenta.moneda, 'importe', p_importe, 'tasa_base', v_tasa,
        'importe_base_deuda',v_base_deuda,'diferencia_cambio_base',v_base-v_base_deuda));
  return v_op_id;
end $$;

-- Reversión referenciada: ningún asiento se edita ni se borra; invierte apuntes y movimientos de socio con las mismas tasas históricas.
create or replace function public.revertir_org(
  p_espacio_id_esperado uuid,
  p_idempotencia uuid,
  p_operacion_id uuid,
  p_motivo text,
  p_fecha_efectiva date default current_date
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_op_id uuid;
  v_hash text := encode(extensions.digest(jsonb_build_array('revertir_org',p_operacion_id,trim(p_motivo),coalesce(p_fecha_efectiva,current_date))::text,'sha256'),'hex');
  v_orig public.org_operaciones%rowtype;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not found then raise exception 'Organización inválida' using errcode = '42501'; end if;
  if nullif(trim(p_motivo),'') is null then
    raise exception 'El motivo es obligatorio para revertir una operación' using errcode = '22023';
  end if;

  select * into v_orig from public.org_operaciones
    where espacio_id = p_espacio_id_esperado and id = p_operacion_id for update;
  if not found then
    raise exception 'Operación inexistente en esta organización' using errcode = '23514';
  end if;
  if v_orig.tipo = 'reversion' then
    raise exception 'No se puede revertir una reversión' using errcode = '22023';
  end if;


  if not public.tiene_permiso(p_espacio_id_esperado,
    case v_orig.tipo when 'transferencia' then 'cuentas'
      when 'financiacion_socio' then 'gastos'
      when 'reembolso_socio' then 'socios'
      when 'retiro_socio' then 'socios' else '' end, 'anular') then
    raise exception 'No tenés permiso para revertir esta operación' using errcode = '42501';
  end if;

  v_op_id := public.reintento_operacion_org(p_espacio_id_esperado,p_idempotencia,v_hash);
  if v_op_id is not null then return v_op_id; end if;

  if exists (select 1 from public.org_operaciones where espacio_id = p_espacio_id_esperado and reversa_de = v_orig.id) then
    raise exception 'Esta operación ya fue revertida' using errcode = '23505';
  end if;

  insert into public.org_operaciones(espacio_id, tipo, fecha_efectiva, registrado_por, idempotencia, solicitud_hash, reversa_de, motivo)
    values(p_espacio_id_esperado, 'reversion', coalesce(p_fecha_efectiva, current_date), auth.uid(), p_idempotencia, v_hash, v_orig.id, trim(p_motivo))
    returning id into v_op_id;

  insert into public.org_apuntes(espacio_id, operacion_id, cuenta_id, importe_firmado, tasa_base, importe_base_firmado, fuente_tasa, fecha_tasa)
  select espacio_id, v_op_id, cuenta_id, -importe_firmado, tasa_base, -importe_base_firmado, fuente_tasa, fecha_tasa
  from public.org_apuntes
  where espacio_id = p_espacio_id_esperado and operacion_id = v_orig.id;

  insert into public.org_movimientos_socios(espacio_id, operacion_id, miembro_id, clase, moneda, importe_deuda_firmado, tasa_base, importe_base_firmado)
  select espacio_id, v_op_id, miembro_id, clase, moneda, -importe_deuda_firmado, tasa_base, -importe_base_firmado
  from public.org_movimientos_socios
  where espacio_id = p_espacio_id_esperado and operacion_id = v_orig.id;

  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'operaciones', v_op_id, 'revertir',
      jsonb_build_object('reversa_de', v_orig.id, 'tipo_original', v_orig.tipo, 'motivo', trim(p_motivo)));
  return v_op_id;
end $$;

-- RLS y permisos de tablas de tesorería: solo SELECT con permiso efectivo; escrituras solo por RPC.
do $$ declare t text; begin
  foreach t in array array['org_cuentas','org_operaciones','org_apuntes','org_movimientos_socios'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant all on public.%I to service_role', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('create policy "Sesión vigente %s" on public.%I as restrictive for all to authenticated using (public.sesion_auth_id() is not null) with check (public.sesion_auth_id() is not null)', t, t);
  end loop;
end $$;

create policy "Ver cuentas org" on public.org_cuentas for select to authenticated
  using (espacio_id = public.mi_espacio_id() and public.tiene_permiso(espacio_id, 'finanzas', 'ver') and public.tiene_permiso(espacio_id, 'cuentas', 'ver'));
create policy "Ver operaciones org" on public.org_operaciones for select to authenticated
  using (espacio_id = public.mi_espacio_id() and public.tiene_permiso(espacio_id, 'finanzas', 'ver') and (
    public.tiene_permiso(espacio_id, 'cuentas', 'ver') or public.tiene_permiso(espacio_id, 'socios', 'ver')
  ));
create policy "Ver apuntes org" on public.org_apuntes for select to authenticated
  using (espacio_id = public.mi_espacio_id() and public.tiene_permiso(espacio_id, 'finanzas', 'ver') and public.tiene_permiso(espacio_id, 'cuentas', 'ver'));
create policy "Ver movimientos socios org" on public.org_movimientos_socios for select to authenticated
  using (espacio_id = public.mi_espacio_id() and public.tiene_permiso(espacio_id, 'finanzas', 'ver') and public.tiene_permiso(espacio_id, 'socios', 'ver'));

revoke all on table public.org_saldos_cuentas, public.org_reporte_socios from public, anon, authenticated, service_role;
grant select on table public.org_saldos_cuentas, public.org_reporte_socios to authenticated, service_role;

revoke all on function
  public.proteger_inmutabilidad_libro_org(),
  public.proteger_cuenta_org(),
  public.proteger_moneda_base_org(),
  public.validar_importe_tasa_org(text,numeric,numeric,text),
  public.crear_cuenta_org(uuid,text,text,text,uuid,text),
  public.actualizar_cuenta_org(uuid,uuid,text,text,boolean),
  public.transferir_org(uuid,uuid,uuid,uuid,numeric,numeric,date,numeric,numeric,text,text,boolean),
  public.registrar_pago_personal_socio_org(uuid,uuid,uuid,uuid,numeric,numeric,text,date,text),
  public.registrar_movimiento_socio_org(uuid,uuid,text,uuid,uuid,numeric,numeric,text,date,text,boolean),
  public.revertir_org(uuid,uuid,uuid,text,date)
from public, anon, authenticated;

grant execute on function
  public.proteger_inmutabilidad_libro_org(),
  public.proteger_cuenta_org(),
  public.proteger_moneda_base_org(),
  public.validar_importe_tasa_org(text,numeric,numeric,text),
  public.crear_cuenta_org(uuid,text,text,text,uuid,text),
  public.actualizar_cuenta_org(uuid,uuid,text,text,boolean),
  public.transferir_org(uuid,uuid,uuid,uuid,numeric,numeric,date,numeric,numeric,text,text,boolean),
  public.registrar_pago_personal_socio_org(uuid,uuid,uuid,uuid,numeric,numeric,text,date,text),
  public.registrar_movimiento_socio_org(uuid,uuid,text,uuid,uuid,numeric,numeric,text,date,text,boolean),
  public.revertir_org(uuid,uuid,uuid,text,date)
to service_role;

grant execute on function
  public.crear_cuenta_org(uuid,text,text,text,uuid,text),
  public.actualizar_cuenta_org(uuid,uuid,text,text,boolean),
  public.transferir_org(uuid,uuid,uuid,uuid,numeric,numeric,date,numeric,numeric,text,text,boolean),
  public.registrar_pago_personal_socio_org(uuid,uuid,uuid,uuid,numeric,numeric,text,date,text),
  public.registrar_movimiento_socio_org(uuid,uuid,text,uuid,uuid,numeric,numeric,text,date,text,boolean),
  public.revertir_org(uuid,uuid,uuid,text,date)
to authenticated;
commit;

-- Complemento comprobantes de tesorería.
-- Complemento incremental de #36. Aplicar después de 20261129120000, en mantenimiento.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

-- Abortar ante movimientos legados sin evidencia: nunca fabricar comprobantes.
do $$ begin
  if exists(select 1 from public.org_operaciones where tipo in ('financiacion_socio','reembolso_socio','retiro_socio')) then
    raise exception 'Existen movimientos de socios previos: conciliar y resolver evidencia antes de aplicar';
  end if;
end $$;

create table public.org_adjuntos (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null references public.espacios(id),
  destino text not null default 'tesoreria' check (destino = 'tesoreria'),
  finalidad text not null default 'comprobante' check (finalidad = 'comprobante'),
  tipo_operacion text not null check (tipo_operacion in ('financiacion_socio','reembolso_socio','retiro_socio')),
  miembro_id uuid not null,
  object_path text not null unique,
  nombre_original text not null check (length(nombre_original) between 1 and 160),
  mime text not null check (mime in ('application/pdf','image/jpeg','image/png')),
  bytes bigint not null check (bytes between 1 and 10485760),
  subido_por uuid not null references auth.users(id),
  estado text not null default 'pendiente' check (estado in ('pendiente','listo','consumido','descartado')),
  verificado_at timestamptz,
  sha256 text,
  storage_object_id uuid,
  storage_version text,
  created_at timestamptz not null default now(),
  unique (espacio_id,id),
  foreign key (espacio_id,miembro_id) references public.espacio_miembros(espacio_id,id),
  check (estado not in ('listo','consumido') or
    (verificado_at is not null and sha256 is not null and sha256 ~ '^[0-9a-f]{64}$' and storage_object_id is not null)),
  check (object_path = espacio_id::text || '/tesoreria/' || id::text || case mime
    when 'application/pdf' then '.pdf' when 'image/jpeg' then '.jpg' else '.png' end)
);
create index org_adjuntos_autor_idx on public.org_adjuntos(subido_por,created_at);
alter table public.org_operaciones add constraint org_operaciones_comprobante_fk
  foreign key (espacio_id,comprobante_id) references public.org_adjuntos(espacio_id,id);
alter table public.org_operaciones add constraint org_operaciones_comprobante_obligatorio
  check (tipo not in ('financiacion_socio','reembolso_socio','retiro_socio') or comprobante_id is not null);
alter table public.org_adjuntos enable row level security;
revoke all on public.org_adjuntos from public,anon,authenticated,service_role;
grant select on public.org_adjuntos to authenticated;

create function public.validar_permiso_comprobante_org(p_espacio uuid,p_tipo text,p_miembro uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_usuario uuid;
begin
  perform public.validar_contexto(p_espacio);
  if not exists(select 1 from public.espacios where id=p_espacio and tipo='organizacion') then
    raise exception 'Organización inválida' using errcode='42501';
  end if;
  select usuario_id into v_usuario from public.espacio_miembros
    where espacio_id=p_espacio and id=p_miembro and activo;
  if not found then raise exception 'Socio inexistente o inactivo' using errcode='42501'; end if;
  if p_tipo='financiacion_socio' then
    if not public.tiene_permiso(p_espacio,'gastos','pagar') or
      (v_usuario<>auth.uid() and not (public.tiene_permiso(p_espacio,'socios','crear') or public.tiene_permiso(p_espacio,'socios','pagar'))) then
      raise exception 'No tenés permiso para este pago personal' using errcode='42501';
    end if;
  elsif p_tipo in ('reembolso_socio','retiro_socio') then
    if not (public.tiene_permiso(p_espacio,'cuentas','pagar') and public.tiene_permiso(p_espacio,'socios','pagar')) then
      raise exception 'Se requieren cuentas.pagar y socios.pagar' using errcode='42501';
    end if;
  else raise exception 'Finalidad inválida' using errcode='22023'; end if;
end $$;

create function public.puede_leer_comprobante_org(p_espacio uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select public.sesion_auth_id() is not null and public.mi_espacio_id()=p_espacio
    and public.tiene_permiso(p_espacio,'finanzas','ver') and public.tiene_permiso(p_espacio,'socios','ver');
$$;
create policy org_adjuntos_lectura on public.org_adjuntos for select to authenticated
using (public.puede_leer_comprobante_org(espacio_id));

create function public.reservar_comprobante_org(p_espacio_id_esperado uuid,p_tipo text,p_miembro_id uuid,p_nombre text,p_mime text,p_bytes bigint)
returns public.org_adjuntos language plpgsql security definer set search_path = '' as $$
declare v_id uuid:=gen_random_uuid(); v_adjunto public.org_adjuntos;
begin
  perform public.validar_permiso_comprobante_org(p_espacio_id_esperado,p_tipo,p_miembro_id);
  perform 1 from public.espacios where id=p_espacio_id_esperado for update;
  perform public.validar_permiso_comprobante_org(p_espacio_id_esperado,p_tipo,p_miembro_id);
  if p_mime not in ('application/pdf','image/jpeg','image/png') or p_mime is null
    or p_bytes is null or p_bytes not between 1 and 10485760 then
    raise exception 'Adjuntá PDF, JPG o PNG de hasta 10 MiB' using errcode='22023';
  end if;
  -- Evita acumular reservas sin límite por usuario. Descartar libera el cupo.
  if (select count(*) from public.org_adjuntos where subido_por=auth.uid() and espacio_id=p_espacio_id_esperado and estado in ('pendiente','listo'))>=30 then
    raise exception 'Descartá comprobantes pendientes antes de reservar otro' using errcode='22023';
  end if;
  insert into public.org_adjuntos(id,espacio_id,tipo_operacion,miembro_id,object_path,nombre_original,mime,bytes,subido_por)
  values(v_id,p_espacio_id_esperado,p_tipo,p_miembro_id,
    p_espacio_id_esperado::text||'/tesoreria/'||v_id::text||case p_mime when 'application/pdf' then '.pdf' when 'image/jpeg' then '.jpg' else '.png' end,
    coalesce(nullif(left(regexp_replace(trim(p_nombre),'[^[:alnum:] ._-]','','g'),160),''),'Comprobante'),p_mime,p_bytes,auth.uid())
  returning * into v_adjunto;
  return v_adjunto;
end $$;

-- Acceso para verificar/subir: exige el autor y el permiso concreto actual.
create function public.obtener_reserva_comprobante_org(p_espacio_id_esperado uuid,p_adjunto_id uuid)
returns public.org_adjuntos language plpgsql security definer set search_path = '' as $$
declare v public.org_adjuntos;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  select * into v from public.org_adjuntos where id=p_adjunto_id and espacio_id=p_espacio_id_esperado and subido_por=auth.uid();
  if not found or v.estado='descartado' then raise exception 'Reserva no disponible' using errcode='42501'; end if;
  perform public.validar_permiso_comprobante_org(v.espacio_id,v.tipo_operacion,v.miembro_id);
  return v;
end $$;

create function public.puede_subir_comprobante_org(p_path text)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare v public.org_adjuntos;
begin
  select * into v from public.org_adjuntos where object_path=p_path and subido_por=auth.uid() and estado='pendiente';
  if not found then return false; end if;
  perform public.validar_permiso_comprobante_org(v.espacio_id,v.tipo_operacion,v.miembro_id);
  return true;
exception when others then return false;
end $$;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('org-comprobantes','org-comprobantes',false,10485760,array['application/pdf','image/jpeg','image/png']);

create policy org_comprobantes_subir on storage.objects for insert to authenticated
with check(bucket_id='org-comprobantes' and public.puede_subir_comprobante_org(name));
-- Restrictivas: las políticas permisivas preexistentes de otros buckets no abren éste.
create policy org_comprobantes_insert_guard on storage.objects as restrictive for insert to authenticated
with check(bucket_id<>'org-comprobantes' or public.puede_subir_comprobante_org(name));
create policy org_comprobantes_read_guard on storage.objects as restrictive for select to authenticated
using(bucket_id<>'org-comprobantes');
create policy org_comprobantes_update_guard on storage.objects as restrictive for update to authenticated
using(bucket_id<>'org-comprobantes') with check(bucket_id<>'org-comprobantes');
create policy org_comprobantes_delete_guard on storage.objects as restrictive for delete to authenticated
using(bucket_id<>'org-comprobantes');
create policy org_comprobantes_anon_guard on storage.objects as restrictive for all to anon
using(bucket_id<>'org-comprobantes') with check(bucket_id<>'org-comprobantes');

-- También protege frente a una limpieza privilegiada accidental. No modifica bytes de Storage.
create function public.proteger_objeto_comprobante_org()
returns trigger language plpgsql security definer set search_path = '' as $$
declare v_estado text;
begin
  if old.bucket_id='org-comprobantes' then
    select estado into v_estado from public.org_adjuntos where object_path=old.name for update;
    if tg_op='UPDATE' or v_estado is distinct from 'descartado' then
      raise exception 'El comprobante no se puede sustituir ni borrar; descartá primero una reserva no consumida' using errcode='42501';
    end if;
  elsif tg_op='UPDATE' and new.bucket_id='org-comprobantes' then
    raise exception 'No se puede mover un objeto a comprobantes' using errcode='42501';
  end if;
  if tg_op='DELETE' then return old; end if;
  return new;
end $$;
create trigger proteger_objeto_comprobante_org before update or delete on storage.objects
for each row execute function public.proteger_objeto_comprobante_org();

-- Exclusiva del verificador Edge: actor/sesión provienen de Auth, nunca del body cliente.
create function public.confirmar_comprobante_servidor_org(p_espacio uuid,p_adjunto uuid,p_actor uuid,p_sesion uuid,p_sha256 text,p_bytes bigint,p_mime text)
returns void language plpgsql security definer set search_path = '' as $$
declare v public.org_adjuntos; o storage.objects;
begin
  perform set_config('request.jwt.claims',jsonb_build_object('sub',p_actor,'session_id',p_sesion,'role','authenticated')::text,true);
  perform set_config('request.headers','{"x-app-version":"2"}',true);
  perform public.validar_contexto(p_espacio);
  perform 1 from public.espacios where id=p_espacio for update;
  v:=public.obtener_reserva_comprobante_org(p_espacio,p_adjunto);
  select * into v from public.org_adjuntos where id=p_adjunto for update;
  if v.estado not in ('pendiente','listo','consumido') then raise exception 'Reserva descartada' using errcode='23514'; end if;
  select * into o from storage.objects where bucket_id='org-comprobantes' and name=v.object_path;
  if not found or p_sha256 is null or p_sha256 !~ '^[0-9a-f]{64}$'
    or p_bytes is distinct from v.bytes or p_mime is distinct from v.mime
    or (o.metadata->>'size')::bigint is distinct from p_bytes
    or o.metadata->>'mimetype' is distinct from p_mime then
    raise exception 'El objeto real no coincide con la reserva verificada' using errcode='23514';
  end if;
  if v.estado in ('listo','consumido') then
    if v.sha256 is distinct from p_sha256 or v.storage_object_id is distinct from o.id or v.storage_version is distinct from o.version then
      raise exception 'El objeto verificado cambió' using errcode='23514';
    end if;
    return;
  end if;
  update public.org_adjuntos set estado='listo',verificado_at=now(),sha256=p_sha256,storage_object_id=o.id,storage_version=o.version where id=v.id;
end $$;

create function public.descartar_comprobante_org(p_espacio_id_esperado uuid,p_adjunto_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v public.org_adjuntos;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform 1 from public.espacios where id=p_espacio_id_esperado for update;
  select * into v from public.org_adjuntos where id=p_adjunto_id and espacio_id=p_espacio_id_esperado and subido_por=auth.uid() for update;
  if not found or v.estado='consumido' then raise exception 'No se puede descartar este comprobante' using errcode='42501'; end if;
  if v.estado='descartado' then return; end if;
  update public.org_adjuntos set estado='descartado' where id=v.id;
end $$;

create function public.consumir_comprobante_org(p_espacio uuid,p_adjunto uuid,p_tipo text,p_miembro uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v public.org_adjuntos; o storage.objects;
begin
  perform public.validar_permiso_comprobante_org(p_espacio,p_tipo,p_miembro);
  select * into v from public.org_adjuntos where espacio_id=p_espacio and id=p_adjunto for update;
  if not found or v.estado<>'listo' or v.subido_por<>auth.uid() or v.tipo_operacion<>p_tipo or v.miembro_id<>p_miembro then
    raise exception 'Falta un comprobante verificado propio, disponible y de esta operación' using errcode='23514';
  end if;
  select * into o from storage.objects where bucket_id='org-comprobantes' and name=v.object_path;
  if not found or o.id is distinct from v.storage_object_id or o.version is distinct from v.storage_version
    or (o.metadata->>'size')::bigint is distinct from v.bytes or o.metadata->>'mimetype' is distinct from v.mime then
    raise exception 'El comprobante real no está disponible o cambió' using errcode='23514';
  end if;
  update public.org_adjuntos set estado='consumido' where id=v.id;
end $$;

create function public.proteger_adjunto_org()
returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op='DELETE' or old.estado in ('consumido','descartado') or
    (to_jsonb(new)-array['estado','verificado_at','sha256','storage_object_id','storage_version']) is distinct from
    (to_jsonb(old)-array['estado','verificado_at','sha256','storage_object_id','storage_version']) or
    not ((old.estado='pendiente' and new.estado in ('listo','descartado')) or (old.estado='listo' and new.estado in ('consumido','descartado'))) or
    (old.estado='listo' and (new.verificado_at,new.sha256,new.storage_object_id,new.storage_version) is distinct from (old.verificado_at,old.sha256,old.storage_object_id,old.storage_version)) then
    raise exception 'Comprobante inmutable o transición inválida' using errcode='42501';
  end if;
  return new;
end $$;
create trigger proteger_adjunto_org before update or delete on public.org_adjuntos for each row execute function public.proteger_adjunto_org();

create function public.validar_consumo_comprobante_org()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.estado='consumido' and not exists(select 1 from public.org_operaciones o where o.espacio_id=new.espacio_id
    and o.comprobante_id=new.id and o.tipo=new.tipo_operacion and o.registrado_por=new.subido_por) then
    raise exception 'Consumo sin operación atómica' using errcode='23514';
  end if;
  return null;
end $$;
create constraint trigger validar_consumo_comprobante_org after update on public.org_adjuntos
deferrable initially deferred for each row execute function public.validar_consumo_comprobante_org();

create function public.validar_comprobante_operacion_org()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.comprobante_id is not null and not exists(select 1 from public.org_adjuntos a
    where a.id=new.comprobante_id and a.espacio_id=new.espacio_id and a.estado='consumido'
      and a.tipo_operacion=new.tipo and a.subido_por=new.registrado_por) then
    raise exception 'Operación sin consumo de comprobante compatible' using errcode='23514';
  end if;
  return new;
end $$;
create trigger validar_comprobante_operacion_org before insert on public.org_operaciones
for each row execute function public.validar_comprobante_operacion_org();

-- Las firmas antiguas se eliminan: un frontend cacheado falla cerrado antes de contabilizar.
drop function public.registrar_pago_personal_socio_org(uuid,uuid,uuid,uuid,numeric,numeric,text,date,text);
drop function public.registrar_movimiento_socio_org(uuid,uuid,text,uuid,uuid,numeric,numeric,text,date,text,boolean);

-- RPC financieras nuevas se agregan a continuación (con comprobante obligatorio).

create or replace function public.registrar_pago_personal_socio_org(
  p_espacio_id_esperado uuid,
  p_idempotencia uuid,
  p_miembro_id uuid,
  p_cuenta_socio_id uuid,
  p_importe numeric,
  p_comprobante_id uuid,
  p_tasa_base numeric default null,
  p_fuente_tasa text default 'manual_confirmada',
  p_fecha_efectiva date default current_date,
  p_motivo text default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_op_id uuid;
  v_hash text := encode(extensions.digest(jsonb_build_array('registrar_pago_personal_socio_org',p_comprobante_id,p_miembro_id,p_cuenta_socio_id,p_importe,p_tasa_base,trim(p_fuente_tasa),coalesce(p_fecha_efectiva,current_date),trim(p_motivo))::text,'sha256'),'hex');
  v_cuenta public.org_cuentas%rowtype;
  v_miembro public.espacio_miembros%rowtype;
  v_tasa numeric;
  v_base numeric(20,6);
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not found then raise exception 'Organización inválida' using errcode = '42501'; end if;

  if not public.tiene_permiso(p_espacio_id_esperado, 'gastos', 'pagar') then
    raise exception 'No tenés permiso para registrar pagos' using errcode = '42501';
  end if;

  perform public.validar_permiso_comprobante_org(p_espacio_id_esperado,'financiacion_socio',p_miembro_id);
  v_op_id := public.reintento_operacion_org(p_espacio_id_esperado,p_idempotencia,v_hash);
  if v_op_id is not null then return v_op_id; end if;
  perform public.consumir_comprobante_org(p_espacio_id_esperado,p_comprobante_id,'financiacion_socio',p_miembro_id);

  select * into v_miembro from public.espacio_miembros
    where espacio_id = p_espacio_id_esperado and id = p_miembro_id and activo for update;
  if not found then raise exception 'Socio inexistente o inactivo en esta organización' using errcode = '23514'; end if;

  if v_miembro.usuario_id <> auth.uid()
     and not (public.tiene_permiso(p_espacio_id_esperado, 'socios', 'crear') or public.tiene_permiso(p_espacio_id_esperado, 'socios', 'pagar')) then
    raise exception 'Solo podés registrar pagos personales propios o tener permiso en socios' using errcode = '42501';
  end if;

  select * into v_cuenta from public.org_cuentas
    where espacio_id = p_espacio_id_esperado and id = p_cuenta_socio_id for update;
  if not found or v_cuenta.tipo <> 'socio' or v_cuenta.titular_miembro_id is distinct from v_miembro.id then
    raise exception 'La cuenta debe ser una cuenta de socio cuyo titular sea ese integrante' using errcode = '23514';
  end if;
  if not v_cuenta.activa then
    raise exception 'La cuenta del socio está inactiva' using errcode = '22023';
  end if;
  if nullif(trim(p_motivo),'') is null then
    raise exception 'Indicá el concepto o motivo del pago personal del socio' using errcode = '22023';
  end if;

  v_tasa := case when v_cuenta.moneda = 'PYG' then coalesce(p_tasa_base, 1) else p_tasa_base end;
  perform public.validar_importe_tasa_org(v_cuenta.moneda, p_importe, v_tasa, p_fuente_tasa);
  v_base := round(p_importe * v_tasa, 6);

  insert into public.org_operaciones(espacio_id, tipo, fecha_efectiva, registrado_por, idempotencia, solicitud_hash, motivo, comprobante_id)
    values(p_espacio_id_esperado, 'financiacion_socio', coalesce(p_fecha_efectiva, current_date), auth.uid(), p_idempotencia, v_hash, trim(p_motivo), p_comprobante_id)
    returning id into v_op_id;

  -- Dos apuntes en la cuenta del socio (+financiación y −gasto) que dejan custodia neta sin cambio.
  insert into public.org_apuntes(espacio_id, operacion_id, cuenta_id, importe_firmado, tasa_base, importe_base_firmado, fuente_tasa)
    values
      (p_espacio_id_esperado, v_op_id, v_cuenta.id, p_importe, v_tasa, v_base, trim(p_fuente_tasa)),
      (p_espacio_id_esperado, v_op_id, v_cuenta.id, -p_importe, v_tasa, -v_base, trim(p_fuente_tasa));

  -- Deuda positiva: la empresa le debe al socio.
  insert into public.org_movimientos_socios(espacio_id, operacion_id, miembro_id, clase, moneda, importe_deuda_firmado, tasa_base, importe_base_firmado)
    values(p_espacio_id_esperado, v_op_id, v_miembro.id, 'prestamo', v_cuenta.moneda, p_importe, v_tasa, v_base);

  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'operaciones', v_op_id, 'pago_personal_socio',
      jsonb_build_object('miembro_id', v_miembro.id, 'cuenta_id', v_cuenta.id, 'moneda', v_cuenta.moneda, 'importe', p_importe, 'tasa_base', v_tasa));
  return v_op_id;
end $$;


create or replace function public.registrar_movimiento_socio_org(
  p_espacio_id_esperado uuid,
  p_idempotencia uuid,
  p_tipo text,
  p_miembro_id uuid,
  p_cuenta_id uuid,
  p_importe numeric,
  p_comprobante_id uuid,
  p_tasa_base numeric default null,
  p_fuente_tasa text default 'manual_confirmada',
  p_fecha_efectiva date default current_date,
  p_motivo text default null,
  p_confirmar_saldo_insuficiente boolean default false
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_op_id uuid;
  v_hash text := encode(extensions.digest(jsonb_build_array('registrar_movimiento_socio_org',p_comprobante_id,p_tipo,p_miembro_id,p_cuenta_id,p_importe,p_tasa_base,trim(p_fuente_tasa),coalesce(p_fecha_efectiva,current_date),trim(p_motivo),coalesce(p_confirmar_saldo_insuficiente,false))::text,'sha256'),'hex');
  v_cuenta public.org_cuentas%rowtype;
  v_miembro public.espacio_miembros%rowtype;
  v_clase text;
  v_tasa numeric;
  v_base numeric(20,6);
  v_saldo_actual numeric(20,6);
  v_deuda_a_favor numeric(20,6);
  v_deuda_base numeric(20,6);
  v_base_deuda numeric(20,6);
  v_tasa_deuda numeric(20,10);
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not found then raise exception 'Organización inválida' using errcode = '42501'; end if;

  if p_tipo not in ('reembolso_socio','retiro_socio') then
    raise exception 'Tipo de movimiento de socio inválido' using errcode = '22023';
  end if;
  if not (
    public.tiene_permiso(p_espacio_id_esperado, 'cuentas', 'pagar')
    and public.tiene_permiso(p_espacio_id_esperado, 'socios', 'pagar')
  ) then
    raise exception 'Se requieren los permisos cuentas.pagar y socios.pagar' using errcode = '42501';
  end if;

  perform public.validar_permiso_comprobante_org(p_espacio_id_esperado,p_tipo,p_miembro_id);
  v_op_id := public.reintento_operacion_org(p_espacio_id_esperado,p_idempotencia,v_hash);
  if v_op_id is not null then return v_op_id; end if;
  perform public.consumir_comprobante_org(p_espacio_id_esperado,p_comprobante_id,p_tipo,p_miembro_id);

  select * into v_miembro from public.espacio_miembros
    where espacio_id = p_espacio_id_esperado and id = p_miembro_id and activo for update;
  if not found then raise exception 'Socio inexistente o inactivo en esta organización' using errcode = '23514'; end if;

  select * into v_cuenta from public.org_cuentas
    where espacio_id = p_espacio_id_esperado and id = p_cuenta_id for update;
  if not found then raise exception 'Cuenta inexistente en esta organización' using errcode = '23514'; end if;
  if not v_cuenta.activa then raise exception 'La cuenta seleccionada está inactiva' using errcode = '22023'; end if;
  if nullif(trim(p_motivo),'') is null then
    raise exception 'Indicá el motivo del movimiento con el socio' using errcode = '22023';
  end if;

  v_tasa := case when v_cuenta.moneda = 'PYG' then coalesce(p_tasa_base, 1) else p_tasa_base end;
  perform public.validar_importe_tasa_org(v_cuenta.moneda, p_importe, v_tasa, p_fuente_tasa);
  v_base := round(p_importe * v_tasa, 6);
  v_base_deuda := v_base;
  v_tasa_deuda := v_tasa;

  select coalesce(sum(importe_firmado), 0) into v_saldo_actual
    from public.org_apuntes where espacio_id = p_espacio_id_esperado and cuenta_id = v_cuenta.id;
  if v_saldo_actual < p_importe then
    if not coalesce(p_confirmar_saldo_insuficiente, false) then
      raise exception 'Saldo insuficiente en % (disponible: %). Confirmá la excepción para continuar', v_cuenta.nombre, v_saldo_actual using errcode = '22023';
    end if;
  end if;

  if p_tipo = 'reembolso_socio' then
    select coalesce(sum(importe_deuda_firmado), 0), coalesce(sum(importe_base_firmado), 0)
      into v_deuda_a_favor, v_deuda_base
      from public.org_movimientos_socios
      where espacio_id = p_espacio_id_esperado and miembro_id = v_miembro.id and moneda = v_cuenta.moneda;
    if v_deuda_a_favor < p_importe then
      raise exception 'El reembolso (%) supera lo que la empresa le debe al socio en % (%)', p_importe, v_cuenta.moneda, greatest(v_deuda_a_favor, 0) using errcode = '22023';
    end if;
    -- Cancela la valoración histórica de la deuda, no la de la caja de hoy.
    -- El último reembolso absorbe el residuo de redondeo y salda ambas monedas.
    v_base_deuda := case when p_importe = v_deuda_a_favor then v_deuda_base
      else round(v_deuda_base * p_importe / v_deuda_a_favor,6) end;
    v_tasa_deuda := round(v_base_deuda / p_importe,10);
    v_clase := 'reembolso';
  else
    v_clase := 'retiro';
  end if;

  insert into public.org_operaciones(espacio_id, tipo, fecha_efectiva, registrado_por, idempotencia, solicitud_hash, motivo, comprobante_id)
    values(p_espacio_id_esperado, p_tipo, coalesce(p_fecha_efectiva, current_date), auth.uid(), p_idempotencia, v_hash, trim(p_motivo), p_comprobante_id)
    returning id into v_op_id;

  insert into public.org_apuntes(espacio_id, operacion_id, cuenta_id, importe_firmado, tasa_base, importe_base_firmado, fuente_tasa)
    values(p_espacio_id_esperado, v_op_id, v_cuenta.id, -p_importe, v_tasa, -v_base, trim(p_fuente_tasa));

  insert into public.org_movimientos_socios(espacio_id, operacion_id, miembro_id, clase, moneda, importe_deuda_firmado, tasa_base, importe_base_firmado)
    values(p_espacio_id_esperado, v_op_id, v_miembro.id, v_clase, v_cuenta.moneda, -p_importe, v_tasa_deuda, -v_base_deuda);

  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'operaciones', v_op_id, p_tipo,
      jsonb_build_object('miembro_id', v_miembro.id, 'cuenta_id', v_cuenta.id, 'moneda', v_cuenta.moneda, 'importe', p_importe, 'tasa_base', v_tasa,
        'importe_base_deuda',v_base_deuda,'diferencia_cambio_base',v_base-v_base_deuda));
  return v_op_id;
end $$;


revoke all on function public.validar_permiso_comprobante_org(uuid,text,uuid), public.puede_leer_comprobante_org(uuid), public.reservar_comprobante_org(uuid,text,uuid,text,text,bigint), public.obtener_reserva_comprobante_org(uuid,uuid), public.puede_subir_comprobante_org(text), public.proteger_objeto_comprobante_org(), public.confirmar_comprobante_servidor_org(uuid,uuid,uuid,uuid,text,bigint,text), public.descartar_comprobante_org(uuid,uuid), public.consumir_comprobante_org(uuid,uuid,text,uuid), public.proteger_adjunto_org(), public.validar_consumo_comprobante_org(), public.validar_comprobante_operacion_org(), public.registrar_pago_personal_socio_org(uuid,uuid,uuid,uuid,numeric,uuid,numeric,text,date,text), public.registrar_movimiento_socio_org(uuid,uuid,text,uuid,uuid,numeric,uuid,numeric,text,date,text,boolean) from public,anon,authenticated,service_role;
grant execute on function public.puede_leer_comprobante_org(uuid), public.puede_subir_comprobante_org(text), public.reservar_comprobante_org(uuid,text,uuid,text,text,bigint), public.obtener_reserva_comprobante_org(uuid,uuid), public.descartar_comprobante_org(uuid,uuid), public.registrar_pago_personal_socio_org(uuid,uuid,uuid,uuid,numeric,uuid,numeric,text,date,text), public.registrar_movimiento_socio_org(uuid,uuid,text,uuid,uuid,numeric,uuid,numeric,text,date,text,boolean) to authenticated;
grant execute on function public.confirmar_comprobante_servidor_org(uuid,uuid,uuid,uuid,text,bigint,text) to service_role;
-- La lectura del contenido se emite solamente en Edge, con URL de 60 segundos.
create function public.obtener_lectura_comprobante_org(p_espacio_id_esperado uuid,p_adjunto_id uuid)
returns public.org_adjuntos language plpgsql security definer set search_path = '' as $$
declare v public.org_adjuntos;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.puede_leer_comprobante_org(p_espacio_id_esperado) then raise exception 'Sin permiso para leer comprobantes' using errcode='42501'; end if;
  select * into v from public.org_adjuntos where espacio_id=p_espacio_id_esperado and id=p_adjunto_id and estado in ('listo','consumido');
  if not found then raise exception 'Comprobante no disponible' using errcode='42501'; end if;
  return v;
end $$;
revoke all on function public.obtener_lectura_comprobante_org(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function public.obtener_lectura_comprobante_org(uuid,uuid) to authenticated;

-- Recuperar reservas propias al volver al formulario/espacio, sin persistir archivos en el navegador.
create function public.listar_reservas_comprobante_org(p_espacio_id_esperado uuid,p_tipo text,p_miembro_id uuid)
returns setof public.org_adjuntos language plpgsql security definer set search_path = '' as $$
begin
  perform public.validar_permiso_comprobante_org(p_espacio_id_esperado,p_tipo,p_miembro_id);
  return query select * from public.org_adjuntos where espacio_id=p_espacio_id_esperado and subido_por=auth.uid()
    and tipo_operacion=p_tipo and miembro_id=p_miembro_id and estado in ('pendiente','listo') order by created_at desc limit 30;
end $$;
revoke all on function public.listar_reservas_comprobante_org(uuid,text,uuid) from public,anon,authenticated,service_role;
grant execute on function public.listar_reservas_comprobante_org(uuid,text,uuid) to authenticated;

-- Fase 1 de limpieza privilegiada. Tras el commit, borrar solo los paths retornados usando Storage API.
-- No toca consumidos ni espera adjuntos que estén siendo verificados/contabilizados.
create function public.descartar_reservas_vencidas_org(p_limite integer default 100)
returns table(adjunto_id uuid,object_path text) language plpgsql security definer set search_path = '' as $$
begin
  if p_limite is null or p_limite not between 1 and 1000 then raise exception 'Límite inválido' using errcode='22023'; end if;
  return query
  with vencidos as (
    select a.id from public.org_adjuntos a where a.estado in ('pendiente','listo')
      and a.created_at < now()-interval '24 hours'
      and not exists(select 1 from public.org_operaciones o where o.comprobante_id=a.id)
    order by a.created_at limit p_limite for update of a skip locked
  )
  update public.org_adjuntos a set estado='descartado' from vencidos v where a.id=v.id returning a.id,a.object_path;
end $$;
revoke all on function public.descartar_reservas_vencidas_org(integer) from public,anon,authenticated,service_role;
grant execute on function public.descartar_reservas_vencidas_org(integer) to service_role;

commit;

-- Issue #40: catálogos dinámicos y validación de medios de pago.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

create table public.catalogos_sistema (
  id uuid primary key default gen_random_uuid(),
  grupo text not null,
  codigo text not null,
  nombre text not null,
  es_default boolean not null default false,
  orden integer not null default 10,
  activo boolean not null default true,
  created_at timestamptz not null default now(),
  constraint catalogos_sistema_grupo_codigo_key unique (grupo, codigo)
);
create unique index catalogos_sistema_un_default_por_grupo
  on public.catalogos_sistema (grupo) where es_default and activo;
create index catalogos_sistema_lectura_ordenada
  on public.catalogos_sistema (grupo, activo, orden, nombre);
alter table public.catalogos_sistema enable row level security;
revoke all on public.catalogos_sistema from public, anon, authenticated, service_role;
grant select on public.catalogos_sistema to authenticated;
grant all on public.catalogos_sistema to service_role;
create policy catalogos_sistema_lectura on public.catalogos_sistema
  for select to authenticated
  using (activo and (select public.sesion_auth_id()) is not null);
create policy catalogos_sistema_administracion on public.catalogos_sistema
  for all to authenticated, service_role
  using ((select public.es_superadmin()) or (select auth.role()) = 'service_role')
  with check ((select public.es_superadmin()) or (select auth.role()) = 'service_role');

insert into public.catalogos_sistema (grupo,codigo,nombre,es_default,orden,activo) values
  ('medio_pago','transferencia','Transferencia',true,10,true),
  ('medio_pago','efectivo','Efectivo',false,20,true),
  ('medio_pago','qr','QR',false,30,true),
  ('medio_pago','tarjeta_debito','Tarjeta de Débito',false,40,true),
  ('medio_pago','tarjeta_credito','Tarjeta de Crédito',false,50,true),
  ('medio_pago','cheque','Cheque',false,60,true),
  ('tipo_evento','viaje','Viaje',true,10,true),
  ('tipo_evento','visita_cliente','Visita a Cliente',false,20,true),
  ('tipo_evento','fiesta_reunion','Fiesta / Reunión',false,30,true),
  ('tipo_evento','otro','Otro',false,40,true),
  ('estado_registro','pendiente','Pendiente',true,10,true),
  ('estado_registro','pagado_cobrado','Pagado / Cobrado',false,20,true),
  ('estado_registro','vencido','Vencido',false,30,true),
  ('estado_registro','parcial','Parcial',false,40,true),
  ('estado_registro','anulado','Anulado',false,50,true)
on conflict (grupo,codigo) do update set nombre=excluded.nombre,
  es_default=excluded.es_default,orden=excluded.orden,activo=excluded.activo;

-- Sustituye las listas cerradas sin invalidar el medio histórico si luego se desactiva.
create function public.validar_medio_pago_catalogo()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and new.medio_pago is not distinct from old.medio_pago then return new; end if;
  if new.medio_pago is not null and not exists (
    select 1 from public.catalogos_sistema where grupo='medio_pago' and codigo=new.medio_pago and activo
  ) then raise exception 'Medio de pago no disponible' using errcode='23514'; end if;
  return new;
end $$;
revoke all on function public.validar_medio_pago_catalogo() from public,anon,authenticated,service_role;
alter table public.gastos drop constraint gastos_medio_pago_check;
alter table public.gastos_programados drop constraint gastos_programados_medio_pago_check;
alter table public.deudas_maestras drop constraint deudas_maestras_medio_pago_check;
create trigger validar_catalogo_gastos before insert or update of medio_pago on public.gastos
  for each row execute function public.validar_medio_pago_catalogo();
create trigger validar_catalogo_gastos_programados before insert or update of medio_pago on public.gastos_programados
  for each row execute function public.validar_medio_pago_catalogo();
create trigger validar_catalogo_deudas_maestras before insert or update of medio_pago on public.deudas_maestras
  for each row execute function public.validar_medio_pago_catalogo();
commit;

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

-- Etapa 1b de la unificación: préstamos de cuota fija y flexibles en organización.
-- Mismas reglas que la parte familiar: N cuotas mensuales con vencimiento en día hábil, cuotas ya pagadas al registrar,
-- tasa anual y seguros/cargos por cuota (tabla de amortización), cuota fija por el monto exacto y flexible con abonos parciales.
-- Cambios deliberados: cada pago queda en el libro y se vincula a su cuota (ajustable/anulable con motivo), las cuotas
-- se pagan en orden (la más antigua primero) y la mora se calcula con las cuotas pendientes ya vencidas.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

alter table public.org_deudas
  drop constraint org_deudas_tipo_check,
  add constraint org_deudas_tipo_check check (tipo in ('fijo','tarjeta','prestamo_fijo','prestamo_flexible')),
  add constraint org_deudas_prestamo_check check (tipo not in ('prestamo_fijo','prestamo_flexible') or (not debito_automatico and dia_vencimiento is not null));

-- Seguros/cargos incluidos en cada cuota del préstamo (solo informativos para la tabla de amortización).
alter table public.org_deuda_cuotas
  add column cargos numeric(20,6) not null default 0,
  add constraint org_deuda_cuotas_cargos_check check (cargos >= 0 and cargos <= saldo_inicial + compras);

-- Estado de cada cuota según lo abonado y próximo vencimiento del préstamo (la primera cuota pendiente).
create function public.recalcular_prestamo_org(p_deuda uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.org_deuda_cuotas set estado = case when abonado >= saldo_inicial + compras then 'pagada' else 'pendiente' end
    where deuda_id = p_deuda;
  update public.org_deudas d set fecha_vencimiento = coalesce(
      (select min(fecha_vencimiento) from public.org_deuda_cuotas where deuda_id = d.id and estado = 'pendiente'),
      (select max(fecha_vencimiento) from public.org_deuda_cuotas where deuda_id = d.id), d.fecha_vencimiento)
    where d.id = p_deuda and d.tipo in ('prestamo_fijo','prestamo_flexible');
end $$;

-- Alta o edición de un préstamo. Con pagos registrados solo cambia el nombre (los pagos y sus importes se conservan).
create function public.guardar_prestamo_org(
  p_espacio_id_esperado uuid, p_id uuid, p_titulo text, p_flexible boolean, p_monto_cuota numeric, p_cantidad_cuotas integer,
  p_primer_vencimiento date, p_cuotas_pagadas integer default 0, p_tasa_interes numeric default 0, p_cargos numeric default 0,
  p_moneda text default 'PYG'
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_d public.org_deudas%rowtype; v_tasa numeric; v_cargos numeric;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos', case when p_id is null then 'crear' else 'editar' end) then
    raise exception 'No tenés permiso para gestionar préstamos' using errcode = '42501';
  end if;
  if nullif(trim(p_titulo),'') is null or length(trim(p_titulo)) > 120 then raise exception 'Ingresá el nombre del préstamo' using errcode = '22023'; end if;
  if p_id is not null then
    select * into v_d from public.org_deudas where espacio_id = p_espacio_id_esperado and id = p_id and tipo in ('prestamo_fijo','prestamo_flexible') and activa for update;
    if not found then raise exception 'Préstamo inexistente' using errcode = '22023'; end if;
    if exists (select 1 from public.org_deuda_pagos where deuda_id = p_id) then
      update public.org_deudas set titulo = trim(p_titulo) where id = p_id;
      return p_id;
    end if;
  end if;
  perform public.validar_importe_tasa_org(p_moneda, p_monto_cuota, case when p_moneda = 'PYG' then 1 else 2 end, 'cuota_prestamo');
  if p_cantidad_cuotas is null or p_cantidad_cuotas not between 1 and 600 then raise exception 'Indicá entre 1 y 600 cuotas' using errcode = '22023'; end if;
  if coalesce(p_cuotas_pagadas,0) < 0 or coalesce(p_cuotas_pagadas,0) >= p_cantidad_cuotas then
    raise exception 'Las cuotas ya pagadas deben ser menos que el total' using errcode = '22023';
  end if;
  if p_primer_vencimiento is null then raise exception 'Indicá la fecha del primer vencimiento' using errcode = '22023'; end if;
  -- Los créditos flexibles no llevan interés ni cargos (igual que en la parte familiar).
  v_tasa := case when coalesce(p_flexible,false) then 0 else coalesce(p_tasa_interes,0) end;
  v_cargos := case when coalesce(p_flexible,false) then 0 else coalesce(p_cargos,0) end;
  if v_tasa < 0 or v_tasa > 1000 then raise exception 'Tasa de interés inválida' using errcode = '22023'; end if;
  if v_cargos < 0 or v_cargos >= p_monto_cuota then raise exception 'Los cargos deben ser menores a la cuota' using errcode = '22023'; end if;
  if v_cargos <> trunc(v_cargos, case when p_moneda = 'PYG' then 0 else 2 end) then raise exception 'Cargos con decimales inválidos' using errcode = '22023'; end if;
  if p_id is null then
    insert into public.org_deudas(espacio_id, titulo, monto, moneda, fecha_vencimiento, frecuencia, tipo, dia_vencimiento, tasa_interes, creado_por)
      values(p_espacio_id_esperado, trim(p_titulo), p_monto_cuota, p_moneda, p_primer_vencimiento, 'mensual',
        case when p_flexible then 'prestamo_flexible' else 'prestamo_fijo' end, extract(day from p_primer_vencimiento)::smallint, v_tasa, auth.uid())
      returning id into v_id;
  else
    delete from public.org_deuda_cuotas where deuda_id = p_id;
    update public.org_deudas set titulo = trim(p_titulo), monto = p_monto_cuota, moneda = p_moneda,
        tipo = case when p_flexible then 'prestamo_flexible' else 'prestamo_fijo' end,
        dia_vencimiento = extract(day from p_primer_vencimiento)::smallint, tasa_interes = v_tasa
      where id = p_id returning id into v_id;
  end if;
  -- Cuota i: mismo día del mes que la primera (recortado a fin de mes) y pasada al día hábil siguiente.
  insert into public.org_deuda_cuotas(espacio_id, deuda_id, numero, saldo_inicial, abonado, cargos, fecha_vencimiento, estado)
    select p_espacio_id_esperado, v_id, i, p_monto_cuota, case when i <= coalesce(p_cuotas_pagadas,0) then p_monto_cuota else 0 end, v_cargos,
      public.dia_habil_org((p_primer_vencimiento + make_interval(months => i - 1))::date),
      case when i <= coalesce(p_cuotas_pagadas,0) then 'pagada' else 'pendiente' end
    from generate_series(1, p_cantidad_cuotas) i;
  perform public.recalcular_prestamo_org(v_id);
  return v_id;
end $$;

-- Pago de una cuota: en préstamos, en orden y (cuota fija) por el monto exacto; la cuota saldada pasa a pagada.
create or replace function public.pagar_cuota_deuda_org(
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
  if v_d.tipo like 'prestamo%' then
    if exists (select 1 from public.org_deuda_cuotas where deuda_id = v_d.id and estado = 'pendiente' and numero < v_c.numero) then
      raise exception 'Pagá primero la cuota más antigua' using errcode = '22023';
    end if;
    if v_d.tipo = 'prestamo_fijo' and p_importe <> v_c.saldo_inicial - v_c.abonado then
      raise exception 'Las cuotas fijas se pagan por el monto exacto de la cuota' using errcode = '22023';
    end if;
  end if;
  perform public.validar_medio_org(p_medio_codigo);
  v_caja := coalesce(p_cuenta_id,
    (select c.id from public.org_cuentas c join public.espacio_miembros m on m.espacio_id = c.espacio_id and m.id = c.responsable_id
      where c.espacio_id = p_espacio_id_esperado and m.usuario_id = auth.uid() and c.activa order by c.created_at limit 1),
    public.caja_principal_org(p_espacio_id_esperado));
  if v_caja is null then raise exception 'Elegí la caja de pago' using errcode = '22023'; end if;
  v_tasa := case when v_d.moneda = 'PYG' then 1 else p_tasa_base end;
  perform public.validar_importe_tasa_org(v_d.moneda, p_importe, v_tasa, 'manual_confirmada');
  v_op := public.asentar_operacion_org(p_espacio_id_esperado, 'pago', p_idempotencia, v_hash, current_date,
    left(case when v_d.tipo = 'tarjeta' then 'Pago tarjeta · ' || v_d.titulo
      when v_d.tipo like 'prestamo%' then 'Pago cuota ' || v_c.numero || ' · ' || v_d.titulo else 'Pago deuda · ' || v_d.titulo end, 160), p_medio_codigo, p_comprobante_nro);
  perform public.asentar_apunte_org(p_espacio_id_esperado, v_op, v_caja, -public.importe_en_caja_org(p_espacio_id_esperado, v_caja, p_importe * v_tasa));
  insert into public.org_deuda_pagos(espacio_id, deuda_id, cuota_id, operacion_id, monto) values(p_espacio_id_esperado, v_d.id, v_c.id, v_op, p_importe);
  update public.org_deuda_cuotas set abonado = abonado + p_importe where id = v_c.id;
  if v_d.tipo like 'prestamo%' then perform public.recalcular_prestamo_org(v_d.id); end if;
  return v_op;
end $$;

-- Préstamos: los pagos de cuotas ya saldadas también se ajustan o anulan (la cuota se recalcula).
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

revoke all on function public.recalcular_prestamo_org(uuid),
  public.guardar_prestamo_org(uuid,uuid,text,boolean,numeric,integer,date,integer,numeric,numeric,text)
from public, anon, authenticated;
grant execute on function public.guardar_prestamo_org(uuid,uuid,text,boolean,numeric,integer,date,integer,numeric,numeric,text) to authenticated, service_role;
grant execute on function public.recalcular_prestamo_org(uuid) to service_role;
commit;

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

-- Etapa 1d de la unificación: previsiones (topes de gasto mensuales) con consumo y alerta de exceso.
-- Igual que la parte familiar: cada previsión tiene un nombre, un límite mensual y a quién está destinada; los gastos
-- elegidos en "Previsión (opcional)" consumen su límite del mes y se avisa si lo superan (no se bloquea el gasto).
-- Cambio deliberado: el vínculo gasto → previsión es una fila propia (no un prefijo en el concepto), se registra en la
-- misma transacción que el gasto y acompaña al gasto cuando se ajusta; un gasto anulado deja de consumir.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

create table public.org_previsiones (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null references public.espacios(id),
  nombre text not null check (length(trim(nombre)) between 1 and 80),
  monto numeric(20,6) not null check (monto > 0),
  responsable_usuario_id uuid references public.perfiles(id),
  activa boolean not null default true,
  creado_por uuid references public.perfiles(id),
  created_at timestamptz not null default now(),
  constraint org_previsiones_espacio_id_id_key unique (espacio_id, id)
);
create unique index org_previsiones_nombre_key on public.org_previsiones(espacio_id, lower(trim(nombre))) where activa;

create table public.org_prevision_gastos (
  operacion_id uuid primary key,
  espacio_id uuid not null,
  prevision_id uuid not null,
  created_at timestamptz not null default now(),
  constraint org_prevision_gastos_operacion_fkey foreign key (espacio_id, operacion_id) references public.org_operaciones(espacio_id, id),
  constraint org_prevision_gastos_prevision_fkey foreign key (espacio_id, prevision_id) references public.org_previsiones(espacio_id, id)
);
create index org_prevision_gastos_prevision_idx on public.org_prevision_gastos(espacio_id, prevision_id);

-- Alta o ajuste de una previsión (límite mensual en PYG, la moneda del libro). Destinatario: un integrante o el equipo (null).
create function public.guardar_prevision_org(
  p_espacio_id_esperado uuid, p_id uuid, p_nombre text, p_monto numeric, p_responsable_usuario_id uuid default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos', case when p_id is null then 'crear' else 'editar' end) then
    raise exception 'No tenés permiso para gestionar previsiones' using errcode = '42501';
  end if;
  if nullif(trim(p_nombre),'') is null or length(trim(p_nombre)) > 80 then raise exception 'Ingresá el nombre de la previsión' using errcode = '22023'; end if;
  perform public.validar_importe_tasa_org('PYG', p_monto, 1, 'prevision');
  if p_responsable_usuario_id is not null and not exists (
    select 1 from public.espacio_miembros where espacio_id = p_espacio_id_esperado and usuario_id = p_responsable_usuario_id and activo
  ) then raise exception 'El destinatario no integra la organización' using errcode = '22023'; end if;
  if exists (select 1 from public.org_previsiones where espacio_id = p_espacio_id_esperado and activa
      and lower(trim(nombre)) = lower(trim(p_nombre)) and id is distinct from p_id) then
    raise exception 'Ya existe una previsión con ese nombre' using errcode = '23505';
  end if;
  if p_id is null then
    insert into public.org_previsiones(espacio_id, nombre, monto, responsable_usuario_id, creado_por)
      values(p_espacio_id_esperado, trim(p_nombre), p_monto, p_responsable_usuario_id, auth.uid()) returning id into v_id;
  else
    update public.org_previsiones set nombre = trim(p_nombre), monto = p_monto, responsable_usuario_id = p_responsable_usuario_id
      where espacio_id = p_espacio_id_esperado and id = p_id and activa returning id into v_id;
    if v_id is null then raise exception 'Previsión inexistente' using errcode = '22023'; end if;
  end if;
  return v_id;
end $$;

-- Eliminar una previsión: deja de mostrarse; sus gastos siguen en Movimientos.
create function public.archivar_prevision_org(p_espacio_id_esperado uuid, p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_nombre text;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos','editar') then raise exception 'No tenés permiso para eliminar previsiones' using errcode = '42501'; end if;
  update public.org_previsiones set activa = false where espacio_id = p_espacio_id_esperado and id = p_id and activa returning nombre into v_nombre;
  if v_nombre is null then raise exception 'Previsión inexistente' using errcode = '22023'; end if;
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'previsiones', p_id, 'archivar', jsonb_build_object('nombre', v_nombre));
end $$;

-- Gasto de caja imputado a una previsión, en una sola transacción (reintento idempotente: mismo gasto, mismo vínculo).
create function public.registrar_gasto_prevision_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_prevision_id uuid, p_cuenta_id uuid, p_importe numeric, p_concepto text,
  p_medio_codigo text default 'transferencia', p_comprobante_nro text default null, p_tasa_base numeric default null,
  p_pedir_reposicion boolean default false
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_op uuid; v_vinculada uuid;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform 1 from public.org_previsiones where espacio_id = p_espacio_id_esperado and id = p_prevision_id and activa;
  if not found then raise exception 'Previsión inexistente' using errcode = '22023'; end if;
  v_op := public.registrar_movimiento_caja_org(p_espacio_id_esperado, p_idempotencia, 'pago', p_cuenta_id, p_importe, p_concepto,
    p_medio_codigo, p_comprobante_nro, p_tasa_base, current_date, p_pedir_reposicion);
  select prevision_id into v_vinculada from public.org_prevision_gastos where operacion_id = v_op;
  if v_vinculada is not null and v_vinculada <> p_prevision_id then
    raise exception 'La clave de idempotencia ya se usó con otra previsión' using errcode = '22023';
  end if;
  insert into public.org_prevision_gastos(operacion_id, espacio_id, prevision_id) values(v_op, p_espacio_id_esperado, p_prevision_id)
    on conflict (operacion_id) do nothing;
  return v_op;
end $$;

-- Ajustar un gasto mantiene su previsión (el reemplazo hereda el vínculo).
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
  foreach t in array array['org_previsiones','org_prevision_gastos'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant all on public.%I to service_role', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('create policy "Sesión vigente %s" on public.%I as restrictive for all to authenticated using (public.sesion_auth_id() is not null) with check (public.sesion_auth_id() is not null)', t, t);
    execute format('create policy "Ver %s org" on public.%I for select to authenticated using (espacio_id = public.mi_espacio_id() and public.tiene_permiso(espacio_id, ''finanzas'', ''ver''))', t, t);
  end loop;
end $$;

revoke all on function public.guardar_prevision_org(uuid,uuid,text,numeric,uuid), public.archivar_prevision_org(uuid,uuid), public.registrar_gasto_prevision_org(uuid,uuid,uuid,uuid,numeric,text,text,text,numeric,boolean) from public, anon, authenticated;
grant execute on function public.guardar_prevision_org(uuid,uuid,text,numeric,uuid), public.archivar_prevision_org(uuid,uuid), public.registrar_gasto_prevision_org(uuid,uuid,uuid,uuid,numeric,text,text,text,numeric,boolean) to authenticated, service_role;
commit;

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

-- Etapa 1h de la unificación: avisos persistentes de organización.
-- Igual que la parte familiar: avisos de vencimiento (hoy o en los próximos 2 días) sin repetirse y con estado leído.
-- Cambios deliberados: se generan en el servidor al abrir la app (iguales para todo el equipo, sin duplicados gracias a
-- una clave única), suman cuotas atrasadas, previsiones excedidas y sueldos acreditados, y el leído es por persona.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

create table public.org_avisos (
  id uuid primary key default gen_random_uuid(),
  espacio_id uuid not null references public.espacios(id),
  usuario_id uuid references public.perfiles(id),
  tipo text not null default 'info' check (tipo in ('info','alerta','exito')),
  titulo text not null check (length(trim(titulo)) between 1 and 120),
  mensaje text not null check (length(trim(mensaje)) between 1 and 300),
  clave text not null check (length(clave) between 1 and 200),
  created_at timestamptz not null default now(),
  constraint org_avisos_espacio_id_id_key unique (espacio_id, id),
  constraint org_avisos_clave_key unique (espacio_id, clave)
);
create index org_avisos_espacio_idx on public.org_avisos(espacio_id, created_at desc);

create table public.org_aviso_lecturas (
  espacio_id uuid not null,
  aviso_id uuid not null,
  usuario_id uuid not null references public.perfiles(id),
  leido_at timestamptz not null default now(),
  constraint org_aviso_lecturas_pkey primary key (aviso_id, usuario_id),
  constraint org_aviso_lecturas_aviso_fkey foreign key (espacio_id, aviso_id) references public.org_avisos(espacio_id, id)
);

-- Monto legible para los mensajes: "Gs. 1.250.000" o "USD 20,50".
create function public.formato_monto_org(p_monto numeric, p_moneda text)
returns text language sql immutable set search_path = '' as $$
  select case when coalesce(p_moneda,'PYG') = 'PYG'
    then 'Gs. ' || replace(to_char(round(p_monto), 'FM999,999,999,990'), ',', '.')
    else p_moneda || ' ' || translate(to_char(p_monto, 'FM999,999,999,990.00'), ',.', '.,') end;
$$;

-- Genera los avisos del día (idempotente: la clave evita repetirlos). Solo lectura de datos financieros.
create function public.generar_avisos_org(p_espacio_id_esperado uuid)
returns integer language plpgsql security definer set search_path = '' as $$
declare v_total integer := 0; v_n integer; v_mes date := date_trunc('month', current_date)::date;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'finanzas','ver') then return 0; end if;

  -- Cuotas de préstamos y ciclos de tarjeta con saldo que vencen hoy o en los próximos 2 días.
  insert into public.org_avisos(espacio_id, tipo, titulo, mensaje, clave)
    select p_espacio_id_esperado, 'alerta', 'Vencimiento',
      left(case when d.tipo = 'tarjeta' then 'Pago de "' || d.titulo || '"' else 'Cuota ' || c.numero || ' de "' || d.titulo || '"' end
        || case c.fecha_vencimiento - current_date when 0 then ' vence hoy' when 1 then ' vence mañana' else ' vence en 2 días' end
        || ' · ' || public.formato_monto_org(c.saldo_inicial + c.compras - c.abonado, d.moneda), 300),
      'venc:' || c.id || ':' || c.fecha_vencimiento
    from public.org_deuda_cuotas c join public.org_deudas d on d.id = c.deuda_id
    where c.espacio_id = p_espacio_id_esperado and d.activa and c.estado = 'pendiente'
      and c.saldo_inicial + c.compras - c.abonado > 0 and c.fecha_vencimiento between current_date and current_date + 2
    on conflict (espacio_id, clave) do nothing;
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  -- Cuotas de préstamos ya vencidas sin pagar (mora): un aviso por cuota.
  insert into public.org_avisos(espacio_id, tipo, titulo, mensaje, clave)
    select p_espacio_id_esperado, 'alerta', 'Cuota atrasada',
      left('Cuota ' || c.numero || ' de "' || d.titulo || '" venció el ' || to_char(c.fecha_vencimiento, 'DD/MM')
        || ' · ' || public.formato_monto_org(c.saldo_inicial - c.abonado, d.moneda), 300),
      'mora:' || c.id
    from public.org_deuda_cuotas c join public.org_deudas d on d.id = c.deuda_id
    where c.espacio_id = p_espacio_id_esperado and d.activa and d.tipo in ('prestamo_fijo','prestamo_flexible')
      and c.estado = 'pendiente' and c.fecha_vencimiento < current_date
    on conflict (espacio_id, clave) do nothing;
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  -- Gastos fijos con pago manual que vencen hoy o en los próximos 2 días (pagar mueve el vencimiento al mes siguiente).
  insert into public.org_avisos(espacio_id, tipo, titulo, mensaje, clave)
    select p_espacio_id_esperado, 'info', 'Gasto fijo por pagar',
      left('"' || d.titulo || '"' || case d.fecha_vencimiento - current_date when 0 then ' vence hoy' when 1 then ' vence mañana' else ' vence en 2 días' end
        || ' · ' || public.formato_monto_org(d.monto, d.moneda), 300),
      'fijo:' || d.id || ':' || d.fecha_vencimiento
    from public.org_deudas d
    where d.espacio_id = p_espacio_id_esperado and d.activa and d.tipo = 'fijo' and not d.debito_automatico
      and d.fecha_vencimiento between current_date and current_date + 2
    on conflict (espacio_id, clave) do nothing;
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  -- Previsiones que superaron su límite este mes (gastos vinculados no anulados).
  insert into public.org_avisos(espacio_id, tipo, titulo, mensaje, clave)
    select p_espacio_id_esperado, 'alerta', 'Previsión excedida',
      left('"' || p.nombre || '" superó su límite de ' || public.formato_monto_org(p.monto, 'PYG') || ' este mes', 300),
      'prev:' || p.id || ':' || to_char(v_mes, 'YYYY-MM')
    from public.org_previsiones p
    where p.espacio_id = p_espacio_id_esperado and p.activa and p.monto < (
      select coalesce(sum(-a.importe_base_firmado), 0) from public.org_prevision_gastos g
        join public.org_operaciones o on o.id = g.operacion_id
        join public.org_apuntes a on a.operacion_id = o.id
      where g.prevision_id = p.id and o.fecha_efectiva >= v_mes
        and not exists (select 1 from public.org_operaciones r where r.reversa_de = o.id))
    on conflict (espacio_id, clave) do nothing;
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  -- Sueldos e ingresos programados acreditados este mes: aviso para su beneficiario (o para todos).
  insert into public.org_avisos(espacio_id, usuario_id, tipo, titulo, mensaje, clave)
    select p_espacio_id_esperado, i.beneficiario_usuario_id, 'exito', 'Ingreso acreditado',
      left('"' || i.descripcion || '" se acreditó · ' || public.formato_monto_org(i.monto, i.moneda), 300),
      'acred:' || i.id || ':' || to_char(a.periodo, 'YYYY-MM')
    from public.org_ingreso_acreditaciones a join public.org_ingresos_programados i on i.id = a.ingreso_programado_id
    where a.espacio_id = p_espacio_id_esperado and a.periodo = v_mes
      and not exists (select 1 from public.org_operaciones r where r.reversa_de = a.operacion_id)
    on conflict (espacio_id, clave) do nothing;
  get diagnostics v_n = row_count; v_total := v_total + v_n;
  return v_total;
end $$;

-- Marca como leídos (para quien llama) los avisos visibles indicados, o todos si no se indican.
create function public.marcar_avisos_leidos_org(p_espacio_id_esperado uuid, p_ids uuid[] default null)
returns integer language plpgsql security definer set search_path = '' as $$
declare v_n integer;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'finanzas','ver') then raise exception 'No tenés permiso para ver avisos' using errcode = '42501'; end if;
  insert into public.org_aviso_lecturas(espacio_id, aviso_id, usuario_id)
    select p_espacio_id_esperado, a.id, auth.uid() from public.org_avisos a
    where a.espacio_id = p_espacio_id_esperado and (a.usuario_id is null or a.usuario_id = auth.uid())
      and (p_ids is null or a.id = any(p_ids))
    on conflict (aviso_id, usuario_id) do nothing;
  get diagnostics v_n = row_count;
  return v_n;
end $$;

-- RLS: cada integrante ve los avisos generales y los propios; las lecturas, solo las suyas.
do $$ declare t text; begin
  foreach t in array array['org_avisos','org_aviso_lecturas'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant all on public.%I to service_role', t);
    execute format('grant select on public.%I to authenticated', t);
    execute format('create policy "Sesión vigente %s" on public.%I as restrictive for all to authenticated using (public.sesion_auth_id() is not null) with check (public.sesion_auth_id() is not null)', t, t);
  end loop;
end $$;
create policy "Ver avisos org" on public.org_avisos for select to authenticated
  using (espacio_id = public.mi_espacio_id() and public.tiene_permiso(espacio_id, 'finanzas', 'ver') and (usuario_id is null or usuario_id = auth.uid()));
create policy "Ver mis lecturas org" on public.org_aviso_lecturas for select to authenticated
  using (espacio_id = public.mi_espacio_id() and usuario_id = auth.uid());

revoke all on function public.formato_monto_org(numeric,text), public.generar_avisos_org(uuid), public.marcar_avisos_leidos_org(uuid,uuid[]) from public, anon, authenticated;
grant execute on function public.formato_monto_org(numeric,text), public.generar_avisos_org(uuid), public.marcar_avisos_leidos_org(uuid,uuid[]) to authenticated, service_role;
commit;

-- Etapa 1i de la unificación: superadmin sobre organizaciones.
-- La parte familiar opera tablas directamente desde el panel; acá cada acción es una RPC que exige es_superadmin(),
-- valida en el servidor y deja auditoría. El superadmin no ve saldos de cajas ni movimientos por caja.
-- Deliberadamente no se porta "vaciar transacciones": el libro de organización es inmutable.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

-- Listado con métricas (solo lectura): integrantes, cajas, movimientos, último movimiento y saldo en PYG.
create function public.superadmin_organizaciones_org()
returns table(id uuid, nombre text, tipo text, created_at timestamptz, miembros_activos integer, admins integer,
  cajas integer, operaciones integer, ultimo_movimiento date, saldo_base numeric)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.es_superadmin() then raise exception 'Solo superadmin' using errcode = '42501'; end if;
  return query
    select e.id, e.nombre_familia, e.tipo, e.created_at,
      (select count(*)::integer from public.espacio_miembros m where m.espacio_id = e.id and m.activo),
      (select count(*)::integer from public.espacio_miembros m where m.espacio_id = e.id and m.activo and m.rol_plantilla = 'admin'),
      (select count(*)::integer from public.org_cuentas c where c.espacio_id = e.id and c.activa),
      (select count(*)::integer from public.org_operaciones o where o.espacio_id = e.id and o.tipo <> 'reversion'),
      (select max(o.fecha_efectiva) from public.org_operaciones o where o.espacio_id = e.id),
      (select coalesce(sum(a.importe_base_firmado), 0) from public.org_apuntes a where a.espacio_id = e.id)
    from public.espacios e
    order by e.tipo desc, e.created_at desc;
end $$;

create function public.superadmin_miembros_org(p_espacio uuid)
returns table(miembro_id uuid, usuario_id uuid, nombre text, email text, plantilla text, activo boolean, created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.es_superadmin() then raise exception 'Solo superadmin' using errcode = '42501'; end if;
  return query
    select m.id, m.usuario_id, p.nombre, u.email::text, m.rol_plantilla, m.activo, m.created_at
    from public.espacio_miembros m join public.perfiles p on p.id = m.usuario_id left join auth.users u on u.id = m.usuario_id
    where m.espacio_id = p_espacio
    order by m.activo desc, m.created_at;
end $$;

-- Cambia la plantilla de permisos de un integrante activo; nunca deja la organización sin administrador.
create function public.superadmin_cambiar_plantilla_org(p_espacio uuid, p_miembro_id uuid, p_plantilla text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_m public.espacio_miembros%rowtype;
begin
  if not public.es_superadmin() then raise exception 'Solo superadmin' using errcode = '42501'; end if;
  perform 1 from public.espacios where id = p_espacio and tipo = 'organizacion' for update;
  if not found then raise exception 'Organización inexistente' using errcode = '22023'; end if;
  if p_plantilla is null or p_plantilla not in ('admin','miembro','contador','lectura') then raise exception 'Plantilla inválida' using errcode = '22023'; end if;
  select * into v_m from public.espacio_miembros where espacio_id = p_espacio and id = p_miembro_id and activo for update;
  if not found then raise exception 'Integrante inexistente o inactivo' using errcode = '22023'; end if;
  if v_m.rol_plantilla = 'admin' and p_plantilla <> 'admin' and not exists (
    select 1 from public.espacio_miembros where espacio_id = p_espacio and activo and rol_plantilla = 'admin' and id <> p_miembro_id
  ) then raise exception 'La organización necesita al menos un administrador' using errcode = '22023'; end if;
  update public.espacio_miembros set rol_plantilla = p_plantilla where id = p_miembro_id;
  perform public.aplicar_plantilla_miembro(p_miembro_id, p_plantilla);
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio, auth.uid(), 'integrantes', p_miembro_id, 'superadmin_plantilla',
      jsonb_build_object('anterior', v_m.rol_plantilla, 'nueva', p_plantilla));
end $$;

-- Desactiva un integrante (con motivo); nunca al último administrador activo.
create function public.superadmin_desactivar_miembro_org(p_espacio uuid, p_miembro_id uuid, p_motivo text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_m public.espacio_miembros%rowtype;
begin
  if not public.es_superadmin() then raise exception 'Solo superadmin' using errcode = '42501'; end if;
  if nullif(trim(p_motivo),'') is null then raise exception 'Indicá el motivo.' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio and tipo = 'organizacion' for update;
  if not found then raise exception 'Organización inexistente' using errcode = '22023'; end if;
  select * into v_m from public.espacio_miembros where espacio_id = p_espacio and id = p_miembro_id and activo for update;
  if not found then raise exception 'Integrante inexistente o inactivo' using errcode = '22023'; end if;
  if v_m.rol_plantilla = 'admin' and not exists (
    select 1 from public.espacio_miembros where espacio_id = p_espacio and activo and rol_plantilla = 'admin' and id <> p_miembro_id
  ) then raise exception 'La organización necesita al menos un administrador' using errcode = '22023'; end if;
  update public.espacio_miembros set activo = false where id = p_miembro_id;
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio, auth.uid(), 'integrantes', p_miembro_id, 'superadmin_desactivar', jsonb_build_object('motivo', trim(p_motivo)));
end $$;

create function public.superadmin_renombrar_org(p_espacio uuid, p_nombre text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_anterior text;
begin
  if not public.es_superadmin() then raise exception 'Solo superadmin' using errcode = '42501'; end if;
  if nullif(trim(p_nombre),'') is null or length(trim(p_nombre)) > 80 then raise exception 'Ingresá el nombre de la organización' using errcode = '22023'; end if;
  select nombre_familia into v_anterior from public.espacios where id = p_espacio and tipo = 'organizacion' for update;
  if v_anterior is null then raise exception 'Organización inexistente' using errcode = '22023'; end if;
  update public.espacios set nombre_familia = trim(p_nombre) where id = p_espacio;
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio, auth.uid(), 'organizacion', p_espacio, 'superadmin_renombrar', jsonb_build_object('anterior', v_anterior, 'nuevo', trim(p_nombre)));
end $$;

-- Solo expone nombre, moneda, responsable y conteos para que Superadmin retire cajas vacías.
create function public.superadmin_listar_cajas_org(p_espacio uuid)
returns table(cuenta_id uuid, nombre text, moneda text, responsable text, es_principal boolean, activa boolean,
  movimientos integer, referencias integer)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.es_superadmin() then raise exception 'Solo superadmin' using errcode = '42501'; end if;
  if not exists (select 1 from public.espacios where id=p_espacio and tipo='organizacion') then
    raise exception 'Organización inexistente' using errcode = '22023';
  end if;
  return query
    select c.id,c.nombre,c.moneda,coalesce(p.nombre,'Sin responsable'),c.es_principal,c.activa,
      (select count(*)::integer from public.org_apuntes a where a.espacio_id=c.espacio_id and a.cuenta_id=c.id),
      (select count(*)::integer from public.org_deudas d where d.espacio_id=c.espacio_id and d.caja_debito_id=c.id)
      + (select count(*)::integer from public.org_evento_gastos g where g.espacio_id=c.espacio_id and g.caja_id=c.id)
      + (select count(*)::integer from public.org_ingresos_programados i where i.espacio_id=c.espacio_id and i.caja_id=c.id)
    from public.org_cuentas c
    left join public.espacio_miembros m on m.espacio_id=c.espacio_id and m.id=c.responsable_id
    left join public.perfiles p on p.id=m.usuario_id
    where c.espacio_id=p_espacio
    order by c.activa desc,c.es_principal desc,c.created_at,c.id;
end $$;

create function public.superadmin_desactivar_caja_vacia_org(p_espacio uuid,p_cuenta_id uuid,p_motivo text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_c public.org_cuentas%rowtype;
begin
  if not public.es_superadmin() then raise exception 'Solo superadmin' using errcode = '42501'; end if;
  if nullif(trim(p_motivo),'') is null or length(trim(p_motivo))>200 then
    raise exception 'Indicá un motivo de hasta 200 caracteres.' using errcode = '22023';
  end if;
  perform 1 from public.espacios where id=p_espacio and tipo='organizacion' for update;
  if not found then raise exception 'Organización inexistente' using errcode = '22023'; end if;
  select * into v_c from public.org_cuentas where espacio_id=p_espacio and id=p_cuenta_id for update;
  if not found or not v_c.activa then raise exception 'Caja inexistente o ya desactivada' using errcode = '22023'; end if;
  if v_c.es_principal then raise exception 'Primero asigná otra Caja Principal.' using errcode = '22023'; end if;
  if exists (select 1 from public.org_apuntes a where a.espacio_id=p_espacio and a.cuenta_id=p_cuenta_id)
     or exists (select 1 from public.org_deudas d where d.espacio_id=p_espacio and d.caja_debito_id=p_cuenta_id)
     or exists (select 1 from public.org_evento_gastos g where g.espacio_id=p_espacio and g.caja_id=p_cuenta_id)
     or exists (select 1 from public.org_ingresos_programados i where i.espacio_id=p_espacio and i.caja_id=p_cuenta_id) then
    raise exception 'La caja tiene movimientos o referencias y no se puede desactivar desde Superadmin.' using errcode = '23514';
  end if;
  update public.org_cuentas set activa=false where espacio_id=p_espacio and id=p_cuenta_id;
  insert into public.org_auditoria(espacio_id,actor_id,entidad,entidad_id,accion,cambios)
    values(p_espacio,auth.uid(),'cuentas',p_cuenta_id,'superadmin_desactivar_caja_vacia',
      jsonb_build_object('nombre',v_c.nombre,'moneda',v_c.moneda,'responsable_id',v_c.responsable_id,'motivo',trim(p_motivo)));
end $$;

revoke all on function public.superadmin_organizaciones_org(), public.superadmin_miembros_org(uuid), public.superadmin_cambiar_plantilla_org(uuid,uuid,text), public.superadmin_desactivar_miembro_org(uuid,uuid,text), public.superadmin_renombrar_org(uuid,text), public.superadmin_listar_cajas_org(uuid), public.superadmin_desactivar_caja_vacia_org(uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.superadmin_organizaciones_org(), public.superadmin_miembros_org(uuid), public.superadmin_cambiar_plantilla_org(uuid,uuid,text), public.superadmin_desactivar_miembro_org(uuid,uuid,text), public.superadmin_renombrar_org(uuid,text), public.superadmin_listar_cajas_org(uuid), public.superadmin_desactivar_caja_vacia_org(uuid,uuid,text) to authenticated, service_role;
commit;

-- Etapa 1j de la unificación: crear, unirse y configurar la organización desde la app nueva.
-- Crear organización e invitación por enlace ya existían; se suman renombrar (admin) y la protección del último
-- administrador al salir (antes una organización podía quedar con integrantes y sin nadie que la administre).
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

create function public.renombrar_organizacion_org(p_espacio_id_esperado uuid, p_nombre text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_anterior text;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.es_admin_espacio(p_espacio_id_esperado) then raise exception 'Solo admin puede renombrar la organización' using errcode = '42501'; end if;
  if nullif(trim(p_nombre),'') is null or length(trim(p_nombre)) > 80 then raise exception 'Ingresá el nombre de la organización' using errcode = '22023'; end if;
  select nombre_familia into v_anterior from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if v_anterior is null then raise exception 'Organización inexistente' using errcode = '22023'; end if;
  update public.espacios set nombre_familia = trim(p_nombre) where id = p_espacio_id_esperado;
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'organizacion', p_espacio_id_esperado, 'renombrar', jsonb_build_object('anterior', v_anterior, 'nuevo', trim(p_nombre)));
end $$;

create or replace function public.salir_de_espacio(p_espacio_id_esperado uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform 1 from public.espacios where id = p_espacio_id_esperado for update;
  -- Organización: el último administrador no puede irse dejando integrantes sin nadie que administre.
  if exists (select 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion')
     and exists (select 1 from public.espacio_miembros where espacio_id = p_espacio_id_esperado and usuario_id = auth.uid() and activo and rol_plantilla = 'admin')
     and not exists (select 1 from public.espacio_miembros where espacio_id = p_espacio_id_esperado and usuario_id <> auth.uid() and activo and rol_plantilla = 'admin')
     and exists (select 1 from public.espacio_miembros where espacio_id = p_espacio_id_esperado and usuario_id <> auth.uid() and activo) then
    raise exception 'Asigná otro administrador antes de salir de la organización' using errcode = '22023';
  end if;
  update public.espacio_miembros set activo = false where espacio_id = p_espacio_id_esperado and usuario_id = auth.uid() and activo;
  update public.perfiles set espacio_id = null where id = auth.uid() and espacio_id = p_espacio_id_esperado;
  -- Sin esto, un hogar creado o unido después queda inaccesible hasta reelegirlo.
  delete from public.sesiones_espacio where usuario_id = auth.uid() and espacio_id = p_espacio_id_esperado;
end $$;

revoke all on function public.renombrar_organizacion_org(uuid,text) from public, anon, authenticated;
grant execute on function public.renombrar_organizacion_org(uuid,text) to authenticated, service_role;
commit;

-- Etapa 2 de la unificación: migrar hogares a organización (docs/PLAN_UNIFICACION.md).
-- Solo crea las herramientas; la migración de cada hogar se ejecuta aparte con migrar_hogar_org(espacio) (service_role),
-- un hogar por transacción, con respaldo previo en el esquema respaldo y verificación automática que aborta ante diferencias.
-- Decisión de saldos (28/11/2026): historial completo importado tal cual; cada caja queda en Gs. 0 con un asiento
-- "Saldo de apertura" (anulable/ajustable desde Movimientos con el permiso de cuentas) y el admin recibe el aviso
-- "Confirmá el saldo real de tus cajas".
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

-- Respaldo previo por hogar (solo service_role): copia exacta de las filas familiares antes de migrar.
-- El esquema ya existe en producción con respaldos anteriores (27/11/2026): se reutiliza sin tocar esas tablas.
create schema if not exists respaldo;
revoke all on schema respaldo from public, anon, authenticated;
grant usage on schema respaldo to service_role;
do $$ declare t text; begin
  foreach t in array array['espacios','perfiles','espacio_miembros','gastos','ingresos_mensuales','deudas_maestras','cuotas_detalle',
      'gastos_programados','ingresos_programados','historial_salarios','notificaciones'] loop
    execute format('create table respaldo.%I (like public.%I)', t, t);
    execute format('alter table respaldo.%I add column respaldado_at timestamptz not null default now()', t);
    execute format('revoke all on respaldo.%I from public, anon, authenticated', t);
    execute format('grant all on respaldo.%I to service_role', t);
  end loop;
end $$;

-- Registro de cada hogar migrado y trazabilidad origen → destino (moneda, monto y tasa originales).
create table public.org_migraciones (
  espacio_id uuid primary key references public.espacios(id),
  migrado_at timestamptz not null default now(),
  admin_id uuid not null references public.perfiles(id),
  resumen jsonb not null,
  verificacion jsonb not null
);
create table public.org_migracion_origen (
  origen_tabla text not null,
  origen_id uuid not null,
  espacio_id uuid not null references public.espacios(id),
  destino_tabla text, -- null: omitido (el motivo queda en org_migraciones.resumen)
  destino_id uuid,
  moneda text,
  monto numeric,
  tasa numeric,
  fecha date,
  persona_id uuid,
  constraint org_migracion_origen_pkey primary key (origen_tabla, origen_id)
);
create index org_migracion_origen_espacio_idx on public.org_migracion_origen(espacio_id, origen_tabla);
do $$ declare t text; begin
  foreach t in array array['org_migraciones','org_migracion_origen'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from public, anon, authenticated', t);
    execute format('grant all on public.%I to service_role', t);
  end loop;
end $$;

-- Clave determinística (idempotencia y trazabilidad) a partir de un texto.
create function public.migracion_clave_org(p_texto text)
returns uuid language sql immutable set search_path = '' as $$ select md5(p_texto)::uuid $$;

-- Asienta una operación de una sola caja con clave determinística (reintento seguro).
create function public.migracion_asentar_org(p_espacio uuid, p_clave text, p_tipo text, p_fecha date, p_concepto text,
  p_medio text, p_persona uuid, p_caja uuid, p_importe_firmado numeric, p_motivo text default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_op uuid;
begin
  v_op := public.asentar_operacion_org(p_espacio, p_tipo, public.migracion_clave_org(p_clave),
    encode(extensions.digest(p_clave, 'sha256'), 'hex'), p_fecha, left(coalesce(nullif(trim(p_concepto),''), 'Movimiento'), 160),
    p_medio, null, p_persona, p_motivo);
  perform public.asentar_apunte_org(p_espacio, v_op, p_caja, p_importe_firmado);
  return v_op;
end $$;

-- Medio de pago del catálogo (o transferencia si el familiar usaba uno que ya no existe).
create function public.migracion_medio_org(p_medio text)
returns text language sql stable security definer set search_path = '' as $$
  select coalesce((select codigo from public.catalogos_sistema where grupo = 'medio_pago' and codigo = p_medio and activo), 'transferencia');
$$;

-- Verificación por hogar: todo registro familiar tiene destino; cantidades y sumas por mes, persona y moneda
-- iguales; el libro suma lo mismo en PYG; cuotas con el mismo total y abonado; cajas en cero tras la apertura.
create function public.verificar_migracion_hogar_org(p_espacio uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_dif jsonb := '[]'::jsonb; r record;
begin
  -- Gastos e ingresos: mismo conteo y suma por mes, persona y moneda (desde el origen y desde la trazabilidad).
  for r in
    with fam as (
      select 'gastos' t, to_char((g.fecha at time zone 'America/Asuncion')::date, 'YYYY-MM') mes, coalesce(g.pagador_id, g.usuario_id) persona, g.moneda, count(*) n, sum(g.monto) s
        from public.gastos g where g.espacio_id = p_espacio group by 1,2,3,4
      union all
      select 'ingresos_mensuales', to_char(coalesce(i.fecha_efectiva, make_date(i.anio, i.mes, 1), (i.fecha at time zone 'America/Asuncion')::date), 'YYYY-MM'), i.usuario_id, i.moneda, count(*), sum(i.monto)
        from public.ingresos_mensuales i where i.espacio_id = p_espacio group by 1,2,3,4
    ), mig as (
      select origen_tabla t, to_char(fecha, 'YYYY-MM') mes, persona_id persona, moneda, count(*) n, sum(monto) s
        from public.org_migracion_origen where espacio_id = p_espacio and origen_tabla in ('gastos','ingresos_mensuales') group by 1,2,3,4
    )
    select coalesce(f.t, m.t) t, coalesce(f.mes, m.mes) mes, coalesce(f.persona, m.persona) persona, coalesce(f.moneda, m.moneda) moneda,
      f.n fn, m.n mn, f.s fs, m.s ms
    from fam f full join mig m on m.t = f.t and m.mes is not distinct from f.mes and m.persona is not distinct from f.persona and m.moneda = f.moneda
    where f.n is distinct from m.n or f.s is distinct from m.s
  loop
    v_dif := v_dif || jsonb_build_object('tipo', 'conteo_suma', 'tabla', r.t, 'mes', r.mes, 'persona', r.persona, 'moneda', r.moneda,
      'origen', jsonb_build_object('n', r.fn, 'suma', r.fs), 'migrado', jsonb_build_object('n', r.mn, 'suma', r.ms));
  end loop;
  -- Libro: lo que entró como pago o cobro suma en PYG lo mismo que monto × tasa del familiar (redondeado).
  for r in
    select o.origen_tabla t, sum(round(o.monto * o.tasa)) esperado, sum(abs(a.importe_base_firmado)) asentado
    from public.org_migracion_origen o join public.org_apuntes a on a.operacion_id = o.destino_id
    where o.espacio_id = p_espacio and o.destino_tabla = 'org_operaciones' group by 1
    having sum(round(o.monto * o.tasa)) <> sum(abs(a.importe_base_firmado))
  loop
    v_dif := v_dif || jsonb_build_object('tipo', 'libro', 'tabla', r.t, 'esperado', r.esperado, 'asentado', r.asentado);
  end loop;
  -- Compras con tarjeta: mismo monto que el gasto familiar.
  for r in
    select sum(o.monto) esperado, sum(k.monto) asentado from public.org_migracion_origen o join public.org_deuda_compras k on k.id = o.destino_id
    where o.espacio_id = p_espacio and o.destino_tabla = 'org_deuda_compras' having sum(o.monto) <> sum(k.monto)
  loop
    v_dif := v_dif || jsonb_build_object('tipo', 'compras', 'esperado', r.esperado, 'asentado', r.asentado);
  end loop;
  -- Cuotas: mismo total y abonado por deuda.
  for r in
    select d.id, d.titulo, sum(c.monto_cuota) total_fam, sum(least(coalesce(c.monto_abonado,0), c.monto_cuota)) abonado_fam,
      (select sum(oc.saldo_inicial + oc.compras) from public.org_deuda_cuotas oc where oc.deuda_id = o.destino_id) total_org,
      (select sum(oc.abonado) from public.org_deuda_cuotas oc where oc.deuda_id = o.destino_id) abonado_org
    from public.deudas_maestras d join public.cuotas_detalle c on c.deuda_maestra_id = d.id
      join public.org_migracion_origen o on o.origen_tabla = 'deudas_maestras' and o.origen_id = d.id
    where d.espacio_id = p_espacio group by d.id, d.titulo, o.destino_id
    having sum(c.monto_cuota) is distinct from (select sum(oc.saldo_inicial + oc.compras) from public.org_deuda_cuotas oc where oc.deuda_id = o.destino_id)
      or sum(least(coalesce(c.monto_abonado,0), c.monto_cuota)) is distinct from (select sum(oc.abonado) from public.org_deuda_cuotas oc where oc.deuda_id = o.destino_id)
  loop
    v_dif := v_dif || jsonb_build_object('tipo', 'cuotas', 'deuda', r.titulo, 'total', jsonb_build_array(r.total_fam, r.total_org), 'abonado', jsonb_build_array(r.abonado_fam, r.abonado_org));
  end loop;
  -- Ningún registro sin destino (lo omitido queda trazado con destino nulo y motivo en el resumen).
  for r in
    select x.t, x.n from (
      select 'deudas_maestras' t, count(*) n from public.deudas_maestras d where d.espacio_id = p_espacio and not exists (select 1 from public.org_migracion_origen o where o.origen_tabla = 'deudas_maestras' and o.origen_id = d.id)
      union all select 'gastos_programados', count(*) from public.gastos_programados g where g.espacio_id = p_espacio and not exists (select 1 from public.org_migracion_origen o where o.origen_tabla = 'gastos_programados' and o.origen_id = g.id)
      union all select 'ingresos_programados', count(*) from public.ingresos_programados g where g.espacio_id = p_espacio and not exists (select 1 from public.org_migracion_origen o where o.origen_tabla = 'ingresos_programados' and o.origen_id = g.id)
      union all select 'historial_salarios', count(*) from public.historial_salarios h where h.espacio_id = p_espacio and not exists (select 1 from public.org_migracion_origen o where o.origen_tabla = 'historial_salarios' and o.origen_id = h.id)
    ) x where x.n > 0
  loop
    v_dif := v_dif || jsonb_build_object('tipo', 'sin_destino', 'tabla', r.t, 'n', r.n);
  end loop;
  -- Cajas en cero después del saldo de apertura.
  for r in select c.nombre, public.saldo_cuenta_org(p_espacio, c.id) saldo from public.org_cuentas c where c.espacio_id = p_espacio and public.saldo_cuenta_org(p_espacio, c.id) <> 0 loop
    v_dif := v_dif || jsonb_build_object('tipo', 'saldo', 'caja', r.nombre, 'saldo', r.saldo);
  end loop;
  return jsonb_build_object('ok', jsonb_array_length(v_dif) = 0, 'diferencias', v_dif);
end $$;

-- Migra un hogar a organización en una sola transacción (ver docs/PLAN_UNIFICACION.md, etapa 2).
-- Si la verificación encuentra diferencias, aborta y no queda nada a medias.
create function public.migrar_hogar_org(p_espacio uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_e public.espacios%rowtype; v_admin uuid; v_admin_m uuid; v_principal uuid; v_caja uuid; v_op uuid; v_deuda uuid; v_cuota uuid;
  v_cajas jsonb := '{}'::jsonb; v_res jsonb := '{}'::jsonb; v_omitidos jsonb := '[]'::jsonb; v_verif jsonb;
  r record; c record; k record; v_nombre text; v_concepto text; v_n integer; v_tipo text; v_restante numeric; v_link numeric;
  v_periodo date := date_trunc('month', current_date)::date; v_persona uuid; v_saldo numeric; v_dia integer; v_linea numeric;
begin
  select * into v_e from public.espacios where id = p_espacio for update;
  if not found then raise exception 'Espacio inexistente' using errcode = '22023'; end if;
  if v_e.tipo <> 'hogar' or exists (select 1 from public.org_migraciones where espacio_id = p_espacio) then
    raise exception 'El espacio ya es una organización o ya fue migrado' using errcode = '22023';
  end if;
  -- Un hogar sin integrantes activos no se migra (queda para la limpieza de la etapa 3).
  if not exists (select 1 from public.espacio_miembros where espacio_id = p_espacio and activo) then
    return jsonb_build_object('estado', 'omitido', 'motivo', 'Hogar sin integrantes activos');
  end if;

  -- 1. Respaldo exacto de todo lo familiar del hogar.
  insert into respaldo.espacios select e.*, now() from public.espacios e where e.id = p_espacio;
  insert into respaldo.espacio_miembros select m.*, now() from public.espacio_miembros m where m.espacio_id = p_espacio;
  insert into respaldo.perfiles select p.*, now() from public.perfiles p where p.id in (select usuario_id from public.espacio_miembros where espacio_id = p_espacio);
  insert into respaldo.gastos select x.*, now() from public.gastos x where x.espacio_id = p_espacio;
  insert into respaldo.ingresos_mensuales select x.*, now() from public.ingresos_mensuales x where x.espacio_id = p_espacio;
  insert into respaldo.deudas_maestras select x.*, now() from public.deudas_maestras x where x.espacio_id = p_espacio;
  insert into respaldo.cuotas_detalle select x.*, now() from public.cuotas_detalle x where x.espacio_id = p_espacio
    or x.deuda_maestra_id in (select id from public.deudas_maestras where espacio_id = p_espacio);
  insert into respaldo.gastos_programados select x.*, now() from public.gastos_programados x where x.espacio_id = p_espacio;
  insert into respaldo.ingresos_programados select x.*, now() from public.ingresos_programados x where x.espacio_id = p_espacio;
  insert into respaldo.historial_salarios select x.*, now() from public.historial_salarios x where x.espacio_id = p_espacio;
  insert into respaldo.notificaciones select x.*, now() from public.notificaciones x where x.espacio_id = p_espacio;

  -- 2. Integrantes → plantillas: admin_hogar → Admin, miembro → Cargar y ver; siempre al menos un Admin.
  select m.id, m.usuario_id into v_admin_m, v_admin from public.espacio_miembros m
    where m.espacio_id = p_espacio and m.activo order by (m.rol_plantilla = 'admin') desc, m.created_at, m.id limit 1;
  -- Los asientos y permisos quedan registrados por el admin (auth.uid() de las funciones del libro).
  perform set_config('request.jwt.claims', jsonb_build_object('sub', v_admin, 'role', 'service_role')::text, true);
  update public.espacios set tipo = 'organizacion', moneda_principal = 'PYG',
      limite_usuarios = least(10, greatest(coalesce(limite_usuarios, 2), (select count(*) from public.espacio_miembros where espacio_id = p_espacio and activo)))
    where id = p_espacio;
  for r in select id, rol_plantilla from public.espacio_miembros where espacio_id = p_espacio and activo order by created_at loop
    v_tipo := case when r.id = v_admin_m or r.rol_plantilla = 'admin' then 'admin' else 'miembro' end;
    update public.espacio_miembros set rol_plantilla = v_tipo where id = r.id and rol_plantilla <> v_tipo;
    perform public.aplicar_plantilla_miembro(r.id, v_tipo);
  end loop;

  -- 3. Cajas: Caja Principal (admin) y una por integrante.
  insert into public.org_cuentas(espacio_id, nombre, tipo, moneda, es_principal, responsable_id)
    values(p_espacio, 'Caja Principal', 'efectivo', 'PYG', true, v_admin_m) returning id into v_principal;
  for r in select m.id, m.usuario_id, coalesce(nullif(trim(p.nombre),''), 'Integrante') nombre, row_number() over (partition by lower(trim(p.nombre)) order by m.created_at) n
      from public.espacio_miembros m join public.perfiles p on p.id = m.usuario_id where m.espacio_id = p_espacio and m.activo order by m.created_at loop
    insert into public.org_cuentas(espacio_id, nombre, tipo, moneda, responsable_id)
      values(p_espacio, left('Caja de ' || r.nombre || case when r.n > 1 then ' ' || r.n else '' end, 100), 'efectivo', 'PYG', r.id) returning id into v_caja;
    v_cajas := v_cajas || jsonb_build_object(r.usuario_id::text, v_caja);
  end loop;

  -- 4. Deudas. Las compras con tarjeta ("X (Tarjeta: T)") van a la tarjeta y su ciclo (no salen de una caja).
  create temp table if not exists migracion_compras(gasto_id uuid primary key, deuda_fam uuid, cuota_fam uuid, concepto text) on commit drop;
  truncate migracion_compras;
  for r in select d.* from public.deudas_maestras d where d.espacio_id = p_espacio and d.tipo = 'tarjeta_credito' loop
    for k in select g.id, g.monto, g.moneda, (g.fecha at time zone 'America/Asuncion')::date f,
        left(trim(regexp_replace(g.concepto, '\s*\(Tarjeta: .*\)\s*$', '')), 160) concepto
      from public.gastos g where g.espacio_id = p_espacio and g.concepto like '%(Tarjeta: ' || r.titulo || ')'
        and g.moneda = coalesce(r.moneda, 'PYG') and not exists (select 1 from migracion_compras mc where mc.gasto_id = g.id)
      order by g.fecha loop
      -- Ciclo: el primero que vence desde la compra (o el último); solo si su total alcanza para contenerla.
      v_cuota := null;
      select c2.id into v_cuota from public.cuotas_detalle c2 where c2.deuda_maestra_id = r.id
        order by (coalesce(c2.fecha_vencimiento, current_date) < k.f), c2.fecha_vencimiento nulls last, c2.numero_cuota limit 1;
      if v_cuota is not null and (select c3.monto_cuota from public.cuotas_detalle c3 where c3.id = v_cuota)
          >= coalesce((select sum(g2.monto) from migracion_compras mc join public.gastos g2 on g2.id = mc.gasto_id where mc.cuota_fam = v_cuota), 0) + k.monto then
        insert into migracion_compras values (k.id, r.id, v_cuota, coalesce(nullif(k.concepto,''), 'Compra con tarjeta'));
      end if;
    end loop;
  end loop;

  for r in select d.* from public.deudas_maestras d where d.espacio_id = p_espacio order by d.created_at loop
    if not exists (select 1 from public.cuotas_detalle c2 where c2.deuda_maestra_id = r.id and c2.monto_cuota > 0) then
      insert into public.org_migracion_origen(origen_tabla, origen_id, espacio_id, destino_tabla) values('deudas_maestras', r.id, p_espacio, null);
      v_omitidos := v_omitidos || jsonb_build_object('tabla', 'deudas_maestras', 'id', r.id, 'motivo', 'Deuda sin cuotas con monto');
      continue;
    end if;
    v_tipo := case r.tipo when 'tarjeta_credito' then 'tarjeta' when 'flexible' then 'prestamo_flexible' else 'prestamo_fijo' end;
    v_persona := case when exists (select 1 from public.espacio_miembros where espacio_id = p_espacio and usuario_id = r.creador_id) then r.creador_id else v_admin end;
    v_dia := coalesce((select extract(day from c2.fecha_vencimiento)::integer from public.cuotas_detalle c2 where c2.deuda_maestra_id = r.id
      and c2.fecha_vencimiento is not null order by (c2.estado = 'pendiente') desc, c2.numero_cuota limit 1), 5);
    v_linea := greatest(coalesce(r.linea_credito_total, 0), coalesce((select max(c2.monto_cuota) from public.cuotas_detalle c2 where c2.deuda_maestra_id = r.id), 0), 1);
    insert into public.org_deudas(espacio_id, titulo, monto, moneda, fecha_vencimiento, frecuencia, tipo, linea_credito, dia_cierre, dia_vencimiento,
        tasa_interes, nro_tarjeta, creado_por, medio_codigo, tipo_cuenta, alias_cuenta, nro_cuenta, nombre_titular, ci_titular)
      values(p_espacio, left(coalesce(nullif(trim(r.titulo),''), 'Deuda'), 120),
        case when v_tipo = 'tarjeta' then v_linea else (select c2.monto_cuota from public.cuotas_detalle c2 where c2.deuda_maestra_id = r.id and c2.monto_cuota > 0 order by c2.numero_cuota limit 1) end,
        case when r.moneda in ('PYG','USD','BRL') then r.moneda else 'PYG' end,
        coalesce((select c2.fecha_vencimiento from public.cuotas_detalle c2 where c2.deuda_maestra_id = r.id and c2.estado = 'pendiente' order by c2.numero_cuota limit 1),
          (select max(c2.fecha_vencimiento) from public.cuotas_detalle c2 where c2.deuda_maestra_id = r.id), current_date),
        'mensual', v_tipo, case when v_tipo = 'tarjeta' then v_linea end,
        case when v_tipo = 'tarjeta' then coalesce(case when r.fecha_cierre_tarjeta between 1 and 31 then r.fecha_cierre_tarjeta end, 25) end,
        v_dia, least(greatest(coalesce(r.tasa_interes, 0), 0), 1000),
        case when v_tipo = 'tarjeta' and r.nro_tarjeta ~ '^[0-9]{4}$' then r.nro_tarjeta end, v_persona,
        public.migracion_medio_org(r.medio_pago), case when r.medio_pago = 'transferencia' and r.tipo_cuenta in ('alias','nro_cuenta') then r.tipo_cuenta end,
        case when r.medio_pago = 'transferencia' and r.tipo_cuenta = 'alias' then left(nullif(trim(r.alias_cuenta),''), 120) end,
        case when r.medio_pago = 'transferencia' and r.tipo_cuenta = 'nro_cuenta' then left(nullif(trim(r.nro_cuenta),''), 60) end,
        case when r.medio_pago = 'transferencia' and r.tipo_cuenta = 'nro_cuenta' then left(nullif(trim(r.nombre_titular),''), 120) end,
        case when r.medio_pago = 'transferencia' and r.tipo_cuenta = 'nro_cuenta' then left(nullif(trim(r.ci_titular),''), 30) end)
      returning id into v_deuda;
    insert into public.org_migracion_origen(origen_tabla, origen_id, espacio_id, destino_tabla, destino_id, moneda, persona_id)
      values('deudas_maestras', r.id, p_espacio, 'org_deudas', v_deuda, r.moneda, v_persona);
    v_n := 0;
    for c in select c2.*, coalesce((select sum(g2.monto) from migracion_compras mc join public.gastos g2 on g2.id = mc.gasto_id where mc.cuota_fam = c2.id), 0) compras_fam,
        c2.id = (select c4.id from public.cuotas_detalle c4 where c4.deuda_maestra_id = r.id and c4.estado = 'pendiente' order by c4.numero_cuota desc limit 1) es_ciclo_abierto
      from public.cuotas_detalle c2 where c2.deuda_maestra_id = r.id and c2.monto_cuota > 0 order by c2.numero_cuota, c2.fecha_vencimiento loop
      v_n := v_n + 1;
      insert into public.org_deuda_cuotas(espacio_id, deuda_id, numero, saldo_inicial, compras, abonado, cargos, fecha_cierre, fecha_vencimiento, estado, cerrada_at)
        values(p_espacio, v_deuda, v_n, c.monto_cuota - c.compras_fam, c.compras_fam, least(coalesce(c.monto_abonado, 0), c.monto_cuota),
          case when v_tipo = 'tarjeta' then 0 else least(greatest(coalesce(c.cargos, 0), 0), c.monto_cuota) end,
          -- El ciclo abierto cierra en el próximo día de cierre (no se cierra solo con interés al primer ingreso).
          case when v_tipo = 'tarjeta' and c.es_ciclo_abierto then public.proximo_dia_mes_org(current_date, coalesce(case when r.fecha_cierre_tarjeta between 1 and 31 then r.fecha_cierre_tarjeta end, 25)) end,
          coalesce(c.fecha_vencimiento, current_date),
          case when v_tipo = 'tarjeta' then case when c.es_ciclo_abierto then 'pendiente' else 'cerrada' end
            when coalesce(c.monto_abonado, 0) >= c.monto_cuota then 'pagada' else 'pendiente' end,
          case when v_tipo = 'tarjeta' and not c.es_ciclo_abierto then now() end)
        returning id into v_cuota;
      insert into public.org_migracion_origen(origen_tabla, origen_id, espacio_id, destino_tabla, destino_id, moneda, monto)
        values('cuotas_detalle', c.id, p_espacio, 'org_deuda_cuotas', v_cuota, r.moneda, c.monto_cuota);
    end loop;
    if v_tipo <> 'tarjeta' then perform public.recalcular_prestamo_org(v_deuda);
    elsif not exists (select 1 from public.org_deuda_cuotas where deuda_id = v_deuda and estado = 'pendiente') then
      -- Tarjeta sin ciclo abierto en el familiar: se abre uno vacío para seguir cargando compras y pagos.
      insert into public.org_deuda_cuotas(espacio_id, deuda_id, numero, saldo_inicial, fecha_cierre, fecha_vencimiento)
        select p_espacio, v_deuda, v_n + 1, 0, x.cierre, public.dia_habil_org(public.proximo_dia_mes_org(x.cierre, d.dia_vencimiento, true))
        from public.org_deudas d cross join lateral (select public.proximo_dia_mes_org(current_date, d.dia_cierre) cierre) x where d.id = v_deuda;
      update public.org_deudas set fecha_vencimiento = (select fecha_vencimiento from public.org_deuda_cuotas where deuda_id = v_deuda and estado = 'pendiente') where id = v_deuda;
    end if;
  end loop;

  -- 5. Gastos programados: [PRESUPUESTO] → previsión (PYG); el resto → gasto fijo (monto > 0).
  for r in select g.* from public.gastos_programados g where g.espacio_id = p_espacio order by g.created_at loop
    if r.concepto like '[PRESUPUESTO] %' then
      v_nombre := left(trim(substr(r.concepto, 15)), 80);
      if r.moneda <> 'PYG' or r.monto <= 0 or v_nombre = '' or exists (select 1 from public.org_previsiones where espacio_id = p_espacio and activa and lower(trim(nombre)) = lower(v_nombre)) then
        insert into public.org_migracion_origen(origen_tabla, origen_id, espacio_id, destino_tabla) values('gastos_programados', r.id, p_espacio, null);
        v_omitidos := v_omitidos || jsonb_build_object('tabla', 'gastos_programados', 'id', r.id, 'motivo', 'Previsión en otra moneda, sin monto o repetida');
        continue;
      end if;
      insert into public.org_previsiones(espacio_id, nombre, monto, activa, creado_por)
        values(p_espacio, v_nombre, round(r.monto), r.activo, v_admin) returning id into v_op;
      insert into public.org_migracion_origen(origen_tabla, origen_id, espacio_id, destino_tabla, destino_id, moneda, monto)
        values('gastos_programados', r.id, p_espacio, 'org_previsiones', v_op, r.moneda, r.monto);
    else
      -- Monto variable (0 en la app familiar): gasto fijo de monto variable.
      insert into public.org_deudas(espacio_id, titulo, monto, moneda, fecha_vencimiento, frecuencia, activa, creado_por, medio_codigo,
          tipo_cuenta, alias_cuenta, nro_cuenta, nombre_titular, ci_titular)
        values(p_espacio, left(trim(r.concepto), 120), greatest(case when r.moneda = 'PYG' then round(r.monto) else round(r.monto, 2) end, 0),
          case when r.moneda in ('PYG','USD','BRL') then r.moneda else 'PYG' end,
          public.proximo_dia_mes_org(current_date, least(greatest(r.dia_recurrencia, 1), 31)), 'mensual', r.activo, v_admin, public.migracion_medio_org(r.medio_pago),
          case when r.medio_pago = 'transferencia' and r.tipo_cuenta in ('alias','nro_cuenta') then r.tipo_cuenta end,
          case when r.medio_pago = 'transferencia' and r.tipo_cuenta = 'alias' then left(nullif(trim(r.alias_cuenta),''), 120) end,
          case when r.medio_pago = 'transferencia' and r.tipo_cuenta = 'nro_cuenta' then left(nullif(trim(r.nro_cuenta),''), 60) end,
          case when r.medio_pago = 'transferencia' and r.tipo_cuenta = 'nro_cuenta' then left(nullif(trim(r.nombre_titular),''), 120) end,
          case when r.medio_pago = 'transferencia' and r.tipo_cuenta = 'nro_cuenta' then left(nullif(trim(r.ci_titular),''), 30) end)
        returning id into v_op;
      insert into public.org_migracion_origen(origen_tabla, origen_id, espacio_id, destino_tabla, destino_id, moneda, monto)
        values('gastos_programados', r.id, p_espacio, 'org_deudas', v_op, r.moneda, r.monto);
    end if;
  end loop;

  -- 6. Sueldos programados (en la caja del integrante, en PYG) e historial salarial.
  for r in select i.* from public.ingresos_programados i where i.espacio_id = p_espacio order by i.created_at loop
    if coalesce(r.moneda, 'PYG') <> 'PYG' or r.monto <= 0 or r.dia_recurrencia not between 1 and 31 then
      insert into public.org_migracion_origen(origen_tabla, origen_id, espacio_id, destino_tabla) values('ingresos_programados', r.id, p_espacio, null);
      v_omitidos := v_omitidos || jsonb_build_object('tabla', 'ingresos_programados', 'id', r.id, 'motivo', 'Sueldo en otra moneda o con datos inválidos');
      continue;
    end if;
    v_persona := case when v_cajas ? coalesce(r.usuario_id::text, '') then r.usuario_id end;
    insert into public.org_ingresos_programados(espacio_id, descripcion, monto, moneda, dia_recurrencia, solo_dias_habiles, ajuste_dia_habil, categoria,
        caja_id, beneficiario_usuario_id, monto_descuento, concepto_descuento, activo, creado_por, created_at)
      values(p_espacio, left(trim(r.descripcion), 120), round(r.monto), 'PYG', r.dia_recurrencia, coalesce(r.solo_dias_habiles, true),
        case when r.ajuste_dia_habil = 'siguiente' then 'siguiente' else 'anterior' end, left(coalesce(nullif(trim(r.categoria),''), 'Sueldo'), 60),
        coalesce((v_cajas ->> coalesce(r.usuario_id::text, ''))::uuid, v_principal), v_persona,
        case when coalesce(r.monto_descuento, 0) > 0 and r.monto_descuento < r.monto then round(r.monto_descuento) else 0 end,
        case when coalesce(r.monto_descuento, 0) > 0 and r.monto_descuento < r.monto then left(coalesce(nullif(trim(r.concepto_descuento),''), 'Descuento automático'), 120) end,
        coalesce(r.activo, true), v_admin, coalesce(r.created_at, now()))
      returning id into v_op;
    insert into public.org_migracion_origen(origen_tabla, origen_id, espacio_id, destino_tabla, destino_id, moneda, monto, persona_id)
      values('ingresos_programados', r.id, p_espacio, 'org_ingresos_programados', v_op, 'PYG', r.monto, r.usuario_id);
  end loop;
  for r in select h.*, o.destino_id programado from public.historial_salarios h
      left join public.org_migracion_origen o on o.origen_tabla = 'ingresos_programados' and o.origen_id = h.ingreso_programado_id
      where h.espacio_id = p_espacio order by h.created_at loop
    if r.programado is null then
      insert into public.org_migracion_origen(origen_tabla, origen_id, espacio_id, destino_tabla) values('historial_salarios', r.id, p_espacio, null);
      continue;
    end if;
    insert into public.org_historial_salarios(espacio_id, ingreso_programado_id, monto_anterior, monto_nuevo, moneda, motivo, actor_id, created_at)
      values(p_espacio, r.programado, r.monto_anterior, r.monto_nuevo, coalesce(r.moneda, 'PYG'), coalesce(nullif(trim(r.motivo),''), 'Ajuste Salarial'),
        case when exists (select 1 from public.perfiles where id = r.usuario_id) then r.usuario_id end, coalesce(r.created_at, now()))
      returning id into v_op;
    insert into public.org_migracion_origen(origen_tabla, origen_id, espacio_id, destino_tabla, destino_id) values('historial_salarios', r.id, p_espacio, 'org_historial_salarios', v_op);
  end loop;

  -- 7. Gastos: compras con tarjeta, o pagos desde la caja de quien pagó (con previsión, pago de deuda o del gasto fijo del mes).
  for r in select g.*, (g.fecha at time zone 'America/Asuncion')::date f, coalesce(g.pagador_id, g.usuario_id) quien from public.gastos g
      where g.espacio_id = p_espacio order by g.fecha, g.id loop
    v_persona := case when exists (select 1 from public.perfiles where id = r.quien) then r.quien else v_admin end;
    select * into k from migracion_compras where gasto_id = r.id;
    if found then
      insert into public.org_deuda_compras(espacio_id, deuda_id, cuota_id, concepto, monto, fecha, persona_id)
        values(p_espacio, (select destino_id from public.org_migracion_origen where origen_tabla = 'deudas_maestras' and origen_id = k.deuda_fam),
          (select destino_id from public.org_migracion_origen where origen_tabla = 'cuotas_detalle' and origen_id = k.cuota_fam), k.concepto, r.monto, r.f, v_persona)
        returning id into v_op;
      insert into public.org_migracion_origen(origen_tabla, origen_id, espacio_id, destino_tabla, destino_id, moneda, monto, tasa, fecha, persona_id)
        values('gastos', r.id, p_espacio, 'org_deuda_compras', v_op, r.moneda, r.monto, coalesce(r.tasa_cambio, 1), r.f, r.quien);
      continue;
    end if;
    v_concepto := r.concepto; v_nombre := null;
    if v_concepto ~ '^\[B: [^]]+\] ' then
      v_nombre := substring(v_concepto from '^\[B: ([^]]+)\] ');
      v_concepto := regexp_replace(v_concepto, '^\[B: [^]]+\] ', '');
    end if;
    v_caja := coalesce((v_cajas ->> coalesce(r.quien::text, ''))::uuid, v_principal);
    if round(r.monto * coalesce(r.tasa_cambio, 1)) <= 0 then
      insert into public.org_migracion_origen(origen_tabla, origen_id, espacio_id, destino_tabla, moneda, monto, tasa, fecha, persona_id)
        values('gastos', r.id, p_espacio, null, r.moneda, r.monto, coalesce(r.tasa_cambio, 1), r.f, r.quien);
      v_omitidos := v_omitidos || jsonb_build_object('tabla', 'gastos', 'id', r.id, 'motivo', 'Gasto sin monto');
      continue;
    end if;
    v_op := public.migracion_asentar_org(p_espacio, 'migracion:gastos:' || r.id, 'pago', r.f, v_concepto, public.migracion_medio_org(r.medio_pago),
      v_persona, v_caja, -round(r.monto * coalesce(r.tasa_cambio, 1)));
    insert into public.org_migracion_origen(origen_tabla, origen_id, espacio_id, destino_tabla, destino_id, moneda, monto, tasa, fecha, persona_id)
      values('gastos', r.id, p_espacio, 'org_operaciones', v_op, r.moneda, r.monto, coalesce(r.tasa_cambio, 1), r.f, r.quien);
    if v_nombre is not null then
      insert into public.org_prevision_gastos(operacion_id, espacio_id, prevision_id)
        select v_op, p_espacio, p.id from public.org_previsiones p where p.espacio_id = p_espacio and lower(p.nombre) = lower(trim(v_nombre)) limit 1;
    end if;
    -- "Pago Deuda: T": se vincula a la cuota abonada que estaba por vencer al pagar (si no, la más antigua con abono libre).
    if v_concepto ~ '^Pago Deuda: ' then
      select o.destino_id, d.moneda into v_deuda, v_tipo from public.deudas_maestras d join public.org_migracion_origen o on o.origen_tabla = 'deudas_maestras' and o.origen_id = d.id
        where d.espacio_id = p_espacio and d.titulo = substr(v_concepto, 13) and o.destino_id is not null order by d.created_at limit 1;
      if v_deuda is not null and coalesce(v_tipo, 'PYG') = r.moneda then
        v_restante := r.monto;
        for c in select oc.id, oc.abonado - coalesce((select sum(pg.monto) from public.org_deuda_pagos pg where pg.cuota_id = oc.id), 0) libre
            from public.org_deuda_cuotas oc where oc.deuda_id = v_deuda order by (oc.fecha_vencimiento < r.f), oc.numero loop
          exit when v_restante <= 0;
          continue when c.libre <= 0;
          v_link := least(c.libre, v_restante);
          insert into public.org_deuda_pagos(espacio_id, deuda_id, cuota_id, operacion_id, monto)
            select p_espacio, v_deuda, c.id, v_op, v_link where not exists (select 1 from public.org_deuda_pagos where operacion_id = v_op);
          v_restante := v_restante - v_link;
          exit;
        end loop;
      end if;
      v_deuda := null;
    end if;
    -- "[FIJO] X" de este mes: el gasto fijo X queda pagado en el período (no vuelve a pedir el pago).
    if v_concepto like '[FIJO] %' and r.f >= v_periodo then
      update public.org_deudas set debito_movimiento_id = v_op, fecha_vencimiento = public.proximo_dia_mes_org((v_periodo + interval '1 month')::date, extract(day from fecha_vencimiento)::integer)
        where id = (select id from public.org_deudas where espacio_id = p_espacio and tipo = 'fijo' and activa and debito_movimiento_id is null
          and lower(titulo) = lower(substr(v_concepto, 8)) order by created_at limit 1);
    end if;
  end loop;

  -- 8. Ingresos: cobros en la caja del integrante; un "[FIJO] sueldo" de este mes deja el sueldo acreditado.
  for r in select i.*, coalesce(i.fecha_efectiva, make_date(i.anio, i.mes, 1), (i.fecha at time zone 'America/Asuncion')::date) f from public.ingresos_mensuales i
      where i.espacio_id = p_espacio order by f, i.id loop
    if round(r.monto * coalesce(r.tasa_cambio, 1)) <= 0 then
      insert into public.org_migracion_origen(origen_tabla, origen_id, espacio_id, destino_tabla, moneda, monto, tasa, fecha, persona_id)
        values('ingresos_mensuales', r.id, p_espacio, null, r.moneda, r.monto, coalesce(r.tasa_cambio, 1), r.f, r.usuario_id);
      v_omitidos := v_omitidos || jsonb_build_object('tabla', 'ingresos_mensuales', 'id', r.id, 'motivo', 'Ingreso sin monto');
      continue;
    end if;
    v_caja := coalesce((v_cajas ->> coalesce(r.usuario_id::text, ''))::uuid, v_principal);
    v_op := public.migracion_asentar_org(p_espacio, 'migracion:ingresos:' || r.id, 'cobro', r.f, r.concepto, 'transferencia',
      case when exists (select 1 from public.perfiles where id = r.usuario_id) then r.usuario_id else v_admin end, v_caja, round(r.monto * coalesce(r.tasa_cambio, 1)));
    insert into public.org_migracion_origen(origen_tabla, origen_id, espacio_id, destino_tabla, destino_id, moneda, monto, tasa, fecha, persona_id)
      values('ingresos_mensuales', r.id, p_espacio, 'org_operaciones', v_op, r.moneda, r.monto, coalesce(r.tasa_cambio, 1), r.f, r.usuario_id);
    if r.concepto like '[FIJO] %' and r.f >= v_periodo then
      insert into public.org_ingreso_acreditaciones(espacio_id, ingreso_programado_id, periodo, operacion_id)
        select p_espacio, p.id, v_periodo, v_op from public.org_ingresos_programados p
        where p.espacio_id = p_espacio and lower(p.descripcion) = lower(substr(r.concepto, 8)) and p.beneficiario_usuario_id is not distinct from r.usuario_id
          and not exists (select 1 from public.org_ingreso_acreditaciones a where a.ingreso_programado_id = p.id and a.periodo = v_periodo)
        order by p.created_at limit 1;
    end if;
  end loop;

  -- 9. Saldo de apertura: cada caja queda en Gs. 0 (la app familiar nunca controló saldos de caja).
  for r in select oc.id, oc.nombre, public.saldo_cuenta_org(p_espacio, oc.id) saldo from public.org_cuentas oc where oc.espacio_id = p_espacio loop
    continue when r.saldo = 0;
    perform public.migracion_asentar_org(p_espacio, 'migracion:apertura:' || r.id, 'ajuste', current_date, 'Saldo de apertura', null, v_admin, r.id, -r.saldo,
      'Migración del hogar: la app familiar no controlaba saldos de caja. Confirmá el saldo real con un ingreso "Saldo inicial".');
  end loop;

  -- 10. Aviso al admin para cargar los saldos reales.
  insert into public.org_avisos(espacio_id, usuario_id, tipo, titulo, mensaje, clave)
    values(p_espacio, v_admin, 'alerta', 'Confirmá el saldo real de tus cajas',
      'Tu hogar ahora es una organización. Cargá lo que realmente tenés en cada caja con un ingreso "Saldo inicial".', 'migracion:saldos')
    on conflict (espacio_id, clave) do nothing;

  -- 11. Verificación: con cualquier diferencia, se aborta todo el hogar.
  v_verif := public.verificar_migracion_hogar_org(p_espacio);
  if not (v_verif->>'ok')::boolean then
    raise exception 'La verificación de la migración encontró diferencias: %', v_verif->'diferencias' using errcode = 'P0001';
  end if;
  select jsonb_build_object(
    'integrantes', (select count(*) from public.espacio_miembros where espacio_id = p_espacio and activo),
    'cajas', (select count(*) from public.org_cuentas where espacio_id = p_espacio),
    'pagos', (select count(*) from public.org_migracion_origen where espacio_id = p_espacio and origen_tabla = 'gastos' and destino_tabla = 'org_operaciones'),
    'compras_tarjeta', (select count(*) from public.org_migracion_origen where espacio_id = p_espacio and destino_tabla = 'org_deuda_compras'),
    'cobros', (select count(*) from public.org_migracion_origen where espacio_id = p_espacio and origen_tabla = 'ingresos_mensuales' and destino_tabla = 'org_operaciones'),
    'deudas', (select count(*) from public.org_migracion_origen where espacio_id = p_espacio and destino_tabla = 'org_deudas' and origen_tabla = 'deudas_maestras'),
    'gastos_fijos', (select count(*) from public.org_migracion_origen where espacio_id = p_espacio and origen_tabla = 'gastos_programados' and destino_tabla = 'org_deudas'),
    'previsiones', (select count(*) from public.org_migracion_origen where espacio_id = p_espacio and destino_tabla = 'org_previsiones'),
    'sueldos', (select count(*) from public.org_migracion_origen where espacio_id = p_espacio and destino_tabla = 'org_ingresos_programados'),
    'omitidos', v_omitidos) into v_res;
  insert into public.org_migraciones(espacio_id, admin_id, resumen, verificacion) values(p_espacio, v_admin, v_res, v_verif);
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios) values(p_espacio, v_admin, 'espacios', p_espacio, 'migrar_hogar', v_res);
  return jsonb_build_object('estado', 'migrado') || v_res;
end $$;

-- El saldo de apertura (tipo ajuste) se ajusta o anula desde Movimientos con el permiso de cuentas.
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
  if v_o.tipo not in ('pago','cobro','transferencia','ajuste') then raise exception 'Este registro no se ajusta desde Movimientos' using errcode = '22023'; end if;
  if not public.tiene_permiso(p_espacio_id_esperado,
      case v_o.tipo when 'pago' then 'gastos' when 'cobro' then 'ingresos' else 'cuentas' end, 'anular') then -- ajuste (saldo de apertura): cuentas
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

-- Gastos fijos de monto variable (6 de 43 en producción): monto 0, sin débito automático; se pagan con el monto real.
alter table public.org_deudas drop constraint org_deudas_monto_check,
  add constraint org_deudas_monto_check check (monto > 0 or (tipo = 'fijo' and monto = 0 and not debito_automatico));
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
  -- Monto 0 = gasto fijo de monto variable (como en la parte familiar): se paga con el monto real de cada factura.
  if coalesce(p_monto, 0) = 0 then
    if coalesce(p_debito_automatico, false) then raise exception 'Un gasto fijo de monto variable no puede tener débito automático' using errcode = '22023'; end if;
  else
    perform public.validar_importe_tasa_org(p_moneda, p_monto, case when p_moneda = 'PYG' then 1 else 2 end, 'deuda');
  end if;
  if coalesce(p_debito_automatico,false) and not exists (
    select 1 from public.org_cuentas where espacio_id = p_espacio_id_esperado and id = p_caja_debito_id and activa
  ) then raise exception '¿De qué caja se debita? Elegí una caja activa' using errcode = '22023'; end if;
  if p_id is null then
    insert into public.org_deudas(espacio_id, titulo, monto, moneda, fecha_vencimiento, frecuencia, debito_automatico, caja_debito_id, creado_por)
      values(p_espacio_id_esperado, trim(p_titulo), coalesce(p_monto, 0), p_moneda, p_fecha_vencimiento, p_frecuencia,
        coalesce(p_debito_automatico,false), case when p_debito_automatico then p_caja_debito_id end, auth.uid())
      returning id into v_id;
  else
    update public.org_deudas set titulo = trim(p_titulo), monto = coalesce(p_monto, 0), moneda = p_moneda, fecha_vencimiento = p_fecha_vencimiento,
        frecuencia = p_frecuencia, debito_automatico = coalesce(p_debito_automatico,false),
        caja_debito_id = case when p_debito_automatico then p_caja_debito_id end
      where espacio_id = p_espacio_id_esperado and id = p_id and activa and tipo = 'fijo' returning id into v_id;
    if v_id is null then raise exception 'Deuda inexistente' using errcode = '22023'; end if;
  end if;
  return v_id;
end $$;

create or replace function public.generar_avisos_org(p_espacio_id_esperado uuid)
returns integer language plpgsql security definer set search_path = '' as $$
declare v_total integer := 0; v_n integer; v_mes date := date_trunc('month', current_date)::date;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'finanzas','ver') then return 0; end if;

  -- Cuotas de préstamos y ciclos de tarjeta con saldo que vencen hoy o en los próximos 2 días.
  insert into public.org_avisos(espacio_id, tipo, titulo, mensaje, clave)
    select p_espacio_id_esperado, 'alerta', 'Vencimiento',
      left(case when d.tipo = 'tarjeta' then 'Pago de "' || d.titulo || '"' else 'Cuota ' || c.numero || ' de "' || d.titulo || '"' end
        || case c.fecha_vencimiento - current_date when 0 then ' vence hoy' when 1 then ' vence mañana' else ' vence en 2 días' end
        || ' · ' || public.formato_monto_org(c.saldo_inicial + c.compras - c.abonado, d.moneda), 300),
      'venc:' || c.id || ':' || c.fecha_vencimiento
    from public.org_deuda_cuotas c join public.org_deudas d on d.id = c.deuda_id
    where c.espacio_id = p_espacio_id_esperado and d.activa and c.estado = 'pendiente'
      and c.saldo_inicial + c.compras - c.abonado > 0 and c.fecha_vencimiento between current_date and current_date + 2
    on conflict (espacio_id, clave) do nothing;
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  -- Cuotas de préstamos ya vencidas sin pagar (mora): un aviso por cuota.
  insert into public.org_avisos(espacio_id, tipo, titulo, mensaje, clave)
    select p_espacio_id_esperado, 'alerta', 'Cuota atrasada',
      left('Cuota ' || c.numero || ' de "' || d.titulo || '" venció el ' || to_char(c.fecha_vencimiento, 'DD/MM')
        || ' · ' || public.formato_monto_org(c.saldo_inicial - c.abonado, d.moneda), 300),
      'mora:' || c.id
    from public.org_deuda_cuotas c join public.org_deudas d on d.id = c.deuda_id
    where c.espacio_id = p_espacio_id_esperado and d.activa and d.tipo in ('prestamo_fijo','prestamo_flexible')
      and c.estado = 'pendiente' and c.fecha_vencimiento < current_date
    on conflict (espacio_id, clave) do nothing;
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  -- Gastos fijos con pago manual que vencen hoy o en los próximos 2 días (pagar mueve el vencimiento al mes siguiente).
  insert into public.org_avisos(espacio_id, tipo, titulo, mensaje, clave)
    select p_espacio_id_esperado, 'info', 'Gasto fijo por pagar',
      left('"' || d.titulo || '"' || case d.fecha_vencimiento - current_date when 0 then ' vence hoy' when 1 then ' vence mañana' else ' vence en 2 días' end
        || ' · ' || case when d.monto = 0 then 'monto variable' else public.formato_monto_org(d.monto, d.moneda) end, 300),
      'fijo:' || d.id || ':' || d.fecha_vencimiento
    from public.org_deudas d
    where d.espacio_id = p_espacio_id_esperado and d.activa and d.tipo = 'fijo' and not d.debito_automatico
      and d.fecha_vencimiento between current_date and current_date + 2
    on conflict (espacio_id, clave) do nothing;
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  -- Previsiones que superaron su límite este mes (gastos vinculados no anulados).
  insert into public.org_avisos(espacio_id, tipo, titulo, mensaje, clave)
    select p_espacio_id_esperado, 'alerta', 'Previsión excedida',
      left('"' || p.nombre || '" superó su límite de ' || public.formato_monto_org(p.monto, 'PYG') || ' este mes', 300),
      'prev:' || p.id || ':' || to_char(v_mes, 'YYYY-MM')
    from public.org_previsiones p
    where p.espacio_id = p_espacio_id_esperado and p.activa and p.monto < (
      select coalesce(sum(-a.importe_base_firmado), 0) from public.org_prevision_gastos g
        join public.org_operaciones o on o.id = g.operacion_id
        join public.org_apuntes a on a.operacion_id = o.id
      where g.prevision_id = p.id and o.fecha_efectiva >= v_mes
        and not exists (select 1 from public.org_operaciones r where r.reversa_de = o.id))
    on conflict (espacio_id, clave) do nothing;
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  -- Sueldos e ingresos programados acreditados este mes: aviso para su beneficiario (o para todos).
  insert into public.org_avisos(espacio_id, usuario_id, tipo, titulo, mensaje, clave)
    select p_espacio_id_esperado, i.beneficiario_usuario_id, 'exito', 'Ingreso acreditado',
      left('"' || i.descripcion || '" se acreditó · ' || public.formato_monto_org(i.monto, i.moneda), 300),
      'acred:' || i.id || ':' || to_char(a.periodo, 'YYYY-MM')
    from public.org_ingreso_acreditaciones a join public.org_ingresos_programados i on i.id = a.ingreso_programado_id
    where a.espacio_id = p_espacio_id_esperado and a.periodo = v_mes
      and not exists (select 1 from public.org_operaciones r where r.reversa_de = a.operacion_id)
    on conflict (espacio_id, clave) do nothing;
  get diagnostics v_n = row_count; v_total := v_total + v_n;
  return v_total;
end $$;

revoke all on function public.migracion_clave_org(text), public.migracion_asentar_org(uuid,text,text,date,text,text,uuid,uuid,numeric,text), public.migracion_medio_org(text), public.verificar_migracion_hogar_org(uuid), public.migrar_hogar_org(uuid) from public, anon, authenticated;
grant execute on function public.migracion_clave_org(text), public.migracion_asentar_org(uuid,text,text,date,text,text,uuid,uuid,numeric,text), public.migracion_medio_org(text), public.verificar_migracion_hogar_org(uuid), public.migrar_hogar_org(uuid) to service_role;
commit;

-- Planes de cobro: cuotas definidas y mensualidades cancelables.

-- Planes de cobro: cuotas definidas y mensualidades cancelables.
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

-- 20261211120000_adjuntos_generales_organizacion.sql
-- Adjuntos privados para gastos, cobros, reposiciones y gastos de eventos.
alter table public.org_operaciones add column if not exists comprobante_url text
  check (comprobante_url is null or length(comprobante_url) <= 2048);

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('org-adjuntos','org-adjuntos',false,10485760,array['application/pdf','image/jpeg','image/png'])
on conflict (id) do nothing;

create or replace function public.org_adjunto_path_valido(p_path text)
returns boolean language sql immutable set search_path = '' as $$
  select p_path ~ ('^[0-9a-f-]{36}/(operaciones/[0-9a-f-]{36}|eventos/[0-9a-f-]{36}/[0-9a-f-]{36})/[0-9a-f-]{36}\.(pdf|jpg|png)$');
$$;

create or replace function public.puede_subir_adjunto_org(p_path text)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare v_espacio uuid; v_usuario uuid;
begin
  if not public.org_adjunto_path_valido(p_path) or auth.uid() is null then return false; end if;
  v_espacio := split_part(p_path,'/',1)::uuid;
  v_usuario := case when split_part(p_path,'/',2)='operaciones' then split_part(p_path,'/',3)::uuid else split_part(p_path,'/',4)::uuid end;
  return v_usuario=auth.uid() and public.mi_espacio_id()=v_espacio
    and (public.tiene_permiso(v_espacio,'gastos','crear') or public.tiene_permiso(v_espacio,'gastos','pagar') or public.tiene_permiso(v_espacio,'ingresos','cobrar') or public.tiene_permiso(v_espacio,'cuentas','pagar'));
exception when others then return false;
end $$;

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

drop policy if exists org_adjuntos_subir on storage.objects;
create policy org_adjuntos_subir on storage.objects for insert to authenticated
with check (bucket_id='org-adjuntos' and public.puede_subir_adjunto_org(name));
drop policy if exists org_adjuntos_leer on storage.objects;
create policy org_adjuntos_leer on storage.objects for select to authenticated
using (bucket_id='org-adjuntos' and public.puede_leer_adjunto_org(name));
drop policy if exists org_adjuntos_borrar on storage.objects;
create policy org_adjuntos_borrar on storage.objects for delete to authenticated
using (bucket_id='org-adjuntos' and public.puede_borrar_adjunto_org(name));
drop policy if exists org_adjuntos_insert_guard on storage.objects;
create policy org_adjuntos_insert_guard on storage.objects as restrictive for insert to authenticated
with check (bucket_id<>'org-adjuntos' or public.puede_subir_adjunto_org(name));
drop policy if exists org_adjuntos_read_guard on storage.objects;
create policy org_adjuntos_read_guard on storage.objects as restrictive for select to authenticated
using (bucket_id<>'org-adjuntos' or public.puede_leer_adjunto_org(name));
drop policy if exists org_adjuntos_update_guard on storage.objects;
create policy org_adjuntos_update_guard on storage.objects as restrictive for update to authenticated
using (bucket_id<>'org-adjuntos') with check (bucket_id<>'org-adjuntos');
drop policy if exists org_adjuntos_delete_guard on storage.objects;
create policy org_adjuntos_delete_guard on storage.objects as restrictive for delete to authenticated
using (bucket_id<>'org-adjuntos' or public.puede_borrar_adjunto_org(name));
drop policy if exists org_adjuntos_anon_guard on storage.objects;
create policy org_adjuntos_anon_guard on storage.objects as restrictive for all to anon
using (bucket_id<>'org-adjuntos') with check (bucket_id<>'org-adjuntos');

revoke all on function public.org_adjunto_path_valido(text), public.puede_subir_adjunto_org(text), public.puede_leer_adjunto_org(text), public.puede_borrar_adjunto_org(text) from public, anon, authenticated;
grant execute on function public.org_adjunto_path_valido(text), public.puede_subir_adjunto_org(text), public.puede_leer_adjunto_org(text), public.puede_borrar_adjunto_org(text) to service_role;
grant execute on function public.puede_subir_adjunto_org(text), public.puede_leer_adjunto_org(text), public.puede_borrar_adjunto_org(text) to authenticated;

create or replace function public.asentar_operacion_org(
  p_espacio uuid, p_tipo text, p_clave uuid, p_hash text, p_fecha date, p_concepto text,
  p_medio text default null, p_comprobante text default null, p_persona uuid default null,
  p_motivo text default null, p_reemplaza_a uuid default null, p_pedir_reposicion boolean default false
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_ruta text; v_nro text:=p_comprobante;
begin
  if left(coalesce(p_comprobante,''),9)='@archivo:' then
    v_ruta:=split_part(substr(p_comprobante,10),'|',1);
    v_nro:=nullif(left(split_part(substr(p_comprobante,10),'|',2),60),'');
    if not public.puede_subir_adjunto_org(v_ruta) or not exists(select 1 from storage.objects where bucket_id='org-adjuntos' and name=v_ruta) then
      raise exception 'El documento adjunto no existe o no tenés permiso para usarlo' using errcode='42501';
    end if;
  end if;
  insert into public.org_operaciones(espacio_id,tipo,fecha_efectiva,registrado_por,idempotencia,solicitud_hash,
      motivo,concepto,medio_codigo,comprobante_nro,comprobante_url,persona_id,reemplaza_a,pedir_reposicion)
    values(p_espacio,p_tipo,coalesce(p_fecha,current_date),auth.uid(),p_clave,p_hash,
      nullif(trim(p_motivo),''),nullif(trim(p_concepto),''),p_medio,nullif(trim(v_nro),''),v_ruta,
      coalesce(p_persona,auth.uid()),p_reemplaza_a,coalesce(p_pedir_reposicion,false)) returning id into v_id;
  return v_id;
end $$;

-- 20261212120000_bloquear_archivo_deudas_pendientes.sql
-- Una deuda (préstamo o tarjeta) con cuotas pendientes no se puede archivar.
-- Antes solo se bloqueaban las tarjetas con saldo; los préstamos se podían archivar con cuotas sin pagar.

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
  if v_d.tipo in ('prestamo_fijo','prestamo_flexible') and exists (select 1 from public.org_deuda_cuotas where deuda_id = v_d.id and estado <> 'pagada' and saldo_inicial + compras - abonado > 0) then
    raise exception 'Pagá las cuotas pendientes antes de eliminar el préstamo' using errcode = '22023';
  end if;
  update public.org_deudas set activa = false where id = v_d.id;
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'deudas', p_id, 'archivar', jsonb_build_object('titulo', v_d.titulo));
end $$;


-- 20261213120000_superadmin_cupo_org.sql
-- Superadmin cambia el cupo de integrantes de un espacio (hogar u organización).
-- Antes el panel escribía directo en public.espacios; la política "No editar org directamente"
-- descartaba la escritura en organizaciones sin error y la pantalla mostraba un éxito falso.

create function public.superadmin_cambiar_limite_org(p_espacio uuid, p_limite integer)
returns integer language plpgsql security definer set search_path = '' as $$
declare v_anterior integer; v_activos integer;
begin
  if not public.es_superadmin() then raise exception 'Solo superadmin' using errcode = '42501'; end if;
  if p_limite is null or p_limite not between 1 and 10 then
    raise exception 'El cupo debe estar entre 1 y 10 integrantes' using errcode = '22023';
  end if;
  -- Bloquea el espacio: aceptar invitaciones también lo bloquea, así el conteo no queda desfasado.
  select limite_usuarios into v_anterior from public.espacios where id = p_espacio for update;
  if not found then raise exception 'Espacio inexistente' using errcode = '22023'; end if;
  select count(*)::integer into v_activos from public.espacio_miembros where espacio_id = p_espacio and activo;
  if p_limite < v_activos then
    raise exception 'No se puede bajar el cupo a % porque hay % integrantes activos', p_limite, v_activos using errcode = '22023';
  end if;
  if v_anterior is distinct from p_limite then
    update public.espacios set limite_usuarios = p_limite where id = p_espacio;
    insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
      values(p_espacio, auth.uid(), 'espacios', p_espacio, 'superadmin_cupo',
        jsonb_build_object('anterior', v_anterior, 'nuevo', p_limite, 'activos', v_activos));
  end if;
  return p_limite;
end $$;

revoke all on function public.superadmin_cambiar_limite_org(uuid,integer) from public, anon, authenticated;
grant execute on function public.superadmin_cambiar_limite_org(uuid,integer) to authenticated, service_role;


-- 20261214120000_validar_adjunto_gasto_evento.sql
-- Gastos de evento: el comprobante debe ser un archivo propio subido al evento en org-adjuntos.
-- Antes se guardaba cualquier texto: el archivo de otro integrante, una ruta inexistente o una URL
-- externa que el visor abría dentro de la app. Las restricciones impiden rutas fuera del formato privado.

create or replace function public.registrar_gasto_evento_org(
  p_espacio_id_esperado uuid, p_evento_id uuid, p_concepto text, p_monto numeric, p_moneda text default 'PYG',
  p_tasa numeric default 1, p_caja_id uuid default null, p_medio_codigo text default 'transferencia',
  p_comprobante_nro text default null, p_comprobante_url text default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_ruta text; v_tasa numeric := case when p_moneda = 'PYG' then 1 else p_tasa end;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos','crear') then raise exception 'No tenés permiso para cargar gastos' using errcode = '42501'; end if;
  if not exists (select 1 from public.org_eventos where espacio_id = p_espacio_id_esperado and id = p_evento_id and eliminado_at is null) then
    raise exception 'Evento inexistente' using errcode = '22023';
  end if;
  perform public.validar_importe_tasa_org(p_moneda, p_monto, v_tasa, 'manual_confirmada');
  perform public.validar_medio_org(p_medio_codigo);
  if nullif(trim(p_comprobante_url),'') is not null then
    v_ruta := trim(p_comprobante_url);
    -- Solo un archivo propio, subido al evento en org-adjuntos y sin usar en otro registro.
    if not public.org_adjunto_path_valido(v_ruta)
       or split_part(v_ruta,'/',1) <> p_espacio_id_esperado::text or split_part(v_ruta,'/',2) <> 'eventos'
       or split_part(v_ruta,'/',3) <> p_evento_id::text or split_part(v_ruta,'/',4) <> auth.uid()::text
       or not public.puede_subir_adjunto_org(v_ruta)
       or not exists (select 1 from storage.objects where bucket_id = 'org-adjuntos' and name = v_ruta) then
      raise exception 'El documento adjunto no existe o no tenés permiso para usarlo' using errcode = '42501';
    end if;
    if exists (select 1 from public.org_evento_gastos where comprobante_url = v_ruta)
       or exists (select 1 from public.org_operaciones where comprobante_url = v_ruta) then
      raise exception 'Ese documento ya está adjunto a otro registro' using errcode = '23505';
    end if;
  end if;
  if p_caja_id is not null and not exists (select 1 from public.org_cuentas where espacio_id = p_espacio_id_esperado and id = p_caja_id) then
    raise exception 'La caja no pertenece a la organización activa' using errcode = '23514';
  end if;
  -- El monto queda en PYG (base), la moneda y tasa originales quedan como referencia.
  insert into public.org_evento_gastos(espacio_id, evento_id, concepto, monto, moneda, tasa, pagador_id, caja_id, medio_codigo, comprobante_nro, comprobante_url)
    values(p_espacio_id_esperado, p_evento_id, trim(p_concepto), round(p_monto * v_tasa, 0), p_moneda, v_tasa, auth.uid(), p_caja_id,
      p_medio_codigo, nullif(trim(p_comprobante_nro),''), v_ruta)
    returning id into v_id;
  return v_id;
end $$;

-- Defensa adicional: solo rutas privadas del bucket (al 1/12/2026 no había filas fuera del formato).
alter table public.org_evento_gastos add constraint org_evento_gastos_comprobante_ruta_check
  check (comprobante_url is null or public.org_adjunto_path_valido(comprobante_url));
alter table public.org_operaciones add constraint org_operaciones_comprobante_ruta_check
  check (comprobante_url is null or public.org_adjunto_path_valido(comprobante_url));

-- Un mismo archivo no puede respaldar dos gastos del evento, ni siquiera con dos envíos simultáneos.
create unique index org_evento_gastos_comprobante_url_key on public.org_evento_gastos(comprobante_url) where comprobante_url is not null;


-- 20261215120000_anular_gasto_evento.sql
-- Eliminar un gasto de evento todavía sin impacto en caja ya no lo borra: queda anulado con auditoría.
-- Antes cualquier integrante con permiso de edición podía borrar del todo el gasto de otro, sin rastro,
-- y el comprobante adjunto quedaba huérfano en Storage.

create or replace function public.editar_gasto_evento_org(p_espacio_id_esperado uuid, p_gasto_id uuid, p_concepto text, p_monto numeric, p_eliminar boolean default false)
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
    -- No se borra: queda anulado y visible en el evento, con quién lo eliminó y el monto que tenía.
    update public.org_evento_gastos set estado = 'anulado',
        auditoria = auditoria || jsonb_build_array(jsonb_build_object('accion','Eliminado','actor',auth.uid(),'fecha',now(),'monto',v_g.monto))
      where id = v_g.id;
  else
    perform public.validar_importe_tasa_org('PYG', p_monto, 1, 'manual_confirmada');
    update public.org_evento_gastos set concepto = trim(p_concepto), monto = p_monto, estado = 'pendiente_ok', aprobado_por = null, aprobado_at = null,
        auditoria = auditoria || jsonb_build_array(jsonb_build_object('accion','Editado','actor',auth.uid(),'fecha',now(),'montoAnterior',v_g.monto,'montoNuevo',p_monto))
      where id = v_g.id;
  end if;
end $$;


-- 20261216120000_avisos_correo.sql
-- Avisos por correo: 24 horas antes de cada vencimiento y cuando ya venció (deudas, tarjetas, gastos fijos,
-- cuentas por cobrar) e ingresos (el día anterior y al acreditarse). Cada integrante recibe solo los avisos de
-- sus organizaciones, apenas se generan: una tarea de pg_cron llama cada 5 minutos a la función avisos-correo.
-- Las fechas usan el día de Paraguay (UTC−3), no el de UTC.

create extension if not exists pg_cron;
create extension if not exists pg_net with schema extensions;

-- Registro de envío por integrante: evita repetir y permite reintentar los fallidos.
create table public.org_aviso_correos (
  aviso_id uuid not null,
  espacio_id uuid not null,
  usuario_id uuid not null references auth.users(id) on delete cascade,
  enviado_at timestamptz,
  intentos integer not null default 0,
  ultimo_error text check (ultimo_error is null or length(ultimo_error) <= 500),
  created_at timestamptz not null default now(),
  primary key (aviso_id, usuario_id),
  constraint org_aviso_correos_aviso_fkey foreign key (espacio_id, aviso_id) references public.org_avisos(espacio_id, id) on delete cascade
);
alter table public.org_aviso_correos enable row level security;
revoke all on public.org_aviso_correos from public, anon, authenticated;

-- Fecha de hoy en Paraguay.
create function public.hoy_py()
returns date language sql stable set search_path = '' as $$
  select (now() at time zone 'America/Asuncion')::date;
$$;

-- Generación de avisos sin contexto de sesión (la usan la app, con permiso, y la tarea programada).
create function public.generar_avisos_espacio_org(p_espacio uuid)
returns integer language plpgsql security definer set search_path = '' as $$
declare v_total integer := 0; v_n integer; v_hoy date := public.hoy_py(); v_manana date := public.hoy_py() + 1;
  v_mes date := date_trunc('month', public.hoy_py())::date;
begin
  -- Cuotas de préstamos y ciclos de tarjeta con saldo que vencen mañana.
  insert into public.org_avisos(espacio_id, tipo, titulo, mensaje, clave)
    select p_espacio, 'alerta', 'Vence mañana',
      left(case when d.tipo = 'tarjeta' then 'Pago de la tarjeta "' || d.titulo || '"' else 'Cuota ' || c.numero || ' de "' || d.titulo || '"' end
        || ' vence mañana (' || to_char(c.fecha_vencimiento, 'DD/MM') || ') · '
        || public.formato_monto_org(c.saldo_inicial + c.compras - c.abonado, d.moneda), 300),
      'venc1:' || c.id || ':' || c.fecha_vencimiento
    from public.org_deuda_cuotas c join public.org_deudas d on d.id = c.deuda_id
    where c.espacio_id = p_espacio and d.activa and c.estado in ('pendiente','cerrada')
      and c.saldo_inicial + c.compras - c.abonado > 0 and c.fecha_vencimiento = v_manana
    on conflict (espacio_id, clave) do nothing;
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  -- Cuotas de préstamos vencidas sin pagar (un aviso por cuota).
  insert into public.org_avisos(espacio_id, tipo, titulo, mensaje, clave)
    select p_espacio, 'alerta', 'Cuota vencida',
      left('Cuota ' || c.numero || ' de "' || d.titulo || '" venció el ' || to_char(c.fecha_vencimiento, 'DD/MM')
        || ' y sigue sin pagar · ' || public.formato_monto_org(c.saldo_inicial - c.abonado, d.moneda), 300),
      'mora:' || c.id
    from public.org_deuda_cuotas c join public.org_deudas d on d.id = c.deuda_id
    where c.espacio_id = p_espacio and d.activa and d.tipo in ('prestamo_fijo','prestamo_flexible')
      and c.estado = 'pendiente' and c.fecha_vencimiento < v_hoy
    on conflict (espacio_id, clave) do nothing;
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  -- Tarjetas con un pago vencido en los últimos 30 días y saldo sin cubrir.
  insert into public.org_avisos(espacio_id, tipo, titulo, mensaje, clave)
    select p_espacio, 'alerta', 'Tarjeta vencida',
      left('El pago de la tarjeta "' || d.titulo || '" venció el ' || to_char(c.fecha_vencimiento, 'DD/MM') || ' · saldo '
        || public.formato_monto_org(c.saldo_inicial + c.compras - c.abonado, d.moneda), 300),
      'tarjmora:' || c.id
    from public.org_deuda_cuotas c join public.org_deudas d on d.id = c.deuda_id
    where c.espacio_id = p_espacio and d.activa and d.tipo = 'tarjeta' and c.estado in ('pendiente','cerrada')
      and c.saldo_inicial + c.compras - c.abonado > 0 and c.fecha_vencimiento between v_hoy - 30 and v_hoy - 1
    on conflict (espacio_id, clave) do nothing;
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  -- Gastos fijos que vencen mañana (con débito automático se aclara de qué caja sale).
  insert into public.org_avisos(espacio_id, tipo, titulo, mensaje, clave)
    select p_espacio, 'info', 'Gasto fijo mañana',
      left('"' || d.titulo || '" vence mañana (' || to_char(d.fecha_vencimiento, 'DD/MM') || ') · '
        || case when d.monto = 0 then 'monto variable' else public.formato_monto_org(d.monto, d.moneda) end
        || case when d.debito_automatico then ' · se debita de ' || coalesce((select k.nombre from public.org_cuentas k where k.id = d.caja_debito_id), 'la caja asignada') else '' end, 300),
      'fijo1:' || d.id || ':' || d.fecha_vencimiento
    from public.org_deudas d
    where d.espacio_id = p_espacio and d.activa and d.tipo = 'fijo' and d.fecha_vencimiento = v_manana
    on conflict (espacio_id, clave) do nothing;
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  -- Gastos fijos de pago manual vencidos (pagarlos mueve el vencimiento al mes siguiente).
  insert into public.org_avisos(espacio_id, tipo, titulo, mensaje, clave)
    select p_espacio, 'alerta', 'Gasto fijo vencido',
      left('"' || d.titulo || '" venció el ' || to_char(d.fecha_vencimiento, 'DD/MM') || ' y sigue sin pagar · '
        || case when d.monto = 0 then 'monto variable' else public.formato_monto_org(d.monto, d.moneda) end, 300),
      'fijomora:' || d.id || ':' || d.fecha_vencimiento
    from public.org_deudas d
    where d.espacio_id = p_espacio and d.activa and d.tipo = 'fijo' and not d.debito_automatico and d.fecha_vencimiento < v_hoy
    on conflict (espacio_id, clave) do nothing;
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  -- Cuentas por cobrar que vencen mañana.
  insert into public.org_avisos(espacio_id, tipo, titulo, mensaje, clave)
    select p_espacio, 'info', 'Cobro mañana',
      left(c.cliente_nombre || ' · ' || c.concepto || ' vence mañana (' || to_char(c.fecha_vencimiento, 'DD/MM') || ') · '
        || public.formato_monto_org(c.monto, c.moneda), 300),
      'cxc1:' || c.id || ':' || c.fecha_vencimiento
    from public.cuentas_por_cobrar c
    where c.espacio_id = p_espacio and c.estado = 'pendiente' and c.fecha_vencimiento = v_manana
    on conflict (espacio_id, clave) do nothing;
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  -- Cuentas por cobrar vencidas.
  insert into public.org_avisos(espacio_id, tipo, titulo, mensaje, clave)
    select p_espacio, 'alerta', 'Cobro vencido',
      left(c.cliente_nombre || ' no pagó ' || c.concepto || ' (venció el ' || to_char(c.fecha_vencimiento, 'DD/MM') || ') · '
        || public.formato_monto_org(c.monto, c.moneda), 300),
      'cxcmora:' || c.id
    from public.cuentas_por_cobrar c
    where c.espacio_id = p_espacio and c.estado = 'pendiente' and c.fecha_vencimiento < v_hoy
    on conflict (espacio_id, clave) do nothing;
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  -- Ingresos programados que se acreditan mañana (si todavía no se acreditaron ese mes).
  insert into public.org_avisos(espacio_id, usuario_id, tipo, titulo, mensaje, clave)
    select p_espacio, i.beneficiario_usuario_id, 'info', 'Ingreso mañana',
      left('"' || i.descripcion || '" se acredita mañana · ' || public.formato_monto_org(i.monto, i.moneda), 300),
      'ing1:' || i.id || ':' || v_manana
    from public.org_ingresos_programados i
    where i.espacio_id = p_espacio and i.activo
      and public.fecha_cobro_org(extract(year from v_manana)::integer, extract(month from v_manana)::integer,
            i.dia_recurrencia, i.solo_dias_habiles, i.ajuste_dia_habil) = v_manana
      and not exists (select 1 from public.org_ingreso_acreditaciones a
                       where a.ingreso_programado_id = i.id and a.periodo = date_trunc('month', v_manana)::date)
    on conflict (espacio_id, clave) do nothing;
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  -- Previsiones que superaron su límite este mes (gastos vinculados no anulados).
  insert into public.org_avisos(espacio_id, tipo, titulo, mensaje, clave)
    select p_espacio, 'alerta', 'Previsión excedida',
      left('"' || p.nombre || '" superó su límite de ' || public.formato_monto_org(p.monto, 'PYG') || ' este mes', 300),
      'prev:' || p.id || ':' || to_char(v_mes, 'YYYY-MM')
    from public.org_previsiones p
    where p.espacio_id = p_espacio and p.activa and p.monto < (
      select coalesce(sum(-a.importe_base_firmado), 0) from public.org_prevision_gastos g
        join public.org_operaciones o on o.id = g.operacion_id
        join public.org_apuntes a on a.operacion_id = o.id
      where g.prevision_id = p.id and o.fecha_efectiva >= v_mes
        and not exists (select 1 from public.org_operaciones r where r.reversa_de = o.id))
    on conflict (espacio_id, clave) do nothing;
  get diagnostics v_n = row_count; v_total := v_total + v_n;

  -- Ingresos programados acreditados este mes: aviso para su beneficiario (o para todos).
  insert into public.org_avisos(espacio_id, usuario_id, tipo, titulo, mensaje, clave)
    select p_espacio, i.beneficiario_usuario_id, 'exito', 'Ingreso acreditado',
      left('"' || i.descripcion || '" se acreditó · ' || public.formato_monto_org(i.monto, i.moneda), 300),
      'acred:' || i.id || ':' || to_char(a.periodo, 'YYYY-MM')
    from public.org_ingreso_acreditaciones a join public.org_ingresos_programados i on i.id = a.ingreso_programado_id
    where a.espacio_id = p_espacio and a.periodo = v_mes
      and not exists (select 1 from public.org_operaciones r where r.reversa_de = a.operacion_id)
    on conflict (espacio_id, clave) do nothing;
  get diagnostics v_n = row_count; v_total := v_total + v_n;
  return v_total;
end $$;

-- La app sigue llamando a la misma función: valida sesión y permiso y delega.
create or replace function public.generar_avisos_org(p_espacio_id_esperado uuid)
returns integer language plpgsql security definer set search_path = '' as $$
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'finanzas','ver') then return 0; end if;
  return public.generar_avisos_espacio_org(p_espacio_id_esperado);
end $$;

-- Tarea programada: genera los avisos de todas las organizaciones, aunque nadie haya abierto la app.
create function public.generar_avisos_todas_org()
returns integer language plpgsql security definer set search_path = '' as $$
declare v_total integer := 0; r record;
begin
  for r in select id from public.espacios where tipo = 'organizacion' loop
    v_total := v_total + public.generar_avisos_espacio_org(r.id);
  end loop;
  return v_total;
end $$;

-- Correos pendientes: un renglón por aviso y destinatario. Destinatarios = integrantes activos que ven las
-- finanzas (mismo criterio que la campana de la app); los avisos personales van solo a su usuario.
-- Se omiten los usuarios internos sin casilla y los avisos de más de 3 días o con 5 intentos fallidos.
create function public.avisos_correo_pendientes(p_limite integer default 300)
returns table(aviso_id uuid, espacio_id uuid, espacio_nombre text, usuario_id uuid, email text, nombre text,
  tipo text, titulo text, mensaje text, creado timestamptz)
language sql stable security definer set search_path = '' as $$
  select a.id, a.espacio_id, e.nombre_familia, m.usuario_id, u.email::text, coalesce(nullif(trim(p.nombre), ''), split_part(u.email, '@', 1)),
         a.tipo, a.titulo, a.mensaje, a.created_at
    from public.org_avisos a
    join public.espacios e on e.id = a.espacio_id
    join public.espacio_miembros m on m.espacio_id = a.espacio_id and m.activo
    join auth.users u on u.id = m.usuario_id
    left join public.perfiles p on p.id = m.usuario_id
    left join public.org_aviso_correos c on c.aviso_id = a.id and c.usuario_id = m.usuario_id
   where a.created_at > now() - interval '3 days'
     and (a.usuario_id is null or a.usuario_id = m.usuario_id)
     and exists (select 1 from public.miembro_permisos mp where mp.miembro_id = m.id and mp.espacio_id = a.espacio_id
                  and mp.recurso = 'finanzas' and mp.accion = 'ver' and mp.permitido)
     and u.email is not null and u.email not ilike '%@nandefinanza.com'
     and (c.aviso_id is null or (c.enviado_at is null and c.intentos < 5))
   order by a.espacio_id, m.usuario_id, a.created_at
   limit greatest(1, least(coalesce(p_limite, 300), 1000));
$$;

-- Resultado del envío de un aviso a un integrante.
create function public.registrar_aviso_correo(p_aviso uuid, p_usuario uuid, p_error text default null)
returns void language sql security definer set search_path = '' as $$
  insert into public.org_aviso_correos(aviso_id, espacio_id, usuario_id, enviado_at, intentos, ultimo_error)
    select p_aviso, a.espacio_id, p_usuario, case when p_error is null then now() end, 1, left(p_error, 500)
      from public.org_avisos a where a.id = p_aviso
  on conflict (aviso_id, usuario_id) do update
    set enviado_at = coalesce(public.org_aviso_correos.enviado_at, excluded.enviado_at),
        intentos = public.org_aviso_correos.intentos + 1,
        ultimo_error = excluded.ultimo_error;
$$;

-- Clave compartida entre la tarea programada y la función: vive solo en Vault (nunca en el repositorio).
do $$ begin
  if not exists (select 1 from vault.secrets where name = 'avisos_correo_clave') then
    perform vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'avisos_correo_clave', 'Clave de la tarea de avisos por correo');
  end if;
end $$;

create function public.avisos_correo_clave_valida(p_clave text)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(p_clave, '') <> '' and exists (select 1 from vault.decrypted_secrets where name = 'avisos_correo_clave' and decrypted_secret = p_clave);
$$;

-- Llama a la función de envío. La URL se guarda en Vault por ambiente ('avisos_correo_url'); sin URL no hace nada.
create function public.disparar_avisos_correo()
returns bigint language plpgsql security definer set search_path = '' as $$
declare v_url text; v_clave text;
begin
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'avisos_correo_url';
  select decrypted_secret into v_clave from vault.decrypted_secrets where name = 'avisos_correo_clave';
  if v_url is null or v_clave is null then return null; end if;
  return net.http_post(url := v_url, body := '{}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-avisos-clave', v_clave),
    timeout_milliseconds := 120000);
end $$;

revoke all on function public.hoy_py(), public.generar_avisos_espacio_org(uuid), public.generar_avisos_todas_org(),
  public.avisos_correo_pendientes(integer), public.registrar_aviso_correo(uuid, uuid, text),
  public.avisos_correo_clave_valida(text), public.disparar_avisos_correo() from public, anon, authenticated;
grant execute on function public.generar_avisos_todas_org(), public.avisos_correo_pendientes(integer),
  public.registrar_aviso_correo(uuid, uuid, text), public.avisos_correo_clave_valida(text) to service_role;
grant execute on function public.hoy_py() to authenticated, service_role;

-- Mismos permisos explícitos de la migración, incluso después de un reset local.
grant all on public.org_aviso_correos to service_role;
grant execute on function public.generar_avisos_espacio_org(uuid), public.disparar_avisos_correo() to service_role;

-- Los avisos que ya existían no se mandan por correo: solo los nuevos desde ahora.
insert into public.org_aviso_correos(aviso_id, espacio_id, usuario_id, enviado_at, intentos, ultimo_error)
  select a.id, a.espacio_id, m.usuario_id, now(), 0, 'anterior a los avisos por correo'
    from public.org_avisos a join public.espacio_miembros m on m.espacio_id = a.espacio_id and m.activo
on conflict do nothing;

-- Cada 5 minutos: así el correo sale apenas aparece un aviso nuevo.
select cron.schedule('avisos-correo', '*/5 * * * *', 'select public.disparar_avisos_correo()');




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


-- 20261219120000_deuda_usd_comprobante.sql
-- Deudas fijas en moneda original, comprobante privado y cotización de cada débito confirmado.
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

-- 20261220120000_avisos_movimientos.sql
-- Aviso por correo de cada movimiento de dinero registrado o anulado (pago, cobro, transferencia, aporte,
-- reembolso, retiro, ajuste y anulación). Un trigger diferido crea el aviso al confirmar la transacción, cuando
-- los apuntes ya existen; la cola de 20261216120000_avisos_correo lo envía en los 5 minutos siguientes.
-- Si la operación se deshace (rollback), no queda aviso. org_operaciones.id es único y la clave también:
-- los reintentos idempotentes no duplican avisos.

create function public.avisar_movimiento_org()
returns trigger language plpgsql security definer set search_path = '' as $$
declare v_titulo text; v_monto numeric; v_moneda text; v_quien text; v_detalle text; v_concepto text;
begin
  v_titulo := case new.tipo
    when 'pago' then 'Pago registrado'
    when 'cobro' then 'Cobro registrado'
    when 'transferencia' then 'Transferencia registrada'
    when 'financiacion_socio' then 'Aporte de socio registrado'
    when 'reembolso_socio' then 'Reembolso registrado'
    when 'retiro_socio' then 'Retiro registrado'
    when 'ajuste' then 'Ajuste registrado'
    when 'reversion' then 'Movimiento anulado'
    else 'Movimiento registrado'
  end;
  -- Importe: el mayor apunte (en una transferencia, lo que salió del origen), en la moneda de esa cuenta.
  select abs(a.importe_firmado), k.moneda into v_monto, v_moneda
    from public.org_apuntes a join public.org_cuentas k on k.id = a.cuenta_id
   where a.operacion_id = new.id
   order by abs(a.importe_base_firmado) desc, a.importe_firmado limit 1;
  select coalesce(nullif(trim(p.nombre), ''), 'un integrante') into v_quien from public.perfiles p where p.id = new.registrado_por;
  -- Una anulación repite el concepto del original.
  v_concepto := coalesce(nullif(trim(new.concepto), ''),
    (select nullif(trim(o.concepto), '') from public.org_operaciones o where o.id = new.reversa_de), 'Sin concepto');
  v_detalle := v_concepto
    || case when v_monto is not null then ' · ' || public.formato_monto_org(v_monto, coalesce(v_moneda, 'PYG')) else '' end
    || ' · ' || to_char(new.fecha_efectiva, 'DD/MM') || ' · por ' || coalesce(v_quien, 'un integrante')
    || case when nullif(trim(new.motivo), '') is not null then ' · Motivo: ' || trim(new.motivo) else '' end;
  insert into public.org_avisos(espacio_id, tipo, titulo, mensaje, clave)
    values (new.espacio_id, case when new.tipo = 'reversion' then 'alerta' else 'info' end,
      v_titulo, left(v_detalle, 300), 'movimiento:' || new.id::text)
    on conflict (espacio_id, clave) do nothing;
  return null;
end $$;

revoke all on function public.avisar_movimiento_org() from public, anon, authenticated;
grant execute on function public.avisar_movimiento_org() to service_role;

create constraint trigger tr_avisar_movimiento_org
  after insert on public.org_operaciones deferrable initially deferred
  for each row execute function public.avisar_movimiento_org();


-- 20261221120000_fechas_reales_historicos.sql
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

create index org_operaciones_cursor_idx on public.org_operaciones(espacio_id,created_at desc,id desc);
-- Fecha del dinero y período adeudado son independientes. Auditoría created_at/actor no cambia.
create table public.org_deuda_periodos_pagados (
  operacion_id uuid primary key references public.org_operaciones(id),
  espacio_id uuid not null references public.espacios(id),
  deuda_id uuid not null references public.org_deudas(id),
  vencimiento date not null
);
alter table public.org_deuda_periodos_pagados enable row level security;
create policy org_deuda_periodos_leer on public.org_deuda_periodos_pagados for select to authenticated
  using (espacio_id=public.mi_espacio_id() and public.tiene_permiso(espacio_id,'finanzas','ver'));
revoke all on public.org_deuda_periodos_pagados from public,anon,authenticated;
grant select on public.org_deuda_periodos_pagados to authenticated;
grant all on public.org_deuda_periodos_pagados to service_role;
create trigger tr_inmutable_org_deuda_periodos before update or delete on public.org_deuda_periodos_pagados
  for each row execute function public.proteger_inmutabilidad_libro_org();

create function public.validar_fecha_real_org(p_fecha date)
returns void language plpgsql stable set search_path = '' as $$
begin
  if p_fecha is not null and (not isfinite(p_fecha) or p_fecha > (now() at time zone 'America/Asuncion')::date) then
    raise exception 'La fecha real debe ser un día válido, hasta hoy' using errcode = '22023';
  end if;
end $$;
revoke all on function public.validar_fecha_real_org(date) from public, anon, authenticated;
grant execute on function public.validar_fecha_real_org(date) to service_role;

-- Una solicitud explícita paga el vencimiento pendiente, aunque se carguen varios meses hoy.
-- Los clientes anteriores sin fecha conservan su bloqueo mensual y sus hashes de reintento.
create function public.validar_periodo_historico_org(p_espacio uuid, p_ultimo uuid, p_vencimiento date, p_fecha date)
returns void language plpgsql stable security definer set search_path = '' as $$
begin
  if p_fecha is null then
    perform public.validar_pago_unico_periodo_org(p_espacio,p_ultimo);
  elsif exists(select 1 from public.org_operaciones o join public.org_deuda_periodos_pagados p on p.operacion_id=o.id
      where o.espacio_id=p_espacio and o.id=p_ultimo and p.vencimiento=p_vencimiento
      and not exists(select 1 from public.org_operaciones r where r.espacio_id=p_espacio and r.reversa_de=o.id)) then
    raise exception 'Este período ya está pagado' using errcode='23505';
  end if;
end $$;
revoke all on function public.validar_periodo_historico_org(uuid,uuid,date,date) from public,anon,authenticated;
grant execute on function public.validar_periodo_historico_org(uuid,uuid,date,date) to service_role;

drop function public.cobrar_cuenta_por_cobrar_org(uuid,uuid,uuid,uuid,text,text,numeric);
create or replace function public.cobrar_cuenta_por_cobrar_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_id uuid, p_cuenta_id uuid default null,
  p_medio_codigo text default 'transferencia', p_comprobante_nro text default null, p_tasa_base numeric default null, p_fecha_efectiva date default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_cc public.cuentas_por_cobrar%rowtype; v_caja uuid; v_op uuid; v_importe numeric; v_tasa numeric; v_dia integer; v_mes date; v_proximo date;
  v_hash text := encode(extensions.digest((jsonb_build_array('cobrar_cxc',p_id,p_cuenta_id,p_medio_codigo,nullif(trim(p_comprobante_nro),''),p_tasa_base) || case when p_fecha_efectiva is null then '[]'::jsonb else jsonb_build_array(p_fecha_efectiva) end)::text,'sha256'),'hex');
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform public.validar_fecha_real_org(p_fecha_efectiva);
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
  v_op := public.asentar_operacion_org(p_espacio_id_esperado, 'cobro', p_idempotencia, v_hash, coalesce(p_fecha_efectiva,(now() at time zone 'America/Asuncion')::date),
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
revoke all on function public.cobrar_cuenta_por_cobrar_org(uuid,uuid,uuid,uuid,text,text,numeric,date) from public,anon,authenticated;
grant execute on function public.cobrar_cuenta_por_cobrar_org(uuid,uuid,uuid,uuid,text,text,numeric,date) to authenticated,service_role;

drop function public.cobrar_meses_cuenta_por_cobrar_org(uuid,uuid,uuid,uuid,text,text,numeric,integer);
create or replace function public.cobrar_meses_cuenta_por_cobrar_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_id uuid, p_cuenta_id uuid default null,
  p_medio_codigo text default 'transferencia', p_comprobante_nro text default null,
  p_tasa_base numeric default null, p_cantidad_meses integer default 2, p_fecha_efectiva date default null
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
  perform public.validar_fecha_real_org(p_fecha_efectiva);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  if v_cantidad is null or v_cantidad < 2 or v_cantidad > 12 then
    raise exception 'Elegí entre 2 y 12 mensualidades' using errcode = '22023';
  end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not public.tiene_permiso(p_espacio_id_esperado,'ingresos','cobrar') then
    raise exception 'No tenés permiso para cobrar' using errcode = '42501';
  end if;

  v_hash := encode(extensions.digest((jsonb_build_array('cobrar_cxc_meses',p_id,p_cuenta_id,
    coalesce(nullif(trim(p_medio_codigo),''),'transferencia'),nullif(trim(p_comprobante_nro),''),p_tasa_base,v_cantidad) || case when p_fecha_efectiva is null then '[]'::jsonb else jsonb_build_array(p_fecha_efectiva) end)::text,'sha256'),'hex');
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
  v_operacion := public.asentar_operacion_org(p_espacio_id_esperado,'cobro',p_idempotencia,v_hash,coalesce(p_fecha_efectiva,(now() at time zone 'America/Asuncion')::date),
    left(v_cxc.cliente_nombre || ' · ' || v_cxc.concepto || ' · ' || v_cantidad::text || ' meses',160),
    coalesce(nullif(trim(p_medio_codigo),''),'transferencia'),p_comprobante_nro);
  perform public.asentar_apunte_org(p_espacio_id_esperado,v_operacion,v_caja,v_importe);
  update public.cuentas_por_cobrar set estado = 'cobrado',movimiento_id = v_operacion,updated_at = now()
    where espacio_id = p_espacio_id_esperado and id = any(v_ids);
  return v_operacion;
end $$;
revoke all on function public.cobrar_meses_cuenta_por_cobrar_org(uuid,uuid,uuid,uuid,text,text,numeric,integer,date) from public,anon,authenticated;
grant execute on function public.cobrar_meses_cuenta_por_cobrar_org(uuid,uuid,uuid,uuid,text,text,numeric,integer,date) to authenticated,service_role;

drop function public.pagar_deuda_org(uuid,uuid,uuid,uuid,text,text,numeric,numeric);
create or replace function public.pagar_deuda_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_id uuid, p_cuenta_id uuid default null,
  p_medio_codigo text default null, p_comprobante_nro text default null, p_tasa_base numeric default null,
  p_importe numeric default null, p_fecha_efectiva date default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_d public.org_deudas%rowtype; v_op uuid; v_tasa numeric; v_caja uuid; v_importe numeric; v_medio text;
  v_hash text := encode(extensions.digest((jsonb_build_array('pagar_deuda',p_id,p_cuenta_id,p_medio_codigo,nullif(trim(p_comprobante_nro),''),p_tasa_base,p_importe) || case when p_fecha_efectiva is null then '[]'::jsonb else jsonb_build_array(p_fecha_efectiva) end)::text,'sha256'),'hex');
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform public.validar_fecha_real_org(p_fecha_efectiva);
  if p_idempotencia is null then raise exception 'Falta clave de idempotencia' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio_id_esperado and tipo = 'organizacion' for update;
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos','pagar') then raise exception 'No tenés permiso para pagar' using errcode = '42501'; end if;
  v_op := public.reintento_operacion_org(p_espacio_id_esperado, p_idempotencia, v_hash);
  if v_op is not null then return v_op; end if;
  select * into v_d from public.org_deudas where espacio_id = p_espacio_id_esperado and id = p_id and activa and tipo = 'fijo' for update;
  if not found then raise exception 'Deuda inexistente o archivada' using errcode = '22023'; end if;
  if v_d.debito_automatico then raise exception 'Esta deuda se paga por débito automático' using errcode = '22023'; end if;
  perform public.validar_periodo_historico_org(p_espacio_id_esperado,v_d.debito_movimiento_id,v_d.fecha_vencimiento,p_fecha_efectiva);
  -- Sin medio indicado se usa el habitual del gasto fijo.
  v_medio := coalesce(nullif(trim(p_medio_codigo),''), v_d.medio_codigo);
  perform public.validar_medio_org(v_medio);
  v_caja := coalesce(p_cuenta_id, public.caja_principal_org(p_espacio_id_esperado));
  if v_caja is null then raise exception 'Elegí la caja de pago' using errcode = '22023'; end if;
  v_tasa := case when v_d.moneda = 'PYG' then 1 else p_tasa_base end;
  -- Monto real de la factura del mes (por defecto, el monto estimado).
  v_importe := coalesce(p_importe, v_d.monto);
  perform public.validar_importe_tasa_org(v_d.moneda, v_importe, v_tasa, 'manual_confirmada');
  v_op := public.asentar_operacion_org(p_espacio_id_esperado, 'pago', p_idempotencia, v_hash, coalesce(p_fecha_efectiva,(now() at time zone 'America/Asuncion')::date), v_d.titulo, v_medio, p_comprobante_nro);
  perform public.asentar_apunte_org(p_espacio_id_esperado, v_op, v_caja, -public.importe_en_caja_org(p_espacio_id_esperado, v_caja, v_importe * v_tasa));
  insert into public.org_deuda_periodos_pagados(operacion_id,espacio_id,deuda_id,vencimiento) values(v_op,p_espacio_id_esperado,v_d.id,v_d.fecha_vencimiento);
  update public.org_deudas set debito_movimiento_id = v_op,
      fecha_vencimiento = case when frecuencia = 'mensual' then (fecha_vencimiento + interval '1 month')::date else fecha_vencimiento end,
      activa = frecuencia = 'mensual'
    where id = v_d.id;
  return v_op;
end $$;
revoke all on function public.pagar_deuda_org(uuid,uuid,uuid,uuid,text,text,numeric,numeric,date) from public,anon,authenticated;
grant execute on function public.pagar_deuda_org(uuid,uuid,uuid,uuid,text,text,numeric,numeric,date) to authenticated,service_role;

drop function public.pagar_cuota_deuda_org(uuid,uuid,uuid,numeric,uuid,text,text,numeric);
create or replace function public.pagar_cuota_deuda_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_cuota_id uuid, p_importe numeric, p_cuenta_id uuid default null,
  p_medio_codigo text default 'transferencia', p_comprobante_nro text default null, p_tasa_base numeric default null, p_fecha_efectiva date default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_c public.org_deuda_cuotas%rowtype; v_d public.org_deudas%rowtype; v_op uuid; v_caja uuid; v_tasa numeric;
  v_hash text := encode(extensions.digest((jsonb_build_array('pagar_cuota',p_cuota_id,p_importe,p_cuenta_id,p_medio_codigo,nullif(trim(p_comprobante_nro),''),p_tasa_base) || case when p_fecha_efectiva is null then '[]'::jsonb else jsonb_build_array(p_fecha_efectiva) end)::text,'sha256'),'hex');
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform public.validar_fecha_real_org(p_fecha_efectiva);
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
  if v_d.tipo like 'prestamo%' then
    if exists (select 1 from public.org_deuda_cuotas where deuda_id = v_d.id and estado = 'pendiente' and numero < v_c.numero) then
      raise exception 'Pagá primero la cuota más antigua' using errcode = '22023';
    end if;
    if v_d.tipo = 'prestamo_fijo' and p_importe <> v_c.saldo_inicial - v_c.abonado then
      raise exception 'Las cuotas fijas se pagan por el monto exacto de la cuota' using errcode = '22023';
    end if;
  end if;
  perform public.validar_medio_org(p_medio_codigo);
  v_caja := coalesce(p_cuenta_id,
    (select c.id from public.org_cuentas c join public.espacio_miembros m on m.espacio_id = c.espacio_id and m.id = c.responsable_id
      where c.espacio_id = p_espacio_id_esperado and m.usuario_id = auth.uid() and c.activa order by c.created_at limit 1),
    public.caja_principal_org(p_espacio_id_esperado));
  if v_caja is null then raise exception 'Elegí la caja de pago' using errcode = '22023'; end if;
  v_tasa := case when v_d.moneda = 'PYG' then 1 else p_tasa_base end;
  perform public.validar_importe_tasa_org(v_d.moneda, p_importe, v_tasa, 'manual_confirmada');
  v_op := public.asentar_operacion_org(p_espacio_id_esperado, 'pago', p_idempotencia, v_hash, coalesce(p_fecha_efectiva,(now() at time zone 'America/Asuncion')::date),
    left(case when v_d.tipo = 'tarjeta' then 'Pago tarjeta · ' || v_d.titulo
      when v_d.tipo like 'prestamo%' then 'Pago cuota ' || v_c.numero || ' · ' || v_d.titulo else 'Pago deuda · ' || v_d.titulo end, 160), p_medio_codigo, p_comprobante_nro);
  perform public.asentar_apunte_org(p_espacio_id_esperado, v_op, v_caja, -public.importe_en_caja_org(p_espacio_id_esperado, v_caja, p_importe * v_tasa));
  insert into public.org_deuda_pagos(espacio_id, deuda_id, cuota_id, operacion_id, monto) values(p_espacio_id_esperado, v_d.id, v_c.id, v_op, p_importe);
  update public.org_deuda_cuotas set abonado = abonado + p_importe where id = v_c.id;
  if v_d.tipo like 'prestamo%' then perform public.recalcular_prestamo_org(v_d.id); end if;
  return v_op;
end $$;
revoke all on function public.pagar_cuota_deuda_org(uuid,uuid,uuid,numeric,uuid,text,text,numeric,date) from public,anon,authenticated;
grant execute on function public.pagar_cuota_deuda_org(uuid,uuid,uuid,numeric,uuid,text,text,numeric,date) to authenticated,service_role;

drop function public.registrar_gasto_prevision_org(uuid,uuid,uuid,uuid,numeric,text,text,text,numeric,boolean);
create or replace function public.registrar_gasto_prevision_org(
  p_espacio_id_esperado uuid, p_idempotencia uuid, p_prevision_id uuid, p_cuenta_id uuid, p_importe numeric, p_concepto text,
  p_medio_codigo text default 'transferencia', p_comprobante_nro text default null, p_tasa_base numeric default null,
  p_pedir_reposicion boolean default false, p_fecha_efectiva date default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_op uuid; v_vinculada uuid;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform public.validar_fecha_real_org(p_fecha_efectiva);
  perform 1 from public.org_previsiones where espacio_id = p_espacio_id_esperado and id = p_prevision_id and activa;
  if not found then raise exception 'Previsión inexistente' using errcode = '22023'; end if;
  v_op := public.registrar_movimiento_caja_org(p_espacio_id_esperado, p_idempotencia, 'pago', p_cuenta_id, p_importe, p_concepto,
    p_medio_codigo, p_comprobante_nro, p_tasa_base, p_fecha_efectiva, p_pedir_reposicion);
  select prevision_id into v_vinculada from public.org_prevision_gastos where operacion_id = v_op;
  if v_vinculada is not null and v_vinculada <> p_prevision_id then
    raise exception 'La clave de idempotencia ya se usó con otra previsión' using errcode = '22023';
  end if;
  insert into public.org_prevision_gastos(operacion_id, espacio_id, prevision_id) values(v_op, p_espacio_id_esperado, p_prevision_id)
    on conflict (operacion_id) do nothing;
  return v_op;
end $$;
revoke all on function public.registrar_gasto_prevision_org(uuid,uuid,uuid,uuid,numeric,text,text,text,numeric,boolean,date) from public,anon,authenticated;
grant execute on function public.registrar_gasto_prevision_org(uuid,uuid,uuid,uuid,numeric,text,text,text,numeric,boolean,date) to authenticated,service_role;

drop function public.debitar_deuda_org(uuid,uuid,uuid,numeric,text,timestamp);
create or replace function public.debitar_deuda_org(
  p_espacio_id_esperado uuid,p_idempotencia uuid,p_id uuid,p_tasa_base numeric,
  p_fuente_tasa text,p_cotizacion_actualizada timestamp, p_fecha_efectiva date default null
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
  v_hash:=encode(extensions.digest((jsonb_build_array('debitar_deuda',p_id,p_tasa_base,v_fuente,v_actualizada) || case when p_fecha_efectiva is null then '[]'::jsonb else jsonb_build_array(p_fecha_efectiva) end)::text,'sha256'),'hex');
  perform public.validar_contexto(p_espacio_id_esperado);
  perform public.validar_fecha_real_org(p_fecha_efectiva);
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
  perform public.validar_periodo_historico_org(p_espacio_id_esperado,v_d.debito_movimiento_id,v_d.fecha_vencimiento,p_fecha_efectiva);
  v_tasa:=case when v_d.moneda='PYG' then 1 else p_tasa_base end;
  perform public.validar_importe_tasa_org(v_d.moneda,v_d.monto,v_tasa,'manual_confirmada');
  v_op:=public.asentar_operacion_org(p_espacio_id_esperado,'pago',p_idempotencia,v_hash,coalesce(p_fecha_efectiva,(now() at time zone 'America/Asuncion')::date),v_d.titulo,'transferencia');
  perform public.asentar_apunte_org(p_espacio_id_esperado,v_op,v_d.caja_debito_id,
    -public.importe_en_caja_org(p_espacio_id_esperado,v_d.caja_debito_id,v_d.monto*v_tasa));
  insert into public.org_deuda_debitos(espacio_id,deuda_id,operacion_id,importe,moneda,tasa_base,fecha_tasa,fuente_tasa,cotizacion_actualizada)
    values(p_espacio_id_esperado,v_d.id,v_op,v_d.monto,v_d.moneda,v_tasa,(now() at time zone 'America/Asuncion')::date,
      case when v_d.moneda='PYG' then 'Manual' else v_fuente end,case when v_d.moneda='PYG' then null else v_actualizada end);
  insert into public.org_deuda_periodos_pagados(operacion_id,espacio_id,deuda_id,vencimiento) values(v_op,p_espacio_id_esperado,v_d.id,v_d.fecha_vencimiento);
  update public.org_deudas set debito_movimiento_id=v_op,reposicion_movimiento_id=null,recepcion_movimiento_id=null,
      estado_reposicion='Pendiente',
      fecha_vencimiento=case when frecuencia='mensual' then (fecha_vencimiento+interval '1 month')::date else fecha_vencimiento end,
      activa=frecuencia='mensual'
    where id=v_d.id;
  return v_op;
end $$;
revoke all on function public.debitar_deuda_org(uuid,uuid,uuid,numeric,text,timestamp,date) from public,anon,authenticated;
grant execute on function public.debitar_deuda_org(uuid,uuid,uuid,numeric,text,timestamp,date) to authenticated,service_role;
create or replace function public.registrar_movimiento_caja_org(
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
  v_id := public.asentar_operacion_org(p_espacio_id_esperado, p_tipo, p_idempotencia, v_hash, p_fecha_efectiva, p_concepto,
    p_medio_codigo, p_comprobante_nro, null, null, null, p_tipo = 'pago' and coalesce(p_pedir_reposicion,false));
  perform public.asentar_apunte_org(p_espacio_id_esperado, v_id, p_cuenta_id, case when p_tipo = 'pago' then -p_importe else p_importe end, p_tasa_base);
  return v_id;
end $$;
revoke all on function public.registrar_movimiento_caja_org(uuid,uuid,text,uuid,numeric,text,text,text,numeric,date,boolean) from public,anon,authenticated;
grant execute on function public.registrar_movimiento_caja_org(uuid,uuid,text,uuid,numeric,text,text,text,numeric,date,boolean) to authenticated,service_role;

notify pgrst, 'reload schema';
commit;

-- 20261221120100_movimiento_fecha_local.sql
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
