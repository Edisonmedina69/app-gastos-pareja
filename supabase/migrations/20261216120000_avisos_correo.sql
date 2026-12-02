-- Avisos por correo: 24 horas antes de cada vencimiento y cuando ya venció (deudas, tarjetas, gastos fijos,
-- cuentas por cobrar) e ingresos (el día anterior y al acreditarse). Cada integrante recibe solo los avisos de
-- sus organizaciones, apenas se generan: una tarea de pg_cron llama cada 5 minutos a la función avisos-correo.
-- Las fechas usan el día de Paraguay (UTC−3), no el de UTC.
begin;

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

-- Permisos explícitos: equivalencia también en un esquema reconstruido sin
-- los privilegios predeterminados del stack original de Supabase.
grant all on public.org_aviso_correos to service_role;
grant execute on function public.generar_avisos_espacio_org(uuid), public.disparar_avisos_correo() to service_role;

-- Los avisos que ya existían no se mandan por correo: solo los nuevos desde ahora.
insert into public.org_aviso_correos(aviso_id, espacio_id, usuario_id, enviado_at, intentos, ultimo_error)
  select a.id, a.espacio_id, m.usuario_id, now(), 0, 'anterior a los avisos por correo'
    from public.org_avisos a join public.espacio_miembros m on m.espacio_id = a.espacio_id and m.activo
on conflict do nothing;

-- Cada 5 minutos: así el correo sale apenas aparece un aviso nuevo.
select cron.schedule('avisos-correo', '*/5 * * * *', 'select public.disparar_avisos_correo()');

commit;
