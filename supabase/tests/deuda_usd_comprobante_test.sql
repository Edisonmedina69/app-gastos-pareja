-- Deudas en moneda extranjera: débito con cotización de MaxiCambios (dolar.melizeche.com) o manual, y comprobante.
-- Datos inventados. Corre en Postgres efímero (run_deuda_usd_comprobante.py), con hoy_py() ausente como en producción.
\set ON_ERROR_STOP 0
insert into auth.users(id,email)
  select ('7d000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,'qa-usd-'||i||'@example.invalid' from generate_series(1,2) i;
insert into auth.sessions(id,user_id) select id,id from auth.users where email like 'qa-usd-%';
insert into public.org_piloto_usuarios select id from auth.users where email like 'qa-usd-%';

create function pg_temp.u(i integer) returns uuid language sql immutable as $$ select ('7d000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid $$;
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
create function pg_temp.saldo(c uuid) returns numeric language sql security definer as $$ select coalesce(sum(importe_firmado),0) from public.org_apuntes where cuenta_id=c $$;
create function pg_temp.miembro(org uuid, i integer) returns uuid language sql security definer as $$ select id from public.espacio_miembros where espacio_id=org and usuario_id=pg_temp.u(i) $$;
create function pg_temp.debito(op uuid) returns public.org_deuda_debitos language sql security definer as $$ select * from public.org_deuda_debitos where operacion_id=op $$;
create function pg_temp.deuda(d uuid) returns public.org_deudas language sql security definer as $$ select * from public.org_deudas where id=d $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select pg_temp.check(to_regprocedure('public.hoy_py()') is null,'0 hoy_py() ausente, igual que producción');

select pg_temp.como(1);
select public.crear_organizacion('QA USD',2) as org \gset
select public.seleccionar_espacio(:'org');
select pg_temp.miembro(:'org',1) as m_edi \gset
select public.crear_caja_org(:'org','Caja Principal','PYG',:'m_edi',true) as c_pri \gset
select public.registrar_movimiento_caja_org(:'org',gen_random_uuid(),'cobro',:'c_pri',10000000,'Fondo inicial (QA)');

-- U1 Deuda en USD con débito desde caja.
select public.guardar_deuda_con_comprobante_org(:'org',null,'QA Hosting USD',100,current_date,true,:'c_pri','mensual','USD',null) as d_usd \gset
select pg_temp.check((pg_temp.deuda(:'d_usd')).moneda='USD' and (pg_temp.deuda(:'d_usd')).monto=100,'U1 la deuda conserva importe y moneda original');

-- U2 Débito con la cotización de MaxiCambios: guarda tasa, fuente y hora informada (hora de Paraguay).
select public.debitar_deuda_org(:'org',gen_random_uuid(),:'d_usd',6350,'MaxiCambios','2026-12-02 18:00:42'::timestamp) as op1 \gset
select pg_temp.check(pg_temp.saldo(:'c_pri')=10000000-635000,'U2 descuenta 100 USD × 6.350 = 635.000 PYG de la caja');
select pg_temp.check((pg_temp.debito(:'op1')).fuente_tasa='MaxiCambios' and (pg_temp.debito(:'op1')).tasa_base=6350
  and (pg_temp.debito(:'op1')).importe=100 and (pg_temp.debito(:'op1')).moneda='USD','U2 registra importe, moneda, tasa y fuente');
select pg_temp.check((pg_temp.debito(:'op1')).cotizacion_actualizada='2026-12-02 21:00:42+00'::timestamptz,'U2 la hora informada se guarda como hora de Paraguay');
select pg_temp.check((pg_temp.debito(:'op1')).fecha_tasa=(now() at time zone 'America/Asuncion')::date,'U2 fecha del débito en hora de Paraguay');
select pg_temp.check((select count(*)=1 from public.org_deuda_debitos),'U2 el usuario ve su débito por RLS');

-- U3 Validaciones de la cotización.
select public.guardar_deuda_con_comprobante_org(:'org',null,'QA Licencia USD',12.5,current_date,true,:'c_pri','mensual','USD',null) as d_lic \gset
select pg_temp.check(pg_temp.rechaza(format($$select public.debitar_deuda_org(%L,gen_random_uuid(),%L,6350,'MaxiCambios',null)$$,:'org',:'d_lic'),'fecha de actualización'),'U3 MaxiCambios exige la hora de la cotización');
select pg_temp.check(pg_temp.rechaza(format($$select public.debitar_deuda_org(%L,gen_random_uuid(),%L,6350,'Otra','2026-12-02 18:00:42')$$,:'org',:'d_lic'),'Fuente de cotización inválida'),'U3 fuente desconocida rechazada');
select pg_temp.check(pg_temp.rechaza(format($$select public.debitar_deuda_org(%L,gen_random_uuid(),%L,1,'Manual',null)$$,:'org',:'d_lic')),'U3 tasa menor o igual a 1 rechazada');

-- U4 Tasa manual: no guarda hora de proveedor aunque llegue.
select public.debitar_deuda_org(:'org',gen_random_uuid(),:'d_lic',6400,'Manual','2026-12-02 18:00:42'::timestamp) as op2 \gset
select pg_temp.check((pg_temp.debito(:'op2')).fuente_tasa='Manual' and (pg_temp.debito(:'op2')).cotizacion_actualizada is null,'U4 tasa manual sin hora de proveedor');
select pg_temp.check(pg_temp.saldo(:'c_pri')=10000000-635000-80000,'U4 descuenta 12,50 USD × 6.400 = 80.000 PYG');

-- U5 Idempotencia: la misma clave no duplica el débito.
select public.guardar_deuda_con_comprobante_org(:'org',null,'QA Dominio USD',10,current_date,true,:'c_pri','unica','USD',null) as d_dom \gset
select public.debitar_deuda_org(:'org','7d000000-0000-4000-8000-0000000000aa',:'d_dom',6350,'MaxiCambios','2026-12-02 18:00:42'::timestamp) as op3 \gset
select public.debitar_deuda_org(:'org','7d000000-0000-4000-8000-0000000000aa',:'d_dom',6350,'MaxiCambios','2026-12-02 18:00:42'::timestamp) as op3b \gset
select pg_temp.check(:'op3'=:'op3b' and (select count(*)=1 from public.org_deuda_debitos where deuda_id=:'d_dom'),'U5 reintento con la misma clave no duplica');

-- U6 Firma anterior (clientes no actualizados) sigue funcionando y queda como Manual.
select public.guardar_deuda_org(:'org',null,'QA Luz',150000,current_date,true,:'c_pri') as d_pyg \gset
select public.debitar_deuda_org(:'org',gen_random_uuid(),:'d_pyg') as op4 \gset
select pg_temp.check((pg_temp.debito(:'op4')).moneda='PYG' and (pg_temp.debito(:'op4')).tasa_base=1 and (pg_temp.debito(:'op4')).fuente_tasa='Manual','U6 firma de 4 argumentos funciona sin hoy_py()');
select public.guardar_deuda_con_comprobante_org(:'org',null,'QA Agua',90000,current_date,true,:'c_pri','mensual','PYG',null) as d_pyg2 \gset
select public.debitar_deuda_org(:'org',gen_random_uuid(),:'d_pyg2',null,'MaxiCambios','2026-12-02 18:00:42'::timestamp) as op5 \gset
select pg_temp.check((pg_temp.debito(:'op5')).fuente_tasa='Manual' and (pg_temp.debito(:'op5')).cotizacion_actualizada is null,'U6 deuda en PYG no se atribuye a MaxiCambios');

-- U7 Comprobante: rutas inexistentes o ajenas se rechazan.
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_deuda_con_comprobante_org(%L,null,'X',10,current_date,false,null,'mensual','USD',%L)$$,:'org',:'org'||'/operaciones/'||pg_temp.u(1)||'/'||gen_random_uuid()||'.pdf'),'no existe'),'U7 comprobante inexistente rechazado');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_deuda_con_comprobante_org(%L,null,'X',10,current_date,false,null,'mensual','USD',%L)$$,:'org',:'org'||'/operaciones/'||pg_temp.u(2)||'/'||gen_random_uuid()||'.pdf')),'U7 comprobante de otro usuario rechazado');

-- U8 Sin sesión no se ven débitos.
select pg_temp.como(2);
select pg_temp.check((select count(*)=0 from public.org_deuda_debitos),'U8 ajeno a la organización no ve débitos');
