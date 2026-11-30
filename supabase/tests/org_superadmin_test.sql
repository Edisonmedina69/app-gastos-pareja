-- Etapa 1i: superadmin sobre organizaciones. 1 admin · 2 Cargar y ver · 3 Solo ver · 4 superadmin (sin membresía) Datos sintéticos; termina en rollback.
-- 1 admin · 2 Cargar y ver · 3 Solo ver
begin;
insert into auth.users(id,email) select ('7c000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,'superadmin-'||i||'@example.invalid' from generate_series(1,4) i;
insert into auth.sessions(id,user_id) select id,id from auth.users where email like 'superadmin-%@example.invalid';
insert into public.org_piloto_usuarios values ('7c000000-0000-4000-8000-000000000001');
create function pg_temp.como(i integer) returns void language plpgsql as $$
begin
 perform set_config('request.jwt.claims',jsonb_build_object('sub',('7c000000-0000-4000-8000-'||lpad(i::text,12,'0')),'session_id',('7c000000-0000-4000-8000-'||lpad(i::text,12,'0')),'role','authenticated')::text,true);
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

insert into public.perfiles(id,nombre,rol) values('7c000000-0000-4000-8000-000000000004','Soporte','superadmin') on conflict (id) do update set rol = 'superadmin';
select pg_temp.como(1);
select public.crear_organizacion('Superadmin QA',2) as org \gset
select public.seleccionar_espacio(:'org');
select token from public.crear_invitacion_org(:'org','miembro',1) \gset inv_
select token from public.crear_invitacion_org(:'org','lectura',1) \gset invl_
reset role;
select pg_temp.como(2); select public.aceptar_invitacion_org(:'inv_token',2); select public.seleccionar_espacio(:'org'); reset role;
select pg_temp.como(3); select public.aceptar_invitacion_org(:'invl_token',2); select public.seleccionar_espacio(:'org'); reset role;
select id as m1 from public.espacio_miembros where espacio_id=:'org' and usuario_id='7c000000-0000-4000-8000-000000000001' \gset
select id as m2 from public.espacio_miembros where espacio_id=:'org' and usuario_id='7c000000-0000-4000-8000-000000000002' \gset
select id as m3 from public.espacio_miembros where espacio_id=:'org' and usuario_id='7c000000-0000-4000-8000-000000000003' \gset
select pg_temp.como(1);
select public.crear_caja_org(:'org','Caja Principal','PYG',:'m1',true) as caja \gset
select public.registrar_movimiento_caja_org(:'org',gen_random_uuid(),'cobro',:'caja',750000,'Fondo');
reset role;

-- Solo superadmin
select pg_temp.como(1);
select pg_temp.check(pg_temp.rechaza('select * from public.superadmin_organizaciones_org()','Solo superadmin'),'un admin de organización no usa el panel de superadmin');
select pg_temp.check(pg_temp.rechaza(format($$select public.superadmin_renombrar_org(%L,'X')$$,:'org'),'Solo superadmin'),'un admin de organización no renombra desde superadmin');
reset role;

select pg_temp.como(4);
select pg_temp.check((select miembros_activos=3 and admins=1 and cajas=1 and operaciones=1 and saldo_base=750000 and tipo='organizacion' from public.superadmin_organizaciones_org() where id=:'org'),'listado con métricas de la organización');
select pg_temp.check((select count(*)=3 and bool_or(email='superadmin-2@example.invalid' and plantilla='miembro') from public.superadmin_miembros_org(:'org')),'integrantes con email y plantilla');
select pg_temp.check(pg_temp.rechaza(format($$select public.registrar_movimiento_caja_org(%L,gen_random_uuid(),'cobro',%L,1,'X')$$,:'org',:'caja'),'El espacio cambió'),'el superadmin no opera finanzas de una organización ajena');

-- Plantillas y último administrador
select pg_temp.check(pg_temp.rechaza(format($$select public.superadmin_cambiar_plantilla_org(%L,%L,'lectura')$$,:'org',:'m1'),'al menos un administrador'),'no se quita al último administrador');
select pg_temp.check(pg_temp.rechaza(format($$select public.superadmin_cambiar_plantilla_org(%L,%L,'jefe')$$,:'org',:'m2'),'Plantilla inválida'),'plantilla válida');
select public.superadmin_cambiar_plantilla_org(:'org',:'m2','admin');
reset role;
select pg_temp.check((select rol_plantilla='admin' from public.espacio_miembros where id=:'m2') and (select count(*)>0 and bool_and(permitido) from public.miembro_permisos where miembro_id=:'m2'),'promover a administrador aplica todos sus permisos');
select pg_temp.como(4);
select public.superadmin_cambiar_plantilla_org(:'org',:'m1','miembro');
reset role;
select pg_temp.check((select rol_plantilla='miembro' from public.espacio_miembros where id=:'m1'),'con otro administrador sí se cambia la plantilla');
select pg_temp.como(4);

-- Desactivar con motivo; nunca al último administrador
select pg_temp.check(pg_temp.rechaza(format($$select public.superadmin_desactivar_miembro_org(%L,%L,' ')$$,:'org',:'m3'),'motivo'),'desactivar exige motivo');
select pg_temp.check(pg_temp.rechaza(format($$select public.superadmin_desactivar_miembro_org(%L,%L,'Salida')$$,:'org',:'m2'),'al menos un administrador'),'no se desactiva al último administrador');
select public.superadmin_desactivar_miembro_org(:'org',:'m3','Dejó la empresa');
reset role;
select pg_temp.check((select not activo from public.espacio_miembros where id=:'m3'),'desactivar un integrante');
select pg_temp.como(4);
select pg_temp.check((select miembros_activos=2 from public.superadmin_organizaciones_org() where id=:'org'),'el listado refleja la baja');

-- Renombrar y auditoría
select pg_temp.check(pg_temp.rechaza(format($$select public.superadmin_renombrar_org(%L,'  ')$$,:'org'),'nombre de la organización'),'nombre obligatorio');
select public.superadmin_renombrar_org(:'org','CaninDevs SA');
select pg_temp.check((select nombre='CaninDevs SA' from public.superadmin_organizaciones_org() where id=:'org'),'renombrar la organización');
reset role;
select pg_temp.check((select count(*)=4 and bool_and(actor_id='7c000000-0000-4000-8000-000000000004') from public.org_auditoria where espacio_id=:'org' and accion like 'superadmin_%'),'cada acción de superadmin queda en la auditoría');
rollback;
