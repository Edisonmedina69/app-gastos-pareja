-- Etapa 1d: previsiones (topes de gasto mensuales) con consumo en organización. Datos sintéticos; termina en rollback.
-- 1 admin · 2 Cargar y ver · 3 Solo ver
begin;
insert into auth.users(id,email) select ('76000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,'prevision-'||i||'@example.invalid' from generate_series(1,3) i;
insert into auth.sessions(id,user_id) select id,id from auth.users where email like 'prevision-%@example.invalid';
insert into public.org_piloto_usuarios values ('76000000-0000-4000-8000-000000000001');
create function pg_temp.como(i integer) returns void language plpgsql as $$
begin
 perform set_config('request.jwt.claims',jsonb_build_object('sub',('76000000-0000-4000-8000-'||lpad(i::text,12,'0')),'session_id',('76000000-0000-4000-8000-'||lpad(i::text,12,'0')),'role','authenticated')::text,true);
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
-- Consumo vigente de una previsión: gastos vinculados no anulados (sin reversión).
create function pg_temp.consumo(p uuid) returns numeric language sql as $$ select coalesce(sum(-a.importe_firmado),0) from public.org_prevision_gastos g join public.org_apuntes a on a.operacion_id=g.operacion_id where g.prevision_id=p and not exists(select 1 from public.org_operaciones r where r.reemplaza_a=g.operacion_id or r.reversa_de=g.operacion_id) $$;

select pg_temp.como(1);
select public.crear_organizacion('Previsiones QA',2) as org \gset
select public.seleccionar_espacio(:'org');
select token from public.crear_invitacion_org(:'org','miembro',1) \gset inv_
select token from public.crear_invitacion_org(:'org','lectura',1) \gset invl_
reset role;
select pg_temp.como(2); select public.aceptar_invitacion_org(:'inv_token',2); select public.seleccionar_espacio(:'org'); reset role;
select pg_temp.como(3); select public.aceptar_invitacion_org(:'invl_token',2); select public.seleccionar_espacio(:'org'); reset role;
select id as m1 from public.espacio_miembros where espacio_id=:'org' and usuario_id='76000000-0000-4000-8000-000000000001' \gset

select pg_temp.como(1);
select public.crear_caja_org(:'org','Caja Principal','PYG',:'m1',true) as caja \gset
select public.registrar_movimiento_caja_org(:'org',gen_random_uuid(),'cobro',:'caja',5000000,'Fondo');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_prevision_org(%L,null,'  ',100000)$$,:'org'),'nombre de la previsión'),'nombre obligatorio');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_prevision_org(%L,null,'Oficina',0)$$,:'org'),'mayor a cero'),'límite mayor a cero');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_prevision_org(%L,null,'Oficina',1000.5)$$,:'org'),'no admiten decimales'),'límite en PYG sin decimales');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_prevision_org(%L,null,'Oficina',100000,'76000000-0000-4000-8000-000000000099')$$,:'org'),'no integra la organización'),'destinatario debe integrar la organización');
select public.guardar_prevision_org(:'org',null,'Gastos de oficina',1000000) as pv \gset
select public.guardar_prevision_org(:'org',null,'Viáticos de Edison',300000,'76000000-0000-4000-8000-000000000002') as pv2 \gset
select pg_temp.check((select responsable_usuario_id is null and monto=1000000 from public.org_previsiones where id=:'pv') and (select responsable_usuario_id='76000000-0000-4000-8000-000000000002' from public.org_previsiones where id=:'pv2'),'previsión del equipo y de un integrante');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_prevision_org(%L,null,'  gastos DE oficina ',5000)$$,:'org'),'Ya existe'),'nombre único sin distinguir mayúsculas ni espacios');
reset role;
select pg_temp.como(3);
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_prevision_org(%L,null,'Ocio',100000)$$,:'org'),'No tenés permiso'),'Solo ver no crea previsiones');
select pg_temp.check((select count(*) from public.org_previsiones where espacio_id=:'org')=2,'Solo ver consulta las previsiones');
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_gasto_prevision_org(%L,gen_random_uuid(),%L,%L,1000,'X')$$,:'org',:'pv',:'caja'),'No tenés permiso'),'Solo ver no registra gastos en previsiones');
reset role;

