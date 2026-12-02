-- Escenario de uso real con datos inventados (docs/qa/PLAN_PRUEBAS_USO_REAL.md).
-- Corre en un Postgres efímero sin red (run_uso_real.py). No sigue en el primer fallo:
-- cada verificación emite "OK …" o "FALLO …" y los errores inesperados quedan como ERROR.
-- Usuarios ficticios: 1 Edison · 2 Bianca · 3 Cristian · 4 Nelson · 5 Fernando
--                     6 Revisor (no viaja) · 7 Contador · 8 Solo ver · 9 Externo
\set ON_ERROR_STOP 0
insert into auth.users(id,email)
  select ('7a000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,'qa-uso-'||i||'@example.invalid' from generate_series(1,9) i;
insert into auth.sessions(id,user_id) select id,id from auth.users where email like 'qa-uso-%';
insert into public.org_piloto_usuarios select id from auth.users where email like 'qa-uso-%';

create function pg_temp.u(i integer) returns uuid language sql immutable as $$ select ('7a000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid $$;
create function pg_temp.como(i integer) returns void language plpgsql as $$
begin
  perform set_config('role','none',false);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',pg_temp.u(i),'session_id',pg_temp.u(i),'role','authenticated')::text,false);
  perform set_config('request.headers','{"x-app-version":"2"}',false);
  perform set_config('role','authenticated',false);
end $$;
create function pg_temp.check(ok boolean,msg text) returns void language plpgsql as $$
begin if ok is true then raise notice 'OK %',msg; else raise notice 'FALLO %',msg; end if; end $$;
-- Rechazo esperado; si se indica motivo, el mensaje debe contenerlo.
create function pg_temp.rechaza(sentencia text, motivo text default '') returns boolean language plpgsql as $$
begin execute sentencia; return false;
exception when others then
  if motivo <> '' and position(lower(motivo) in lower(sqlerrm)) = 0 then raise notice 'Motivo inesperado: %', sqlerrm; return false; end if;
  return true;
end $$;
create function pg_temp.saldo(c uuid) returns numeric language sql security definer as $$ select coalesce(sum(importe_firmado),0) from public.org_apuntes where cuenta_id=c $$;
create function pg_temp.miembro(org uuid, i integer) returns uuid language sql security definer as $$ select id from public.espacio_miembros where espacio_id=org and usuario_id=pg_temp.u(i) $$;
grant usage on schema storage to authenticated;
grant select, insert, delete on storage.objects to authenticated;
grant usage on schema storage to anon; grant select on storage.objects to anon;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- ============ FASE 1 · Hogar de Edison (Edison + Bianca) ============
select pg_temp.como(1);
select public.crear_organizacion('QA Hogar Medina',2) as hogar \gset
reset role;
update public.espacios set limite_usuarios=2 where id=:'hogar';  -- fixture: igual que el hogar migrado en producción
select pg_temp.como(1);
select public.seleccionar_espacio(:'hogar');
select token from public.crear_invitacion_org(:'hogar','miembro',2) \gset hinv_
select pg_temp.como(2); select public.aceptar_invitacion_org(:'hinv_token',2); select public.seleccionar_espacio(:'hogar');
select pg_temp.como(9);
select public.aceptar_invitacion_org(:'hinv_token',2) as acepta_extra \gset
select pg_temp.check(:'acepta_extra' like '%Límite%','1.0 hogar con límite 2 rechaza a un tercero');
reset role;
select pg_temp.check((select count(*) from public.espacio_miembros where espacio_id=:'hogar' and activo)=2,'1.0 el hogar sigue con 2 integrantes');
select pg_temp.como(1);
select pg_temp.miembro(:'hogar',1) as hm_edi \gset
select pg_temp.miembro(:'hogar',2) as hm_bia \gset
select public.crear_caja_org(:'hogar','Caja de Edison','PYG',:'hm_edi',true) as hc_edi \gset
select public.crear_caja_org(:'hogar','Caja de Bianca','PYG',:'hm_bia',false) as hc_bia \gset
select public.registrar_movimiento_caja_org(:'hogar','7b000000-0000-4000-8000-000000000001','cobro',:'hc_edi',5000000,'Sueldo Edison (QA)');
select pg_temp.como(2);
select public.registrar_movimiento_caja_org(:'hogar','7b000000-0000-4000-8000-000000000002','cobro',:'hc_bia',3000000,'Sueldo Bianca (QA)');
select public.registrar_movimiento_caja_org(:'hogar','7b000000-0000-4000-8000-000000000003','pago',:'hc_bia',45000,'Almacén de la esquina','efectivo') as h_gasto_bia \gset
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_movimiento_caja_org(%L,gen_random_uuid(),%L,'error')$$,:'hogar',:'h_gasto_bia'),'permiso'),'1.4 miembro no anula ni ajusta');
select pg_temp.como(1);
select public.registrar_movimiento_caja_org(:'hogar','7b000000-0000-4000-8000-000000000004','pago',:'hc_edi',120000,'Farmacia','tarjeta_debito') as h_gasto_edi \gset
select public.ajustar_movimiento_caja_org(:'hogar','7b000000-0000-4000-8000-000000000005',:'h_gasto_edi','Monto mal cargado',125000) as h_ajuste \gset
select pg_temp.check((select anulado from public.org_movimientos_caja where id=:'h_gasto_edi') and (select reemplaza_a from public.org_movimientos_caja where id=:'h_ajuste')=:'h_gasto_edi','1.3 ajuste = reversa + reemplazo; el original queda visible');
select pg_temp.check(pg_temp.saldo(:'hc_edi')=5000000-125000 and pg_temp.saldo(:'hc_bia')=3000000-45000,'1.1 saldos de cada caja tras gastos rápidos');
select public.transferir_org(:'hogar','7b000000-0000-4000-8000-000000000006',:'hc_edi',:'hc_bia',500000) as h_tr \gset
select pg_temp.check(pg_temp.saldo(:'hc_edi')+pg_temp.saldo(:'hc_bia')=5000000+3000000-125000-45000,'1.6 transferencia entre cajas conserva el total del hogar');
-- Gasto en cuotas: préstamo de electrodoméstico en 3 cuotas, pago de la primera
select public.guardar_prestamo_org(:'hogar',null,'Heladera en cuotas (QA)',false,333334,3,current_date) as h_prest \gset
select id as h_cuota1 from public.org_deuda_cuotas where deuda_id=:'h_prest' and numero=1 \gset
select public.pagar_cuota_deuda_org(:'hogar','7b000000-0000-4000-8000-000000000007',:'h_cuota1',333334,:'hc_edi') as h_pago1 \gset
select pg_temp.check(public.pagar_cuota_deuda_org(:'hogar','7b000000-0000-4000-8000-000000000007',:'h_cuota1',333334,:'hc_edi')=:'h_pago1','1.2 reintento del pago de cuota devuelve la misma operación');
select pg_temp.check((select count(*) from public.org_deuda_cuotas where deuda_id=:'h_prest')=3,'1.2 préstamo genera 3 cuotas');
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_cuota_deuda_org(%L,gen_random_uuid(),%L,333334,%L)$$,:'hogar',:'h_cuota1',:'hc_edi')),'1.2 cuota ya pagada no se paga dos veces');
select pg_temp.como(9);
select public.crear_organizacion('QA Externa',2) as externa \gset
select public.seleccionar_espacio(:'externa');
select pg_temp.check((select count(*) from public.org_movimientos_caja)=0 and (select count(*) from public.org_deudas)=0,'1.5 otro espacio no ve el hogar');
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_movimiento_caja_org(%L,gen_random_uuid(),'pago',%L,1000,'X')$$,:'hogar',:'hc_edi')),'1.5 otro espacio no opera el hogar');

