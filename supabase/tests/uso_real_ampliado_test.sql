-- Escenario ampliado de uso real con datos inventados: préstamos, tarjetas, pagos de deudas, previsiones,
-- sueldos, avisos, cuentas en otra moneda y equipo. Corre en Postgres efímero (run_uso_real.py --ampliado).
-- Usuarios ficticios: 1 Edison (admin) · 2 Bianca (miembro) · 3 Cristian (miembro) · 4 Contador · 5 Solo ver · 6 Externo · 7 Superadmin
\set ON_ERROR_STOP 0
insert into auth.users(id,email)
  select ('7e000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,'qa-amp-'||i||'@example.invalid' from generate_series(1,7) i;
insert into auth.sessions(id,user_id) select id,id from auth.users where email like 'qa-amp-%';
insert into public.org_piloto_usuarios select id from auth.users where email like 'qa-amp-%';
insert into public.perfiles(id,nombre,rol) values('7e000000-0000-4000-8000-000000000007','Soporte QA','superadmin') on conflict (id) do update set rol='superadmin';

create function pg_temp.u(i integer) returns uuid language sql immutable as $$ select ('7e000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid $$;
create function pg_temp.como(i integer) returns void language plpgsql as $$
begin
  perform set_config('role','none',false);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',pg_temp.u(i),'session_id',pg_temp.u(i),'role','authenticated')::text,false);
  perform set_config('request.headers','{"x-app-version":"2"}',false);
  perform set_config('role','authenticated',false);
end $$;
create function pg_temp.check(ok boolean,msg text) returns void language plpgsql as $$
begin if ok is true then raise notice 'OK %',msg; else raise notice 'FALLO %',msg; end if; end $$;
create function pg_temp.rechaza(sentencia text, motivo text default '') returns boolean language plpgsql as $$
begin execute sentencia; return false;
exception when others then
  if motivo <> '' and position(lower(motivo) in lower(sqlerrm)) = 0 then raise notice 'Motivo inesperado: %', sqlerrm; return false; end if;
  return true;
end $$;
create function pg_temp.saldo(c uuid) returns numeric language sql security definer as $$ select coalesce(sum(importe_firmado),0) from public.org_apuntes where cuenta_id=c $$;
create function pg_temp.miembro(org uuid, i integer) returns uuid language sql security definer as $$ select id from public.espacio_miembros where espacio_id=org and usuario_id=pg_temp.u(i) $$;
create function pg_temp.cuota(d uuid, n integer) returns public.org_deuda_cuotas language sql security definer as $$ select * from public.org_deuda_cuotas where deuda_id=d and numero=n $$;
create function pg_temp.ciclo(d uuid) returns public.org_deuda_cuotas language sql security definer as $$ select * from public.org_deuda_cuotas where deuda_id=d and estado='pendiente' order by numero desc limit 1 $$;
create function pg_temp.deuda(d uuid) returns public.org_deudas language sql security definer as $$ select * from public.org_deudas where id=d $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ============ Preparación: organización con cajas, roles y fondos ============
select pg_temp.como(1);
select public.crear_organizacion('QA Ampliado',2) as org \gset
select public.seleccionar_espacio(:'org');
select token from public.crear_invitacion_org(:'org','miembro',2) \gset inv_
select token from public.crear_invitacion_org(:'org','contador',1) \gset invc_
select token from public.crear_invitacion_org(:'org','lectura',1) \gset invl_
select pg_temp.como(2); select public.aceptar_invitacion_org(:'inv_token',2); select public.seleccionar_espacio(:'org');
select pg_temp.como(3); select public.aceptar_invitacion_org(:'inv_token',2); select public.seleccionar_espacio(:'org');
select pg_temp.como(4); select public.aceptar_invitacion_org(:'invc_token',2); select public.seleccionar_espacio(:'org');
select pg_temp.como(5); select public.aceptar_invitacion_org(:'invl_token',2); select public.seleccionar_espacio(:'org');
select pg_temp.como(1);
select pg_temp.miembro(:'org',1) as m_edi \gset
select pg_temp.miembro(:'org',2) as m_bia \gset
select pg_temp.miembro(:'org',3) as m_cri \gset
select public.crear_caja_org(:'org','Caja Principal','PYG',:'m_edi',true) as c_pri \gset
select public.crear_caja_org(:'org','Caja de Bianca','PYG',:'m_bia',false) as c_bia \gset
select public.crear_caja_org(:'org','Caja de Cristian','PYG',:'m_cri',false) as c_cri \gset
select public.registrar_movimiento_caja_org(:'org',gen_random_uuid(),'cobro',:'c_pri',20000000,'Fondo inicial (QA)');
select public.registrar_movimiento_caja_org(:'org',gen_random_uuid(),'cobro',:'c_bia',2000000,'Fondo Bianca (QA)');

-- ============ P · Préstamos ============
-- P1 Préstamo bancario de cuota fija: 12 × 1.000.000, 2 ya pagadas, 24 % anual, 4.500 de seguro por cuota
select public.guardar_prestamo_org(:'org',null,'QA Préstamo banco',false,1000000,12,current_date + 10,2,24,4500) as pf \gset
select pg_temp.check((select count(*)=12 and count(*) filter (where estado='pagada')=2 and bool_and(cargos=4500) from public.org_deuda_cuotas where deuda_id=:'pf'),'P1 12 cuotas, 2 ya pagadas, seguro por cuota');
select pg_temp.check((select bool_and(extract(dow from fecha_vencimiento) not in (0,6)) from public.org_deuda_cuotas where deuda_id=:'pf'),'P1 ningún vencimiento en fin de semana');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_prestamo_org(%L,null,'X',false,1000.5,12,current_date)$$,:'org'),'decimales'),'P1 guaraníes sin decimales');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_prestamo_org(%L,null,'X',false,1000000,0,current_date)$$,:'org'),'entre 1 y 600'),'P1 al menos una cuota');
-- Pagos: Bianca (miembro) paga desde su caja; reglas de orden y monto
select pg_temp.como(2);
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_cuota_deuda_org(%L,gen_random_uuid(),%L,500000,%L)$$,:'org',(pg_temp.cuota(:'pf',3)).id,:'c_bia'),'monto exacto'),'P2 la cuota fija no admite pago parcial');
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_cuota_deuda_org(%L,gen_random_uuid(),%L,1000000,%L)$$,:'org',(pg_temp.cuota(:'pf',4)).id,:'c_bia'),'más antigua'),'P2 no se salta cuotas');
select public.pagar_cuota_deuda_org(:'org','7e100000-0000-4000-8000-000000000001',(pg_temp.cuota(:'pf',3)).id,1000000,:'c_bia') as pf3 \gset
select pg_temp.check(public.pagar_cuota_deuda_org(:'org','7e100000-0000-4000-8000-000000000001',(pg_temp.cuota(:'pf',3)).id,1000000,:'c_bia')=:'pf3','P2 reintento del pago no duplica');
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_cuota_deuda_org(%L,gen_random_uuid(),%L,1000000,%L)$$,:'org',(pg_temp.cuota(:'pf',3)).id,:'c_bia'),''),'P2 cuota pagada no se vuelve a pagar');
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_movimiento_caja_org(%L,gen_random_uuid(),%L,'error')$$,:'org',:'pf3'),'permiso'),'P2 miembro no anula pagos');
reset role;
select pg_temp.check(pg_temp.saldo(:'c_bia')=1000000,'P2 el pago sale de la caja de Bianca');
select pg_temp.check((pg_temp.cuota(:'pf',3)).estado='pagada' and (pg_temp.deuda(:'pf')).fecha_vencimiento=(pg_temp.cuota(:'pf',4)).fecha_vencimiento,'P2 cuota pagada y vencimiento avanza');
select pg_temp.como(5);
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_cuota_deuda_org(%L,gen_random_uuid(),%L,1000000)$$,:'org',(pg_temp.cuota(:'pf',4)).id),'permiso'),'P2 Solo ver no paga');
select pg_temp.check((select count(*) from public.org_deuda_cuotas where deuda_id=:'pf')=12,'P2 Solo ver consulta las cuotas');
-- Anulación por el contador: reabre la cuota y devuelve el dinero
select pg_temp.como(4);
select public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),:'pf3','Pago duplicado en el banco');
reset role;
select pg_temp.check((pg_temp.cuota(:'pf',3)).estado='pendiente' and pg_temp.saldo(:'c_bia')=2000000,'P3 anular el pago reabre la cuota y devuelve el dinero');
select pg_temp.check((pg_temp.deuda(:'pf')).fecha_vencimiento=(pg_temp.cuota(:'pf',3)).fecha_vencimiento,'P3 el vencimiento vuelve a la cuota reabierta');
-- Edición con pagos: solo cambia el nombre
select pg_temp.como(1);
select public.pagar_cuota_deuda_org(:'org',gen_random_uuid(),(pg_temp.cuota(:'pf',3)).id,1000000,:'c_pri');
select public.guardar_prestamo_org(:'org',:'pf','QA Préstamo banco Itaú',false,2000000,24,current_date + 40);
select pg_temp.check((pg_temp.deuda(:'pf')).titulo='QA Préstamo banco Itaú' and (select count(*) from public.org_deuda_cuotas where deuda_id=:'pf')=12 and (pg_temp.deuda(:'pf')).monto=1000000,'P4 con pagos solo se renombra, las cuotas no cambian');
select pg_temp.check(pg_temp.rechaza(format($$select public.archivar_deuda_org(%L,%L)$$,:'org',:'pf'),'cuotas pendientes'),'P5 préstamo con cuotas pendientes no se elimina');
-- P6 Préstamo flexible familiar: abonos parciales
select public.guardar_prestamo_org(:'org',null,'QA Préstamo de papá',true,500000,2,current_date + 15) as px \gset
select public.pagar_cuota_deuda_org(:'org',gen_random_uuid(),(pg_temp.cuota(:'px',1)).id,300000,:'c_pri') as px1 \gset
select pg_temp.check((pg_temp.cuota(:'px',1)).estado='pendiente' and (pg_temp.cuota(:'px',1)).abonado=300000,'P6 abono parcial deja la cuota pendiente');
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_cuota_deuda_org(%L,gen_random_uuid(),%L,300000,%L)$$,:'org',(pg_temp.cuota(:'px',1)).id,:'c_pri'),'supera'),'P6 el abono no supera el saldo de la cuota');
select public.pagar_cuota_deuda_org(:'org',gen_random_uuid(),(pg_temp.cuota(:'px',1)).id,200000,:'c_pri');
select public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),:'px1','Monto real',250000) as px1b \gset
select pg_temp.check((pg_temp.cuota(:'px',1)).estado='pendiente' and (pg_temp.cuota(:'px',1)).abonado=450000,'P6 ajustar un abono recalcula la cuota');
select public.pagar_cuota_deuda_org(:'org',gen_random_uuid(),(pg_temp.cuota(:'px',1)).id,50000,:'c_pri');
select public.pagar_cuota_deuda_org(:'org',gen_random_uuid(),(pg_temp.cuota(:'px',2)).id,500000,:'c_pri');
select pg_temp.check((select bool_and(estado='pagada') from public.org_deuda_cuotas where deuda_id=:'px'),'P6 flexible saldado por completo');
select public.archivar_deuda_org(:'org',:'px');
select pg_temp.check(not (pg_temp.deuda(:'px')).activa,'P6 préstamo saldado se elimina (queda archivado)');
-- P7 Cruces entre tipos
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_deuda_org(%L,gen_random_uuid(),%L)$$,:'org',:'pf')),'P7 un préstamo no se paga como deuda fija');
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_compra_tarjeta_org(%L,%L,'X',1000)$$,:'org',:'pf')),'P7 un préstamo no recibe compras');

