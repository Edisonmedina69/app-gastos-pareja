-- Issues #41–#45: escenario CaninDevs con datos sintéticos; termina en rollback.
-- 1 Fernando (admin) · 2 Edison · 3 Nelson · 4 Cristian (Cargar y ver) · 5 Lectura · 6 otra organización.
begin;
insert into auth.users(id,email)
 select ('60000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,'org41-'||i||'@example.invalid' from generate_series(1,6) i;
insert into auth.sessions(id,user_id) select id,id from auth.users where email like 'org41-%@example.invalid';
insert into public.org_piloto_usuarios values ('60000000-0000-4000-8000-000000000001'),('60000000-0000-4000-8000-000000000006');

create function pg_temp.como(i integer) returns void language plpgsql as $$
begin
 perform set_config('request.jwt.claims',jsonb_build_object('sub',('60000000-0000-4000-8000-'||lpad(i::text,12,'0')),'session_id',('60000000-0000-4000-8000-'||lpad(i::text,12,'0')),'role','authenticated')::text,true);
 perform set_config('request.headers','{"x-app-version":"2"}',true);
 perform set_config('role','authenticated',true);
end $$;
create function pg_temp.check(ok boolean,msg text) returns void language plpgsql as $$
begin if ok is not true then raise exception 'FALLO %',msg; end if; raise notice 'OK %',msg; end $$;
-- Ejecuta una sentencia que debe fallar (devuelve true si fue rechazada).
create function pg_temp.rechaza(sentencia text) returns boolean language plpgsql as $$
begin execute sentencia; return false; exception when others then return true; end $$;
grant execute on function pg_temp.como(integer),pg_temp.check(boolean,text),pg_temp.rechaza(text) to authenticated,anon;
create function pg_temp.saldo(c uuid) returns numeric language sql as $$ select coalesce(sum(importe_firmado),0) from public.org_apuntes where cuenta_id=c $$;

-- Organización y equipo
select pg_temp.como(1);
select public.crear_organizacion('CaninDevs',2) as org \gset
select public.seleccionar_espacio(:'org');
select token from public.crear_invitacion_org(:'org','miembro',3) \gset inv_
select token from public.crear_invitacion_org(:'org','lectura',1) \gset invl_
reset role;
select pg_temp.como(2); select public.aceptar_invitacion_org(:'inv_token',2); select public.seleccionar_espacio(:'org'); reset role;
select pg_temp.como(3); select public.aceptar_invitacion_org(:'inv_token',2); select public.seleccionar_espacio(:'org'); reset role;
select pg_temp.como(4); select public.aceptar_invitacion_org(:'inv_token',2); select public.seleccionar_espacio(:'org'); reset role;
select pg_temp.como(5); select public.aceptar_invitacion_org(:'invl_token',2); select public.seleccionar_espacio(:'org'); reset role;
select id as m_fer from public.espacio_miembros where espacio_id=:'org' and usuario_id='60000000-0000-4000-8000-000000000001' \gset
select id as m_edi from public.espacio_miembros where espacio_id=:'org' and usuario_id='60000000-0000-4000-8000-000000000002' \gset

-- #41 Perfil con apodo y fotos
select pg_temp.como(2);
select public.actualizar_perfil_org(:'org','Edison','@edi','data:image/png;base64,iVBORw0KGgo=');
select pg_temp.check(pg_temp.rechaza(format($$select public.actualizar_perfil_org(%L,'Edison','@edi',null,'data:image/png;base64,AAAA',true)$$,:'org')),'solo admin cambia la foto de la organización');
select pg_temp.check(pg_temp.rechaza(format($$select public.actualizar_perfil_org(%L,'Edison','@edi','javascript:alert(1)')$$,:'org')),'foto con esquema inválido rechazada');
select pg_temp.check((select apodo from public.listar_equipo_org(:'org') where nombre='Edison')='@edi','equipo lista apodo');
reset role;
select pg_temp.como(1);
select public.actualizar_perfil_org(:'org','Fernando','@fer',null,'data:image/png;base64,iVBORw0KGgo=',true);
select pg_temp.check(public.obtener_foto_espacio_org(:'org') like 'data:image/png%','foto de organización guardada');

-- #41 Cajas: principal única, responsable y gasto rápido
select public.crear_caja_org(:'org','Caja Principal','PYG',:'m_fer',true) as c_pri \gset
select public.crear_caja_org(:'org','Caja de Edison','PYG',:'m_edi',false) as c_edi \gset
select public.crear_caja_org(:'org','Caja temporal','PYG',null,true) as c_tmp \gset
select pg_temp.check((select count(*) from public.org_saldos_cuentas where es_principal)=1,'una sola Caja Principal');
select public.configurar_caja_org(:'org',:'c_pri',true);
select pg_temp.check((select es_principal from public.org_saldos_cuentas where id=:'c_pri') and (select responsable_nombre from public.org_saldos_cuentas where id=:'c_edi')='Edison','principal reasignada y responsable visible');
select pg_temp.check(pg_temp.rechaza(format($$select public.crear_caja_org(%L,'Caja USD','USD')$$,:'org')),'caja USD exige cotización');
select public.registrar_movimiento_caja_org(:'org','61000000-0000-4000-8000-000000000001','cobro',:'c_pri',6000000,'Aporte inicial') as op_aporte \gset
select pg_temp.check(public.registrar_movimiento_caja_org(:'org','61000000-0000-4000-8000-000000000001','cobro',:'c_pri',6000000,'Aporte inicial')=:'op_aporte','reintento idempotente devuelve la misma operación');
reset role;
select pg_temp.como(2);
select public.registrar_movimiento_caja_org(:'org','61000000-0000-4000-8000-000000000002','cobro',:'c_edi',1200000,'Fondo Edison') as op_fondo \gset
select public.registrar_movimiento_caja_org(:'org','61000000-0000-4000-8000-000000000003','pago',:'c_edi',85000,'Insumos para oficina','efectivo',null,null,current_date,true) as op_gasto \gset
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_movimiento_caja_org(%L,gen_random_uuid(),'pago',%L,1000,'X','inexistente')$$,:'org',:'c_edi')),'medio fuera de catálogo rechazado');
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_movimiento_caja_org(%L,gen_random_uuid(),%L,'error')$$,:'org',:'op_gasto')),'Cargar y ver no anula');
reset role;
select pg_temp.como(5);
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_movimiento_caja_org(%L,gen_random_uuid(),'pago',%L,1000,'X')$$,:'org',:'c_edi')),'Solo ver no registra');
select pg_temp.check((select count(*) from public.org_movimientos_caja)>=3,'Solo ver consulta movimientos');
reset role;
select pg_temp.check(pg_temp.saldo(:'c_edi')=1115000 and pg_temp.saldo(:'c_pri')=6000000,'saldos tras gasto rápido');

