-- Gastos de evento: el comprobante debe ser un archivo propio subido al evento en org-adjuntos.
-- Antes se guardaba cualquier texto: el archivo de otro integrante, una ruta inexistente o una URL
-- externa que el visor abría dentro de la app. Las restricciones impiden rutas fuera del formato privado.
begin;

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

commit;
