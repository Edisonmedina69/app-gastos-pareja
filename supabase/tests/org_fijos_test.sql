-- Etapa 1c: medio de pago y pago del mes de gastos fijos en organización. Datos sintéticos; termina en rollback.
-- 1 admin · 2 Cargar y ver · 3 Solo ver
begin;
insert into auth.users(id,email) select ('74000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,'fijo-'||i||'@example.invalid' from generate_series(1,3) i;
insert into auth.sessions(id,user_id) select id,id from auth.users where email like 'fijo-%@example.invalid';
insert into public.org_piloto_usuarios values ('74000000-0000-4000-8000-000000000001');
create function pg_temp.como(i integer) returns void language plpgsql as $$
begin
 perform set_config('request.jwt.claims',jsonb_build_object('sub',('74000000-0000-4000-8000-'||lpad(i::text,12,'0')),'session_id',('74000000-0000-4000-8000-'||lpad(i::text,12,'0')),'role','authenticated')::text,true);
 perform set_config('request.headers','{"x-app-version":"2"}',true);
 perform set_config('role','authenticated',true);
end $$;
create function pg_temp.check(ok boolean,msg text) returns void language plpgsql as $$
begin if ok is not true then raise exception 'FALLO %',msg; end if; raise notice 'OK %',msg; end $$;
-- Rechazo esperado con su motivo (fragmento del mensaje), no cualquier error.
create function pg_temp.rechaza(sentencia text, motivo text) returns boolean language plpgsql as $$
begin execute sentencia; return false;
exception when others then
  if position(motivo in sqlerrm) = 0 then raise notice 'Motivo inesperado: %', sqlerrm; return false; end if;
  return true;
end $$;
grant execute on function pg_temp.como(integer),pg_temp.check(boolean,text),pg_temp.rechaza(text,text) to authenticated,anon;
create function pg_temp.saldo(c uuid) returns numeric language sql as $$ select coalesce(sum(importe_firmado),0) from public.org_apuntes where cuenta_id=c $$;
create function pg_temp.deuda(d uuid) returns public.org_deudas language sql as $$ select * from public.org_deudas where id=d $$;

select pg_temp.como(1);
select public.crear_organizacion('Fijos QA',2) as org \gset
select public.seleccionar_espacio(:'org');
select token from public.crear_invitacion_org(:'org','miembro',1) \gset inv_
select token from public.crear_invitacion_org(:'org','lectura',1) \gset invl_
reset role;
select pg_temp.como(2); select public.aceptar_invitacion_org(:'inv_token',2); select public.seleccionar_espacio(:'org'); reset role;
select pg_temp.como(3); select public.aceptar_invitacion_org(:'invl_token',2); select public.seleccionar_espacio(:'org'); reset role;
select id as m1 from public.espacio_miembros where espacio_id=:'org' and usuario_id='74000000-0000-4000-8000-000000000001' \gset
select id as m2 from public.espacio_miembros where espacio_id=:'org' and usuario_id='74000000-0000-4000-8000-000000000002' \gset

select pg_temp.como(1);
select public.crear_caja_org(:'org','Caja Principal','PYG',:'m1',true) as caja \gset
select public.crear_caja_org(:'org','Caja de Edison','PYG',:'m2',false) as caja2 \gset
select public.registrar_movimiento_caja_org(:'org',gen_random_uuid(),'cobro',:'caja',5000000,'Fondo');
select public.registrar_movimiento_caja_org(:'org',gen_random_uuid(),'cobro',:'caja2',1000000,'Fondo');
select public.guardar_deuda_org(:'org',null,'Internet de oficina',220000,current_date + 5) as fijo \gset
select public.guardar_deuda_org(:'org',null,'Agua',80000,current_date + 8) as agua \gset
select pg_temp.check((pg_temp.deuda(:'fijo')).medio_codigo='transferencia' and (pg_temp.deuda(:'fijo')).tipo_cuenta is null,'un gasto fijo nuevo usa transferencia sin datos de cuenta');

-- Medio de pago y datos de cuenta
select public.actualizar_medio_pago_deuda_org(:'org',:'fijo','transferencia','alias','  tigo.oficina  ','999','Nadie','1');
select pg_temp.check((select tipo_cuenta='alias' and alias_cuenta='tigo.oficina' and nro_cuenta is null and nombre_titular is null and ci_titular is null from public.org_deudas where id=:'fijo'),'alias guardado sin datos de otro tipo de cuenta');
select public.actualizar_medio_pago_deuda_org(:'org',:'fijo','transferencia','nro_cuenta',null,'001-123456-00','Tigo S.A.','80012345');
select pg_temp.check((select tipo_cuenta='nro_cuenta' and alias_cuenta is null and nro_cuenta='001-123456-00' and nombre_titular='Tigo S.A.' and ci_titular='80012345' from public.org_deudas where id=:'fijo'),'número de cuenta con titular y CI');
select public.actualizar_medio_pago_deuda_org(:'org',:'agua','efectivo','alias','no.se.guarda');
select pg_temp.check((select medio_codigo='efectivo' and tipo_cuenta is null and alias_cuenta is null from public.org_deudas where id=:'agua'),'en efectivo no se guardan datos de cuenta');
select pg_temp.check(pg_temp.rechaza(format($$select public.actualizar_medio_pago_deuda_org(%L,%L,'cheque_inventado')$$,:'org',:'fijo'),'Medio de pago no disponible'),'medio fuera del catálogo rechazado');
select pg_temp.check(pg_temp.rechaza(format($$select public.actualizar_medio_pago_deuda_org(%L,%L,'transferencia','cbu')$$,:'org',:'fijo'),'Tipo de cuenta inválido'),'tipo de cuenta inválido rechazado');
select pg_temp.check(pg_temp.rechaza(format($$select public.actualizar_medio_pago_deuda_org(%L,%L,'transferencia','alias',repeat('a',121))$$,:'org',:'fijo'),'demasiado largos'),'datos de cuenta con límite de largo');
select public.guardar_tarjeta_org(:'org',null,'Visa',5000000,25,5) as tj \gset
select public.guardar_prestamo_org(:'org',null,'Préstamo Vehículo',false,1000000,12,current_date + 10) as pf \gset
select public.actualizar_medio_pago_deuda_org(:'org',:'tj','transferencia','alias','visa.pagos');
select public.actualizar_medio_pago_deuda_org(:'org',:'pf','transferencia','nro_cuenta',null,'222-1','Banco','800');
select pg_temp.check((pg_temp.deuda(:'tj')).alias_cuenta='visa.pagos' and (pg_temp.deuda(:'pf')).nro_cuenta='222-1','tarjetas y préstamos también guardan su medio de pago');
reset role;
select pg_temp.como(3);
select pg_temp.check(pg_temp.rechaza(format($$select public.actualizar_medio_pago_deuda_org(%L,%L,'efectivo')$$,:'org',:'fijo'),'No tenés permiso'),'Solo ver no edita el medio de pago');
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_deuda_org(%L,gen_random_uuid(),%L)$$,:'org',:'fijo'),'No tenés permiso'),'Solo ver no paga');
select pg_temp.check((select count(*) from public.org_deudas where espacio_id=:'org' and medio_codigo is not null)>=4,'Solo ver consulta los medios de pago');
reset role;

