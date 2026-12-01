-- Quita la función de cupo de superadmin. Los cupos ya cambiados y su auditoría se conservan.
begin;
drop function if exists public.superadmin_cambiar_limite_org(uuid,integer);
commit;