-- ============ FASE 0 · CaninDevs QA ============
select pg_temp.como(1);
select public.crear_organizacion('QA CaninDevs',2) as org \gset
reset role;
update public.espacios set limite_usuarios=8 where id=:'org';  -- fixture: el superadmin amplía el cupo
select pg_temp.como(1);
select public.seleccionar_espacio(:'org');
select token from public.crear_invitacion_org(:'org','miembro',4) \gset inv_
select token from public.crear_invitacion_org(:'org','contador',1) \gset invc_
select token from public.crear_invitacion_org(:'org','lectura',1) \gset invl_
select pg_temp.como(3); select public.aceptar_invitacion_org(:'inv_token',2); select public.seleccionar_espacio(:'org');
select pg_temp.como(4); select public.aceptar_invitacion_org(:'inv_token',2); select public.seleccionar_espacio(:'org');
select pg_temp.como(5); select public.aceptar_invitacion_org(:'inv_token',2); select public.seleccionar_espacio(:'org');
select pg_temp.como(6); select public.aceptar_invitacion_org(:'inv_token',2); select public.seleccionar_espacio(:'org');
select pg_temp.como(7); select public.aceptar_invitacion_org(:'invc_token',2); select public.seleccionar_espacio(:'org');
select pg_temp.como(8); select public.aceptar_invitacion_org(:'invl_token',2); select public.seleccionar_espacio(:'org');
reset role;
select pg_temp.check((select count(*) from public.espacio_miembros where espacio_id=:'org' and activo)=7,'0.1 organización con 7 integrantes');
select pg_temp.como(1);
select pg_temp.miembro(:'org',1) as m_edi \gset
select pg_temp.miembro(:'org',3) as m_cri \gset
select pg_temp.miembro(:'org',4) as m_nel \gset
select pg_temp.miembro(:'org',5) as m_fer \gset
select public.crear_caja_org(:'org','Caja Principal','PYG',:'m_edi',true) as c_pri \gset
select public.crear_caja_org(:'org','Caja de Cristian','PYG',:'m_cri',false) as c_cri \gset
select public.crear_caja_org(:'org','Caja de Nelson','PYG',:'m_nel',false) as c_nel \gset
select public.crear_caja_org(:'org','Caja de Fernando','PYG',:'m_fer',false) as c_fer \gset
select public.crear_caja_org(:'org','Cuenta USD','USD',null,false,7300) as c_usd \gset
select public.crear_caja_org(:'org','Otra principal','PYG',null,true) as c_otra \gset
select pg_temp.check((select count(*) from public.org_cuentas where espacio_id=:'org' and es_principal)=1,'0.2 una sola Caja Principal');
select public.configurar_caja_org(:'org',:'c_pri',true);
select pg_temp.check((select es_principal from public.org_cuentas where id=:'c_pri'),'0.2 Caja Principal de Edison');
select pg_temp.como(8);
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_movimiento_caja_org(%L,gen_random_uuid(),'pago',%L,1000,'X')$$,:'org',:'c_pri'),'permiso'),'0.3 Solo ver no registra');
select pg_temp.check(pg_temp.rechaza(format($$select public.crear_evento_org(%L,'X','viaje',current_date,array[%L]::uuid[])$$,:'org',pg_temp.u(8)),'permiso'),'0.3 Solo ver no crea eventos');
select pg_temp.como(7);
select pg_temp.check(pg_temp.rechaza(format($$select public.crear_invitacion_org(%L,'admin',1)$$,:'org')),'0.3 contador no invita');

