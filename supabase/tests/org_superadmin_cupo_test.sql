-- Cupo de integrantes cambiado por superadmin. Datos inventados; termina en rollback.
-- 1 admin de la organización · 2..5 invitados · 6 superadmin (sin membresía)
begin;
insert into auth.users(id,email) select ('7f000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,'cupo-'||i||'@example.invalid' from generate_series(1,6) i;
insert into auth.sessions(id,user_id) select id,id from auth.users where email like 'cupo-%@example.invalid';
insert into public.org_piloto_usuarios values ('7f000000-0000-4000-8000-000000000001');
insert into public.perfiles(id,nombre,rol) values('7f000000-0000-4000-8000-000000000006','Soporte','superadmin') on conflict (id) do update set rol = 'superadmin';
create function pg_temp.como(i integer) returns void language plpgsql as $$
begin
 perform set_config('request.jwt.claims',jsonb_build_object('sub',('7f000000-0000-4000-8000-'||lpad(i::text,12,'0')),'session_id',('7f000000-0000-4000-8000-'||lpad(i::text,12,'0')),'role','authenticated')::text,true);
 perform set_config('request.headers','{"x-app-version":"2"}',true);
 perform set_config('role','authenticated',true);
end $$;
create function pg_temp.check(ok boolean,msg text) returns void language plpgsql as $$
begin if ok is not true then raise exception 'FALLO %',msg; end if; raise notice 'OK %',msg; end $$;
create function pg_temp.rechaza(sentencia text, motivo text) returns boolean language plpgsql as $$
begin execute sentencia; return false;
exception when others then
  if position(motivo in sqlerrm) = 0 then raise notice 'Motivo inesperado: %', sqlerrm; return false; end if;
  return true;
end $$;
grant execute on function pg_temp.como(integer),pg_temp.check(boolean,text),pg_temp.rechaza(text,text) to authenticated,anon;
create function pg_temp.auditorias(e uuid) returns bigint language sql as $$ select count(*) from public.org_auditoria where espacio_id=e and accion='superadmin_cupo' $$;

select pg_temp.como(1);
select public.crear_organizacion('Cupo QA',2) as org \gset
select public.seleccionar_espacio(:'org');
select token from public.crear_invitacion_org(:'org','miembro',10) \gset inv_
reset role;
update public.espacios set limite_usuarios = 2 where id = :'org';  -- como Familia Medina en producción
select pg_temp.como(2); select public.aceptar_invitacion_org(:'inv_token',2); reset role;
select pg_temp.como(3);
select pg_temp.check((public.aceptar_invitacion_org(:'inv_token',2))->>'error' like 'Límite%','con el cupo lleno no entra un tercero');
reset role;

-- Permisos
select pg_temp.como(1);
select pg_temp.check(pg_temp.rechaza(format($$select public.superadmin_cambiar_limite_org(%L,4)$$,:'org'),'Solo superadmin'),'el admin de la organización no cambia su propio cupo');
reset role;
set local role anon;
select pg_temp.check(pg_temp.rechaza(format($$select public.superadmin_cambiar_limite_org(%L,4)$$,:'org'),'permission denied for function superadmin_cambiar_limite_org'),'anónimo no puede ejecutar la función');
reset role;

-- Validaciones
select pg_temp.como(6);
select pg_temp.check(pg_temp.rechaza(format($$select public.superadmin_cambiar_limite_org(%L,0)$$,:'org'),'entre 1 y 10'),'cupo 0 rechazado');
select pg_temp.check(pg_temp.rechaza(format($$select public.superadmin_cambiar_limite_org(%L,11)$$,:'org'),'entre 1 y 10'),'cupo 11 rechazado');
select pg_temp.check(pg_temp.rechaza(format($$select public.superadmin_cambiar_limite_org(%L,null)$$,:'org'),'entre 1 y 10'),'cupo vacío rechazado');
select pg_temp.check(pg_temp.rechaza('select public.superadmin_cambiar_limite_org(gen_random_uuid(),4)','Espacio inexistente'),'espacio inexistente rechazado');
select pg_temp.check(pg_temp.rechaza(format($$select public.superadmin_cambiar_limite_org(%L,1)$$,:'org'),'hay 2 integrantes activos'),'no baja por debajo de los integrantes activos');
reset role;
select pg_temp.check((select limite_usuarios from public.espacios where id=:'org')=2 and pg_temp.auditorias(:'org')=0,'los rechazos no cambian nada');
select pg_temp.como(6);

-- Subir el cupo
select pg_temp.check(public.superadmin_cambiar_limite_org(:'org',4)=4,'superadmin sube el cupo a 4');
reset role;
select pg_temp.check((select limite_usuarios from public.espacios where id=:'org')=4,'el cupo queda guardado');
select pg_temp.check((select cambios = jsonb_build_object('anterior',2,'nuevo',4,'activos',2) and actor_id='7f000000-0000-4000-8000-000000000006'
  from public.org_auditoria where espacio_id=:'org' and accion='superadmin_cupo'),'la auditoría registra anterior, nuevo, activos y quién lo hizo');
select pg_temp.como(3); select pg_temp.check((public.aceptar_invitacion_org(:'inv_token',2))->>'error' is null,'con cupo nuevo entra el tercero'); reset role;
select pg_temp.como(4); select pg_temp.check((public.aceptar_invitacion_org(:'inv_token',2))->>'error' is null,'entra el cuarto'); reset role;
select pg_temp.como(5); select pg_temp.check((public.aceptar_invitacion_org(:'inv_token',2))->>'error' like 'Límite%','el quinto queda afuera con cupo 4'); reset role;

-- Mismo valor y bajar hasta el mínimo
select pg_temp.como(6);
select public.superadmin_cambiar_limite_org(:'org',4);
reset role;
select pg_temp.check(pg_temp.auditorias(:'org')=1,'repetir el mismo cupo no duplica la auditoría');
select pg_temp.como(6);
select pg_temp.check(pg_temp.rechaza(format($$select public.superadmin_cambiar_limite_org(%L,3)$$,:'org'),'hay 4 integrantes activos'),'no baja a 3 con 4 activos');
select pg_temp.check(public.superadmin_cambiar_limite_org(:'org',10)=10,'sube al máximo de 10');
reset role;
select pg_temp.check(pg_temp.auditorias(:'org')=2,'cada cambio real queda auditado');
rollback;
