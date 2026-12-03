-- Se ejecuta dentro de la fixture de organizacion_unificada_test.sql, en Postgres efímero.
reset role;
savepoint reposicion_permisos;
create function pg_temp.denegado(sentencia text) returns boolean language plpgsql as $$
begin execute sentencia; return false; exception when sqlstate '42501' then return true; end $$;
grant execute on function pg_temp.denegado(text) to authenticated;
select pg_temp.como(1);
select public.actualizar_permisos_miembro(:'org',:'m_edi','[]','miembro',null);
reset role;
select pg_temp.como(2);
select public.guardar_deuda_org(:'org',null,'Reposición permisos',111062,current_date,true,:'c_edi') as deuda_perm \gset
select public.debitar_deuda_org(:'org',gen_random_uuid(),:'deuda_perm');
select pg_temp.check(not public.tiene_permiso(:'org','cuentas','pagar'),'miembro no tiene cuentas/pagar por ser titular de caja');
select pg_temp.check(pg_temp.denegado(format($$select public.reponer_deuda_org(%L,gen_random_uuid(),%L)$$,:'org',:'deuda_perm')),'RPC rechaza exactamente 42501 al miembro sin permiso');
reset role;
select count(*) as ops_antes from public.org_operaciones \gset
select pg_temp.saldo(:'c_pri') as saldo_antes \gset
update public.miembro_permisos set permitido=false where espacio_id=:'org' and miembro_id=:'m_fer' and recurso='cuentas' and accion='pagar';
select pg_temp.como(1);
select pg_temp.check(not public.tiene_permiso(:'org','cuentas','pagar'),'admin con permiso revocado no queda autorizado por rol');
select pg_temp.check(pg_temp.denegado(format($$select public.reponer_deuda_org(%L,gen_random_uuid(),%L)$$,:'org',:'deuda_perm')),'admin sin permiso efectivo también recibe 42501');
reset role;
select pg_temp.check((select count(*) from public.org_operaciones)=:'ops_antes'::int and pg_temp.saldo(:'c_pri')=:'saldo_antes'::numeric and (select estado_reposicion from public.org_deudas where id=:'deuda_perm')='Pendiente','rechazos no alteran operaciones, saldo ni estado');
update public.miembro_permisos set permitido=true where espacio_id=:'org' and miembro_id=:'m_edi' and recurso='cuentas' and accion='pagar';
select :'org'||'/operaciones/60000000-0000-4000-8000-000000000002/64000000-0000-4000-8000-000000000098.pdf' as ruta_perm \gset
select :'org'||'/operaciones/60000000-0000-4000-8000-000000000001/64000000-0000-4000-8000-000000000097.pdf' as ruta_ajena \gset
insert into storage.objects(bucket_id,name) values ('org-adjuntos',:'ruta_perm'),('org-adjuntos',:'ruta_ajena');
select pg_temp.como(2);
select pg_temp.check(public.tiene_permiso(:'org','cuentas','pagar'),'concesión explícita autoriza sin ascender el rol');
select pg_temp.check(pg_temp.denegado(format($$select public.reponer_deuda_org(%L,gen_random_uuid(),%L,'transferencia',%L)$$,:'org',:'deuda_perm','@archivo:'||:'ruta_ajena'||'|6822024')),'permiso de pago no habilita usar un archivo ajeno');
select public.reponer_deuda_org(:'org','64000000-0000-4000-8000-000000000099',:'deuda_perm','transferencia','@archivo:'||:'ruta_perm'||'|6822024') as op_perm \gset
select pg_temp.check(public.reponer_deuda_org(:'org','64000000-0000-4000-8000-000000000099',:'deuda_perm','transferencia','@archivo:'||:'ruta_perm'||'|6822024')=:'op_perm','reintento de reposición devuelve la misma operación');
reset role;
select pg_temp.check((select count(*) from public.org_apuntes where operacion_id=:'op_perm' and cuenta_id=:'c_pri' and importe_firmado=-111062)=1 and not exists(select 1 from public.org_apuntes where operacion_id=:'op_perm' and cuenta_id<>:'c_pri'),'origen real es Caja Principal, no caja del actor');
select pg_temp.check((select comprobante_nro='6822024' and comprobante_url=:'ruta_perm' from public.org_operaciones where id=:'op_perm'),'reposición conserva número y archivo privado del comprobante');
select pg_temp.como(5);
select pg_temp.check(pg_temp.denegado(format($$select public.reponer_deuda_org(%L,gen_random_uuid(),%L)$$,:'org',:'deuda_perm')),'Solo ver sigue sin autorización');
reset role;
select pg_temp.como(6);
select pg_temp.check(pg_temp.denegado(format($$select public.reponer_deuda_org(%L,gen_random_uuid(),%L)$$,:'org',:'deuda_perm')),'otra organización no puede operar la reposición');
reset role;
select pg_temp.como(2);
select public.guardar_deuda_org(:'org',null,'Reposición permiso delegado',1000,current_date,true,:'c_edi') as deuda_lectura \gset
select public.debitar_deuda_org(:'org',gen_random_uuid(),:'deuda_lectura');
reset role;
update public.miembro_permisos p set permitido=true from public.espacio_miembros m
where p.miembro_id=m.id and p.espacio_id=:'org' and m.usuario_id='60000000-0000-4000-8000-000000000005'
  and p.recurso='cuentas' and p.accion='pagar';
select pg_temp.como(5);
select pg_temp.check(public.tiene_permiso(:'org','cuentas','pagar') and (select rol_plantilla='lectura' from public.espacio_miembros where espacio_id=:'org' and usuario_id=auth.uid()),'lectura conserva plantilla y puede recibir permiso efectivo explícito');
select public.reponer_deuda_org(:'org',gen_random_uuid(),:'deuda_lectura') as op_lectura \gset
reset role;
select pg_temp.check((select estado_reposicion='Enviado' from public.org_deudas where id=:'deuda_lectura') and (select count(*) from public.org_apuntes where operacion_id=:'op_lectura' and cuenta_id=:'c_pri' and importe_firmado=-1000)=1,'RPC permite reposición desde principal a lectura con permiso efectivo');
update public.miembro_permisos p set permitido=false from public.espacio_miembros m
where p.miembro_id=m.id and p.espacio_id=:'org' and m.usuario_id='60000000-0000-4000-8000-000000000005'
  and p.recurso='cuentas' and p.accion='pagar';
select pg_temp.como(5);
select pg_temp.check(pg_temp.denegado(format($$select public.reponer_deuda_org(%L,gen_random_uuid(),%L)$$,:'org',:'deuda_lectura')),'revocar permiso de lectura vuelve a rechazar exactamente 42501');
reset role;
rollback to savepoint reposicion_permisos;