-- ============ FASE 2 · Viaje de 4 integrantes ============
select pg_temp.como(1);
select public.registrar_movimiento_caja_org(:'org','7c000000-0000-4000-8000-000000000001','cobro',:'c_pri',300000,'Fondo inicial (QA)');
select pg_temp.como(3);
select pg_temp.check(pg_temp.rechaza(format($$select public.crear_evento_org(%L,'X','viaje',current_date,array[%L,%L]::uuid[])$$,:'org',pg_temp.u(3),pg_temp.u(9)),'integrantes activos'),'2.1 participante ajeno rechazado');
select public.crear_evento_org(:'org','QA Viaje a Ciudad del Este','viaje',current_date,array[pg_temp.u(1),pg_temp.u(3),pg_temp.u(4),pg_temp.u(5)]) as ev \gset
select pg_temp.check((select count(*) from public.org_evento_participantes where evento_id=:'ev')=4,'2.1 evento con 4 participantes');
-- Comprobante privado del gasto de Cristian
select format('%s/eventos/%s/%s/%s.jpg',:'org',:'ev',pg_temp.u(3),'7d000000-0000-4000-8000-000000000001') as ruta_ev \gset
insert into storage.objects(bucket_id,name,owner) values ('org-adjuntos',:'ruta_ev',pg_temp.u(3));
select public.registrar_gasto_evento_org(:'org',:'ev','Combustible',350000,'PYG',1,null,'transferencia','FAC-001',:'ruta_ev') as g_cri1 \gset
select public.registrar_gasto_evento_org(:'org',:'ev','Peaje',15000) as g_cri2 \gset
select pg_temp.como(4);
select public.registrar_gasto_evento_org(:'org',:'ev','Almuerzo',180000) as g_nel \gset
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_gasto_evento_org(%L,%L,'Intruso',1000,'PYG',1,null,'transferencia',null,%L)$$,:'org',:'ev',:'ruta_ev')),'2.2 no se reutiliza el comprobante de otro integrante');
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_gasto_evento_org(%L,%L,'Inexistente',1000,'PYG',1,null,'transferencia',null,%L)$$,:'org',:'ev',format('%s/eventos/%s/%s/%s.png',:'org',:'ev',pg_temp.u(4),gen_random_uuid()))),'2.2 no se acepta un comprobante que no fue subido');
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_gasto_evento_org(%L,%L,'Externo',1000,'PYG',1,null,'transferencia',null,'https://example.invalid/x.png')$$,:'org',:'ev')),'2.2 no se acepta una URL externa como comprobante');
reset role;
select pg_temp.check((select count(*) from public.org_evento_gastos where evento_id=:'ev' and concepto in ('Intruso','Inexistente','Externo'))=0,'2.2 los intentos rechazados no dejan gastos');
select pg_temp.como(4);
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_gasto_evento_org(%L,%L,'Ruta de otro espacio',1000,'PYG',1,null,'transferencia',null,%L)$$,:'org',:'ev',format('%s/eventos/%s/%s/%s.png',:'externa',:'ev',pg_temp.u(4),gen_random_uuid()))),'2.2 no se acepta una ruta de otro espacio');
select pg_temp.como(3);
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_gasto_evento_org(%L,%L,'Duplicado',1000,'PYG',1,null,'transferencia',null,%L)$$,:'org',:'ev',:'ruta_ev'),'otro registro'),'2.2 el mismo archivo no respalda dos gastos');
reset role;
select pg_temp.check(pg_temp.rechaza(format($$insert into public.org_evento_gastos(espacio_id,evento_id,concepto,monto,moneda,tasa,pagador_id,medio_codigo,comprobante_url) values(%L,%L,'Directo',1,'PYG',1,%L,'transferencia','https://example.invalid/x.png')$$,:'org',:'ev',pg_temp.u(3)),'comprobante_ruta_check'),'2.2 la tabla rechaza URLs externas aunque se inserte directo');
-- Eliminar un gasto pendiente ajeno deja rastro (no se borra).
select pg_temp.como(4);
select public.registrar_gasto_evento_org(:'org',:'ev','Gasto a eliminar',5000) as g_borrar \gset
select pg_temp.como(3);
select public.editar_gasto_evento_org(:'org',:'g_borrar','Gasto a eliminar',5000,true);
reset role;
select pg_temp.check((select estado='anulado' and auditoria->-1->>'accion'='Eliminado' and auditoria->-1->>'actor'=pg_temp.u(3)::text from public.org_evento_gastos where id=:'g_borrar'),'2.2b eliminar un gasto de otro lo deja anulado con quién lo hizo');
select pg_temp.como(6);
select pg_temp.check(public.aprobar_gastos_evento_org(:'org',:'ev',array[:'g_borrar']::uuid[])=0,'2.2b un gasto anulado no se aprueba');
reset role;
select pg_temp.check((select estado from public.org_evento_gastos where id=:'g_borrar')='anulado','2.2b sigue anulado');
select pg_temp.como(5);
select public.registrar_gasto_evento_org(:'org',:'ev','Hotel (USD)',50,'USD',7300) as g_fer \gset
select pg_temp.como(1);
select public.registrar_gasto_evento_org(:'org',:'ev','Cena',220000) as g_edi \gset
-- Comprobante: visible dentro del espacio, invisible fuera
select pg_temp.como(6);
select pg_temp.check((select count(*) from storage.objects where name=:'ruta_ev')=1,'5.3 integrante ve el comprobante del gasto');
select pg_temp.como(9);
select public.seleccionar_espacio(:'externa');
select pg_temp.check((select count(*) from storage.objects where name=:'ruta_ev')=0,'5.3 otro espacio no ve el comprobante');
select pg_temp.check((select count(*) from public.org_eventos)=0,'5.3 otro espacio no ve el evento');
reset role; set role anon;
select pg_temp.check((select count(*) from storage.objects where name=:'ruta_ev')=0,'5.3 anónimo no ve el comprobante');
reset role;
-- OK: involucrados no; el revisor sí
select pg_temp.como(5);
select pg_temp.check(pg_temp.rechaza(format($$select public.aprobar_gastos_evento_org(%L,%L,array[%L]::uuid[])$$,:'org',:'ev',:'g_cri1'),'involucrados'),'2.3 participante no da OK a otro');
select pg_temp.como(1);
select pg_temp.check(pg_temp.rechaza(format($$select public.aprobar_gastos_evento_org(%L,%L,array[%L]::uuid[])$$,:'org',:'ev',:'g_nel'),'involucrados'),'2.3 admin participante tampoco da OK');
select pg_temp.como(6);
select pg_temp.check(pg_temp.rechaza(format($$select public.transferir_gastos_evento_org(%L,gen_random_uuid(),%L,array[%L]::uuid[])$$,:'org',:'ev',:'g_cri1'),'con OK'),'2.5 no se transfiere sin OK');
select pg_temp.check(public.aprobar_gastos_evento_org(:'org',:'ev',array[:'g_cri1',:'g_cri2']::uuid[])=2,'2.4 revisor aprueba una selección');
select pg_temp.check((select count(*) from public.org_evento_gastos where evento_id=:'ev' and estado='aprobado')=2,'2.4 solo la selección queda aprobada');
select pg_temp.check(public.aprobar_gastos_evento_org(:'org',:'ev',array[:'g_nel',:'g_fer',:'g_edi']::uuid[])=3,'2.4 revisor aprueba el resto');
select pg_temp.check(pg_temp.rechaza(format($$select public.transferir_gastos_evento_org(%L,gen_random_uuid(),%L,array[%L,%L,%L,%L]::uuid[])$$,:'org',:'ev',:'g_cri1',:'g_cri2',:'g_nel',:'g_fer'),'insuficiente'),'2.7 saldo insuficiente en la principal');
select pg_temp.check(pg_temp.saldo(:'c_pri')=300000,'2.7 sin efectos parciales tras el rechazo');
select pg_temp.como(1);
select public.registrar_movimiento_caja_org(:'org','7c000000-0000-4000-8000-000000000002','cobro',:'c_pri',2000000,'Aporte socios (QA)');
select pg_temp.como(6);
select pg_temp.check(pg_temp.rechaza(format($$select public.transferir_gastos_evento_org(%L,gen_random_uuid(),%L,array[%L]::uuid[])$$,:'org',:'ev',:'g_edi'),'caja asignada'),'2.8 Edison (responsable de la principal) no tiene caja destino');
reset role;
select pg_temp.saldo(:'c_pri') as pri0 \gset
select pg_temp.como(6);
select pg_temp.check(public.transferir_gastos_evento_org(:'org','7c000000-0000-4000-8000-000000000003',:'ev',array[:'g_cri1',:'g_cri2',:'g_nel',:'g_fer']::uuid[])=4,'2.5 transfiere 4 gastos aprobados');
select pg_temp.check(public.transferir_gastos_evento_org(:'org','7c000000-0000-4000-8000-000000000003',:'ev',array[:'g_cri1',:'g_cri2',:'g_nel',:'g_fer']::uuid[])=0,'2.6 reintento con la misma clave no transfiere de nuevo');
select pg_temp.check(public.transferir_gastos_evento_org(:'org',gen_random_uuid(),:'ev',array[:'g_cri1']::uuid[])=0,'2.6 doble clic con otra clave no duplica');
reset role;
select pg_temp.check(pg_temp.saldo(:'c_cri')=365000,'2.10 Caja de Cristian recibe combustible + peaje');
select pg_temp.check(pg_temp.saldo(:'c_nel')=180000,'2.10 Caja de Nelson recibe el almuerzo');
select pg_temp.check(pg_temp.saldo(:'c_fer')=365000,'2.10 hotel USD 50 × 7.300 se repone en guaraníes');
select pg_temp.check(:pri0 - pg_temp.saldo(:'c_pri') = pg_temp.saldo(:'c_cri')+pg_temp.saldo(:'c_nel')+pg_temp.saldo(:'c_fer'),'2.10 conciliación: débito de la principal = créditos de las cajas');
select pg_temp.como(3);
select pg_temp.check(pg_temp.rechaza(format($$select public.editar_gasto_evento_org(%L,%L,'Combustible',1)$$,:'org',:'g_cri1'),'impactó'),'2.9 gasto transferido no se edita');
-- Caja personal de Edison para reponer su gasto
select pg_temp.como(1);
select public.crear_caja_org(:'org','Caja personal de Edison','PYG',:'m_edi',false) as c_edi \gset
select pg_temp.como(6);
select pg_temp.check(public.transferir_gastos_evento_org(:'org',gen_random_uuid(),:'ev',array[:'g_edi']::uuid[])=1,'2.8 con caja personal, el gasto de Edison se repone');
reset role;
select pg_temp.check(pg_temp.saldo(:'c_edi')=220000,'2.8 Caja personal de Edison recibe la cena');
select pg_temp.saldo(:'c_pri') as pri_post_viaje \gset
select pg_temp.como(4);
select pg_temp.check(pg_temp.rechaza(format($$select public.eliminar_evento_org(%L,gen_random_uuid(),%L,'x')$$,:'org',:'ev'),'permiso'),'2.11 miembro no elimina un evento con transferencias');
select pg_temp.como(1);
select pg_temp.check(pg_temp.rechaza(format($$select public.eliminar_evento_org(%L,gen_random_uuid(),%L)$$,:'org',:'ev'),'motivo'),'2.11 eliminar con transferencias exige motivo');

