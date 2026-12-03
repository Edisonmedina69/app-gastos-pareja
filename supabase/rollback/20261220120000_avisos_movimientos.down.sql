-- Quita el aviso por movimiento. Conserva los avisos ya creados y su registro de envío.
begin;
drop trigger if exists tr_avisar_movimiento_org on public.org_operaciones;
drop function if exists public.avisar_movimiento_org();
commit;
