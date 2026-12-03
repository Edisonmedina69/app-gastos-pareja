-- Avisos por correo (20261216120000). Datos inventados. Corre con: python3 supabase/tests/run_uso_real.py --avisos
-- 1 Edison (admin) · 2 Bianca (solo ver) · 3 Interno sin casilla (@nandefinanza.com) · 4 Dado de baja · 5 Externo (otra org)
\set ON_ERROR_STOP 0
insert into auth.users(id,email) values
  ('7f100000-0000-4000-8000-000000000001','edison@example.invalid'),
  ('7f100000-0000-4000-8000-000000000002','bianca@example.invalid'),
  ('7f100000-0000-4000-8000-000000000003','interno@nandefinanza.com'),
  ('7f100000-0000-4000-8000-000000000004','baja@example.invalid'),
  ('7f100000-0000-4000-8000-000000000005','externo@example.invalid');
insert into auth.sessions(id,user_id) select id,id from auth.users where id::text like '7f100000%';
insert into public.org_piloto_usuarios select id from auth.users where id::text like '7f100000%';
create function pg_temp.u(i integer) returns uuid language sql immutable as $$ select ('7f100000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid $$;
create function pg_temp.como(i integer) returns void language plpgsql as $$
begin
  perform set_config('role','none',false);
  perform set_config('request.jwt.claims',jsonb_build_object('sub',pg_temp.u(i),'session_id',pg_temp.u(i),'role','authenticated')::text,false);
  perform set_config('request.headers','{"x-app-version":"2"}',false);
  perform set_config('role','authenticated',false);
end $$;
create function pg_temp.check(ok boolean,msg text) returns void language plpgsql as $$
begin if ok is true then raise notice 'OK %',msg; else raise notice 'FALLO %',msg; end if; end $$;
create function pg_temp.rechaza(sentencia text, motivo text default '') returns boolean language plpgsql as $$
begin execute sentencia; return false;
exception when others then
  if motivo <> '' and position(lower(motivo) in lower(sqlerrm)) = 0 then raise notice 'Motivo inesperado: %', sqlerrm; return false; end if;
  return true;
end $$;
create function pg_temp.avisos(org uuid, prefijo text) returns bigint language sql security definer as $$ select count(*) from public.org_avisos where espacio_id=org and clave like prefijo||':%' $$;
-- Pendientes de vencimientos (los avisos de movimientos se cuentan aparte con pendmov).
create function pg_temp.pend(org uuid, i integer) returns bigint language sql security definer as $$ select count(*) from public.avisos_correo_pendientes(1000) p join public.org_avisos a on a.id = p.aviso_id where p.espacio_id=org and p.usuario_id=pg_temp.u(i) and a.clave not like 'movimiento:%' $$;
create function pg_temp.pendmov(org uuid, i integer) returns bigint language sql security definer as $$ select count(*) from public.avisos_correo_pendientes(1000) p join public.org_avisos a on a.id = p.aviso_id where p.espacio_id=org and p.usuario_id=pg_temp.u(i) and a.clave like 'movimiento:%' $$;
create function pg_temp.mov(op uuid) returns public.org_avisos language sql security definer as $$ select * from public.org_avisos where clave = 'movimiento:' || op $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

-- Organización A con todos los casos y organización B ajena
select pg_temp.como(1);
select public.crear_organizacion('QA Avisos Familia',2) as org \gset
select public.seleccionar_espacio(:'org');
select token from public.crear_invitacion_org(:'org','lectura',1) \gset invl_
select token from public.crear_invitacion_org(:'org','miembro',2) \gset inv_
select pg_temp.como(2); select public.aceptar_invitacion_org(:'invl_token',2);
select pg_temp.como(3); select public.aceptar_invitacion_org(:'inv_token',2);
select pg_temp.como(4); select public.aceptar_invitacion_org(:'inv_token',2);
select pg_temp.como(5); select public.crear_organizacion('QA Avisos Ajena',2) as orgb \gset
select public.seleccionar_espacio(:'orgb');
select public.guardar_deuda_org(:'orgb',null,'Alquiler ajeno',900000,public.hoy_py() + 1) as fijob \gset
select pg_temp.como(1);
select id as m_baja from public.espacio_miembros where espacio_id=:'org' and usuario_id=pg_temp.u(4) \gset
select public.actualizar_permisos_miembro(:'org',:'m_baja','[]',null,false);
select id as m1 from public.espacio_miembros where espacio_id=:'org' and usuario_id=pg_temp.u(1) \gset
select public.crear_caja_org(:'org','Caja Principal','PYG',:'m1',true) as caja \gset
reset role;
update public.perfiles set nombre = 'Edison' where id = pg_temp.u(1);
select pg_temp.como(1);
select public.registrar_movimiento_caja_org(:'org','7f200000-0000-4000-8000-000000000001','cobro',:'caja',10000000,'Fondo inicial') as op_fondo \gset
reset role;
select pg_temp.check((select titulo = 'Cobro registrado' and tipo = 'info' and mensaje like 'Fondo inicial · Gs. 10.000.000 · __/__ · por Edison' from pg_temp.mov(:'op_fondo')),'M1 un cobro registrado crea su aviso con concepto, monto, fecha y quién lo cargó');
select pg_temp.como(1);
select public.registrar_movimiento_caja_org(:'org','7f200000-0000-4000-8000-000000000001','cobro',:'caja',10000000,'Fondo inicial');
reset role;
select pg_temp.check((select count(*) from public.org_avisos where espacio_id = :'org' and clave like 'movimiento:%') = 1,'M2 el reintento idempotente no duplica el aviso');
select pg_temp.como(1);
select public.crear_caja_org(:'org','Caja chica','PYG') as caja2 \gset
select public.transferir_org(:'org',gen_random_uuid(),:'caja',:'caja2',250000) as op_tr \gset
select public.registrar_movimiento_caja_org(:'org',gen_random_uuid(),'pago',:'caja',85000,'Insumos de oficina') as op_pago \gset
select public.ajustar_movimiento_caja_org(:'org',gen_random_uuid(),:'op_pago','Ticket duplicado') as op_anula \gset
reset role;
select pg_temp.check((select titulo = 'Transferencia registrada' and mensaje like '%Gs. 250.000%' from pg_temp.mov(:'op_tr')),'M3 la transferencia avisa el monto que salió');
select pg_temp.check((select titulo = 'Pago registrado' from pg_temp.mov(:'op_pago')),'M4 el pago avisa');
select pg_temp.check((select titulo = 'Movimiento anulado' and tipo = 'alerta' and mensaje like 'Insumos de oficina · Gs. 85.000%Motivo: Ticket duplicado' from public.org_avisos where espacio_id = :'org' and titulo = 'Movimiento anulado'),'M5 la anulación avisa en rojo con el concepto, el monto y el motivo');
begin;
select pg_temp.como(1);
select public.registrar_movimiento_caja_org(:'org',gen_random_uuid(),'pago',:'caja',1000,'Se deshace');
rollback;
reset role;
select pg_temp.check(not exists (select 1 from public.org_avisos where mensaje like 'Se deshace%'),'M6 una operación deshecha no deja aviso');
select pg_temp.como(1);
-- Préstamo: una cuota vence mañana y otra está vencida
select public.guardar_prestamo_org(:'org',null,'QA Préstamo banco',false,1000000,3,public.hoy_py() + 1) as pf \gset
select public.guardar_prestamo_org(:'org',null,'QA Préstamo atrasado',false,500000,3,public.hoy_py() + 5) as pm \gset
-- Tarjeta: ciclo que vence mañana y otra con un pago vencido
select public.guardar_tarjeta_org(:'org',null,'QA Visa',5000000,25,5,0,null,300000) as tj \gset
select public.guardar_tarjeta_org(:'org',null,'QA Master',5000000,25,5,0,null,200000) as tj2 \gset
-- Gastos fijos: manual mañana, débito automático mañana, monto variable mañana y manual vencido
select public.guardar_deuda_org(:'org',null,'QA Internet',220000,public.hoy_py() + 1) as fijo \gset
select public.guardar_deuda_org(:'org',null,'QA Hosting',320000,public.hoy_py() + 1,true,:'caja') as fijod \gset
select public.guardar_deuda_org(:'org',null,'QA Luz',0,public.hoy_py() + 1) as fijov \gset
select public.guardar_deuda_org(:'org',null,'QA Agua',80000,public.hoy_py() + 1) as fijom \gset
-- Cuentas por cobrar: mañana, vencida y ya cobrada (no avisa)
select public.guardar_cuenta_por_cobrar_org(:'org',null,'QA Cliente Alfa','Soporte',450000,public.hoy_py() + 1) as cxc1 \gset
select public.guardar_cuenta_por_cobrar_org(:'org',null,'QA Cliente Beta','Desarrollo',1200000,public.hoy_py() + 1) as cxcm \gset
select public.guardar_cuenta_por_cobrar_org(:'org',null,'QA Cliente Gamma','Licencia',300000,public.hoy_py() + 1) as cxcc \gset
select public.cobrar_cuenta_por_cobrar_org(:'org',gen_random_uuid(),:'cxcc');
-- Ingreso programado que se acredita mañana (personal de Edison)
select public.guardar_ingreso_programado_org(:'org',null,'QA Sueldo Edison',4000000,extract(day from public.hoy_py() + 1)::integer,:'caja',pg_temp.u(1),'Sueldo',false) as ing \gset
reset role;
-- Fixtures de fechas (lo vencido no se puede cargar con las RPC)
update public.org_deuda_cuotas set fecha_vencimiento = public.hoy_py() + 1 where deuda_id = :'pf' and numero = 1;  -- sin corrimiento por fin de semana
update public.org_deuda_cuotas set fecha_vencimiento = public.hoy_py() - 10 where deuda_id = :'pm' and numero = 1;
update public.org_deuda_cuotas set fecha_vencimiento = public.hoy_py() + 1 where deuda_id = :'tj';
update public.org_deuda_cuotas set fecha_vencimiento = public.hoy_py() - 3 where deuda_id = :'tj2';
update public.org_deudas set fecha_vencimiento = public.hoy_py() - 3 where id = :'fijom';
update public.cuentas_por_cobrar set fecha_vencimiento = public.hoy_py() - 2 where id = :'cxcm';

-- Generación para todas las organizaciones (tarea programada)
select pg_temp.check(public.hoy_py() = (now() at time zone 'America/Asuncion')::date,'G0 la fecha de los avisos es la de Paraguay');
select public.generar_avisos_todas_org() as generados \gset
select pg_temp.check(pg_temp.avisos(:'org','venc1') = 2,'G1 vence mañana: cuota del préstamo y ciclo de la tarjeta');
select pg_temp.check(pg_temp.avisos(:'org','mora') = 1,'G2 cuota de préstamo vencida');
select pg_temp.check(pg_temp.avisos(:'org','tarjmora') = 1,'G3 tarjeta con pago vencido');
select pg_temp.check(pg_temp.avisos(:'org','fijo1') = 3,'G4 gastos fijos que vencen mañana (manual, débito y variable)');
select pg_temp.check(pg_temp.avisos(:'org','fijomora') = 1,'G5 gasto fijo manual vencido');
select pg_temp.check(pg_temp.avisos(:'org','cxc1') = 1,'G6 cobro mañana (no el ya cobrado)');
select pg_temp.check(pg_temp.avisos(:'org','cxcmora') = 1,'G7 cobro vencido');
select pg_temp.check(pg_temp.avisos(:'org','ing1') = 1,'G8 ingreso que se acredita mañana');
select pg_temp.check(pg_temp.avisos(:'orgb','fijo1') = 1,'G9 la otra organización tiene su propio aviso');
select pg_temp.check((select mensaje like '%se debita de Caja Principal%' from public.org_avisos where clave like 'fijo1:'||:'fijod'||':%'),'G10 el débito automático dice de qué caja sale');
select pg_temp.check((select mensaje like '%monto variable%' from public.org_avisos where clave like 'fijo1:'||:'fijov'||':%'),'G11 gasto fijo sin monto dice "monto variable"');
select pg_temp.check((select mensaje like '%no pagó Desarrollo%' from public.org_avisos where clave like 'cxcmora:%' and espacio_id=:'org'),'G12 el cobro vencido nombra al cliente y el concepto');
select pg_temp.check((select usuario_id = pg_temp.u(1) from public.org_avisos where clave like 'ing1:%' and espacio_id=:'org'),'G13 el ingreso programado es personal del beneficiario');
select pg_temp.check(public.generar_avisos_todas_org() = 0,'G14 generar de nuevo no duplica');

-- Destinatarios: solo integrantes activos con casilla, y cada uno solo su organización
select pg_temp.check(pg_temp.pend(:'org',1) = 11,'D1 Edison recibe los 11 avisos de su organización');
select pg_temp.check(pg_temp.pend(:'org',2) = 10,'D2 Bianca (solo ver) recibe los mismos menos el ingreso personal de Edison');
select pg_temp.check(pg_temp.pend(:'org',3) = 0,'D3 el usuario interno sin casilla no recibe correos');
select pg_temp.check(pg_temp.pend(:'org',4) = 0,'D4 el integrante dado de baja no recibe correos');
select pg_temp.check(pg_temp.pend(:'org',5) = 0,'D5 el externo no recibe avisos de esta organización');
select pg_temp.check(pg_temp.pend(:'orgb',5) = 1 and pg_temp.pend(:'orgb',1) = 0,'D6 el aviso de la organización ajena va solo a su integrante');
select pg_temp.check((select bool_and(email = 'edison@example.invalid' and espacio_nombre = 'QA Avisos Familia') from public.avisos_correo_pendientes(1000) where usuario_id = pg_temp.u(1)),'D7 cada renglón trae el correo y el nombre de la organización');

select pg_temp.check(pg_temp.pendmov(:'org',1) = pg_temp.pendmov(:'org',2) and pg_temp.pendmov(:'org',2) >= 4 and pg_temp.pendmov(:'org',3) = 0 and pg_temp.pendmov(:'org',5) = 0,'M7 los avisos de movimientos van a todos los integrantes con casilla de esa organización');

-- Registro de envíos: no repite, reintenta los fallidos y abandona tras 5 intentos
select aviso_id as a_ok from public.avisos_correo_pendientes(1000) where usuario_id = pg_temp.u(1) and titulo = 'Cobro vencido' \gset
select aviso_id as a_err from public.avisos_correo_pendientes(1000) where usuario_id = pg_temp.u(1) and titulo = 'Cobro mañana' \gset
select public.registrar_aviso_correo(:'a_ok', pg_temp.u(1));
select pg_temp.check(pg_temp.pend(:'org',1) = 10,'R1 un aviso enviado deja de estar pendiente');
select pg_temp.check(pg_temp.pend(:'org',2) = 10,'R2 enviarlo a Edison no cuenta como enviado a Bianca');
select public.registrar_aviso_correo(:'a_err', pg_temp.u(1), 'SMTP caído');
select pg_temp.check(pg_temp.pend(:'org',1) = 10 and (select intentos = 1 and ultimo_error = 'SMTP caído' from public.org_aviso_correos where aviso_id = :'a_err' and usuario_id = pg_temp.u(1)),'R3 un envío fallido queda para reintentar');
select public.registrar_aviso_correo(:'a_err', pg_temp.u(1), 'x') from generate_series(1,4);
select pg_temp.check(pg_temp.pend(:'org',1) = 9,'R4 tras 5 intentos fallidos deja de reintentar');
select public.registrar_aviso_correo(:'a_ok', pg_temp.u(1), 'tarde');
select pg_temp.check((select enviado_at is not null from public.org_aviso_correos where aviso_id = :'a_ok' and usuario_id = pg_temp.u(1)),'R5 un error posterior no borra un envío confirmado');
insert into public.org_avisos(espacio_id, tipo, titulo, mensaje, clave, created_at) values (:'org','info','Viejo','Aviso viejo','viejo:1', now() - interval '4 days');
select pg_temp.check(pg_temp.pend(:'org',1) = 9,'R6 los avisos de más de 3 días no se mandan');

-- Permisos
select pg_temp.como(1);
select pg_temp.check(pg_temp.rechaza('select public.avisos_correo_pendientes(10)','permission denied'),'P1 un usuario no lee la cola de correos');
select pg_temp.check(pg_temp.rechaza('select public.generar_avisos_todas_org()','permission denied'),'P2 un usuario no genera avisos de todas las organizaciones');
select pg_temp.check(pg_temp.rechaza(format('select public.registrar_aviso_correo(%L,%L)',:'a_err',pg_temp.u(1)),'permission denied'),'P3 un usuario no marca envíos');
select pg_temp.check(pg_temp.rechaza('select public.disparar_avisos_correo()','permission denied'),'P4 un usuario no dispara el envío');
select pg_temp.check(pg_temp.rechaza('select * from public.org_aviso_correos','permission denied'),'P5 un usuario no lee el registro de envíos');
select pg_temp.check(public.generar_avisos_org(:'org') = 0,'P6 la app sigue generando avisos con su permiso (sin duplicar)');
reset role;

-- Tarea programada: clave en Vault, URL por ambiente y cada 5 minutos
select pg_temp.check((select schedule = '*/5 * * * *' and command like '%disparar_avisos_correo%' from cron.job where jobname = 'avisos-correo'),'C1 la tarea corre cada 5 minutos');
select pg_temp.check(public.disparar_avisos_correo() is null,'C2 sin URL configurada no llama a nada');
select vault.create_secret('http://funciones.local/avisos-correo', 'avisos_correo_url');
select pg_temp.check(public.disparar_avisos_correo() is not null,'C3 con URL llama a la función');
select pg_temp.check((select headers->>'x-avisos-clave' = (select decrypted_secret from vault.decrypted_secrets where name = 'avisos_correo_clave') and url = 'http://funciones.local/avisos-correo' from net.pedidos order by id desc limit 1),'C3b la llamada lleva la clave de Vault');
select pg_temp.check(public.avisos_correo_clave_valida((select decrypted_secret from vault.decrypted_secrets where name = 'avisos_correo_clave'))
  and not public.avisos_correo_clave_valida('otra') and not public.avisos_correo_clave_valida(''),'C4 solo la clave de Vault es válida');
select pg_temp.check((select length(decrypted_secret) = 64 from vault.decrypted_secrets where name = 'avisos_correo_clave'),'C5 la clave es aleatoria de 256 bits');
