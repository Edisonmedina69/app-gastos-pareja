-- Etapa 1b: préstamos de cuota fija y flexibles en organización. Datos sintéticos; termina en rollback.
-- 1 admin · 2 Cargar y ver · 3 Solo ver
begin;
insert into auth.users(id,email) select ('72000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,'prestamo-'||i||'@example.invalid' from generate_series(1,3) i;
insert into auth.sessions(id,user_id) select id,id from auth.users where email like 'prestamo-%@example.invalid';
insert into public.org_piloto_usuarios values ('72000000-0000-4000-8000-000000000001');
create function pg_temp.como(i integer) returns void language plpgsql as $$
begin
 perform set_config('request.jwt.claims',jsonb_build_object('sub',('72000000-0000-4000-8000-'||lpad(i::text,12,'0')),'session_id',('72000000-0000-4000-8000-'||lpad(i::text,12,'0')),'role','authenticated')::text,true);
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
create function pg_temp.cuota(d uuid, n integer) returns public.org_deuda_cuotas language sql as $$ select * from public.org_deuda_cuotas where deuda_id=d and numero=n $$;

select pg_temp.como(1);
select public.crear_organizacion('Préstamos QA',2) as org \gset
select public.seleccionar_espacio(:'org');
select token from public.crear_invitacion_org(:'org','miembro',1) \gset inv_
select token from public.crear_invitacion_org(:'org','lectura',1) \gset invl_
reset role;
select pg_temp.como(2); select public.aceptar_invitacion_org(:'inv_token',2); select public.seleccionar_espacio(:'org'); reset role;
select pg_temp.como(3); select public.aceptar_invitacion_org(:'invl_token',2); select public.seleccionar_espacio(:'org'); reset role;
select id as m1 from public.espacio_miembros where espacio_id=:'org' and usuario_id='72000000-0000-4000-8000-000000000001' \gset

-- Validaciones del alta
select pg_temp.como(1);
select public.crear_caja_org(:'org','Caja Principal','PYG',:'m1',true) as caja \gset
select public.registrar_movimiento_caja_org(:'org',gen_random_uuid(),'cobro',:'caja',10000000,'Fondo');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_prestamo_org(%L,null,'Auto',false,1000000,12,'2026-01-31',12)$$,:'org'),'menos que el total'),'cuotas ya pagadas menores al total');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_prestamo_org(%L,null,'Auto',false,1000000,0,'2026-01-31')$$,:'org'),'entre 1 y 600'),'al menos una cuota');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_prestamo_org(%L,null,'Auto',false,1000000,12,'2026-01-31',0,24,1000000)$$,:'org'),'cargos deben ser menores'),'cargos menores a la cuota');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_prestamo_org(%L,null,'Auto',false,1000.5,12,'2026-01-31')$$,:'org'),'no admiten decimales'),'PYG sin decimales');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_prestamo_org(%L,null,'  ',false,1000000,12,'2026-01-31')$$,:'org'),'nombre del préstamo'),'nombre obligatorio');
reset role;
select pg_temp.como(3);
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_prestamo_org(%L,null,'Auto',false,1000000,12,'2026-01-31')$$,:'org'),'No tenés permiso'),'Solo ver no registra préstamos');
reset role;

-- Préstamo de cuota fija: 12 × 1.000.000, 2 ya pagadas, 24 % anual y 4.500 de seguro por cuota
select pg_temp.como(1);
select public.guardar_prestamo_org(:'org',null,'Préstamo Vehículo',false,1000000,12,'2026-01-31',2,24,4500) as pf \gset
select pg_temp.check((select count(*)=12 and count(*) filter (where estado='pagada' and abonado=1000000)=2 and bool_and(cargos=4500) from public.org_deuda_cuotas where deuda_id=:'pf'),'12 cuotas con 2 ya pagadas y cargos por cuota');
select pg_temp.check((pg_temp.cuota(:'pf',1)).fecha_vencimiento='2026-02-02' and (pg_temp.cuota(:'pf',2)).fecha_vencimiento='2026-03-02' and (pg_temp.cuota(:'pf',3)).fecha_vencimiento='2026-03-31','día 31 se recorta a fin de mes y pasa al día hábil');
select pg_temp.check((select bool_and(extract(dow from fecha_vencimiento) not in (0,6)) from public.org_deuda_cuotas where deuda_id=:'pf'),'ningún vencimiento cae en fin de semana');
select pg_temp.check((select tipo='prestamo_fijo' and tasa_interes=24 and dia_vencimiento=31 and fecha_vencimiento='2026-03-31' from public.org_deudas where id=:'pf'),'el préstamo vence en su primera cuota pendiente');
select pg_temp.check(not exists(select 1 from public.org_deuda_pagos where deuda_id=:'pf'),'cuotas ya pagadas no generan movimientos de caja');
reset role;

