-- Continúa la fixture de organizacion_unificada_test.sql, sin sus datos productivos.
select pg_temp.como(1);
select public.seleccionar_espacio(:'org');
select public.crear_caja_org(:'org','Caja histórica aislada','PYG',null,false) as historica \gset
select public.crear_plan_cobro_org(:'org','Cliente histórico','Cuota septiembre',300000,'2026-09-15','cuotas',3,'PYG') as plan_hist \gset
select id as cuota_hist from public.cuentas_por_cobrar where plan_id=:'plan_hist' and numero_cuota=1 \gset
select public.cobrar_cuenta_por_cobrar_org(:'org','77000000-0000-4000-8000-000000000001',:'cuota_hist',:'historica','transferencia','HIST-01',null,'2026-10-20') as op_hist \gset
select pg_temp.check((select fecha_efectiva='2026-10-20' and created_at::date=current_date and registrado_por=auth.uid() from public.org_operaciones where id=:'op_hist'),'septiembre cobrado en octubre conserva fecha real y auditoría de carga');
select pg_temp.check((select fecha_vencimiento='2026-09-15' and estado='cobrado' from public.cuentas_por_cobrar where id=:'cuota_hist'),'cobrar no mueve vencimiento de septiembre');
select pg_temp.check(public.cobrar_cuenta_por_cobrar_org(:'org','77000000-0000-4000-8000-000000000001',:'cuota_hist',:'historica','transferencia','HIST-01',null,'2026-10-20')=:'op_hist','reintento histórico devuelve el mismo cobro');
select pg_temp.check(pg_temp.rechaza(format($$select public.cobrar_cuenta_por_cobrar_org(%L,'77000000-0000-4000-8000-000000000001',%L,%L,'transferencia','HIST-01',null,'2026-10-21')$$,:'org',:'cuota_hist',:'historica')),'misma clave con fecha distinta rechazada');
select public.registrar_movimiento_caja_org(:'org','77000000-0000-4000-8000-000000000002','pago',:'historica',20000,'Gasto octubre','efectivo',null,null,'2026-10-22') as gasto_hist \gset
select public.guardar_prevision_org(:'org',null,'Previsión histórica',50000) as prev_hist \gset
select public.registrar_gasto_prevision_org(:'org','77000000-0000-4000-8000-000000000003',:'prev_hist',:'historica',5000,'Gasto septiembre','efectivo',null,null,false,'2026-09-25') as gasto_prev \gset
select pg_temp.check((select fecha_efectiva='2026-09-25' from public.org_operaciones where id=:'gasto_prev'),'gasto con previsión guarda fecha anterior');
select pg_temp.check(public.registrar_gasto_prevision_org(:'org','77000000-0000-4000-8000-000000000003',:'prev_hist',:'historica',5000,'Gasto septiembre','efectivo',null,null,false,'2026-09-25')=:'gasto_prev','reintento de previsión no duplica gasto ni vínculo');
select pg_temp.check((select count(*)=1 from public.org_prevision_gastos where operacion_id=:'gasto_prev'),'una sola imputación por operación');
select pg_temp.check((select sum(importe_firmado)=80000 from public.org_movimientos_caja where cuenta_id=:'historica' and fecha_efectiva between '2026-10-01' and '2026-10-31'),'reporte octubre: ingreso 100000 menos gasto 20000');
select pg_temp.check((select sum(importe_firmado)=-5000 from public.org_movimientos_caja where cuenta_id=:'historica' and fecha_efectiva between '2026-09-01' and '2026-09-30'),'reporte septiembre incluye solo gasto, no cuota pendiente');
select pg_temp.check((select count(*)=0 from public.org_movimientos_caja where cuenta_id=:'historica' and fecha_efectiva between '2026-12-01' and '2026-12-31'),'carga posterior no contamina diciembre');
select pg_temp.check((select saldo=75000 from public.org_saldos_cuentas where id=:'historica'),'saldo reconstruido concilia ingresos menos gastos');
select public.crear_plan_cobro_org(:'org','Cliente mensual','Servicio histórico',30000,'2026-09-30','mensual',null,'PYG') as mensual_hist \gset
select id as mensual_cxc from public.cuentas_por_cobrar where plan_id=:'mensual_hist' \gset
select public.cobrar_meses_cuenta_por_cobrar_org(:'org','77000000-0000-4000-8000-000000000004',:'mensual_cxc',:'historica','transferencia',null,null,2,'2026-10-31') as agrupado_hist \gset
select pg_temp.check((select fecha_efectiva='2026-10-31' from public.org_operaciones where id=:'agrupado_hist'),'cobro agrupado tiene una sola fecha real');
select pg_temp.check((select count(*)=2 and sum(monto)=60000 from public.cuentas_por_cobrar where movimiento_id=:'agrupado_hist'),'agrupado conserva dos períodos y un ingreso');
select pg_temp.check((select fecha_vencimiento='2026-11-30' from public.cuentas_por_cobrar where plan_id=:'mensual_hist' and estado='pendiente'),'siguiente vencimiento parte del período, no de la carga');
select pg_temp.check(public.cobrar_meses_cuenta_por_cobrar_org(:'org','77000000-0000-4000-8000-000000000004',:'mensual_cxc',:'historica','transferencia',null,null,2,'2026-10-31')=:'agrupado_hist','agrupado histórico idempotente');
select public.guardar_deuda_org(:'org',null,'Fijo histórico',10000,'2026-09-05',false,null,'mensual','PYG') as fijo_hist \gset
select public.pagar_deuda_org(:'org','77000000-0000-4000-8000-000000000005',:'fijo_hist',:'historica','efectivo',null,null,10000,'2026-10-10') as fijo_sep \gset
select public.pagar_deuda_org(:'org','77000000-0000-4000-8000-000000000006',:'fijo_hist',:'historica','efectivo',null,null,10000,'2026-10-10') as fijo_oct \gset
select pg_temp.check((select count(*)=2 and min(vencimiento)='2026-09-05' and max(vencimiento)='2026-10-05' from public.org_deuda_periodos_pagados where deuda_id=:'fijo_hist'),'dos períodos de fijo pagados el mismo día conservan sus vencimientos');
select pg_temp.check(public.pagar_deuda_org(:'org','77000000-0000-4000-8000-000000000006',:'fijo_hist',:'historica','efectivo',null,null,10000,'2026-10-10')=:'fijo_oct','fijo histórico idempotente aun tras avanzar período');
select public.guardar_deuda_org(:'org',null,'Débito histórico',10000,'2026-09-05',true,:'historica','mensual','PYG') as debito_hist \gset
select public.debitar_deuda_org(:'org','77000000-0000-4000-8000-000000000007',:'debito_hist',null,'Manual',null,'2026-10-11') as op_debito_hist \gset
select pg_temp.check((select fecha_efectiva='2026-10-11' from public.org_operaciones where id=:'op_debito_hist'),'débito conserva fecha real independiente de cotización');
select pg_temp.check(public.debitar_deuda_org(:'org','77000000-0000-4000-8000-000000000007',:'debito_hist',null,'Manual',null,'2026-10-11')=:'op_debito_hist','débito idempotente');
select public.guardar_prestamo_org(:'org',null,'Préstamo histórico',false,1000,2,'2026-09-01') as prest_hist \gset
select id as prest_cuota from public.org_deuda_cuotas where deuda_id=:'prest_hist' order by numero limit 1 \gset
select public.pagar_cuota_deuda_org(:'org','77000000-0000-4000-8000-000000000008',:'prest_cuota',1000,:'historica','efectivo',null,null,'2026-10-12') as pago_cuota_hist \gset
select pg_temp.check((select fecha_efectiva='2026-10-12' from public.org_operaciones where id=:'pago_cuota_hist'),'pago de cuota conserva fecha real');
select pg_temp.check((select fecha_vencimiento='2026-09-01' and abonado=1000 from public.org_deuda_cuotas where id=:'prest_cuota'),'fecha de cuota no se reemplaza por fecha de pago');
select pg_temp.check(public.pagar_cuota_deuda_org(:'org','77000000-0000-4000-8000-000000000008',:'prest_cuota',1000,:'historica','efectivo',null,null,'2026-10-12')=:'pago_cuota_hist','cuota histórica idempotente');
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_movimiento_caja_org(%L,gen_random_uuid(),'pago',%L,100,'Inválido','efectivo',null,null,'infinity')$$,:'org',:'historica')),'fecha infinita rechazada');
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_movimiento_caja_org(%L,gen_random_uuid(),'pago',%L,100,'Futuro','efectivo',null,null,current_date+1)$$,:'org',:'historica')),'fecha futura rechazada');
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_movimiento_caja_org(%L,gen_random_uuid(),'pago',%L,100,'Adjunto ajeno','efectivo','@archivo:ajeno/no-existe.pdf|',null,'2026-10-01')$$,:'org',:'historica')),'fecha histórica no elude validación del comprobante');
select pg_temp.check(pg_temp.rechaza(format($$update public.org_operaciones set fecha_efectiva='2026-11-01' where id=%L$$,:'op_hist')),'libro sigue inmutable');
reset role;
select pg_temp.como(5);
select public.seleccionar_espacio(:'org');
select pg_temp.check(pg_temp.rechaza(format($$select public.cobrar_cuenta_por_cobrar_org(%L,gen_random_uuid(),%L,%L,'efectivo',null,null,'2026-10-01')$$,:'org',:'cuota_hist',:'historica')),'Solo ver no cobra fechas históricas');
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_gasto_prevision_org(%L,gen_random_uuid(),%L,%L,100,'Sin permiso','efectivo',null,null,false,'2026-10-01')$$,:'org',:'prev_hist',:'historica')),'Solo ver no registra gastos históricos');
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_deuda_org(%L,gen_random_uuid(),%L,%L,'efectivo',null,null,10000,'2026-10-10')$$,:'org',:'fijo_hist',:'historica')),'Solo ver no paga fijos históricos');
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_cuota_deuda_org(%L,gen_random_uuid(),%L,1000,%L,'efectivo',null,null,'2026-10-12')$$,:'org',:'prest_cuota',:'historica')),'Solo ver no paga cuotas históricas');
select pg_temp.check(pg_temp.rechaza(format($$select public.debitar_deuda_org(%L,gen_random_uuid(),%L,null,'Manual',null,'2026-10-11')$$,:'org',:'debito_hist')),'Solo ver no registra débitos históricos');
reset role;
select pg_temp.como(6);
select pg_temp.check((select count(*)=0 from public.org_deuda_periodos_pagados where deuda_id=:'fijo_hist'),'otra organización no lee los períodos pagados');
reset role;
select pg_temp.como(1);
select public.seleccionar_espacio(:'org');
set local timezone='Pacific/Kiritimati';
select public.registrar_movimiento_caja_org(:'org','77000000-0000-4000-8000-000000000009','pago',:'historica',100,'Sin fecha explícita') as sin_fecha_hist \gset
select pg_temp.check((select fecha_efectiva=(now() at time zone 'America/Asuncion')::date from public.org_operaciones where id=:'sin_fecha_hist'),'fecha omitida usa Paraguay aunque la sesión esté en otro día');
select public.registrar_movimiento_caja_org(:'org','77000000-0000-4000-8000-000000000010','pago',:'historica',100,'Fecha nula explícita',p_fecha_efectiva=>null) as fecha_nula_hist \gset
select pg_temp.check((select fecha_efectiva=(now() at time zone 'America/Asuncion')::date from public.org_operaciones where id=:'fecha_nula_hist'),'fecha nula explícita usa Paraguay para asiento y hash');
select pg_temp.check(public.registrar_movimiento_caja_org(:'org','77000000-0000-4000-8000-000000000010','pago',:'historica',100,'Fecha nula explícita',p_fecha_efectiva=>null)=:'fecha_nula_hist','reintento sin fecha sigue idempotente en otra zona');
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_movimiento_caja_org(%L,gen_random_uuid(),'pago',%L,100,'Futuro local','efectivo',null,null,(now() at time zone 'America/Asuncion')::date+1)$$,:'org',:'historica')),'zona de sesión no permite fechas futuras para Paraguay');
reset role;
set local timezone='UTC';