-- #45 Ajuste y anulación con motivo obligatorio
select pg_temp.como(1);
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_movimiento_caja_org(%L,gen_random_uuid(),%L,'  ')$$,:'org',:'op_gasto')),'motivo obligatorio');
select public.ajustar_movimiento_caja_org(:'org','62000000-0000-4000-8000-000000000001',:'op_gasto','Ticket corregido',90000) as op_ajuste \gset
select pg_temp.check(public.ajustar_movimiento_caja_org(:'org','62000000-0000-4000-8000-000000000001',:'op_gasto','Ticket corregido',90000)=:'op_ajuste','ajuste idempotente');
reset role;
select pg_temp.check(pg_temp.saldo(:'c_edi')=1110000,'ajuste corrige saldo de la caja');
select pg_temp.como(1);
select pg_temp.check((select anulado from public.org_movimientos_caja where id=:'op_gasto') and (select reemplaza_a from public.org_movimientos_caja where id=:'op_ajuste')=:'op_gasto','original anulado y reemplazo enlazado');
select public.ajustar_movimiento_caja_org(:'org','62000000-0000-4000-8000-000000000002',:'op_ajuste','Gasto duplicado');
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_movimiento_caja_org(%L,gen_random_uuid(),%L,'otra vez')$$,:'org',:'op_ajuste')),'no se anula dos veces');
reset role;
select pg_temp.check(pg_temp.saldo(:'c_edi')=1200000,'anulación restaura saldo');
select pg_temp.check(pg_temp.rechaza(format($$update public.org_operaciones set concepto='x' where id=%L$$,:'op_gasto')),'libro inmutable');

