begin;

-- Adjuntos privados para gastos, cobros, reposiciones y gastos de eventos.
alter table public.org_operaciones add column comprobante_url text
  check (comprobante_url is null or length(comprobante_url) <= 2048);

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('org-adjuntos','org-adjuntos',false,10485760,array['application/pdf','image/jpeg','image/png']);

create function public.org_adjunto_path_valido(p_path text)
returns boolean language sql immutable set search_path = '' as $$
  select p_path ~ ('^[0-9a-f-]{36}/(operaciones/[0-9a-f-]{36}|eventos/[0-9a-f-]{36}/[0-9a-f-]{36})/[0-9a-f-]{36}\.(pdf|jpg|png)$');
$$;

create function public.puede_subir_adjunto_org(p_path text)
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

create function public.puede_leer_adjunto_org(p_path text)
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

create function public.puede_borrar_adjunto_org(p_path text)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare v_espacio uuid; v_usuario uuid;
begin
  if not public.org_adjunto_path_valido(p_path) or auth.uid() is null then return false; end if;
  v_espacio := split_part(p_path,'/',1)::uuid;
  v_usuario := case when split_part(p_path,'/',2)='operaciones' then split_part(p_path,'/',3)::uuid else split_part(p_path,'/',4)::uuid end;
  return v_usuario=auth.uid() and public.mi_espacio_id()=v_espacio and not exists (select 1 from public.org_operaciones o where o.espacio_id=v_espacio and o.comprobante_url=p_path) and not exists (select 1 from public.org_evento_gastos g where g.espacio_id=v_espacio and g.comprobante_url=p_path);
exception when others then return false;
end $$;

create policy org_adjuntos_subir on storage.objects for insert to authenticated
with check (bucket_id='org-adjuntos' and public.puede_subir_adjunto_org(name));
create policy org_adjuntos_leer on storage.objects for select to authenticated
using (bucket_id='org-adjuntos' and public.puede_leer_adjunto_org(name));
create policy org_adjuntos_borrar on storage.objects for delete to authenticated
using (bucket_id='org-adjuntos' and public.puede_borrar_adjunto_org(name));
create policy org_adjuntos_insert_guard on storage.objects as restrictive for insert to authenticated
with check (bucket_id<>'org-adjuntos' or public.puede_subir_adjunto_org(name));
create policy org_adjuntos_read_guard on storage.objects as restrictive for select to authenticated
using (bucket_id<>'org-adjuntos' or public.puede_leer_adjunto_org(name));
create policy org_adjuntos_update_guard on storage.objects as restrictive for update to authenticated
using (bucket_id<>'org-adjuntos') with check (bucket_id<>'org-adjuntos');
create policy org_adjuntos_delete_guard on storage.objects as restrictive for delete to authenticated
using (bucket_id<>'org-adjuntos' or public.puede_borrar_adjunto_org(name));
create policy org_adjuntos_anon_guard on storage.objects as restrictive for all to anon
using (bucket_id<>'org-adjuntos') with check (bucket_id<>'org-adjuntos');

revoke all on function public.org_adjunto_path_valido(text), public.puede_subir_adjunto_org(text), public.puede_leer_adjunto_org(text), public.puede_borrar_adjunto_org(text) from public, anon, authenticated;
grant execute on function public.puede_subir_adjunto_org(text), public.puede_leer_adjunto_org(text), public.puede_borrar_adjunto_org(text) to authenticated;
grant execute on function public.org_adjunto_path_valido(text), public.puede_subir_adjunto_org(text), public.puede_leer_adjunto_org(text), public.puede_borrar_adjunto_org(text) to service_role;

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

commit;
