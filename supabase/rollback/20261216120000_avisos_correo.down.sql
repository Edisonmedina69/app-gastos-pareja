-- Quita los avisos por correo y vuelve a la generación anterior (solo al abrir la app).
-- Conserva los avisos ya creados y las extensiones pg_cron/pg_net (otras tareas podrían usarlas).
begin;
select cron.unschedule('avisos-correo') where exists (select 1 from cron.job where jobname = 'avisos-correo');
drop function if exists public.disparar_avisos_correo();
drop function if exists public.avisos_correo_clave_valida(text);
drop function if exists public.registrar_aviso_correo(uuid, uuid, text);
drop function if exists public.avisos_correo_pendientes(integer);
drop function if exists public.generar_avisos_todas_org();
drop table if exists public.org_aviso_correos;
delete from vault.secrets where name in ('avisos_correo_clave', 'avisos_correo_url');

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

drop function if exists public.generar_avisos_espacio_org(uuid);
drop function if exists public.hoy_py();
commit;
