-- Etapa 1e: sueldos e ingresos programados con acreditación e historial salarial. Datos sintéticos; termina en rollback.
-- 1 admin · 2 Cargar y ver · 3 Solo ver
begin;
insert into auth.users(id,email) select ('78000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,'sueldo-'||i||'@example.invalid' from generate_series(1,3) i;
insert into auth.sessions(id,user_id) select id,id from auth.users where email like 'sueldo-%@example.invalid';
insert into public.org_piloto_usuarios values ('78000000-0000-4000-8000-000000000001');
create function pg_temp.como(i integer) returns void language plpgsql as $$
begin
 perform set_config('request.jwt.claims',jsonb_build_object('sub',('78000000-0000-4000-8000-'||lpad(i::text,12,'0')),'session_id',('78000000-0000-4000-8000-'||lpad(i::text,12,'0')),'role','authenticated')::text,true);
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

-- Fecha real de cobro (misma regla que calcularFechaCobroReal)
select pg_temp.check(public.fecha_cobro_org(2026,11,28,true,'anterior')='2026-11-27' and public.fecha_cobro_org(2026,11,28,true,'siguiente')='2026-11-30','sábado pasa al viernes anterior o al lunes siguiente');
select pg_temp.check(public.fecha_cobro_org(2026,3,1,true,'anterior')='2026-02-27' and public.fecha_cobro_org(2026,3,1,true,'siguiente')='2026-03-02','domingo pasa al viernes anterior o al lunes siguiente');
select pg_temp.check(public.fecha_cobro_org(2026,2,31,false,'anterior')='2026-02-28' and public.fecha_cobro_org(2026,11,28,false,'anterior')='2026-11-28','día 31 se recorta a fin de mes; sin ajuste hábil queda el día exacto');

select pg_temp.como(1);
select public.crear_organizacion('Sueldos QA',2) as org \gset
select public.seleccionar_espacio(:'org');
select token from public.crear_invitacion_org(:'org','miembro',1) \gset inv_
select token from public.crear_invitacion_org(:'org','lectura',1) \gset invl_
reset role;
select pg_temp.como(2); select public.aceptar_invitacion_org(:'inv_token',2); select public.seleccionar_espacio(:'org'); reset role;
select pg_temp.como(3); select public.aceptar_invitacion_org(:'invl_token',2); select public.seleccionar_espacio(:'org'); reset role;
select id as m1 from public.espacio_miembros where espacio_id=:'org' and usuario_id='78000000-0000-4000-8000-000000000001' \gset
select id as m2 from public.espacio_miembros where espacio_id=:'org' and usuario_id='78000000-0000-4000-8000-000000000002' \gset

-- Validaciones del alta
select pg_temp.como(1);
select public.crear_caja_org(:'org','Caja Principal','PYG',:'m1',true) as caja \gset
select public.crear_caja_org(:'org','Caja de Edison','PYG',:'m2',false) as caja2 \gset
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_ingreso_programado_org(%L,null,' ',1000,5,%L)$$,:'org',:'caja'),'descripción del ingreso'),'descripción obligatoria');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_ingreso_programado_org(%L,null,'Sueldo',1000,0,%L)$$,:'org',:'caja'),'entre 1 y 31'),'día de cobro entre 1 y 31');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_ingreso_programado_org(%L,null,'Sueldo',1000,5,gen_random_uuid())$$,:'org'),'caja activa'),'caja de destino obligatoria');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_ingreso_programado_org(%L,null,'Sueldo',1000,5,%L,null,'Sueldo',true,'antes')$$,:'org',:'caja'),'Ajuste de día hábil'),'ajuste hábil válido');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_ingreso_programado_org(%L,null,'Sueldo',1000,5,%L,null,'Sueldo',true,'anterior',1000,'Préstamo')$$,:'org',:'caja'),'menor al monto'),'descuento menor al monto');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_ingreso_programado_org(%L,null,'Sueldo',1000,5,%L,null,'Sueldo',true,'anterior',100)$$,:'org',:'caja'),'concepto del descuento'),'descuento con concepto');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_ingreso_programado_org(%L,null,'Sueldo',1000,5,%L,'78000000-0000-4000-8000-000000000099')$$,:'org',:'caja'),'no integra'),'beneficiario de la organización');
reset role;
select pg_temp.como(3);
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_ingreso_programado_org(%L,null,'Sueldo',1000,5,%L)$$,:'org',:'caja'),'No tenés permiso'),'Solo ver no programa ingresos');
reset role;

-- Sueldo de Edison: día 1 sin ajuste hábil (ya llegó), descuento del préstamo; y un ingreso del día de mañana
select pg_temp.como(1);
select public.guardar_ingreso_programado_org(:'org',null,'Sueldo Edison',4000000,1,:'caja2','78000000-0000-4000-8000-000000000002','Sueldo',false,'anterior',350000,'Cuota préstamo') as s1 \gset
select public.guardar_ingreso_programado_org(:'org',null,'Alquiler cochera',500000,greatest(1,least(31,extract(day from current_date)::integer+1)),:'caja',null,'Alquiler',false) as s2 \gset
select pg_temp.check((select moneda='PYG' and monto_descuento=350000 and beneficiario_usuario_id='78000000-0000-4000-8000-000000000002' from public.org_ingresos_programados where id=:'s1'),'sueldo con beneficiario, moneda de la caja y descuento');
reset role;
-- Recién programados (hoy): todavía no se acreditan solos; se simula que existen desde el mes pasado.
select pg_temp.como(2);
-- s1 (día 1) ya pasó, salvo el día 1, en que se acredita al crearlo; s2 solo si hoy es justo su día de cobro (fin de mes).
select pg_temp.check(public.acreditar_ingresos_programados_org(:'org') = case when public.fecha_cobro_org(extract(year from current_date)::integer,extract(month from current_date)::integer,(select dia_recurrencia from public.org_ingresos_programados where id=:'s2'),false,'anterior') <= current_date then 1 else 0 end + case when extract(day from current_date)=1 then 1 else 0 end
  and (pg_temp.acred(:'s1') is null) = (extract(day from current_date) <> 1),'un ingreso programado después de su día de cobro no se acredita solo este mes (el día 1 ya es su día)');
