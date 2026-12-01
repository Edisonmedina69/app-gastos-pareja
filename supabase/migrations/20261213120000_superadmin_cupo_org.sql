-- Superadmin cambia el cupo de integrantes de un espacio (hogar u organización).
-- Antes el panel escribía directo en public.espacios; la política "No editar org directamente"
-- descartaba la escritura en organizaciones sin error y la pantalla mostraba un éxito falso.
begin;

create function public.superadmin_cambiar_limite_org(p_espacio uuid, p_limite integer)
returns integer language plpgsql security definer set search_path = '' as $$
declare v_anterior integer; v_activos integer;
begin
  if not public.es_superadmin() then raise exception 'Solo superadmin' using errcode = '42501'; end if;
  if p_limite is null or p_limite not between 1 and 10 then
    raise exception 'El cupo debe estar entre 1 y 10 integrantes' using errcode = '22023';
  end if;
  -- Bloquea el espacio: aceptar invitaciones también lo bloquea, así el conteo no queda desfasado.
  select limite_usuarios into v_anterior from public.espacios where id = p_espacio for update;
  if not found then raise exception 'Espacio inexistente' using errcode = '22023'; end if;
  select count(*)::integer into v_activos from public.espacio_miembros where espacio_id = p_espacio and activo;
  if p_limite < v_activos then
    raise exception 'No se puede bajar el cupo a % porque hay % integrantes activos', p_limite, v_activos using errcode = '22023';
  end if;
  if v_anterior is distinct from p_limite then
    update public.espacios set limite_usuarios = p_limite where id = p_espacio;
    insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
      values(p_espacio, auth.uid(), 'espacios', p_espacio, 'superadmin_cupo',
        jsonb_build_object('anterior', v_anterior, 'nuevo', p_limite, 'activos', v_activos));
  end if;
  return p_limite;
end $$;

revoke all on function public.superadmin_cambiar_limite_org(uuid,integer) from public, anon, authenticated;
grant execute on function public.superadmin_cambiar_limite_org(uuid,integer) to authenticated, service_role;

commit;