-- Pagos: orden, monto exacto, permisos e idempotencia
select pg_temp.como(2);
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_cuota_deuda_org(%L,gen_random_uuid(),%L,500000)$$,:'org',(pg_temp.cuota(:'pf',3)).id),'monto exacto'),'cuota fija no admite abonos parciales');
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_cuota_deuda_org(%L,gen_random_uuid(),%L,1000000)$$,:'org',(pg_temp.cuota(:'pf',4)).id),'cuota más antigua'),'las cuotas se pagan en orden');
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_cuota_deuda_org(%L,gen_random_uuid(),%L,1000000)$$,:'org',(pg_temp.cuota(:'pf',1)).id),'ya no admite pagos'),'una cuota ya pagada no admite pagos');
select public.pagar_cuota_deuda_org(:'org','73000000-0000-4000-8000-000000000001',(pg_temp.cuota(:'pf',3)).id,1000000) as p3 \gset
select pg_temp.check(public.pagar_cuota_deuda_org(:'org','73000000-0000-4000-8000-000000000001',(pg_temp.cuota(:'pf',3)).id,1000000)=:'p3','pago idempotente');
select pg_temp.check((pg_temp.cuota(:'pf',3)).estado='pagada' and (pg_temp.cuota(:'pf',3)).abonado=1000000,'la cuota saldada pasa a pagada (Cargar y ver)');
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_movimiento_caja_org(%L,gen_random_uuid(),%L,'error')$$,:'org',:'p3'),'No tenés permiso'),'Cargar y ver no anula pagos');
reset role;
select pg_temp.check(pg_temp.saldo(:'caja')=9000000,'el pago sale de la caja');
select pg_temp.check((select fecha_vencimiento=(pg_temp.cuota(:'pf',4)).fecha_vencimiento from public.org_deudas where id=:'pf'),'el vencimiento avanza a la cuota siguiente');
select pg_temp.check((select concepto='Pago cuota 3 · Préstamo Vehículo' from public.org_operaciones where id=:'p3'),'el movimiento indica cuota y préstamo');
select pg_temp.como(3);
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_cuota_deuda_org(%L,gen_random_uuid(),%L,1000000)$$,:'org',(pg_temp.cuota(:'pf',4)).id),'No tenés permiso'),'Solo ver no paga');
select pg_temp.check((select count(*) from public.org_deuda_cuotas where deuda_id=:'pf')=12,'Solo ver consulta las cuotas');
reset role;

-- Anular el pago de una cuota saldada: vuelve a pendiente y el vencimiento retrocede
select pg_temp.como(1);
select public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),:'p3','Pago duplicado');
select pg_temp.check((pg_temp.cuota(:'pf',3)).estado='pendiente' and (pg_temp.cuota(:'pf',3)).abonado=0 and not exists(select 1 from public.org_deuda_pagos where deuda_id=:'pf'),'anular el pago reabre la cuota');
select pg_temp.check((select fecha_vencimiento='2026-03-31' from public.org_deudas where id=:'pf'),'el vencimiento vuelve a la cuota reabierta');
reset role;
select pg_temp.check(pg_temp.saldo(:'caja')=10000000,'la anulación devuelve el dinero a la caja');

-- Cada tipo usa sus propias funciones
select pg_temp.como(1);
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_deuda_org(%L,gen_random_uuid(),%L)$$,:'org',:'pf'),'Deuda inexistente'),'préstamos no usan el pago de deudas fijas');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_deuda_org(%L,%L,'X',1000,'2026-12-01')$$,:'org',:'pf'),'Deuda inexistente'),'préstamos no se editan como deuda fija');
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_compra_tarjeta_org(%L,%L,'X',1000)$$,:'org',:'pf'),'Tarjeta inexistente'),'préstamos no reciben compras');
select public.guardar_deuda_org(:'org',null,'Internet',220000,'2026-12-30') as fijo \gset
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_prestamo_org(%L,%L,'X',false,1000,2,'2026-12-01')$$,:'org',:'fijo'),'Préstamo inexistente'),'guardar préstamo no convierte un gasto fijo');

