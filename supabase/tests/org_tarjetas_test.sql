-- Etapa 1a: tarjetas de crédito en organización. Datos sintéticos; termina en rollback.
-- 1 admin · 2 Cargar y ver · 3 Solo ver
begin;
insert into auth.users(id,email) select ('70000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,'tarjeta-'||i||'@example.invalid' from generate_series(1,3) i;
insert into auth.sessions(id,user_id) select id,id from auth.users where email like 'tarjeta-%@example.invalid';
insert into public.org_piloto_usuarios values ('70000000-0000-4000-8000-000000000001');
create function pg_temp.como(i integer) returns void language plpgsql as $$
begin
 perform set_config('request.jwt.claims',jsonb_build_object('sub',('70000000-0000-4000-8000-'||lpad(i::text,12,'0')),'session_id',('70000000-0000-4000-8000-'||lpad(i::text,12,'0')),'role','authenticated')::text,true);
 perform set_config('request.headers','{"x-app-version":"2"}',true);
 perform set_config('role','authenticated',true);
end $$;
create function pg_temp.check(ok boolean,msg text) returns void language plpgsql as $$
begin if ok is not true then raise exception 'FALLO %',msg; end if; raise notice 'OK %',msg; end $$;
create function pg_temp.rechaza(sentencia text) returns boolean language plpgsql as $$
begin execute sentencia; return false; exception when others then return true; end $$;
grant execute on function pg_temp.como(integer),pg_temp.check(boolean,text),pg_temp.rechaza(text) to authenticated,anon;
create function pg_temp.saldo(c uuid) returns numeric language sql as $$ select coalesce(sum(importe_firmado),0) from public.org_apuntes where cuenta_id=c $$;
create function pg_temp.ciclo(d uuid) returns public.org_deuda_cuotas language sql as $$ select * from public.org_deuda_cuotas where deuda_id=d and estado='pendiente' order by numero desc limit 1 $$;

-- Fechas puras
select pg_temp.check(public.proximo_dia_mes_org('2026-02-10',31)='2026-02-28','día 31 se recorta a fin de febrero');
select pg_temp.check(public.proximo_dia_mes_org('2026-11-25',25)='2026-11-25' and public.proximo_dia_mes_org('2026-11-25',25,true)='2026-12-25','próximo día del mes, estricto e inclusivo');
select pg_temp.check(public.dia_habil_org('2026-11-28')='2026-11-30' and public.dia_habil_org('2026-11-29')='2026-11-30' and public.dia_habil_org('2026-11-27')='2026-11-27','sábado y domingo pasan al lunes');

select pg_temp.como(1);
select public.crear_organizacion('Tarjetas QA',2) as org \gset
select public.seleccionar_espacio(:'org');
select token from public.crear_invitacion_org(:'org','miembro',1) \gset inv_
select token from public.crear_invitacion_org(:'org','lectura',1) \gset invl_
reset role;
select pg_temp.como(2); select public.aceptar_invitacion_org(:'inv_token',2); select public.seleccionar_espacio(:'org'); reset role;
select pg_temp.como(3); select public.aceptar_invitacion_org(:'invl_token',2); select public.seleccionar_espacio(:'org'); reset role;
select id as m1 from public.espacio_miembros where espacio_id=:'org' and usuario_id='70000000-0000-4000-8000-000000000001' \gset

select pg_temp.como(1);
select public.crear_caja_org(:'org','Caja Principal','PYG',:'m1',true) as caja \gset
select public.registrar_movimiento_caja_org(:'org',gen_random_uuid(),'cobro',:'caja',5000000,'Fondo');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_tarjeta_org(%L,null,'Visa',1000000,25,5,0,'12345')$$,:'org')),'número de tarjeta: solo 4 dígitos');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_tarjeta_org(%L,null,'Visa',1000000,25,5,0,null,2000000)$$,:'org')),'saldo inicial no supera la línea');
select public.guardar_tarjeta_org(:'org',null,'Visa Oro',5000000,25,5,36,'4321',800000) as tj \gset
select pg_temp.check((select numero=1 and saldo_inicial=800000 and fecha_vencimiento > fecha_cierre and extract(dow from fecha_vencimiento) not in (0,6) from pg_temp.ciclo(:'tj')),'primer ciclo con saldo actual y vencimiento hábil posterior al cierre');
reset role;

-- Compras: Cargar y ver compra; no supera el disponible; Solo ver no compra
select pg_temp.como(2);
select public.registrar_compra_tarjeta_org(:'org',:'tj','Supermercado',1200000) as k1 \gset
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_compra_tarjeta_org(%L,%L,'Notebook',4000000)$$,:'org',:'tj')),'compra que supera el disponible se rechaza');
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_compra_tarjeta_org(%L,%L,'error')$$,:'org',:'k1')),'Cargar y ver no anula compras');
reset role;
select pg_temp.como(3);
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_compra_tarjeta_org(%L,%L,'X',1000)$$,:'org',:'tj')),'Solo ver no compra');
select pg_temp.check((select compras from public.org_deuda_cuotas where deuda_id=:'tj')=1200000,'Solo ver consulta ciclos');
select pg_temp.check(public.cerrar_ciclos_vencidos_org(:'org')=0,'cierre automático sin permiso no muta');
reset role;