-- ============ FASE 3 · Clientes y cuentas por cobrar ============
select pg_temp.como(1);
select public.crear_plan_cobro_org(:'org','QA Cliente Alfa SA','Sistema de gestión',1000000,current_date,'cuotas',3,'PYG') as plan_alfa \gset
select pg_temp.check((select sum(monto) from public.cuentas_por_cobrar where plan_id=:'plan_alfa')=1000000,'3.1 cuotas de 1.000.000/3 suman el total exacto');
select pg_temp.check((select bool_and(monto=round(monto)) from public.cuentas_por_cobrar where plan_id=:'plan_alfa'),'3.1 cuotas sin decimales en guaraníes');
select pg_temp.check(pg_temp.rechaza(format($$select public.crear_plan_cobro_org(%L,'QA Cliente Mínimo','Ajuste',2,current_date,'cuotas',3,'PYG')$$,:'org'),'no alcanza'),'3.1 borde: 2 Gs en 3 cuotas se rechaza');
select public.crear_plan_cobro_org(:'org','QA Cliente Impar','Licencias',100,current_date,'cuotas',3,'PYG') as plan_impar \gset
select pg_temp.check((select sum(monto) from public.cuentas_por_cobrar where plan_id=:'plan_impar')=100,'3.1 100 Gs en 3 cuotas suman 100');
select public.crear_plan_cobro_org(:'org','QA Cliente Beta','Soporte mensual',450000,current_date,'mensual',null,'PYG') as plan_beta \gset
select public.guardar_cuenta_por_cobrar_org(:'org',null,'QA Cliente Gamma','Consultoría (USD)',100,current_date,'unica','USD') as cxc_gamma \gset
select id as alfa1 from public.cuentas_por_cobrar where plan_id=:'plan_alfa' order by fecha_vencimiento limit 1 \gset
select id as beta1 from public.cuentas_por_cobrar where plan_id=:'plan_beta' \gset
reset role; select pg_temp.saldo(:'c_pri') as pri1 \gset
-- Cobro de Nelson con comprobante privado
select pg_temp.como(4);
select format('%s/operaciones/%s/%s.pdf',:'org',pg_temp.u(4),'7d000000-0000-4000-8000-000000000002') as ruta_cobro \gset
insert into storage.objects(bucket_id,name,owner) values ('org-adjuntos',:'ruta_cobro',pg_temp.u(4));
select public.cobrar_cuenta_por_cobrar_org(:'org','7e000000-0000-4000-8000-000000000001',:'alfa1',null,'transferencia','@archivo:'||:'ruta_cobro'||'|TRX-QA-1') as op_alfa1 \gset
select pg_temp.check(public.cobrar_cuenta_por_cobrar_org(:'org','7e000000-0000-4000-8000-000000000001',:'alfa1',null,'transferencia','@archivo:'||:'ruta_cobro'||'|TRX-QA-1')=:'op_alfa1','3.8 reintento del cobro (red lenta) devuelve la misma operación');
select pg_temp.check(pg_temp.rechaza(format($$select public.cobrar_cuenta_por_cobrar_org(%L,gen_random_uuid(),%L)$$,:'org',:'alfa1')),'3.8 la factura cobrada no se cobra dos veces');
select pg_temp.check((select comprobante_url from public.org_operaciones where id=:'op_alfa1')=:'ruta_cobro','3.2 el cobro guarda el comprobante');
select pg_temp.como(8);
select pg_temp.check((select count(*) from storage.objects where name=:'ruta_cobro')=1,'3.2 Solo ver puede abrir el comprobante del cobro');
select pg_temp.check(pg_temp.rechaza(format($$select public.cobrar_cuenta_por_cobrar_org(%L,gen_random_uuid(),%L)$$,:'org',:'beta1'),'permiso'),'3.2 Solo ver no cobra');
select pg_temp.como(9); select public.seleccionar_espacio(:'externa');
select pg_temp.check((select count(*) from storage.objects where name=:'ruta_cobro')=0 and (select count(*) from public.cuentas_por_cobrar)=0,'3.2 otro espacio no ve clientes ni comprobantes');
select pg_temp.como(4);
select pg_temp.check(pg_temp.rechaza(format($$delete from storage.objects where name=%L$$,:'ruta_cobro')) or (select count(*) from storage.objects where name=:'ruta_cobro')=1,'3.2 el comprobante vinculado no se puede borrar');
reset role;
select pg_temp.check(pg_temp.saldo(:'c_pri')=:pri1 + (select monto from public.cuentas_por_cobrar where id=:'alfa1'),'3.2 el cobro acredita en la Caja Principal');
-- Moneda: cliente en USD cobrado en la principal en guaraníes
select pg_temp.como(1);
select public.cobrar_cuenta_por_cobrar_org(:'org',gen_random_uuid(),:'cxc_gamma',null,'transferencia','TRX-USD',7300) as op_gamma \gset
reset role;
select pg_temp.check(pg_temp.saldo(:'c_pri')=:pri1 + (select monto from public.cuentas_por_cobrar where id=:'alfa1') + 730000,'3.4 USD 100 × 7.300 entran como 730.000 Gs');
-- Mensualidad: cobrar, cancelar plan, conservar la factura generada
select pg_temp.como(1);
select public.cobrar_cuenta_por_cobrar_org(:'org',gen_random_uuid(),:'beta1');
select id as beta2 from public.cuentas_por_cobrar where generada_por=:'beta1' \gset
select public.cancelar_plan_cobro_org(:'org',:'plan_beta');
select pg_temp.check((select estado='pendiente' and not plan_activo from public.cuentas_por_cobrar where id=:'beta2'),'3.5 cancelar conserva la factura ya generada');
select public.cobrar_cuenta_por_cobrar_org(:'org',gen_random_uuid(),:'beta2');
select pg_temp.check((select count(*) from public.cuentas_por_cobrar where plan_id=:'plan_beta')=2,'3.5 tras cancelar no se generan más facturas');
select pg_temp.check(pg_temp.rechaza(format($$select public.eliminar_cuenta_por_cobrar_org(%L,%L)$$,:'org',:'alfa1')),'3.7 cuenta cobrada no se elimina');
select id as alfa3 from public.cuentas_por_cobrar where plan_id=:'plan_alfa' order by fecha_vencimiento desc limit 1 \gset
select public.guardar_cuenta_por_cobrar_org(:'org',:'alfa3','QA Cliente Alfa SA','Sistema de gestión · cuota 3',333334,(current_date + interval '2 month')::date);
select pg_temp.check((select monto from public.cuentas_por_cobrar where id=:'alfa3')=333334 and (select estado from public.cuentas_por_cobrar where id=:'alfa1')<>'pendiente','3.6 se edita una cuota pendiente sin tocar la cobrada');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_cuenta_por_cobrar_org(%L,%L,'QA Cliente Alfa SA','Cambiada',1,current_date)$$,:'org',:'alfa1')),'3.6 una cuota cobrada no se edita');

