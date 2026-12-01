-- Requiere la fixture de organizacion_unificada_test.sql y la migración de planes.
select pg_temp.como(1);
select public.seleccionar_espacio(:'org');
select public.crear_plan_cobro_org(:'org','Prueba cuotas','Proyecto test',3000000,'2027-01-31','cuotas',3,'PYG') as plan_cuotas \gset
select pg_temp.check((select count(*) from public.cuentas_por_cobrar where plan_id=:'plan_cuotas')=3,'crea cantidad exacta de cuotas');
select pg_temp.check((select sum(monto) from public.cuentas_por_cobrar where plan_id=:'plan_cuotas')=3000000,'cuotas suman el total del proyecto');
select pg_temp.check((select min(monto)=1000000 and max(monto)=1000000 from public.cuentas_por_cobrar where plan_id=:'plan_cuotas'),'reparte cuotas iguales');
select pg_temp.check((select array_agg(fecha_vencimiento order by numero_cuota) from public.cuentas_por_cobrar where plan_id=:'plan_cuotas')=array['2027-01-31'::date,'2027-02-28'::date,'2027-03-31'::date],'mantiene día de vencimiento tras febrero corto');

select public.crear_plan_cobro_org(:'org','Prueba mensual','Soporte test',120000,'2027-01-31','mensual',null,'PYG') as plan_mensual \gset
select id as cobro_inicial from public.cuentas_por_cobrar where plan_id=:'plan_mensual' \gset
select public.cobrar_cuenta_por_cobrar_org(:'org',gen_random_uuid(),:'cobro_inicial');
select id as cobro_siguiente from public.cuentas_por_cobrar where generada_por=:'cobro_inicial' \gset
select pg_temp.check((select fecha_vencimiento='2027-02-28' and plan_activo from public.cuentas_por_cobrar where id=:'cobro_siguiente'),'mensualidad avanza al último día de febrero');
select public.cancelar_plan_cobro_org(:'org',:'plan_mensual');
select pg_temp.check((select estado='pendiente' and not plan_activo from public.cuentas_por_cobrar where id=:'cobro_siguiente'),'cancelar conserva el cobro ya generado');
select public.cobrar_cuenta_por_cobrar_org(:'org',gen_random_uuid(),:'cobro_siguiente');
select pg_temp.check((select count(*) from public.cuentas_por_cobrar where plan_id=:'plan_mensual')=2,'cancelar evita generar otro vencimiento');
reset role;