-- ============ T · Tarjetas de crédito ============
select public.guardar_tarjeta_org(:'org',null,'QA Visa Empresa',5000000,25,5,36,'4321',800000) as tj \gset
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_tarjeta_org(%L,null,'X',1000000,25,5,0,'12345')$$,:'org')),'T1 número: solo 4 dígitos');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_tarjeta_org(%L,null,'X',1000000,25,5,0,null,2000000)$$,:'org')),'T1 saldo inicial no supera la línea');
select pg_temp.check((select numero=1 and saldo_inicial=800000 and fecha_vencimiento > fecha_cierre from pg_temp.ciclo(:'tj')),'T1 primer ciclo con saldo inicial y vencimiento posterior al cierre');
select pg_temp.como(3);
select public.registrar_compra_tarjeta_org(:'org',:'tj','Hosting anual',1200000) as k1 \gset
select public.registrar_compra_tarjeta_org(:'org',:'tj','Licencias',300000) as k2 \gset
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_compra_tarjeta_org(%L,%L,'Notebook',4000000)$$,:'org',:'tj')),'T2 compra mayor al disponible se rechaza');
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_compra_tarjeta_org(%L,%L,'error')$$,:'org',:'k1')),'T2 miembro no anula compras');
select pg_temp.como(5);
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_compra_tarjeta_org(%L,%L,'X',1000)$$,:'org',:'tj')),'T2 Solo ver no compra');
select pg_temp.como(1);
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_compra_tarjeta_org(%L,%L,'  ',100)$$,:'org',:'k1')),'T3 ajustar compra exige motivo');
select public.ajustar_compra_tarjeta_org(:'org',:'k1','Ticket corregido',1000000);
select public.ajustar_compra_tarjeta_org(:'org',:'k2','Compra cancelada');
select pg_temp.check((pg_temp.ciclo(:'tj')).compras=1000000,'T3 ajustes y anulación actualizan las compras del ciclo');
reset role; select pg_temp.saldo(:'c_pri') as pri_t0 \gset
select pg_temp.como(1);
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_cuota_deuda_org(%L,gen_random_uuid(),%L,2000000)$$,:'org',(pg_temp.ciclo(:'tj')).id)),'T4 el pago no supera el saldo del ciclo');
select public.pagar_cuota_deuda_org(:'org','7e200000-0000-4000-8000-000000000001',(pg_temp.ciclo(:'tj')).id,300000) as tp1 \gset
select pg_temp.check(public.pagar_cuota_deuda_org(:'org','7e200000-0000-4000-8000-000000000001',(pg_temp.ciclo(:'tj')).id,300000)=:'tp1','T4 pago de tarjeta idempotente');
reset role;
select pg_temp.check(pg_temp.saldo(:'c_pri')=:pri_t0 - 300000 and (pg_temp.ciclo(:'tj')).abonado=300000,'T4 el pago sale de la caja y suma al ciclo');
-- Cierre: 800.000 + 1.000.000 − 300.000 = 1.500.000; interés 36 % / 12 = 45.000
select pg_temp.como(1);
select pg_temp.check(public.cerrar_ciclo_tarjeta_org(:'org',:'tj') is not null,'T5 cierre manual del ciclo');
select pg_temp.check((select numero=2 and saldo_inicial=1545000 from pg_temp.ciclo(:'tj')),'T5 saldo no pagado + interés (45.000) pasan al ciclo 2');
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_movimiento_caja_org(%L,gen_random_uuid(),%L,'tarde')$$,:'org',:'tp1')),'T5 pago de ciclo cerrado no se ajusta');
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_compra_tarjeta_org(%L,%L,'tarde')$$,:'org',:'k1')),'T5 compra de ciclo cerrado no se ajusta');
select public.registrar_compra_tarjeta_org(:'org',:'tj','Farmacia',50000);
select public.deshacer_cierre_tarjeta_org(:'org',:'tj');
select pg_temp.check((select numero=1 and compras=1050000 and interes=0 from pg_temp.ciclo(:'tj')),'T6 deshacer cierre reabre el ciclo 1 con la compra nueva');
select public.cerrar_ciclo_tarjeta_org(:'org',:'tj');
select public.pagar_cuota_deuda_org(:'org',gen_random_uuid(),(pg_temp.ciclo(:'tj')).id,100000);
select pg_temp.check(pg_temp.rechaza(format($$select public.deshacer_cierre_tarjeta_org(%L,%L)$$,:'org',:'tj')),'T6 no se deshace un cierre si el ciclo nuevo tiene pagos');
reset role;
update public.org_deuda_cuotas set fecha_cierre = current_date - 40 where deuda_id = :'tj' and estado = 'pendiente';  -- fixture: ciclo atrasado
select pg_temp.como(3);
select pg_temp.check(public.cerrar_ciclos_vencidos_org(:'org')>=1,'T7 cierre automático de ciclos vencidos');
select pg_temp.check(public.cerrar_ciclos_vencidos_org(:'org')=0,'T7 el cierre automático es idempotente');
select pg_temp.check((select count(*) from public.org_deuda_cuotas where deuda_id=:'tj' and estado='pendiente')=1,'T7 nunca hay dos ciclos abiertos');
select pg_temp.como(1);
select pg_temp.check(pg_temp.rechaza(format($$select public.archivar_deuda_org(%L,%L)$$,:'org',:'tj'),'saldo'),'T8 tarjeta con saldo no se elimina');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_tarjeta_org(%L,%L,'QA Visa Empresa',1000,25,5)$$,:'org',:'tj')),'T8 la línea no baja del saldo usado');
select public.guardar_tarjeta_org(:'org',null,'QA Mastercard sin uso',2000000,10,20) as tj2 \gset
select public.archivar_deuda_org(:'org',:'tj2');
select pg_temp.check(not (pg_temp.deuda(:'tj2')).activa,'T8 tarjeta sin saldo se elimina');
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_deuda_org(%L,gen_random_uuid(),%L)$$,:'org',:'tj')),'T9 una tarjeta no se paga como deuda fija');