-- Pago del mes con el monto real de la factura, desde la caja elegida (Cargar y ver)
select pg_temp.como(2);
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_deuda_org(%L,gen_random_uuid(),%L,%L,null,null,null,0)$$,:'org',:'fijo',:'caja2'),'mayor a cero'),'monto real mayor a cero');
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_deuda_org(%L,gen_random_uuid(),%L,%L,null,null,null,1000.5)$$,:'org',:'fijo',:'caja2'),'no admiten decimales'),'monto real en PYG sin decimales');
select public.pagar_deuda_org(:'org','75000000-0000-4000-8000-000000000001',:'fijo',:'caja2',null,null,null,245000) as p1 \gset
select pg_temp.check(public.pagar_deuda_org(:'org','75000000-0000-4000-8000-000000000001',:'fijo',:'caja2',null,null,null,245000)=:'p1','pago idempotente');
select pg_temp.check((select medio_codigo='transferencia' and concepto='Internet de oficina' from public.org_operaciones where id=:'p1'),'sin medio indicado usa el habitual del gasto fijo');
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_deuda_org(%L,gen_random_uuid(),%L,%L,null,null,null,245000)$$,:'org',:'fijo',:'caja2'),'ya se pagó este mes'),'un solo pago por mes');
select public.pagar_deuda_org(:'org',gen_random_uuid(),:'agua',:'caja','transferencia') as p2 \gset
select pg_temp.check((select medio_codigo='transferencia' from public.org_operaciones where id=:'p2'),'el medio elegido al pagar reemplaza al habitual');
reset role;
select pg_temp.check(pg_temp.saldo(:'caja2')=755000,'el monto real sale de la caja elegida');
select pg_temp.check(pg_temp.saldo(:'caja')=4920000,'sin monto se paga el estimado');
select pg_temp.check((pg_temp.deuda(:'fijo')).monto=220000 and (pg_temp.deuda(:'fijo')).debito_movimiento_id=:'p1','el estimado del gasto fijo no cambia y el pago marca el mes');

-- Anular el pago devuelve el dinero y reabre el mes
select pg_temp.como(1);
select (pg_temp.deuda(:'fijo')).fecha_vencimiento as venc_pagado \gset
select public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),:'p1','Factura duplicada');
select pg_temp.check((pg_temp.deuda(:'fijo')).debito_movimiento_id is null and (pg_temp.deuda(:'fijo')).fecha_vencimiento < :'venc_pagado'::date,'anular el pago reabre el mes del gasto fijo');
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_deuda_org(%L,gen_random_uuid(),%L)$$,:'org',:'tj'),'Deuda inexistente'),'el pago de fijos sigue sin operar tarjetas');
select public.archivar_deuda_org(:'org',:'agua');
select pg_temp.check(pg_temp.rechaza(format($$select public.actualizar_medio_pago_deuda_org(%L,%L,'efectivo')$$,:'org',:'agua'),'archivada'),'una deuda archivada no cambia su medio de pago');
reset role;
select pg_temp.check(pg_temp.saldo(:'caja2')=1000000,'la anulación devuelve el monto real a la caja');
rollback;
