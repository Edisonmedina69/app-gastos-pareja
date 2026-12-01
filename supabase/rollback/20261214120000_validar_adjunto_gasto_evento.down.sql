-- Restaura registrar_gasto_evento_org sin validación del comprobante y quita las restricciones de ruta.
begin;
drop index if exists public.org_evento_gastos_comprobante_url_key;
alter table public.org_evento_gastos drop constraint if exists org_evento_gastos_comprobante_ruta_check;
alter table public.org_operaciones drop constraint if exists org_operaciones_comprobante_ruta_check;

create or replace function public.registrar_gasto_evento_org(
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

commit;