-- ============ D · Deudas fijas y pagos ============
select public.guardar_deuda_org(:'org',null,'QA Internet oficina',220000,current_date + 5) as fijo \gset
select public.actualizar_medio_pago_deuda_org(:'org',:'fijo','transferencia','alias','  qa.internet  ');
select pg_temp.check((pg_temp.deuda(:'fijo')).fecha_vencimiento=current_date + 5,'D1 deuda fija creada');
select pg_temp.como(2);
select public.pagar_deuda_org(:'org',gen_random_uuid(),:'fijo') as fp \gset
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_deuda_org(%L,gen_random_uuid(),%L)$$,:'org',:'fijo')),'D2 no se paga dos veces en el mes');
reset role;
select pg_temp.check((pg_temp.deuda(:'fijo')).fecha_vencimiento=(current_date + 5 + interval '1 month')::date,'D2 el pago avanza el vencimiento un mes');
select pg_temp.como(1);
select public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),:'fp','Pagado por error');
select pg_temp.check((pg_temp.deuda(:'fijo')).fecha_vencimiento=current_date + 5,'D3 anular el pago restaura el vencimiento');
select public.guardar_deuda_org(:'org',null,'QA Hosting',320000,current_date,true,:'c_cri') as deb \gset
select public.registrar_movimiento_caja_org(:'org',gen_random_uuid(),'cobro',:'c_cri',400000,'Fondo Cristian (QA)');
select public.debitar_deuda_org(:'org',gen_random_uuid(),:'deb');
select public.reponer_deuda_org(:'org',gen_random_uuid(),:'deb');
select pg_temp.como(3);
select public.confirmar_recepcion_deuda_org(:'org',gen_random_uuid(),:'deb');
reset role;
select pg_temp.check((pg_temp.deuda(:'deb')).estado_reposicion='Recibido' and pg_temp.saldo(:'c_cri')=400000,'D4 débito automático, reposición y recepción dejan a Cristian íntegro');
select pg_temp.como(1);
select public.archivar_deuda_org(:'org',:'fijo');
select pg_temp.check(not (pg_temp.deuda(:'fijo')).activa,'D5 una deuda fija sin pagos pendientes se elimina');