-- #42 Cuentas por cobrar
select pg_temp.como(1);
select public.guardar_cuenta_por_cobrar_org(:'org',null,'Comercial del Este','Portal comercial',2400000,current_date,'mensual') as cxc \gset
select public.guardar_cuenta_por_cobrar_org(:'org',null,'Estudio Norte','Mantenimiento web',850000,current_date - 5) as cxc2 \gset
select public.guardar_cuenta_por_cobrar_org(:'org',:'cxc2','Estudio Norte','Mantenimiento web',900000,current_date - 5);
select public.cobrar_cuenta_por_cobrar_org(:'org','63000000-0000-4000-8000-000000000001',:'cxc',null,'transferencia','TRX-1') as op_cobro \gset
select pg_temp.check(public.cobrar_cuenta_por_cobrar_org(:'org','63000000-0000-4000-8000-000000000001',:'cxc',null,'transferencia','TRX-1')=:'op_cobro','cobro idempotente');
select pg_temp.check(pg_temp.rechaza(format($$select public.cobrar_cuenta_por_cobrar_org(%L,gen_random_uuid(),%L)$$,:'org',:'cxc')),'no se cobra dos veces');
select pg_temp.check((select count(*) from public.cuentas_por_cobrar where cliente_nombre='Comercial del Este' and estado='pendiente' and fecha_vencimiento=(current_date + interval '1 month')::date)=1,'mensual genera la próxima cuota');
select pg_temp.check(pg_temp.rechaza(format($$select public.eliminar_cuenta_por_cobrar_org(%L,%L)$$,:'org',:'cxc')),'cobrada no se elimina');
select public.eliminar_cuenta_por_cobrar_org(:'org',:'cxc2');
reset role;
select pg_temp.check(pg_temp.saldo(:'c_pri')=8400000,'cobro acredita en Caja Principal por defecto');

-- #43 Débito automático y reposición en 3 pasos
select pg_temp.como(2);
select public.guardar_deuda_org(:'org',null,'Servidor Cloud / Hosting',320000,current_date,true,:'c_edi') as deuda \gset
select public.debitar_deuda_org(:'org','64000000-0000-4000-8000-000000000001',:'deuda');
select pg_temp.check(pg_temp.rechaza(format($$select public.reponer_deuda_org(%L,gen_random_uuid(),%L)$$,:'org',:'deuda')),'Cargar y ver no repone desde la principal');
reset role;
select pg_temp.check(pg_temp.saldo(:'c_edi')=880000,'débito sale de Caja de Edison');
select pg_temp.como(1);
select public.reponer_deuda_org(:'org','64000000-0000-4000-8000-000000000002',:'deuda','transferencia','84921');
select pg_temp.check((select estado_reposicion from public.org_deudas where id=:'deuda')='Enviado','estado Enviado');
select pg_temp.check(pg_temp.rechaza(format($$select public.confirmar_recepcion_deuda_org(%L,gen_random_uuid(),%L)$$,:'org',:'deuda')),'solo el titular confirma Recibido');
reset role;
select pg_temp.como(2);
select public.confirmar_recepcion_deuda_org(:'org','64000000-0000-4000-8000-000000000003',:'deuda');
select pg_temp.check((select estado_reposicion from public.org_deudas where id=:'deuda')='Recibido','estado Recibido');
reset role;
select pg_temp.check(pg_temp.saldo(:'c_edi')=1200000 and pg_temp.saldo(:'c_pri')=8080000,'reposición neta: Edison restituido, principal descontada');