-- Ajuste de compra con motivo y pago del ciclo desde la caja
select pg_temp.como(1);
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_compra_tarjeta_org(%L,%L,'  ',100)$$,:'org',:'k1')),'ajuste de compra exige motivo');
select public.ajustar_compra_tarjeta_org(:'org',:'k1','Ticket corregido',1000000);
select pg_temp.check((select compras from pg_temp.ciclo(:'tj'))=1000000,'ajuste de compra actualiza el ciclo');
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_cuota_deuda_org(%L,gen_random_uuid(),%L,2000000)$$,:'org',(pg_temp.ciclo(:'tj')).id)),'pago no supera el saldo del ciclo');
select public.pagar_cuota_deuda_org(:'org','71000000-0000-4000-8000-000000000001',(pg_temp.ciclo(:'tj')).id,600000) as pago1 \gset
select pg_temp.check(public.pagar_cuota_deuda_org(:'org','71000000-0000-4000-8000-000000000001',(pg_temp.ciclo(:'tj')).id,600000)=:'pago1','pago idempotente');
select pg_temp.check((select abonado from pg_temp.ciclo(:'tj'))=600000,'pago suma al ciclo');
reset role;
select pg_temp.check(pg_temp.saldo(:'caja')=4400000,'pago sale de la caja');

-- Ajustar y anular el pago con motivo mientras el ciclo está abierto
select pg_temp.como(1);
select public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),:'pago1','Monto real',700000) as pago2 \gset
select pg_temp.check((select abonado from pg_temp.ciclo(:'tj'))=700000 and (select monto from public.org_deuda_pagos where operacion_id=:'pago2')=700000,'ajuste del pago actualiza el ciclo');
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_movimiento_caja_org(%L,gen_random_uuid(),%L,'excede',5000000)$$,:'org',:'pago2')),'ajuste del pago no supera el saldo');
select public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),:'pago2','Pago duplicado');
select pg_temp.check((select abonado from pg_temp.ciclo(:'tj'))=0 and not exists(select 1 from public.org_deuda_pagos where deuda_id=:'tj'),'anular el pago lo saca del ciclo');
select public.pagar_cuota_deuda_org(:'org',gen_random_uuid(),(pg_temp.ciclo(:'tj')).id,300000) as pago3 \gset
reset role;
select pg_temp.check(pg_temp.saldo(:'caja')=4700000,'saldo de caja coherente tras ajustes');

-- Cierre: saldo 800.000 + 1.000.000 − 300.000 = 1.500.000; interés 36%/12 = 45.000
select pg_temp.como(1);
select pg_temp.check(public.cerrar_ciclo_tarjeta_org(:'org',:'tj') is not null,'cierre manual');
select pg_temp.check((select numero=2 and saldo_inicial=1545000 and compras=0 from pg_temp.ciclo(:'tj')),'saldo no pagado + interés pasan al ciclo 2');
select pg_temp.check((select interes=45000 and estado='cerrada' from public.org_deuda_cuotas where deuda_id=:'tj' and numero=1),'ciclo 1 cerrado con su interés');
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_movimiento_caja_org(%L,gen_random_uuid(),%L,'tarde')$$,:'org',:'pago3')),'pago de ciclo cerrado no se ajusta');
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_compra_tarjeta_org(%L,%L,'tarde')$$,:'org',:'k1')),'compra de ciclo cerrado no se ajusta');
-- Deshacer cierre con una compra nueva: vuelve al ciclo 1
select public.registrar_compra_tarjeta_org(:'org',:'tj','Farmacia',50000) as k2 \gset
select public.deshacer_cierre_tarjeta_org(:'org',:'tj');
select pg_temp.check((select numero=1 and compras=1050000 and interes=0 from pg_temp.ciclo(:'tj')) and (select cuota_id from public.org_deuda_compras where id=:'k2')=(pg_temp.ciclo(:'tj')).id,'deshacer cierre reabre el ciclo con sus compras');
select public.cerrar_ciclo_tarjeta_org(:'org',:'tj');
select public.pagar_cuota_deuda_org(:'org',gen_random_uuid(),(pg_temp.ciclo(:'tj')).id,100000);
select pg_temp.check(pg_temp.rechaza(format($$select public.deshacer_cierre_tarjeta_org(%L,%L)$$,:'org',:'tj')),'no se deshace un cierre si el ciclo nuevo tiene pagos');
reset role;

-- Cierre automático de ciclos atrasados (dos meses)
update public.org_deuda_cuotas set fecha_cierre = current_date - 40 where deuda_id = :'tj' and estado = 'pendiente';
select pg_temp.como(2);
select pg_temp.check(public.cerrar_ciclos_vencidos_org(:'org')>=1,'cierre automático de ciclos vencidos al cargar (Cargar y ver)');
reset role;
select pg_temp.como(1);
select pg_temp.check(public.cerrar_ciclos_vencidos_org(:'org')=0,'el cierre automático es idempotente');
select pg_temp.check((select fecha_cierre > current_date from pg_temp.ciclo(:'tj')),'queda un único ciclo abierto con cierre futuro');
select pg_temp.check((select count(*) from public.org_deuda_cuotas where deuda_id=:'tj' and estado='pendiente')=1,'nunca hay dos ciclos abiertos');
-- Edición: línea no menor al saldo; archivar exige saldo cero
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_tarjeta_org(%L,%L,'Visa Oro',1000,25,5)$$,:'org',:'tj')),'línea no menor al saldo');
select public.guardar_tarjeta_org(:'org',:'tj','Visa Oro Empresa',6000000,20,1,30,'4321');
select pg_temp.check((select titulo='Visa Oro Empresa' and linea_credito=6000000 and dia_cierre=20 from public.org_deudas where id=:'tj'),'edición de la tarjeta');
select pg_temp.check(pg_temp.rechaza(format($$select public.archivar_deuda_org(%L,%L)$$,:'org',:'tj')),'no se archiva una tarjeta con saldo');
reset role;
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_deuda_org(%L,gen_random_uuid(),%L)$$,:'org',:'tj')),'tarjetas no usan el pago de deudas fijas');
rollback;