-- ============ V · Previsiones (presupuestos) ============
select public.guardar_prevision_org(:'org',null,'QA Viáticos',1000000) as pv \gset
select pg_temp.como(3);
select public.registrar_gasto_prevision_org(:'org',gen_random_uuid(),:'pv',:'c_cri',300000,'Combustible') as vg1 \gset
select pg_temp.como(1);
select public.registrar_gasto_prevision_org(:'org',gen_random_uuid(),:'pv',:'c_pri',800000,'Hotel') as vg2 \gset
select public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),:'vg2','Precio real',650000);
reset role;
select pg_temp.check((select coalesce(sum(-a.importe_base_firmado),0) from public.org_prevision_gastos pg join public.org_apuntes a on a.operacion_id=pg.operacion_id
   join public.org_movimientos_caja m on m.id=pg.operacion_id where pg.prevision_id=:'pv' and not m.anulado)=950000,'V1 la previsión consume 300.000 + 650.000 (el ajuste reemplaza al original)');
select pg_temp.como(5);
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_gasto_prevision_org(%L,gen_random_uuid(),%L,%L,1000,'X')$$,:'org',:'pv',:'c_pri')),'V2 Solo ver no carga gastos de previsión');
select pg_temp.como(1);
select public.archivar_prevision_org(:'org',:'pv');
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_gasto_prevision_org(%L,gen_random_uuid(),%L,%L,1000,'X')$$,:'org',:'pv',:'c_pri')),'V3 previsión archivada no recibe gastos');

