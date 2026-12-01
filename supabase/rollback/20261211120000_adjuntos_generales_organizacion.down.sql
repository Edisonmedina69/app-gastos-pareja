begin;

do $$
begin
  if exists(select 1 from storage.objects where bucket_id='org-adjuntos') then
    raise exception 'No se puede revertir: org-adjuntos contiene documentos. Exportalos o eliminá sus referencias y archivos primero.';
  end if;
end $$;

drop policy if exists org_adjuntos_subir on storage.objects;
drop policy if exists org_adjuntos_leer on storage.objects;
drop policy if exists org_adjuntos_borrar on storage.objects;

-- Supabase protege storage.buckets contra borrado SQL. Conservamos el bucket vacío,
-- privado y cerrado por las políticas restrictivas; su eliminación física se hace
-- después por Storage API/Dashboard si se requiere.
create or replace function public.puede_subir_adjunto_org(p_path text)
returns boolean language sql stable security definer set search_path = '' as $$ select false $$;
create or replace function public.puede_leer_adjunto_org(p_path text)
returns boolean language sql stable security definer set search_path = '' as $$ select false $$;
create or replace function public.puede_borrar_adjunto_org(p_path text)
returns boolean language sql stable security definer set search_path = '' as $$ select false $$;

create or replace function public.asentar_operacion_org(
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

alter table public.org_operaciones drop column comprobante_url;
commit;