-- Revisión PR #46: correcciones
select pg_temp.como(1);
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_movimiento_caja_org(%L,gen_random_uuid(),'pago',%L,-500000,'Negativo')$$,:'org',:'c_pri')),'importe negativo rechazado');
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_movimiento_caja_org(%L,gen_random_uuid(),'cobro',%L,0,'Cero')$$,:'org',:'c_pri')),'importe cero rechazado');
-- Cobro mensual anulado no duplica la cuota siguiente
select public.guardar_cuenta_por_cobrar_org(:'org',null,'Cliente Mensual','Soporte',100000,current_date,'mensual') as cxm \gset
select public.cobrar_cuenta_por_cobrar_org(:'org',gen_random_uuid(),:'cxm') as op_cxm \gset
select id as cxm_sig from public.cuentas_por_cobrar where generada_por=:'cxm' \gset
select public.cobrar_cuenta_por_cobrar_org(:'org',gen_random_uuid(),:'cxm_sig') as op_cxm_sig \gset
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_movimiento_caja_org(%L,gen_random_uuid(),%L,'error')$$,:'org',:'op_cxm')),'no se anula un cobro con la cuota siguiente ya cobrada');
select public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),:'op_cxm_sig','error');
select public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),:'op_cxm','error');
select pg_temp.check((select count(*) from public.cuentas_por_cobrar where cliente_nombre='Cliente Mensual')=1 and (select estado from public.cuentas_por_cobrar where id=:'cxm')='pendiente','anular el cobro mensual borra la cuota generada');
-- Concepto largo no rompe el cobro ni la transferencia
select public.guardar_cuenta_por_cobrar_org(:'org',null,repeat('C',120),repeat('x',160),1000,current_date) as cxl \gset
select pg_temp.check(public.cobrar_cuenta_por_cobrar_org(:'org',gen_random_uuid(),:'cxl') is not null,'cliente + concepto largos se truncan a 160');
-- Deuda manual: pagar una vez por mes, anular y archivar
select public.guardar_deuda_org(:'org',null,'Alquiler',500000,current_date,false,null) as alq \gset
select public.pagar_deuda_org(:'org',gen_random_uuid(),:'alq') as op_alq \gset
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_deuda_org(%L,gen_random_uuid(),%L)$$,:'org',:'alq')),'deuda manual no se paga dos veces en el mes');
select pg_temp.check((select fecha_vencimiento from public.org_deudas where id=:'alq')=(current_date + interval '1 month')::date,'pago manual avanza el vencimiento');
select public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),:'op_alq','pago duplicado');
select pg_temp.check((select fecha_vencimiento from public.org_deudas where id=:'alq')=current_date and (select debito_movimiento_id from public.org_deudas where id=:'alq') is null,'anular el pago restaura el vencimiento');
select public.archivar_deuda_org(:'org',:'alq');
select pg_temp.check(not (select activa from public.org_deudas where id=:'alq'),'deuda archivada');
-- Débito: un solo débito por mes y anulación en orden inverso
select public.guardar_deuda_org(:'org',null,'Dominio',100000,current_date,true,:'c_pri') as dom \gset
select public.debitar_deuda_org(:'org',gen_random_uuid(),:'dom');
select pg_temp.check(pg_temp.rechaza(format($$select public.debitar_deuda_org(%L,gen_random_uuid(),%L)$$,:'org',:'dom')),'débito automático no se repite en el mes');
select debito_movimiento_id as op_deb, reposicion_movimiento_id as op_rep, recepcion_movimiento_id as op_rec from public.org_deudas where id=:'deuda' \gset
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_movimiento_caja_org(%L,gen_random_uuid(),%L,'x')$$,:'org',:'op_rep')),'no se anula la reposición antes que la recepción');
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_movimiento_caja_org(%L,gen_random_uuid(),%L,'x')$$,:'org',:'op_deb')),'no se anula el débito antes que la reposición');
select public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),:'op_rec','error de recepción');
select pg_temp.check((select estado_reposicion from public.org_deudas where id=:'deuda')='Enviado','anular la recepción vuelve a Enviado');
select public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),:'op_rep','error de reposición');
select public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),:'op_deb','débito rechazado por el banco');
select pg_temp.check((select debito_movimiento_id is null and estado_reposicion='Pendiente' from public.org_deudas where id=:'deuda'),'anular el débito cierra la reposición');
reset role;
select pg_temp.check(pg_temp.saldo(:'c_edi')=1200000,'saldo de Edison íntegro tras anular débito, reposición y recepción');
-- Caja sin responsable: admin confirma la recepción
select pg_temp.como(1);
select public.crear_caja_org(:'org','Caja sin responsable','PYG') as c_sin \gset
select public.guardar_deuda_org(:'org',null,'Licencia',50000,current_date,true,:'c_sin') as lic \gset
select public.debitar_deuda_org(:'org',gen_random_uuid(),:'lic');
select public.reponer_deuda_org(:'org',gen_random_uuid(),:'lic');
select public.confirmar_recepcion_deuda_org(:'org',gen_random_uuid(),:'lic');
select pg_temp.check((select estado_reposicion from public.org_deudas where id=:'lic')='Recibido','admin confirma si la caja no tiene responsable');
reset role;

