-- Etapa 2: migración de hogares a organización (ensayo con datos sintéticos; termina en rollback).
-- Hogar A: 1 Ana (admin_hogar) · 2 Beto (miembro) · 3 Carla (ex integrante). Hogar B: vacío. Hogar C: 4 Dani (miembro, sin admin). Datos sintéticos; termina en rollback.
-- 1 admin · 2 Cargar y ver · 3 Solo ver
begin;
insert into auth.users(id,email) select ('80000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,'hogar-'||i||'@example.invalid' from generate_series(1,6) i;
insert into auth.sessions(id,user_id) select id,id from auth.users where email like 'hogar-%@example.invalid';
create function pg_temp.como(i integer) returns void language plpgsql as $$
begin
 perform set_config('request.jwt.claims',jsonb_build_object('sub',('80000000-0000-4000-8000-'||lpad(i::text,12,'0')),'session_id',('80000000-0000-4000-8000-'||lpad(i::text,12,'0')),'role','authenticated')::text,true);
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


-- Hogares familiares
insert into public.espacios(id, nombre_familia, tipo, moneda_principal, limite_usuarios) values
  ('81000000-0000-4000-8000-00000000000a','Familia A','hogar','PYG',2), ('81000000-0000-4000-8000-00000000000b','Familia B','hogar','PYG',2),
  ('81000000-0000-4000-8000-00000000000c','Familia C','hogar','PYG',2);
insert into public.perfiles(id, nombre, rol, espacio_id) values
  ('80000000-0000-4000-8000-000000000001','Ana','admin_hogar','81000000-0000-4000-8000-00000000000a'), ('80000000-0000-4000-8000-000000000002','Beto','miembro','81000000-0000-4000-8000-00000000000a'),
  ('80000000-0000-4000-8000-000000000003','Carla','miembro',null), ('80000000-0000-4000-8000-000000000004','Dani','miembro','81000000-0000-4000-8000-00000000000c'), ('80000000-0000-4000-8000-000000000005','Eva','miembro',null);
\set A '81000000-0000-4000-8000-00000000000a'
\set B '81000000-0000-4000-8000-00000000000b'
\set C '81000000-0000-4000-8000-00000000000c'
select pg_temp.check((select count(*)=2 from public.espacio_miembros where espacio_id=:'A' and activo),'hogar A con 2 integrantes');

-- Deudas familiares: tarjeta (ciclo cerrado + abierto con una compra), préstamo fijo con atraso, flexible y una sin cuotas
insert into public.deudas_maestras(id, espacio_id, creador_id, titulo, tipo, moneda, linea_credito_total, linea_credito_disponible, fecha_cierre_tarjeta, nro_tarjeta, tasa_interes, medio_pago, tipo_cuenta, alias_cuenta) values
  ('82000000-0000-4000-8000-000000000001',:'A','80000000-0000-4000-8000-000000000001','Visa','tarjeta_credito','PYG',5000000,3900000,25,'4321',36,'transferencia','alias','visa.pagos'),
  ('82000000-0000-4000-8000-000000000002',:'A','80000000-0000-4000-8000-000000000001','Auto','fija','PYG',0,0,null,null,24,'efectivo',null,null),
  ('82000000-0000-4000-8000-000000000003',:'A','80000000-0000-4000-8000-000000000002','Juan','flexible','PYG',0,0,null,null,0,'transferencia',null,null),
  ('82000000-0000-4000-8000-000000000004',:'A','80000000-0000-4000-8000-000000000002','Vacía','fija','PYG',0,0,null,null,0,'transferencia',null,null);
insert into public.cuotas_detalle(espacio_id, deuda_maestra_id, numero_cuota, monto_cuota, monto_abonado, fecha_vencimiento, estado, cargos) values
  (:'A','82000000-0000-4000-8000-000000000001',1,800000,800000,'2026-10-05','pagado',0),
  (:'A','82000000-0000-4000-8000-000000000001',2,1300000,200000,current_date + 20,'pendiente',0),
  (:'A','82000000-0000-4000-8000-000000000002',1,1000000,1000000,'2026-10-10','pagado',4500),
  (:'A','82000000-0000-4000-8000-000000000002',2,1000000,0,current_date - 5,'pendiente',4500),
  (:'A','82000000-0000-4000-8000-000000000002',3,1000000,0,current_date + 25,'pendiente',4500),
  (:'A','82000000-0000-4000-8000-000000000003',1,500000,300000,current_date + 10,'pendiente',0),
  (:'A','82000000-0000-4000-8000-000000000003',2,500000,0,current_date + 40,'pendiente',0);

-- Programados: presupuestos (uno en BRL), fijo pagado este mes, fijo variable; sueldo con descuento y uno en USD; historial
insert into public.gastos_programados(espacio_id, usuario_id, concepto, monto, moneda, dia_recurrencia, medio_pago, tipo_cuenta, nro_cuenta, nombre_titular, ci_titular) values
  (:'A','80000000-0000-4000-8000-000000000001','[PRESUPUESTO] Ocio',100000,'PYG',1,'transferencia',null,null,null,null),
  (:'A','80000000-0000-4000-8000-000000000001','[PRESUPUESTO] Viaje',500,'BRL',1,'transferencia',null,null,null,null),
  (:'A','80000000-0000-4000-8000-000000000002','Internet',220000,'PYG',30,'transferencia','nro_cuenta','001-1','Tigo S.A.','800'),
  (:'A','80000000-0000-4000-8000-000000000002','Luz',0,'PYG',15,'efectivo',null,null,null,null);
insert into public.ingresos_programados(id, espacio_id, usuario_id, descripcion, monto, moneda, dia_recurrencia, monto_descuento, concepto_descuento, created_at) values
  ('83000000-0000-4000-8000-000000000001',:'A','80000000-0000-4000-8000-000000000001','Sueldo Ana',5000000,'PYG',1,350000,'',now() - interval '90 days'),
  ('83000000-0000-4000-8000-000000000002',:'A','80000000-0000-4000-8000-000000000002','Renta',100,'USD',10,0,'',now() - interval '90 days');
insert into public.historial_salarios(espacio_id, usuario_id, ingreso_programado_id, monto_anterior, monto_nuevo, moneda, motivo) values
  (:'A','80000000-0000-4000-8000-000000000001','83000000-0000-4000-8000-000000000001',4500000,5000000,'PYG','Aumento Salarial');

-- Gastos e ingresos (incluye USD/BRL con tasa, compra con tarjeta, pagos de deuda, previsión, fijo del mes y ex integrante)
insert into public.gastos(id, espacio_id, usuario_id, pagador_id, monto, moneda, tasa_cambio, concepto, categoria, fecha, medio_pago) values
  ('84000000-0000-4000-8000-000000000001',:'A','80000000-0000-4000-8000-000000000001','80000000-0000-4000-8000-000000000001',150000,'PYG',1,'Super','Comida','2026-10-05 15:00-03','efectivo'),
  ('84000000-0000-4000-8000-000000000002',:'A','80000000-0000-4000-8000-000000000002','80000000-0000-4000-8000-000000000002',20,'USD',7500,'Nafta','Auto','2026-11-03 10:00-03','transferencia'),
  ('84000000-0000-4000-8000-000000000003',:'A','80000000-0000-4000-8000-000000000001','80000000-0000-4000-8000-000000000001',80000,'PYG',1,'[B: Ocio] Cine','Ocio',date_trunc('month', now()) + interval '2 days','transferencia'),
  ('84000000-0000-4000-8000-000000000004',:'A','80000000-0000-4000-8000-000000000001','80000000-0000-4000-8000-000000000001',300000,'PYG',1,'Ropa (Tarjeta: Visa)','Ropa',date_trunc('month', now()) + interval '3 days','transferencia'),
  ('84000000-0000-4000-8000-000000000005',:'A','80000000-0000-4000-8000-000000000001','80000000-0000-4000-8000-000000000001',200000,'PYG',1,'Pago Deuda: Visa','Pago Tarjeta de Crédito',date_trunc('month', now()) + interval '4 days','transferencia'),
  ('84000000-0000-4000-8000-000000000006',:'A','80000000-0000-4000-8000-000000000002','80000000-0000-4000-8000-000000000002',220000,'PYG',1,'[FIJO] Internet','Servicios',date_trunc('month', now()) + interval '5 days','transferencia'),
  ('84000000-0000-4000-8000-000000000007',:'A','80000000-0000-4000-8000-000000000001','80000000-0000-4000-8000-000000000001',1000000,'PYG',1,'Pago Deuda: Auto','Pago Tarjeta de Crédito','2026-10-10 09:00-03','transferencia'),
  ('84000000-0000-4000-8000-000000000008',:'A','80000000-0000-4000-8000-000000000003',null,45000,'PYG',1,'Farmacia','Salud','2026-09-20 11:00-03','efectivo');
insert into public.ingresos_mensuales(id, espacio_id, usuario_id, monto, moneda, tasa_cambio, concepto, mes, anio, fecha_efectiva) values
  ('85000000-0000-4000-8000-000000000001',:'A','80000000-0000-4000-8000-000000000001',5000000,'PYG',1,'[FIJO] Sueldo Ana',extract(month from current_date),extract(year from current_date),date_trunc('month', current_date)::date),
  ('85000000-0000-4000-8000-000000000002',:'A','80000000-0000-4000-8000-000000000002',300,'BRL',1400,'Extra',10,2026,'2026-10-15');
insert into public.notificaciones(espacio_id, usuario_id, titulo, mensaje, tipo) values(:'A','80000000-0000-4000-8000-000000000001','Vencimiento','Cuota 2 de "Auto" vence hoy.','alerta');
insert into public.gastos(espacio_id, usuario_id, pagador_id, monto, moneda, concepto, fecha) values(:'C','80000000-0000-4000-8000-000000000004','80000000-0000-4000-8000-000000000004',90000,'PYG','Pan',now());

-- Migración del hogar A
select public.migrar_hogar_org(:'A') as res \gset
select pg_temp.check((:'res'::jsonb->>'estado')='migrado','el hogar A se migra');
select pg_temp.check((select (verificacion->>'ok')::boolean from public.org_migraciones where espacio_id=:'A'),'la verificación automática no encuentra diferencias');
select pg_temp.check((select tipo='organizacion' and moneda_principal='PYG' from public.espacios where id=:'A'),'el hogar pasa a organización en PYG');
select pg_temp.check((select bool_and(case usuario_id when '80000000-0000-4000-8000-000000000001' then rol_plantilla='admin' else rol_plantilla='miembro' end) from public.espacio_miembros where espacio_id=:'A' and activo)
  and (select count(*)>0 and bool_and(permitido) from public.miembro_permisos p join public.espacio_miembros m on m.id=p.miembro_id where m.espacio_id=:'A' and m.usuario_id='80000000-0000-4000-8000-000000000001'),'admin_hogar → Admin con todos los permisos; miembro → Cargar y ver');
select pg_temp.check((select count(*)=3 and count(*) filter (where es_principal)=1 and bool_and(public.saldo_cuenta_org(:'A',id)=0) from public.org_cuentas where espacio_id=:'A'),'Caja Principal + una caja por integrante, todas en Gs. 0');
select pg_temp.check((select count(*)>0 and bool_and(o.concepto='Saldo de apertura' and o.tipo='ajuste' and o.motivo like 'Migración del hogar%') from public.org_operaciones o where o.espacio_id=:'A' and o.tipo='ajuste'),'saldos de apertura con motivo');
select pg_temp.check((select a.importe_firmado=-150000 and c.nombre='Caja de Beto' and o.medio_codigo='transferencia' from public.org_migracion_origen m join public.org_operaciones o on o.id=m.destino_id
  join public.org_apuntes a on a.operacion_id=o.id join public.org_cuentas c on c.id=a.cuenta_id where m.origen_id='84000000-0000-4000-8000-000000000002'),'gasto en USD: monto × tasa en la caja de quien pagó, con su medio');
select pg_temp.check((select o.persona_id='80000000-0000-4000-8000-000000000003' and c.es_principal from public.org_migracion_origen m join public.org_operaciones o on o.id=m.destino_id
  join public.org_apuntes a on a.operacion_id=o.id join public.org_cuentas c on c.id=a.cuenta_id where m.origen_id='84000000-0000-4000-8000-000000000008'),'gasto de un ex integrante: conserva la persona y va a la Caja Principal');

-- Tarjeta: la compra va al ciclo abierto (no sale de una caja) y el pago se vincula a su ciclo
select id as visa from public.org_deudas where espacio_id=:'A' and titulo='Visa' \gset
select pg_temp.check((select tipo='tarjeta' and linea_credito=5000000 and dia_cierre=25 and nro_tarjeta='4321' and alias_cuenta='visa.pagos' from public.org_deudas where id=:'visa'),'tarjeta con línea, cierre, últimos 4 dígitos y datos de cuenta');
select pg_temp.check((select saldo_inicial=1000000 and compras=300000 and abonado=200000 and fecha_cierre >= current_date from public.org_deuda_cuotas where deuda_id=:'visa' and estado='pendiente')
  and (select count(*)=1 from public.org_deuda_cuotas where deuda_id=:'visa' and estado='cerrada'),'ciclo abierto: saldo + compra + abonado; el cierre no queda vencido');
select pg_temp.check((select count(*)=1 and min(concepto)='Ropa' from public.org_deuda_compras where deuda_id=:'visa') and not exists(select 1 from public.org_operaciones where espacio_id=:'A' and concepto like 'Ropa%'),'la compra con tarjeta queda en la tarjeta, no en una caja');
select pg_temp.check((select pg.monto=200000 and cu.estado='pendiente' from public.org_deuda_pagos pg join public.org_deuda_cuotas cu on cu.id=pg.cuota_id where pg.deuda_id=:'visa'),'el pago de la tarjeta queda vinculado a su ciclo');

-- Préstamos
select id as auto from public.org_deudas where espacio_id=:'A' and titulo='Auto' \gset
select pg_temp.check((select tipo='prestamo_fijo' and tasa_interes=24 and medio_codigo='efectivo' from public.org_deudas where id=:'auto')
  and (select count(*)=3 and count(*) filter (where estado='pagada')=1 and bool_and(cargos=4500) from public.org_deuda_cuotas where deuda_id=:'auto'),'préstamo fijo con cuotas, cargos y la cuota pagada');
select pg_temp.check((select pg.monto=1000000 and cu.numero=1 from public.org_deuda_pagos pg join public.org_deuda_cuotas cu on cu.id=pg.cuota_id where pg.deuda_id=:'auto'),'el pago del préstamo se vincula a la cuota 1');
select pg_temp.check((select tipo='prestamo_flexible' from public.org_deudas where espacio_id=:'A' and titulo='Juan') and (select abonado=300000 and estado='pendiente' from public.org_deuda_cuotas c join public.org_deudas d on d.id=c.deuda_id where d.titulo='Juan' and d.espacio_id=:'A' and c.numero=1),'crédito flexible con su abono parcial');
select pg_temp.check((:'res'::jsonb->'omitidos') @> '[{"tabla":"deudas_maestras","motivo":"Deuda sin cuotas con monto"}]','una deuda sin cuotas queda informada como omitida');

-- Previsiones, gastos fijos y sueldos
select pg_temp.check((select monto=100000 from public.org_previsiones where espacio_id=:'A' and nombre='Ocio') and exists(select 1 from public.org_prevision_gastos g join public.org_previsiones p on p.id=g.prevision_id where p.nombre='Ocio' and p.espacio_id=:'A')
  and exists(select 1 from public.org_operaciones where espacio_id=:'A' and concepto='Cine'),'presupuesto → previsión; el gasto [B: Ocio] queda vinculado y sin prefijo');
select pg_temp.check((select debito_movimiento_id is not null and fecha_vencimiento > (date_trunc('month', current_date) + interval '1 month')::date - 1 and nro_cuenta='001-1' and nombre_titular='Tigo S.A.' from public.org_deudas where espacio_id=:'A' and titulo='Internet'),'gasto fijo pagado este mes queda al día, con su cuenta');
select pg_temp.check((:'res'::jsonb->'omitidos') @> '[{"motivo":"Previsión en otra moneda, sin monto o repetida"},{"motivo":"Sueldo en otra moneda o con datos inválidos"}]','previsión en BRL y sueldo en USD quedan informados como omitidos');
select pg_temp.check((select monto=0 and not debito_automatico and medio_codigo='efectivo' from public.org_deudas where espacio_id=:'A' and titulo='Luz'),'un gasto fijo de monto variable se migra con monto 0');
select id as sueldo from public.org_ingresos_programados where espacio_id=:'A' and descripcion='Sueldo Ana' \gset
select pg_temp.check((select p.beneficiario_usuario_id='80000000-0000-4000-8000-000000000001' and c.nombre='Caja de Ana' and p.monto_descuento=350000 and p.concepto_descuento='Descuento automático' from public.org_ingresos_programados p join public.org_cuentas c on c.id=p.caja_id where p.id=:'sueldo'),'sueldo con beneficiario, caja y descuento');
select pg_temp.check(exists(select 1 from public.org_ingreso_acreditaciones where ingreso_programado_id=:'sueldo' and periodo=date_trunc('month', current_date)::date),'el sueldo ya cobrado este mes queda acreditado (no se cobra dos veces)');
select pg_temp.check((select count(*)=1 from public.org_historial_salarios where ingreso_programado_id=:'sueldo' and monto_nuevo=5000000),'historial salarial migrado');

-- Respaldo, aviso y repetición
select pg_temp.check((select count(*) from respaldo.gastos where espacio_id=:'A')=8 and (select count(*) from respaldo.cuotas_detalle where espacio_id=:'A')=7 and (select count(*) from respaldo.notificaciones where espacio_id=:'A')=1,'respaldo completo antes de migrar');
select pg_temp.check(exists(select 1 from public.org_avisos where espacio_id=:'A' and usuario_id='80000000-0000-4000-8000-000000000001' and clave='migracion:saldos'),'el admin recibe el aviso de confirmar saldos');
select pg_temp.check(pg_temp.rechaza(format($$select public.migrar_hogar_org(%L)$$,:'A'),'ya fue migrado'),'un hogar no se migra dos veces');

-- La organización funciona después de migrar
select pg_temp.como(2); select public.seleccionar_espacio(:'A');
select id as caja_beto from public.org_cuentas where espacio_id=:'A' and nombre='Caja de Beto' \gset
select public.registrar_movimiento_caja_org(:'A',gen_random_uuid(),'pago',:'caja_beto',50000,'Almuerzo');
select pg_temp.check(pg_temp.rechaza(format($$select public.ajustar_movimiento_caja_org(%L,gen_random_uuid(),(select id from public.org_operaciones where espacio_id=%L and tipo='ajuste' limit 1),'error')$$,:'A',:'A'),'No tenés permiso'),'Cargar y ver no anula un saldo de apertura');
reset role;
select pg_temp.como(1); select public.seleccionar_espacio(:'A');
select public.pagar_cuota_deuda_org(:'A',gen_random_uuid(),(select id from public.org_deuda_cuotas where deuda_id=:'auto' and numero=2),1000000);
select pg_temp.check(public.acreditar_ingresos_programados_org(:'A')=0,'la acreditación automática no repite el sueldo del mes');
select id as luz from public.org_deudas where espacio_id=:'A' and titulo='Luz' \gset
select id as caja_ana from public.org_cuentas where espacio_id=:'A' and nombre='Caja de Ana' \gset
select pg_temp.check(pg_temp.rechaza(format($$select public.pagar_deuda_org(%L,gen_random_uuid(),%L)$$,:'A',:'luz'),'mayor a cero'),'un fijo variable exige el monto real al pagar');
select public.pagar_deuda_org(:'A',gen_random_uuid(),:'luz',null,null,null,null,185000);
select pg_temp.check((select debito_movimiento_id is not null from public.org_deudas where id=:'luz'),'un fijo variable se paga con el monto de la factura');
select pg_temp.check(pg_temp.rechaza(format($$select public.guardar_deuda_org(%L,null,'Agua',0,current_date+5,true,%L)$$,:'A',:'caja_ana'),'monto variable no puede tener débito'),'un fijo variable no admite débito automático');
select public.guardar_deuda_org(:'A',null,'Agua',0,current_date+5);
select pg_temp.check((select monto=0 from public.org_deudas where espacio_id=:'A' and titulo='Agua'),'se puede crear un gasto fijo de monto variable');
select id as caja_ana from public.org_cuentas where espacio_id=:'A' and nombre='Caja de Ana' \gset
select public.ajustar_movimiento_caja_org(:'A',gen_random_uuid(),(select o.id from public.org_operaciones o join public.org_apuntes a on a.operacion_id=o.id where o.espacio_id=:'A' and o.tipo='ajuste' and a.cuenta_id=:'caja_ana'),'Tenía ese dinero');
reset role;
select pg_temp.check(pg_temp.saldo(:'caja_ana') = (select coalesce(sum(a.importe_firmado),0) from public.org_apuntes a join public.org_operaciones o on o.id=a.operacion_id where a.cuenta_id=:'caja_ana' and o.tipo in ('pago','cobro')),'el admin anula su saldo de apertura y la caja vuelve a su saldo histórico');

-- Hogar vacío y hogar sin admin
select pg_temp.check((public.migrar_hogar_org(:'B')->>'estado')='omitido' and (select tipo='hogar' from public.espacios where id=:'B'),'un hogar sin integrantes no se migra');
select public.migrar_hogar_org(:'C') as resc \gset
select pg_temp.check((:'resc'::jsonb->>'estado')='migrado','el hogar C (sin admin_hogar) se migra');
select pg_temp.check((select rol_plantilla='admin' from public.espacio_miembros where espacio_id=:'C' and usuario_id='80000000-0000-4000-8000-000000000004'),'un hogar sin admin_hogar: su integrante pasa a Admin');

-- La verificación detecta diferencias (un gasto familiar sin migrar)
insert into public.gastos(espacio_id, usuario_id, pagador_id, monto, moneda, concepto, fecha) values(:'C','80000000-0000-4000-8000-000000000004','80000000-0000-4000-8000-000000000004',1,'PYG','Agregado después',now());
select pg_temp.check(not (public.verificar_migracion_hogar_org(:'C')->>'ok')::boolean and public.verificar_migracion_hogar_org(:'C')->'diferencias'->0->>'tipo'='conteo_suma','la verificación detecta un gasto sin migrar');
rollback;
