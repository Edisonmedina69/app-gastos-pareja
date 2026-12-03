-- Aviso por correo de cada movimiento de dinero registrado o anulado (pago, cobro, transferencia, aporte,
-- reembolso, retiro, ajuste y anulación). Un trigger diferido crea el aviso al confirmar la transacción, cuando
-- los apuntes ya existen; la cola de 20261216120000_avisos_correo lo envía en los 5 minutos siguientes.
-- Si la operación se deshace (rollback), no queda aviso. org_operaciones.id es único y la clave también:
-- los reintentos idempotentes no duplican avisos.
begin;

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

commit;