-- ============ FASE 4 · Deudas, gastos en cuotas y contador ============
select pg_temp.como(4);
select public.registrar_movimiento_caja_org(:'org',gen_random_uuid(),'cobro',:'c_nel',500000,'Fondo Nelson (QA)');
select pg_temp.como(1);
select public.guardar_deuda_org(:'org',null,'QA Hosting',320000,current_date,true,:'c_nel') as d_host \gset
select public.debitar_deuda_org(:'org',gen_random_uuid(),:'d_host');
select pg_temp.check(pg_temp.rechaza(format($$select public.debitar_deuda_org(%L,gen_random_uuid(),%L)$$,:'org',:'d_host')),'4.1 el débito automático no se repite en el mes');
reset role; select pg_temp.saldo(:'c_nel') as nel_deb \gset
select pg_temp.como(1);
select public.reponer_deuda_org(:'org',gen_random_uuid(),:'d_host','transferencia','REP-QA');
select pg_temp.check(pg_temp.rechaza(format($$select public.confirmar_recepcion_deuda_org(%L,gen_random_uuid(),%L)$$,:'org',:'d_host')),'4.2 solo el responsable de la caja confirma Recibido');
select pg_temp.como(4);
select public.confirmar_recepcion_deuda_org(:'org',gen_random_uuid(),:'d_host');
select pg_temp.check((select estado_reposicion from public.org_deudas where id=:'d_host')='Recibido','4.2 reposición en 3 pasos completa');
reset role;
select pg_temp.check(pg_temp.saldo(:'c_nel')=:nel_deb + 320000,'4.2 Nelson queda restituido');
-- Honorarios del contador en 6 cuotas
select pg_temp.como(1);
select public.guardar_prestamo_org(:'org',null,'QA Contador · honorarios',false,250000,6,current_date) as d_cont \gset
select id as cont1 from public.org_deuda_cuotas where deuda_id=:'d_cont' and numero=1 \gset
select format('%s/operaciones/%s/%s.png',:'org',pg_temp.u(1),'7d000000-0000-4000-8000-000000000003') as ruta_pago \gset
insert into storage.objects(bucket_id,name,owner) values ('org-adjuntos',:'ruta_pago',pg_temp.u(1));
select public.pagar_cuota_deuda_org(:'org',gen_random_uuid(),:'cont1',250000,:'c_pri','transferencia','@archivo:'||:'ruta_pago'||'|REC-QA-1') as op_cont1 \gset
select pg_temp.check((select count(*) from public.org_deuda_cuotas where deuda_id=:'d_cont')=6 and (select count(*) from public.org_deuda_cuotas where deuda_id=:'d_cont' and estado='pagada')=1,'4.3 6 cuotas, una pagada');
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_cuota_deuda_org(%L,gen_random_uuid(),%L,250000,%L)$$,:'org',:'cont1',:'c_pri')),'4.4 la cuota pagada no se paga dos veces');
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_movimiento_caja_org(%L,'7c000000-0000-4000-8000-000000000002','cobro',%L,999,'Otro')$$,:'org',:'c_pri')),'5.2 misma clave con otro contenido es rechazada');
-- Contador: puede anular gastos con motivo; miembro no
select pg_temp.como(3);
select public.registrar_movimiento_caja_org(:'org',gen_random_uuid(),'pago',:'c_cri',25000,'Café con cliente (QA)') as op_cafe \gset
select pg_temp.como(7);
select pg_temp.check(public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),:'op_cafe','Gasto personal, no de la empresa') is not null,'4.6 el contador anula un gasto con motivo');
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_movimiento_caja_org(%L,gen_random_uuid(),'pago',%L,-5,'Negativo')$$,:'org',:'c_pri')),'5.x importe negativo rechazado');
select pg_temp.como(1);
select pg_temp.check(pg_temp.rechaza(format($$select public.archivar_deuda_org(%L,%L)$$,:'org',:'d_cont'),'cuotas pendientes'),'4.6 un préstamo con cuotas pendientes no se archiva');
select pg_temp.check((select activa from public.org_deudas where id=:'d_cont'),'4.6 el préstamo sigue activo');
select public.guardar_prestamo_org(:'org',null,'QA Licencia anual',false,90000,1,current_date) as d_lic \gset
select public.pagar_cuota_deuda_org(:'org',gen_random_uuid(),(select id from public.org_deuda_cuotas where deuda_id=:'d_lic'),90000,:'c_pri');
select public.archivar_deuda_org(:'org',:'d_lic');
select pg_temp.check(not (select activa from public.org_deudas where id=:'d_lic'),'4.6 un préstamo pagado por completo se archiva');
-- Contexto: operar el hogar desde CaninDevs
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_movimiento_caja_org(%L,gen_random_uuid(),'pago',%L,1000,'X')$$,:'hogar',:'hc_edi')),'5.8 no se opera otro espacio sin seleccionarlo');