reset role;
update public.org_ingresos_programados set created_at = created_at - interval '40 days' where id in (:'s1', :'s2');
select pg_temp.como(3);
select pg_temp.check(public.acreditar_ingresos_programados_org(:'org')=0 and pg_temp.saldo(:'caja2')=case when extract(day from current_date)=1 then 3650000 else 0 end,'Solo ver no dispara la acreditación automática');
select pg_temp.check((select count(*) from public.org_ingresos_programados where espacio_id=:'org')=2,'Solo ver consulta los ingresos programados');
reset role;

-- Acreditación automática al cargar (Cargar y ver): cobro + descuento, una sola vez por mes
select pg_temp.como(2);
select public.acreditar_ingresos_programados_org(:'org') as n \gset
select pg_temp.check(:'n'::integer = case when extract(day from current_date)=1 then 0 else 1 end and pg_temp.acred(:'s1') is not null,'se acredita el ingreso cuyo día de cobro ya llegó');
select pg_temp.check(public.acreditar_ingresos_programados_org(:'org')=0,'la acreditación automática es idempotente');
select pg_temp.check((select o.concepto='Sueldo Edison' and o.tipo='cobro' and o.fecha_efectiva=date_trunc('month',current_date)::date from public.org_operaciones o where o.id=(pg_temp.acred(:'s1')).operacion_id),'el sueldo entra como cobro con la fecha de cobro');
select pg_temp.check((select o.concepto='Descuento automático · Cuota préstamo' and o.tipo='pago' from public.org_operaciones o where o.id=(pg_temp.acred(:'s1')).operacion_descuento_id),'el descuento sale como pago');
select pg_temp.check(pg_temp.rechaza(format($$select public.acreditar_ingreso_programado_org(%L,gen_random_uuid(),%L)$$,:'org',:'s1'),'ya se acreditó'),'no se cobra dos veces el mismo mes');
select pg_temp.check(case when not (public.fecha_cobro_org(extract(year from current_date)::integer,extract(month from current_date)::integer,(select dia_recurrencia from public.org_ingresos_programados where id=:'s2'),false,'anterior') <= current_date) then pg_temp.rechaza(format($$select public.acreditar_ingreso_programado_org(%L,gen_random_uuid(),%L)$$,:'org',:'s2'),'Todavía no llegó') else true end,'no se cobra antes del día de cobro');
reset role;
select pg_temp.check(pg_temp.saldo(:'caja2')=3650000,'la caja recibe el sueldo menos el descuento');

-- Ajustar y anular la acreditación
select pg_temp.como(1);
select public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),(pg_temp.acred(:'s1')).operacion_id,'Liquidación real',4100000) as aj \gset
select pg_temp.check((pg_temp.acred(:'s1')).operacion_id=:'aj','el sueldo ajustado sigue acreditado en su mes');
select public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),:'aj','Cobro duplicado');
select pg_temp.check(public.acreditar_ingresos_programados_org(:'org')=0,'una acreditación anulada no se repite sola');
select public.acreditar_ingreso_programado_org(:'org','79000000-0000-4000-8000-000000000001',:'s1') as re \gset
select pg_temp.check(public.acreditar_ingreso_programado_org(:'org','79000000-0000-4000-8000-000000000001',:'s1')=:'re','el cobro manual es idempotente');
select pg_temp.check((pg_temp.acred(:'s1')).operacion_id=:'re','el cobro manual repite una acreditación anulada');
reset role;
select pg_temp.check(pg_temp.saldo(:'caja2')=3300000,'saldo coherente: anulación devuelve y el nuevo cobro acredita (descuentos: 2 × 350.000)');

-- Historial salarial y eliminación
select pg_temp.como(1);
select public.guardar_ingreso_programado_org(:'org',:'s1','Sueldo Edison',4500000,1,:'caja2','78000000-0000-4000-8000-000000000002','Sueldo',false,'anterior',350000,'Cuota préstamo');
select public.guardar_ingreso_programado_org(:'org',:'s1','Sueldo Edison',4200000,1,:'caja2','78000000-0000-4000-8000-000000000002','Sueldo',false,'anterior',350000,'Cuota préstamo');
select public.guardar_ingreso_programado_org(:'org',:'s1','Sueldo Edison (dic)',4200000,1,:'caja2','78000000-0000-4000-8000-000000000002');
select pg_temp.check((select count(*)=2 and bool_or(motivo='Aumento Salarial' and monto_anterior=4000000 and monto_nuevo=4500000) and bool_or(motivo='Ajuste Salarial' and monto_nuevo=4200000) from public.org_historial_salarios where ingreso_programado_id=:'s1'),'cada cambio de monto queda en el historial salarial');
select pg_temp.check((select monto_descuento=0 and concepto_descuento is null from public.org_ingresos_programados where id=:'s1'),'sin descuento no queda concepto');
select public.archivar_ingreso_programado_org(:'org',:'s2');
select pg_temp.check((select not activo from public.org_ingresos_programados where id=:'s2'),'eliminar un ingreso programado lo archiva');
select pg_temp.check(pg_temp.rechaza(format($$select public.acreditar_ingreso_programado_org(%L,gen_random_uuid(),%L)$$,:'org',:'s2'),'inexistente'),'un ingreso archivado no se acredita');
reset role;
rollback;
