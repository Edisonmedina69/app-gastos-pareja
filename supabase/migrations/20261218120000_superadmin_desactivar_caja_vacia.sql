-- Superadmin puede desactivar cajas vacías sin borrar su rastro ni tocar el libro contable.
begin;

create function public.superadmin_listar_cajas_org(p_espacio uuid)
returns table(cuenta_id uuid, nombre text, moneda text, responsable text, es_principal boolean, activa boolean,
  movimientos integer, referencias integer)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.es_superadmin() then raise exception 'Solo superadmin' using errcode = '42501'; end if;
  if not exists (select 1 from public.espacios where id=p_espacio and tipo='organizacion') then
    raise exception 'Organización inexistente' using errcode = '22023';
  end if;
  return query
    select c.id,c.nombre,c.moneda,coalesce(p.nombre,'Sin responsable'),c.es_principal,c.activa,
      (select count(*)::integer from public.org_apuntes a where a.espacio_id=c.espacio_id and a.cuenta_id=c.id),
      (select count(*)::integer from public.org_deudas d where d.espacio_id=c.espacio_id and d.caja_debito_id=c.id)
      + (select count(*)::integer from public.org_evento_gastos g where g.espacio_id=c.espacio_id and g.caja_id=c.id)
      + (select count(*)::integer from public.org_ingresos_programados i where i.espacio_id=c.espacio_id and i.caja_id=c.id)
    from public.org_cuentas c
    left join public.espacio_miembros m on m.espacio_id=c.espacio_id and m.id=c.responsable_id
    left join public.perfiles p on p.id=m.usuario_id
    where c.espacio_id=p_espacio
    order by c.activa desc,c.es_principal desc,c.created_at,c.id;
end $$;

create function public.superadmin_desactivar_caja_vacia_org(p_espacio uuid,p_cuenta_id uuid,p_motivo text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_c public.org_cuentas%rowtype;
begin
  if not public.es_superadmin() then raise exception 'Solo superadmin' using errcode = '42501'; end if;
  if nullif(trim(p_motivo),'') is null or length(trim(p_motivo))>200 then
    raise exception 'Indicá un motivo de hasta 200 caracteres.' using errcode = '22023';
  end if;
  perform 1 from public.espacios where id=p_espacio and tipo='organizacion' for update;
  if not found then raise exception 'Organización inexistente' using errcode = '22023'; end if;
  select * into v_c from public.org_cuentas where espacio_id=p_espacio and id=p_cuenta_id for update;
  if not found or not v_c.activa then raise exception 'Caja inexistente o ya desactivada' using errcode = '22023'; end if;
  if v_c.es_principal then raise exception 'Primero asigná otra Caja Principal.' using errcode = '22023'; end if;
  if exists (select 1 from public.org_apuntes a where a.espacio_id=p_espacio and a.cuenta_id=p_cuenta_id)
     or exists (select 1 from public.org_deudas d where d.espacio_id=p_espacio and d.caja_debito_id=p_cuenta_id)
     or exists (select 1 from public.org_evento_gastos g where g.espacio_id=p_espacio and g.caja_id=p_cuenta_id)
     or exists (select 1 from public.org_ingresos_programados i where i.espacio_id=p_espacio and i.caja_id=p_cuenta_id) then
    raise exception 'La caja tiene movimientos o referencias y no se puede desactivar desde Superadmin.' using errcode = '23514';
  end if;
  update public.org_cuentas set activa=false where espacio_id=p_espacio and id=p_cuenta_id;
  insert into public.org_auditoria(espacio_id,actor_id,entidad,entidad_id,accion,cambios)
    values(p_espacio,auth.uid(),'cuentas',p_cuenta_id,'superadmin_desactivar_caja_vacia',
      jsonb_build_object('nombre',v_c.nombre,'moneda',v_c.moneda,'responsable_id',v_c.responsable_id,'motivo',trim(p_motivo)));
end $$;

revoke all on function public.superadmin_listar_cajas_org(uuid), public.superadmin_desactivar_caja_vacia_org(uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.superadmin_listar_cajas_org(uuid), public.superadmin_desactivar_caja_vacia_org(uuid,uuid,text) to authenticated, service_role;

commit;
