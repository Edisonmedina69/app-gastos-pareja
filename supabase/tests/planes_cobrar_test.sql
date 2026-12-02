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
select pg_temp.check(pg_temp.rechaza(format($$select public.cobrar_meses_cuenta_por_cobrar_org(%L,gen_random_uuid(),%L,null,'transferencia',null,null,2)$$,:'org',:'cobro_siguiente')),'no agrupa períodos de un plan cancelado');
select public.cobrar_cuenta_por_cobrar_org(:'org',gen_random_uuid(),:'cobro_siguiente');
select pg_temp.check((select count(*) from public.cuentas_por_cobrar where plan_id=:'plan_mensual')=2,'cancelar evita generar otro vencimiento');

select public.crear_plan_cobro_org(:'org','Prueba pago doble','Soporte test',120000,'2027-01-31','mensual',null,'PYG') as plan_doble \gset
select id as cobro_doble from public.cuentas_por_cobrar where plan_id=:'plan_doble' \gset
reset role;
insert into public.cuentas_por_cobrar(espacio_id,cliente_nombre,concepto,monto,moneda,fecha_vencimiento,frecuencia,generada_por,creado_por,plan_id,tipo_plan,plan_activo)
  select espacio_id,cliente_nombre,concepto,130000,moneda,'2027-02-28','mensual',id,creado_por,plan_id,tipo_plan,plan_activo from public.cuentas_por_cobrar where id=:'cobro_doble';
select pg_temp.como(1);
select pg_temp.check(pg_temp.rechaza(format($$select public.cobrar_meses_cuenta_por_cobrar_org(%L,gen_random_uuid(),%L,'66000000-0000-4000-8000-000000000001','transferencia',null,null,2)$$,:'org',:'cobro_doble')),'caja inválida rechaza el cobro agrupado');
select pg_temp.check((select count(*)=2 and bool_and(estado='pendiente') from public.cuentas_por_cobrar where plan_id=:'plan_doble'),'el fallo no deja períodos parcialmente creados ni cobrados');
select public.cobrar_meses_cuenta_por_cobrar_org(:'org','65000000-0000-4000-8000-000000000001',:'cobro_doble',null,'transferencia','TRX-DOBLE',null,2) as op_doble \gset
select pg_temp.check((select count(*)=2 and count(distinct movimiento_id)=1 and sum(monto)=250000 from public.cuentas_por_cobrar where plan_id=:'plan_doble' and estado='cobrado'),'dos meses quedan cobrados con el mismo movimiento y sus importes');
select pg_temp.check((select count(*)=1 and sum(importe_firmado)=250000 from public.org_apuntes where operacion_id=:'op_doble'),'un solo apunte de caja registra el total de dos meses');
select pg_temp.check((select count(*)=1 and min(fecha_vencimiento)='2027-03-31' and min(monto)=130000 from public.cuentas_por_cobrar where plan_id=:'plan_doble' and estado='pendiente'),'el vencimiento siguiente conserva día e importe del último período');
select pg_temp.check(public.cobrar_meses_cuenta_por_cobrar_org(:'org','65000000-0000-4000-8000-000000000001',:'cobro_doble',null,'transferencia','TRX-DOBLE',null,2)=:'op_doble','reintento del pago doble es idempotente');
select pg_temp.check((select count(*)=3 from public.cuentas_por_cobrar where plan_id=:'plan_doble'),'reintento no duplica períodos de mensualidad');
select pg_temp.check(pg_temp.rechaza(format($$select public.cobrar_meses_cuenta_por_cobrar_org(%L,gen_random_uuid(),%L,null,'transferencia',null,null,13)$$,:'org',:'cobro_doble')),'rechaza agrupar más de 12 meses');
select id as cuota_sin_plan from public.cuentas_por_cobrar where plan_id=:'plan_cuotas' and estado='pendiente' order by numero_cuota limit 1 \gset
select pg_temp.check(pg_temp.rechaza(format($$select public.cobrar_meses_cuenta_por_cobrar_org(%L,gen_random_uuid(),%L,null,'transferencia',null,null,2)$$,:'org',:'cuota_sin_plan')),'no agrupa cuotas de proyectos como mensualidades');
reset role;