-- ============ S · Sueldos e ingresos programados ============
select public.guardar_ingreso_programado_org(:'org',null,'QA Sueldo Bianca',4000000,1,:'c_bia',pg_temp.u(2),'Sueldo',false,'anterior',350000,'Descuento cuota') as s1 \gset
reset role; select pg_temp.saldo(:'c_bia') as bia_s0 \gset
select pg_temp.como(1);
select public.acreditar_ingreso_programado_org(:'org','7e300000-0000-4000-8000-000000000001',:'s1') as sop \gset
select pg_temp.check(public.acreditar_ingreso_programado_org(:'org','7e300000-0000-4000-8000-000000000001',:'s1')=:'sop','S1 acreditar el sueldo es idempotente');
select pg_temp.check(pg_temp.rechaza(format($$select public.acreditar_ingreso_programado_org(%L,gen_random_uuid(),%L)$$,:'org',:'s1')),'S1 el sueldo no se acredita dos veces en el mes');
reset role;
select pg_temp.check(pg_temp.saldo(:'c_bia')=:bia_s0 + 4000000 - 350000,'S1 sueldo menos descuento entra a la caja de Bianca');
select pg_temp.como(1);
select public.archivar_ingreso_programado_org(:'org',:'s1');
select pg_temp.check(public.acreditar_ingresos_programados_org(:'org')=0,'S2 un ingreso archivado no se acredita');

