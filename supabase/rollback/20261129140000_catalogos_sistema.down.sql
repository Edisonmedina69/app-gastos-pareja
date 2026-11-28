begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';
-- La validación aborta toda la transacción si ya se utilizaron códigos nuevos.
alter table public.gastos add constraint gastos_medio_pago_check check (medio_pago in ('transferencia','efectivo'));
alter table public.gastos_programados add constraint gastos_programados_medio_pago_check check (medio_pago in ('transferencia','efectivo'));
alter table public.deudas_maestras add constraint deudas_maestras_medio_pago_check check (medio_pago in ('transferencia','efectivo'));
drop trigger validar_catalogo_gastos on public.gastos;
drop trigger validar_catalogo_gastos_programados on public.gastos_programados;
drop trigger validar_catalogo_deudas_maestras on public.deudas_maestras;
drop function public.validar_medio_pago_catalogo();
drop table public.catalogos_sistema;
commit;
