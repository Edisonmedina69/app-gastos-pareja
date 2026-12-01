-- Eliminar un gasto de evento todavía sin impacto en caja ya no lo borra: queda anulado con auditoría.
-- Antes cualquier integrante con permiso de edición podía borrar del todo el gasto de otro, sin rastro,
-- y el comprobante adjunto quedaba huérfano en Storage.
begin;

create or replace function public.editar_gasto_evento_org(p_espacio_id_esperado uuid, p_gasto_id uuid, p_concepto text, p_monto numeric, p_eliminar boolean default false)
returns void language plpgsql security definer set search_path = '' as $$
declare v_g public.org_evento_gastos%rowtype;
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  select * into v_g from public.org_evento_gastos where espacio_id = p_espacio_id_esperado and id = p_gasto_id for update;
  if not found then raise exception 'Gasto inexistente' using errcode = '22023'; end if;
  if v_g.pagador_id <> auth.uid() and not public.tiene_permiso(p_espacio_id_esperado,'gastos','editar') then
    raise exception 'No tenés permiso para modificar este gasto' using errcode = '42501';
  end if;
  if v_g.estado not in ('pendiente_ok','aprobado') then
    raise exception 'Este gasto ya impactó en una caja; ajustalo con motivo desde Movimientos' using errcode = '22023';
  end if;
  if coalesce(p_eliminar,false) then
    -- No se borra: queda anulado y visible en el evento, con quién lo eliminó y el monto que tenía.
    update public.org_evento_gastos set estado = 'anulado',
        auditoria = auditoria || jsonb_build_array(jsonb_build_object('accion','Eliminado','actor',auth.uid(),'fecha',now(),'monto',v_g.monto))
      where id = v_g.id;
  else
    perform public.validar_importe_tasa_org('PYG', p_monto, 1, 'manual_confirmada');
    update public.org_evento_gastos set concepto = trim(p_concepto), monto = p_monto, estado = 'pendiente_ok', aprobado_por = null, aprobado_at = null,
        auditoria = auditoria || jsonb_build_array(jsonb_build_object('accion','Editado','actor',auth.uid(),'fecha',now(),'montoAnterior',v_g.monto,'montoNuevo',p_monto))
      where id = v_g.id;
  end if;
end $$;

commit;
