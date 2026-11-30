-- Revierte 20261207120000_org_superadmin.sql (solo funciones; la auditoría ya registrada se conserva).
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';
drop function public.superadmin_renombrar_org(uuid,text);
drop function public.superadmin_desactivar_miembro_org(uuid,uuid,text);
drop function public.superadmin_cambiar_plantilla_org(uuid,uuid,text);
drop function public.superadmin_miembros_org(uuid);
drop function public.superadmin_organizaciones_org();
commit;
