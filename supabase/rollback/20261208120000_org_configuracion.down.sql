-- Revierte 20261208120000_org_configuracion.sql.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';
drop function public.renombrar_organizacion_org(uuid,text);
create or replace function public.salir_de_espacio(p_espacio_id_esperado uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  perform public.validar_contexto(p_espacio_id_esperado);
  perform 1 from public.espacios where id = p_espacio_id_esperado for update;
  update public.espacio_miembros set activo = false where espacio_id = p_espacio_id_esperado and usuario_id = auth.uid() and activo;
  update public.perfiles set espacio_id = null where id = auth.uid() and espacio_id = p_espacio_id_esperado;
  -- Sin esto, un hogar creado o unido después queda inaccesible hasta reelegirlo.
  delete from public.sesiones_espacio where usuario_id = auth.uid() and espacio_id = p_espacio_id_esperado;
end $$;
commit;
