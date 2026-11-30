-- Revierte 20261206120000_org_avisos.sql. Los avisos son derivados: se pierden sin afectar saldos.
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';
drop function public.marcar_avisos_leidos_org(uuid,uuid[]);
drop function public.generar_avisos_org(uuid);
drop function public.formato_monto_org(numeric,text);
drop table public.org_aviso_lecturas;
drop table public.org_avisos;
commit;