-- ============ A · Avisos ============
select public.guardar_deuda_org(:'org',null,'QA Luz',150000,current_date + 1) as luz \gset
select pg_temp.check(public.generar_avisos_org(:'org')>=1,'A1 se generan avisos de vencimientos');
select pg_temp.check(public.generar_avisos_org(:'org')=0,'A1 generar avisos dos veces no los duplica');
select pg_temp.como(5);
select pg_temp.check((select count(*) from public.org_avisos where espacio_id=:'org')>=1,'A2 Solo ver ve los avisos');
select pg_temp.check(public.marcar_avisos_leidos_org(:'org')>=1,'A2 marcar avisos como leídos');
select pg_temp.como(6);
select public.crear_organizacion('QA Externa ampliada',2) as ext \gset
select public.seleccionar_espacio(:'ext');
select pg_temp.check((select count(*) from public.org_avisos)=0 and (select count(*) from public.org_deudas)=0,'A3 otro espacio no ve avisos ni deudas');

-- ============ C · Cuentas en otra moneda y transferencias ============
select pg_temp.como(1);
select public.crear_cuenta_org(:'org','QA Banco USD','banco','USD',null,'Cta. QA') as c_usd \gset
select public.transferir_org(:'org','7e400000-0000-4000-8000-000000000001',:'c_pri',:'c_usd',730000,100,current_date,1,7300) as tr1 \gset
select pg_temp.check(public.transferir_org(:'org','7e400000-0000-4000-8000-000000000001',:'c_pri',:'c_usd',730000,100,current_date,1,7300)=:'tr1','C1 transferencia idempotente');
reset role;
select pg_temp.check(pg_temp.saldo(:'c_usd')=100,'C1 la cuenta USD recibe 100 dólares');
select pg_temp.check((select sum(importe_base_firmado) from public.org_apuntes where operacion_id=:'tr1')=0,'C1 la transferencia suma cero en guaraníes');
select pg_temp.como(1);
select pg_temp.check(pg_temp.rechaza(format($$select public.transferir_org(%L,gen_random_uuid(),%L,%L,1000,1000)$$,:'org',:'c_pri',:'c_pri')),'C2 no se transfiere a la misma cuenta');
select pg_temp.check(pg_temp.rechaza(format($$select public.transferir_org(%L,gen_random_uuid(),%L,%L,999999999,null)$$,:'org',:'c_bia',:'c_pri'),'saldo'),'C2 saldo insuficiente pide confirmación');
select public.revertir_org(:'org',gen_random_uuid(),:'tr1','Transferencia de prueba') as rv \gset
reset role;
select pg_temp.check(pg_temp.saldo(:'c_usd')=0,'C3 revertir devuelve los dólares');
select pg_temp.como(1);
select public.actualizar_cuenta_org(:'org',:'c_usd',null,null,false);
reset role;
select pg_temp.check(not (select activa from public.org_cuentas where id=:'c_usd'),'C4 cuenta sin saldo se desactiva');