select pg_temp.saldo(:'c_pri') as pri0 \gset
-- #44 Eventos: OK bloqueado a involucrados y transferencia desde Caja Principal
select pg_temp.como(2);
select public.crear_evento_org(:'org','Viaje visita a cliente CDE','viaje',current_date,array['60000000-0000-4000-8000-000000000002','60000000-0000-4000-8000-000000000004']::uuid[]) as ev \gset
select public.registrar_gasto_evento_org(:'org',:'ev','Combustible',250000,'PYG',1,:'c_edi') as g1 \gset
select public.registrar_gasto_evento_org(:'org',:'ev',repeat('H',160),280000,'PYG',1,:'c_edi') as g2 \gset
select pg_temp.check(pg_temp.rechaza(format($$select public.aprobar_gastos_evento_org(%L,%L,array[%L]::uuid[])$$,:'org',:'ev',:'g1')),'involucrado no se da el OK');
reset role;
select pg_temp.como(4);
select public.registrar_gasto_evento_org(:'org',:'ev','Almuerzo cliente',90000) as g3 \gset
select public.editar_gasto_evento_org(:'org',:'g3','Almuerzo con cliente',95000);
reset role;
select pg_temp.como(3);
select pg_temp.check(public.aprobar_gastos_evento_org(:'org',:'ev',array[:'g1',:'g2',:'g3']::uuid[])=3,'Nelson da OK a 3 gastos');
select pg_temp.check(pg_temp.rechaza(format($$select public.transferir_gastos_evento_org(%L,gen_random_uuid(),%L,array[%L,%L,%L]::uuid[])$$,:'org',:'ev',:'g1',:'g2',:'g3')),'gasto sin caja destino bloquea la transferencia');
select pg_temp.check(public.transferir_gastos_evento_org(:'org','65000000-0000-4000-8000-000000000001',:'ev',array[:'g1',:'g2']::uuid[])=2,'transferencia de gastos con OK');
reset role;
select pg_temp.check(pg_temp.saldo(:'c_edi')=1730000 and pg_temp.saldo(:'c_pri')=:pri0 - 530000,'transferencia acredita a Edison desde la principal');
select pg_temp.como(4);
select pg_temp.check(pg_temp.rechaza(format($$select public.editar_gasto_evento_org(%L,%L,'x',1)$$,:'org',:'g1')),'transferido no se edita directo');
reset role;
select pg_temp.como(1);
select id as m_nel from public.espacio_miembros where espacio_id=:'org' and usuario_id='60000000-0000-4000-8000-000000000003' \gset
select public.actualizar_permisos_miembro(:'org',:'m_nel','[{"recurso":"gastos","accion":"anular","permitido":true}]');
reset role;
select pg_temp.como(3);
select pg_temp.check(pg_temp.rechaza(format($$select public.eliminar_evento_org(%L,gen_random_uuid(),%L,'sin permiso')$$,:'org',:'ev')),'eliminar evento con transferencias exige cuentas.anular');
reset role;
select pg_temp.como(1);
select pg_temp.check(pg_temp.rechaza(format($$select public.eliminar_evento_org(%L,gen_random_uuid(),%L)$$,:'org',:'ev')),'eliminar evento con transferencias exige motivo');
select public.eliminar_evento_org(:'org','66000000-0000-4000-8000-000000000001',:'ev','Viaje cancelado');
reset role;
select pg_temp.check(pg_temp.saldo(:'c_edi')=1200000 and pg_temp.saldo(:'c_pri')=:pri0,'eliminar evento revierte saldos');
select pg_temp.check((select count(*) from public.org_evento_gastos where evento_id=:'ev' and estado='anulado')=2,'gastos transferidos quedan anulados con auditoría');

-- #45 Equipo en 1 clic y aislamiento
select pg_temp.como(1);
select public.actualizar_permisos_miembro(:'org',:'m_edi','[]','lectura',null);
reset role;
select pg_temp.como(2);
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_movimiento_caja_org(%L,gen_random_uuid(),'pago',%L,1000,'X')$$,:'org',:'c_edi')),'cambio a Solo ver se aplica en 1 clic');
reset role;
select pg_temp.como(6);
select public.crear_organizacion('Otra organización',2) as org_b \gset
select public.seleccionar_espacio(:'org_b');
select pg_temp.check((select count(*) from public.cuentas_por_cobrar)=0 and (select count(*) from public.org_eventos)=0 and (select count(*) from public.org_deudas)=0,'aislamiento entre organizaciones');
select pg_temp.check(pg_temp.rechaza(format($$select public.cobrar_cuenta_por_cobrar_org(%L,gen_random_uuid(),%L)$$,:'org',:'cxc')),'otra organización no opera datos ajenos');
reset role;
rollback;
