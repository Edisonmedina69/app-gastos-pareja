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