-- ============ Libro inmutable y balance ============
reset role;
select pg_temp.check(pg_temp.rechaza(format($$update public.org_operaciones set concepto='x' where id=%L$$,:'op_alfa1')),'L.1 org_operaciones no se modifica ni con superusuario');
select pg_temp.check(pg_temp.rechaza(format($$delete from public.org_apuntes where operacion_id=%L$$,:'op_alfa1')),'L.2 org_apuntes no se borra');
select pg_temp.check((select count(*) from (select o.id from public.org_operaciones o join public.org_apuntes a on a.operacion_id=o.id
   where o.espacio_id=:'org' and o.tipo='transferencia' group by o.id having abs(sum(a.importe_base_firmado))>0.5) x)=0,'L.3 cada transferencia suma cero en guaraníes');
-- Eliminar el viaje revierte sus reposiciones
select pg_temp.como(1);
select public.eliminar_evento_org(:'org',gen_random_uuid(),:'ev','Viaje de prueba QA');
reset role;
select pg_temp.check(pg_temp.saldo(:'c_cri')=0 and pg_temp.saldo(:'c_fer')=0 and pg_temp.saldo(:'c_edi')=0,'2.11 eliminar el evento revierte las reposiciones');
select pg_temp.check((select count(*) from public.org_evento_gastos where evento_id=:'ev' and estado='anulado')=6 and (select eliminado_at is not null from public.org_eventos where id=:'ev'),'2.11 gastos anulados y evento archivado (rastro visible)');
select pg_temp.check((select count(*) from public.org_operaciones where espacio_id=:'org' and tipo='reversion' and motivo is not null)>=6,'2.11 las reversas quedan en el libro con su motivo');
\echo === Saldos finales (datos inventados) ===
select c.nombre, c.moneda, pg_temp.saldo(c.id) saldo from public.org_cuentas c where c.espacio_id in (:'org',:'hogar') order by c.espacio_id, c.nombre;
