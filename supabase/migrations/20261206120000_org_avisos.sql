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
