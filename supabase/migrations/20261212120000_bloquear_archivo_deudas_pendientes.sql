-- Una deuda (préstamo o tarjeta) con cuotas pendientes no se puede archivar.
-- Antes solo se bloqueaban las tarjetas con saldo; los préstamos se podían archivar con cuotas sin pagar.
begin;

create or replace function public.archivar_deuda_org(p_espacio_id_esperado uuid, p_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_d public.org_deudas%rowtype;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  if not public.tiene_permiso(p_espacio_id_esperado,'gastos','editar') then raise exception 'No tenés permiso para eliminar deudas' using errcode = '42501'; end if;
  select * into v_d from public.org_deudas where espacio_id = p_espacio_id_esperado and id = p_id and activa for update;
  if not found then raise exception 'Deuda inexistente o archivada' using errcode = '22023'; end if;
  if v_d.debito_automatico and v_d.debito_movimiento_id is not null and v_d.estado_reposicion <> 'Recibido'
     and public.caja_principal_org(p_espacio_id_esperado) is distinct from v_d.caja_debito_id then
    raise exception 'Cerrá la reposición pendiente antes de eliminar la deuda' using errcode = '22023';
  end if;
  if v_d.tipo = 'tarjeta' and exists (select 1 from public.org_deuda_cuotas where deuda_id = v_d.id and estado = 'pendiente' and saldo_inicial + compras - abonado > 0) then
    raise exception 'Pagá el saldo de la tarjeta antes de eliminarla' using errcode = '22023';
  end if;
  if v_d.tipo in ('prestamo_fijo','prestamo_flexible') and exists (select 1 from public.org_deuda_cuotas where deuda_id = v_d.id and estado <> 'pagada' and saldo_inicial + compras - abonado > 0) then
    raise exception 'Pagá las cuotas pendientes antes de eliminar el préstamo' using errcode = '22023';
  end if;
  update public.org_deudas set activa = false where id = v_d.id;
  insert into public.org_auditoria(espacio_id, actor_id, entidad, entidad_id, accion, cambios)
    values(p_espacio_id_esperado, auth.uid(), 'deudas', p_id, 'archivar', jsonb_build_object('titulo', v_d.titulo));
end $$;

commit;
