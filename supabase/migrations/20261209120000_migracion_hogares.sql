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
