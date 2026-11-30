-- Etapa 1h: avisos persistentes de organización. Datos sintéticos; termina en rollback.
-- 1 admin · 2 Cargar y ver · 3 Solo ver
begin;
insert into auth.users(id,email) select ('7a000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,'aviso-'||i||'@example.invalid' from generate_series(1,3) i;
insert into auth.sessions(id,user_id) select id,id from auth.users where email like 'aviso-%@example.invalid';
insert into public.org_piloto_usuarios values ('7a000000-0000-4000-8000-000000000001');
create function pg_temp.como(i integer) returns void language plpgsql as $$
begin
 perform set_config('request.jwt.claims',jsonb_build_object('sub',('7a000000-0000-4000-8000-'||lpad(i::text,12,'0')),'session_id',('7a000000-0000-4000-8000-'||lpad(i::text,12,'0')),'role','authenticated')::text,true);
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
create function pg_temp.acred(p uuid) returns public.org_ingreso_acreditaciones language sql as $$ select * from public.org_ingreso_acreditaciones where ingreso_programado_id=p and periodo=date_trunc('month',current_date)::date $$;

create function pg_temp.visibles() returns bigint language sql as $$ select count(*) from public.org_avisos $$;
grant execute on function pg_temp.visibles() to authenticated;
select pg_temp.check(public.formato_monto_org(1250000,'PYG')='Gs. 1.250.000' and public.formato_monto_org(20.5,'USD')='USD 20,50','montos legibles en los mensajes');

select pg_temp.como(1);
select public.crear_organizacion('Avisos QA',2) as org \gset
select public.seleccionar_espacio(:'org');
select token from public.crear_invitacion_org(:'org','miembro',1) \gset inv_
select token from public.crear_invitacion_org(:'org','lectura',1) \gset invl_
reset role;
select pg_temp.como(2); select public.aceptar_invitacion_org(:'inv_token',2); select public.seleccionar_espacio(:'org'); reset role;
select pg_temp.como(3); select public.aceptar_invitacion_org(:'invl_token',2); select public.seleccionar_espacio(:'org'); reset role;
select id as m1 from public.espacio_miembros where espacio_id=:'org' and usuario_id='7a000000-0000-4000-8000-000000000001' \gset

-- Datos: préstamo con una cuota atrasada y otra que vence mañana, tarjeta que vence hoy, fijo en 2 días,
-- fijo con débito automático (sin aviso), previsión excedida y sueldo de Edison acreditado.
select pg_temp.como(1);
select public.crear_caja_org(:'org','Caja Principal','PYG',:'m1',true) as caja \gset
select public.registrar_movimiento_caja_org(:'org',gen_random_uuid(),'cobro',:'caja',5000000,'Fondo');
select public.guardar_prestamo_org(:'org',null,'Préstamo de Juan',true,500000,3,current_date + 30) as px \gset
select public.guardar_tarjeta_org(:'org',null,'Visa',5000000,25,5,0,null,100000) as tj \gset
select public.guardar_deuda_org(:'org',null,'Internet',220000,current_date + 2) as fijo \gset
select public.guardar_deuda_org(:'org',null,'Hosting',320000,current_date + 1,true,:'caja') as deb \gset
select public.guardar_prevision_org(:'org',null,'Oficina',100000) as pv \gset
select public.registrar_gasto_prevision_org(:'org',gen_random_uuid(),:'pv',:'caja',150000,'Silla');
select public.guardar_ingreso_programado_org(:'org',null,'Sueldo Edison',4000000,1,:'caja','7a000000-0000-4000-8000-000000000002','Sueldo',false) as s1 \gset
reset role;
update public.org_deuda_cuotas set fecha_vencimiento = current_date - 5 where deuda_id = :'px' and numero = 1;
update public.org_deuda_cuotas set fecha_vencimiento = current_date + 1 where deuda_id = :'px' and numero = 2;
update public.org_deuda_cuotas set fecha_vencimiento = current_date where deuda_id = :'tj';
update public.org_ingresos_programados set created_at = created_at - interval '40 days' where id = :'s1';
select pg_temp.como(1);
select public.acreditar_ingresos_programados_org(:'org');
reset role;

-- Generación (Solo ver también puede: solo lee datos financieros)
select pg_temp.como(3);
select pg_temp.check(public.generar_avisos_org(:'org')=6,'se generan los 6 avisos del día');
select pg_temp.check(public.generar_avisos_org(:'org')=0,'la generación es idempotente: no repite avisos');
reset role;
select pg_temp.check((select count(*)=1 from public.org_avisos where espacio_id=:'org' and titulo='Cuota atrasada' and mensaje like 'Cuota 1 de "Préstamo de Juan" venció el % · Gs. 500.000'),'aviso de cuota atrasada con fecha y monto');
select pg_temp.check((select count(*)=1 from public.org_avisos where espacio_id=:'org' and mensaje = 'Cuota 2 de "Préstamo de Juan" vence mañana · Gs. 500.000'),'aviso de cuota que vence mañana');
select pg_temp.check((select count(*)=1 from public.org_avisos where espacio_id=:'org' and mensaje = 'Pago de "Visa" vence hoy · Gs. 100.000'),'aviso del pago de la tarjeta con su saldo');
select pg_temp.check((select count(*)=1 from public.org_avisos where espacio_id=:'org' and mensaje = '"Internet" vence en 2 días · Gs. 220.000') and not exists(select 1 from public.org_avisos where espacio_id=:'org' and mensaje like '"Hosting"%'),'aviso de gasto fijo manual; el de débito automático no avisa');
select pg_temp.check((select count(*)=1 from public.org_avisos where espacio_id=:'org' and tipo='alerta' and mensaje = '"Oficina" superó su límite de Gs. 100.000 este mes'),'aviso de previsión excedida');
select pg_temp.check((select usuario_id='7a000000-0000-4000-8000-000000000002' and tipo='exito' from public.org_avisos where espacio_id=:'org' and titulo='Ingreso acreditado'),'el aviso de sueldo es para su beneficiario');

-- Visibilidad y leído por persona
select pg_temp.como(3);
select pg_temp.check(pg_temp.visibles()=5,'cada integrante ve los avisos generales (no los de otro)');
reset role;
select id as aviso_sueldo from public.org_avisos where espacio_id=:'org' and titulo='Ingreso acreditado' \gset
select pg_temp.como(2);
select pg_temp.check(pg_temp.visibles()=6,'el beneficiario ve también su aviso');
select pg_temp.check(public.marcar_avisos_leidos_org(:'org')=6,'marcar todo como leído');
select pg_temp.check(public.marcar_avisos_leidos_org(:'org')=0,'marcar leído es idempotente');
reset role;
select pg_temp.como(3);
select pg_temp.check((select count(*) from public.org_aviso_lecturas)=0,'el leído es por persona');
select pg_temp.check(public.marcar_avisos_leidos_org(:'org',array[:'aviso_sueldo']::uuid[])=0,'no se marca un aviso que no es visible');
reset role;

-- Pagar no borra ni repite avisos
select pg_temp.como(1);
select public.pagar_cuota_deuda_org(:'org',gen_random_uuid(),(select id from public.org_deuda_cuotas where deuda_id=:'px' and numero=1),500000);
select pg_temp.check(public.generar_avisos_org(:'org')=0,'pagar no genera avisos repetidos');
reset role;
select pg_temp.check((select count(*) from public.org_avisos where espacio_id=:'org')=6,'pagar no borra los avisos ya emitidos');
rollback;
