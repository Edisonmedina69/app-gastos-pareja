-- Datos inventados para pruebas en celular (stack local). Contraseña de todos: clave-qa-123
-- 1 Edison (admin) · 2 Cristian (miembro) · 3 Nelson (miembro, revisa el viaje) · 4 Bianca (solo ver)
do $$
declare i int; v_uid uuid; v_email text; v_nombres text[] := array['Edison','Cristian','Nelson','Bianca'];
begin
  for i in 1..4 loop
    v_uid := ('7d000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid;
    v_email := 'qa-movil-' || i || '@example.invalid';
    insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at, confirmation_token, email_change, email_change_token_new, recovery_token)
    values ('00000000-0000-0000-0000-000000000000', v_uid, 'authenticated', 'authenticated', v_email,
      extensions.crypt('clave-qa-123', extensions.gen_salt('bf')), now(), '{"provider":"email","providers":["email"]}',
      jsonb_build_object('nombre', v_nombres[i]), now(), now(), '', '', '', '')
    on conflict (id) do update set encrypted_password = excluded.encrypted_password;  -- cada corrida arranca con la clave conocida
    insert into auth.identities (id, user_id, identity_data, provider, provider_id, last_sign_in_at, created_at, updated_at)
    values (gen_random_uuid(), v_uid, jsonb_build_object('sub', v_uid::text, 'email', v_email), 'email', v_uid::text, now(), now(), now())
    on conflict do nothing;
    -- Sesión técnica solo para sembrar con las RPC (los inicios de sesión reales crean las suyas).
    insert into auth.sessions (id, user_id, created_at, updated_at) values (v_uid, v_uid, now(), now()) on conflict do nothing;
    insert into public.perfiles (id, nombre) values (v_uid, v_nombres[i]) on conflict (id) do update set nombre = excluded.nombre;
  end loop;
  insert into public.org_piloto_usuarios (usuario_id) values ('7d000000-0000-4000-8000-000000000001') on conflict do nothing;
end $$;

create function pg_temp.como(i integer) returns void language plpgsql as $$
begin
  perform set_config('role','none',false);
  perform set_config('request.jwt.claims', jsonb_build_object('sub',('7d000000-0000-4000-8000-'||lpad(i::text,12,'0')),
    'session_id',('7d000000-0000-4000-8000-'||lpad(i::text,12,'0')),'role','authenticated')::text, false);
  perform set_config('request.headers','{"x-app-version":"2"}',false);
  perform set_config('role','authenticated',false);
end $$;
grant execute on function pg_temp.como(integer) to authenticated;

select pg_temp.como(1);
select public.crear_organizacion('QA CaninDevs Móvil',2) as org \gset
select public.seleccionar_espacio(:'org');
select token from public.crear_invitacion_org(:'org','miembro',2) \gset inv_
select token from public.crear_invitacion_org(:'org','lectura',1) \gset invl_
select pg_temp.como(2); select public.aceptar_invitacion_org(:'inv_token',2); select public.seleccionar_espacio(:'org');
select pg_temp.como(3); select public.aceptar_invitacion_org(:'inv_token',2); select public.seleccionar_espacio(:'org');
select pg_temp.como(4); select public.aceptar_invitacion_org(:'invl_token',2); select public.seleccionar_espacio(:'org');
select pg_temp.como(1);
select id as m1 from public.espacio_miembros where espacio_id=:'org' and usuario_id='7d000000-0000-4000-8000-000000000001' \gset
select id as m2 from public.espacio_miembros where espacio_id=:'org' and usuario_id='7d000000-0000-4000-8000-000000000002' \gset
select id as m3 from public.espacio_miembros where espacio_id=:'org' and usuario_id='7d000000-0000-4000-8000-000000000003' \gset
select public.crear_caja_org(:'org','Caja Principal','PYG',:'m1',true) as c_pri \gset
select public.crear_caja_org(:'org','Caja de Cristian','PYG',:'m2',false) as c_cri \gset
select public.crear_caja_org(:'org','Caja de Nelson','PYG',:'m3',false) as c_nel \gset
select public.registrar_movimiento_caja_org(:'org',gen_random_uuid(),'cobro',:'c_pri',15000000,'Fondo inicial (QA)');
select public.registrar_movimiento_caja_org(:'org',gen_random_uuid(),'cobro',:'c_cri',500000,'Fondo Cristian (QA)');
select public.guardar_prestamo_org(:'org',null,'QA Préstamo banco',false,1000000,6,current_date + 7,1,24,4500);
select public.guardar_prestamo_org(:'org',null,'QA Préstamo de papá',true,500000,3,current_date + 12);
select public.guardar_tarjeta_org(:'org',null,'QA Visa Empresa',5000000,25,5,36,'4321',800000) as tj \gset
select public.registrar_compra_tarjeta_org(:'org',:'tj','Hosting anual',1200000);
select public.guardar_deuda_org(:'org',null,'QA Internet oficina',220000,current_date + 3);
select public.guardar_deuda_org(:'org',null,'QA Servidor',320000,current_date + 1,true,:'c_cri');
select public.crear_plan_cobro_org(:'org','QA Cliente Alfa SA','Sistema de gestión',3000000,current_date,'cuotas',3,'PYG');
select public.crear_plan_cobro_org(:'org','QA Cliente Beta','Soporte mensual',450000,current_date + 5,'mensual',null,'PYG');
select public.guardar_prevision_org(:'org',null,'QA Viáticos',1000000);
select public.crear_evento_org(:'org','QA Viaje a Ciudad del Este','viaje',current_date,array['7d000000-0000-4000-8000-000000000001','7d000000-0000-4000-8000-000000000002']::uuid[]) as ev \gset
select pg_temp.como(2);
select public.registrar_gasto_evento_org(:'org',:'ev','Combustible',350000);
select pg_temp.como(1);
select public.generar_avisos_org(:'org');
reset role;
-- Las sesiones técnicas no deben quedar vigentes para la app.
delete from auth.sessions where id in (select id from auth.users where email like 'qa-movil-%@example.invalid');
do $$ begin raise notice 'Semilla lista: QA CaninDevs Móvil con 4 usuarios inventados'; end $$;
