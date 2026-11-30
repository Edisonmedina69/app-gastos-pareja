-- Etapa 1j: crear, unirse y configurar la organización. 1 admin · 2 Cargar y ver · 3 Solo ver · 4 sin espacio Datos sintéticos; termina en rollback.
-- 1 admin · 2 Cargar y ver · 3 Solo ver
begin;
insert into auth.users(id,email) select ('7e000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,'config-'||i||'@example.invalid' from generate_series(1,4) i;
insert into auth.sessions(id,user_id) select id,id from auth.users where email like 'config-%@example.invalid';
insert into public.org_piloto_usuarios values ('7e000000-0000-4000-8000-000000000001');
create function pg_temp.como(i integer) returns void language plpgsql as $$
begin
 perform set_config('request.jwt.claims',jsonb_build_object('sub',('7e000000-0000-4000-8000-'||lpad(i::text,12,'0')),'session_id',('7e000000-0000-4000-8000-'||lpad(i::text,12,'0')),'role','authenticated')::text,true);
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

select pg_temp.como(1);
select public.crear_organizacion('Config QA',2) as org \gset
select public.seleccionar_espacio(:'org');
select token from public.crear_invitacion_org(:'org','miembro',1) \gset inv_
select token from public.crear_invitacion_org(:'org','lectura',2) \gset invl_
select id as invl_id from public.org_invitaciones where espacio_id=:'org' and rol='lectura' \gset
reset role;
select pg_temp.como(2); select public.aceptar_invitacion_org(:'inv_token',2); select public.seleccionar_espacio(:'org'); reset role;
select pg_temp.como(3); select public.aceptar_invitacion_org(:'invl_token',2); select public.seleccionar_espacio(:'org'); reset role;
select id as m2 from public.espacio_miembros where espacio_id=:'org' and usuario_id='7e000000-0000-4000-8000-000000000002' \gset

-- Unirse por enlace: una invitación de un solo uso no se reutiliza; revocada ya no sirve
select pg_temp.como(4);
select pg_temp.check(public.aceptar_invitacion_org(:'inv_token',2)->>'error' like '%agotó sus usos%','una invitación de un uso no se reutiliza');
reset role;
select pg_temp.como(1);
select public.revocar_invitacion_org(:'org',:'invl_id');
reset role;
select pg_temp.como(4);
select pg_temp.check(public.aceptar_invitacion_org(:'invl_token',2)->>'error' like '%revocada%','una invitación revocada no permite unirse');
reset role;

-- Renombrar: solo admin, con nombre válido y auditoría
select pg_temp.como(2);
select pg_temp.check(pg_temp.rechaza(format($$select public.renombrar_organizacion_org(%L,'X')$$,:'org'),'Solo admin'),'un integrante no admin no renombra');
reset role;
select pg_temp.como(1);
select pg_temp.check(pg_temp.rechaza(format($$select public.renombrar_organizacion_org(%L,'  ')$$,:'org'),'nombre de la organización'),'nombre obligatorio');
select public.renombrar_organizacion_org(:'org','CaninDevs SA');
reset role;
select pg_temp.check((select nombre_familia='CaninDevs SA' from public.espacios where id=:'org') and exists(select 1 from public.org_auditoria where espacio_id=:'org' and accion='renombrar'),'el admin renombra y queda auditado');

-- Salir: el último admin no puede irse dejando integrantes; un integrante sí
select pg_temp.como(1);
select pg_temp.check(pg_temp.rechaza(format($$select public.salir_de_espacio(%L)$$,:'org'),'Asigná otro administrador'),'el último administrador no puede salir con integrantes');
reset role;
select pg_temp.como(3);
select public.salir_de_espacio(:'org');
reset role;
select pg_temp.check((select not activo from public.espacio_miembros where espacio_id=:'org' and usuario_id='7e000000-0000-4000-8000-000000000003'),'un integrante sale de la organización');
select pg_temp.como(1);
select public.actualizar_permisos_miembro(:'org',:'m2','[]'::jsonb,'admin',null);
select public.salir_de_espacio(:'org');
reset role;
select pg_temp.check((select not activo from public.espacio_miembros where espacio_id=:'org' and usuario_id='7e000000-0000-4000-8000-000000000001'),'con otro administrador, el admin sí puede salir');
rollback;
