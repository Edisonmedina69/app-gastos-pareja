-- Etapa 1i de la unificación: superadmin sobre organizaciones.
-- La parte familiar opera tablas directamente desde el panel; acá cada acción es una RPC que exige es_superadmin(),
-- valida en el servidor y deja auditoría. El superadmin sigue sin permisos financieros dentro de las organizaciones.
-- Deliberadamente no se porta "vaciar transacciones": el libro de organización es inmutable.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

-- Listado con métricas (solo lectura): integrantes, cajas, movimientos, último movimiento y saldo en PYG.
create function public.superadmin_organizaciones_org()
returns table(id uuid, nombre text, tipo text, created_at timestamptz, miembros_activos integer, admins integer,
  cajas integer, operaciones integer, ultimo_movimiento date, saldo_base numeric)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.es_superadmin() then raise exception 'Solo superadmin' using errcode = '42501'; end if;
  return query
    select e.id, e.nombre_familia, e.tipo, e.created_at,
      (select count(*)::integer from public.espacio_miembros m where m.espacio_id = e.id and m.activo),
      (select count(*)::integer from public.espacio_miembros m where m.espacio_id = e.id and m.activo and m.rol_plantilla = 'admin'),
      (select count(*)::integer from public.org_cuentas c where c.espacio_id = e.id and c.activa),
      (select count(*)::integer from public.org_operaciones o where o.espacio_id = e.id and o.tipo <> 'reversion'),
      (select max(o.fecha_efectiva) from public.org_operaciones o where o.espacio_id = e.id),
      (select coalesce(sum(a.importe_base_firmado), 0) from public.org_apuntes a where a.espacio_id = e.id)
    from public.espacios e
    order by e.tipo desc, e.created_at desc;
end $$;

create function public.superadmin_miembros_org(p_espacio uuid)
returns table(miembro_id uuid, usuario_id uuid, nombre text, email text, plantilla text, activo boolean, created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.es_superadmin() then raise exception 'Solo superadmin' using errcode = '42501'; end if;
  return query
    select m.id, m.usuario_id, p.nombre, u.email::text, m.rol_plantilla, m.activo, m.created_at
    from public.espacio_miembros m join public.perfiles p on p.id = m.usuario_id left join auth.users u on u.id = m.usuario_id
    where m.espacio_id = p_espacio
    order by m.activo desc, m.created_at;
end $$;

-- Cambia la plantilla de permisos de un integrante activo; nunca deja la organización sin administrador.
create function public.superadmin_cambiar_plantilla_org(p_espacio uuid, p_miembro_id uuid, p_plantilla text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_m public.espacio_miembros%rowtype;
begin
  if not public.es_superadmin() then raise exception 'Solo superadmin' using errcode = '42501'; end if;
  perform 1 from public.espacios where id = p_espacio and tipo = 'organizacion' for update;
  if not found then raise exception 'Organización inexistente' using errcode = '22023'; end if;
  if p_plantilla is null or p_plantilla not in ('admin','miembro','contador','lectura') then raise exception 'Plantilla inválida' using errcode = '22023'; end if;
  select * into v_m from public.espacio_miembros where espacio_id = p_espacio and id = p_miembro_id and activo for update;
  if not found then raise exception 'Integrante inexistente o inactivo' using errcode = '22023'; end if;
  if v_m.rol_plantilla = 'admin' and p_plantilla <> 'admin' and not exists (
    select 1 from public.espacio_miembros where espacio_id = p_espacio and activo and rol_plantilla = 'admin' and id <> p_miembro_id
  ) then raise exception 'La organización necesita al menos un administrador' using errcode = '22023'; end if;
  update public.espacio_miembros set rol_plantilla = p_plantilla where id = p_miembro_id;
  perform public.aplicar_plantilla_miembro(p_miembro_id, p_plantilla);
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio, auth.uid(), 'integrantes', p_miembro_id, 'superadmin_plantilla',
      jsonb_build_object('anterior', v_m.rol_plantilla, 'nueva', p_plantilla));
end $$;

-- Desactiva un integrante (con motivo); nunca al último administrador activo.
create function public.superadmin_desactivar_miembro_org(p_espacio uuid, p_miembro_id uuid, p_motivo text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_m public.espacio_miembros%rowtype;
begin
  if not public.es_superadmin() then raise exception 'Solo superadmin' using errcode = '42501'; end if;
  if nullif(trim(p_motivo),'') is null then raise exception 'Indicá el motivo.' using errcode = '22023'; end if;
  perform 1 from public.espacios where id = p_espacio and tipo = 'organizacion' for update;
  if not found then raise exception 'Organización inexistente' using errcode = '22023'; end if;
  select * into v_m from public.espacio_miembros where espacio_id = p_espacio and id = p_miembro_id and activo for update;
  if not found then raise exception 'Integrante inexistente o inactivo' using errcode = '22023'; end if;
  if v_m.rol_plantilla = 'admin' and not exists (
    select 1 from public.espacio_miembros where espacio_id = p_espacio and activo and rol_plantilla = 'admin' and id <> p_miembro_id
  ) then raise exception 'La organización necesita al menos un administrador' using errcode = '22023'; end if;
  update public.espacio_miembros set activo = false where id = p_miembro_id;
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio, auth.uid(), 'integrantes', p_miembro_id, 'superadmin_desactivar', jsonb_build_object('motivo', trim(p_motivo)));
end $$;

create function public.superadmin_renombrar_org(p_espacio uuid, p_nombre text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_anterior text;
begin
  if not public.es_superadmin() then raise exception 'Solo superadmin' using errcode = '42501'; end if;
  if nullif(trim(p_nombre),'') is null or length(trim(p_nombre)) > 80 then raise exception 'Ingresá el nombre de la organización' using errcode = '22023'; end if;
  select nombre_familia into v_anterior from public.espacios where id = p_espacio and tipo = 'organizacion' for update;
  if v_anterior is null then raise exception 'Organización inexistente' using errcode = '22023'; end if;
  update public.espacios set nombre_familia = trim(p_nombre) where id = p_espacio;
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio, auth.uid(), 'organizacion', p_espacio, 'superadmin_renombrar', jsonb_build_object('anterior', v_anterior, 'nuevo', trim(p_nombre)));
end $$;

revoke all on function public.superadmin_organizaciones_org(), public.superadmin_miembros_org(uuid), public.superadmin_cambiar_plantilla_org(uuid,uuid,text), public.superadmin_desactivar_miembro_org(uuid,uuid,text), public.superadmin_renombrar_org(uuid,text) from public, anon, authenticated;
grant execute on function public.superadmin_organizaciones_org(), public.superadmin_miembros_org(uuid), public.superadmin_cambiar_plantilla_org(uuid,uuid,text), public.superadmin_desactivar_miembro_org(uuid,uuid,text), public.superadmin_renombrar_org(uuid,text) to authenticated, service_role;
commit;