-- Gastos imputados (Cargar y ver), idempotencia y exceso permitido (solo se avisa)
select pg_temp.como(2);
select public.registrar_gasto_prevision_org(:'org','77000000-0000-4000-8000-000000000001',:'pv',:'caja',600000,'Resmas y tinta') as g1 \gset
select pg_temp.check(public.registrar_gasto_prevision_org(:'org','77000000-0000-4000-8000-000000000001',:'pv',:'caja',600000,'Resmas y tinta')=:'g1','reintento idempotente: mismo gasto');
select pg_temp.check((select count(*) from public.org_prevision_gastos where prevision_id=:'pv')=1,'reintento no duplica el vínculo');
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_gasto_prevision_org(%L,'77000000-0000-4000-8000-000000000001',%L,%L,600000,'Resmas y tinta')$$,:'org',:'pv2',:'caja'),'otra previsión'),'la misma clave no se imputa a otra previsión');
select public.registrar_gasto_prevision_org(:'org',gen_random_uuid(),:'pv',:'caja',500000,'Silla') as g2 \gset
select pg_temp.check(pg_temp.consumo(:'pv')=1100000,'el consumo puede superar el límite (se avisa, no se bloquea)');
select pg_temp.check((select concepto='Silla' and tipo='pago' from public.org_operaciones where id=:'g2'),'el gasto es un pago normal del libro');
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_gasto_prevision_org(%L,gen_random_uuid(),%L,%L,0,'X')$$,:'org',:'pv',:'caja'),'mayor a cero'),'importe del gasto validado');
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_gasto_prevision_org(%L,gen_random_uuid(),gen_random_uuid(),%L,1000,'X')$$,:'org',:'caja'),'Previsión inexistente'),'previsión inexistente rechazada');
reset role;
select pg_temp.check(pg_temp.saldo(:'caja')=3900000,'los gastos salen de la caja');

-- Ajuste y anulación: el reemplazo hereda la previsión; el anulado deja de consumir
select pg_temp.como(1);
select public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),:'g2','Precio real',400000) as g2b \gset
select pg_temp.check((select prevision_id=:'pv' from public.org_prevision_gastos where operacion_id=:'g2b') and not exists(select 1 from public.org_prevision_gastos where operacion_id=:'g2'),'el gasto ajustado sigue en su previsión');
select pg_temp.check(pg_temp.consumo(:'pv')=1000000,'el consumo refleja el monto ajustado');
select public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),:'g1','Duplicado');
select pg_temp.check(pg_temp.consumo(:'pv')=400000,'un gasto anulado deja de consumir');

-- Edición y eliminación
select public.guardar_prevision_org(:'org',:'pv','Oficina',1500000);
select pg_temp.check((select nombre='Oficina' and monto=1500000 from public.org_previsiones where id=:'pv'),'ajustar nombre y límite');
select public.archivar_prevision_org(:'org',:'pv');
select pg_temp.check((select not activa from public.org_previsiones where id=:'pv') and exists(select 1 from public.org_operaciones where id=:'g2b'),'eliminar la previsión conserva sus gastos en el libro');
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_gasto_prevision_org(%L,gen_random_uuid(),%L,%L,1000,'X')$$,:'org',:'pv',:'caja'),'Previsión inexistente'),'una previsión eliminada no recibe gastos');
select public.guardar_prevision_org(:'org',null,'Oficina',800000) as pv3 \gset
select pg_temp.check(:'pv3' is not null,'el nombre de una previsión eliminada se puede reutilizar');
reset role;
select pg_temp.como(2);
select public.guardar_prevision_org(:'org',:'pv2','Viáticos de Edison',350000,'76000000-0000-4000-8000-000000000002');
select pg_temp.check((select monto=350000 from public.org_previsiones where id=:'pv2'),'Cargar y ver ajusta el límite (su plantilla permite editar gastos)');
reset role;
rollback;