-- Edición con pagos: solo cambia el nombre; sin pagos se regeneran las cuotas
select public.pagar_cuota_deuda_org(:'org',gen_random_uuid(),(pg_temp.cuota(:'pf',3)).id,1000000);
select public.guardar_prestamo_org(:'org',:'pf','Préstamo Vehículo Itaú',false,2000000,24,'2026-05-10');
select pg_temp.check((select titulo='Préstamo Vehículo Itaú' and monto=1000000 from public.org_deudas where id=:'pf') and (select count(*) from public.org_deuda_cuotas where deuda_id=:'pf')=12,'con pagos registrados solo cambia el nombre');

-- Crédito flexible: abonos parciales, sin interés ni cargos
select public.guardar_prestamo_org(:'org',null,'Préstamo de Juan',true,500000,3,'2026-12-10',0,30,1000) as px \gset
select public.guardar_prestamo_org(:'org',:'px','Préstamo de Juan',true,500000,4,'2026-12-10',0,30,1000);
select pg_temp.check((select count(*)=4 and bool_and(cargos=0) from public.org_deuda_cuotas where deuda_id=:'px') and (select tipo='prestamo_flexible' and tasa_interes=0 from public.org_deudas where id=:'px'),'sin pagos la edición regenera las cuotas; flexible sin interés ni cargos');
select public.pagar_cuota_deuda_org(:'org',gen_random_uuid(),(pg_temp.cuota(:'px',1)).id,300000) as f1 \gset
select pg_temp.check((pg_temp.cuota(:'px',1)).estado='pendiente' and (pg_temp.cuota(:'px',1)).abonado=300000,'abono parcial deja la cuota pendiente');
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_cuota_deuda_org(%L,gen_random_uuid(),%L,300000)$$,:'org',(pg_temp.cuota(:'px',1)).id),'supera el saldo'),'el abono no supera el saldo de la cuota');
select public.pagar_cuota_deuda_org(:'org',gen_random_uuid(),(pg_temp.cuota(:'px',1)).id,200000) as f2 \gset
select pg_temp.check((pg_temp.cuota(:'px',1)).estado='pagada','el segundo abono salda la cuota');
select public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),:'f2','Monto real',100000) as f3 \gset
select pg_temp.check((pg_temp.cuota(:'px',1)).estado='pendiente' and (pg_temp.cuota(:'px',1)).abonado=400000,'ajustar a menos reabre la cuota con el abono corregido');
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_movimiento_caja_org(%L,gen_random_uuid(),%L,'excede',900000)$$,:'org',:'f3'),'supera el saldo'),'el ajuste no supera el saldo de la cuota');
reset role;

-- Restricciones, mora y convivencia con tarjetas
select pg_temp.check(pg_temp.rechaza(format($$update public.org_deudas set debito_automatico=true, caja_debito_id=%L where id=%L$$,:'caja',:'pf'),'org_deudas_prestamo_check'),'los préstamos no usan débito automático');
update public.org_deuda_cuotas set fecha_vencimiento = current_date - 10 where deuda_id = :'px' and numero = 1;
select pg_temp.como(1);
select public.cerrar_ciclos_vencidos_org(:'org');
select pg_temp.check((pg_temp.cuota(:'px',1)).estado='pendiente' and (pg_temp.cuota(:'px',1)).fecha_vencimiento < current_date,'el cierre de tarjetas no toca préstamos; la cuota vencida queda en mora');
select public.guardar_tarjeta_org(:'org',null,'Visa',5000000,25,5,0,null,100000) as tj \gset
select public.pagar_cuota_deuda_org(:'org',gen_random_uuid(),(select id from public.org_deuda_cuotas where deuda_id=:'tj'),50000) as tp \gset
select public.cerrar_ciclo_tarjeta_org(:'org',:'tj');
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_movimiento_caja_org(%L,gen_random_uuid(),%L,'tarde')$$,:'org',:'tp'),'ya cerró'),'el pago de un ciclo de tarjeta cerrado sigue sin ajustarse');
select pg_temp.check((select concepto='Pago tarjeta · Visa' from public.org_operaciones where id=:'tp'),'el pago de tarjeta conserva su concepto');
select public.archivar_deuda_org(:'org',:'px');
select pg_temp.check((select not activa from public.org_deudas where id=:'px'),'un préstamo se puede eliminar (queda archivado con su historial)');
reset role;
rollback;