-- ============ E · Equipo ============
select pg_temp.como(1);
select token, id from public.crear_invitacion_org(:'org','lectura',1) \gset inv2_
select public.revocar_invitacion_org(:'org',:'inv2_id');
select pg_temp.como(6);
select pg_temp.check(coalesce((public.aceptar_invitacion_org(:'inv2_token',2))->>'error','') <> '' or pg_temp.rechaza(format($$select public.aceptar_invitacion_org(%L,2)$$,:'inv2_token')),'E1 una invitación revocada no sirve');
select pg_temp.como(1);
select pg_temp.check(pg_temp.rechaza(format($$select public.salir_de_espacio(%L)$$,:'org'),'admin'),'E2 el último admin no puede salir');
select public.renombrar_organizacion_org(:'org','QA Ampliado SA');
select pg_temp.como(3);
select pg_temp.check(pg_temp.rechaza(format($$select public.renombrar_organizacion_org(%L,'Otro')$$,:'org')),'E3 un miembro no renombra');
select pg_temp.como(7);
select public.superadmin_cambiar_plantilla_org(:'org',:'m_cri','lectura');
select pg_temp.como(3);
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_movimiento_caja_org(%L,gen_random_uuid(),'pago',%L,1000,'X')$$,:'org',:'c_cri'),'permiso'),'E4 superadmin baja a Cristian a Solo ver y deja de operar');
select pg_temp.como(7);
select public.superadmin_desactivar_miembro_org(:'org',:'m_cri','Ya no trabaja con nosotros');
reset role;
select pg_temp.check(not (select activo from public.espacio_miembros where id=:'m_cri'),'E5 superadmin da de baja a un integrante');
select pg_temp.como(3);
select pg_temp.check((select count(*) from public.org_cuentas where espacio_id=:'org')=0,'E5 el integrante dado de baja deja de ver la organización');

-- ============ L · Libro ============
reset role;
select pg_temp.check((select count(*) from (select o.id from public.org_operaciones o join public.org_apuntes a on a.operacion_id=o.id
   where o.espacio_id=:'org' and o.tipo='transferencia' group by o.id having abs(sum(a.importe_base_firmado))>0.5) x)=0,'L1 todas las transferencias suman cero');
select pg_temp.check((select count(*) from public.org_operaciones where espacio_id=:'org' and tipo='reversion' and motivo is null)=0,'L2 toda reversa tiene motivo');
\echo === Saldos finales (datos inventados) ===
select c.nombre, c.moneda, pg_temp.saldo(c.id) saldo from public.org_cuentas c where c.espacio_id=:'org' order by c.nombre;
