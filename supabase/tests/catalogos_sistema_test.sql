-- Funciones de sesión del fixture devuelven los mismos tipos del baseline; no simulan la autenticación completa.
set role authenticated;
set request.jwt.claim.role = 'authenticated';
set qa.session = '11111111-1111-4111-8111-111111111111';
set qa.admin = 'false';
do $$ begin
  if (select count(*) from public.catalogos_sistema) <> 15 then raise exception 'Semillas incompletas'; end if;
  if (select count(*) from public.catalogos_sistema where es_default and activo) <> 3 then raise exception 'Defaults incorrectos'; end if;
  begin insert into public.catalogos_sistema(grupo,codigo,nombre) values('medio_pago','prohibido','Prohibido'); raise exception 'Escritura de miembro permitida'; exception when insufficient_privilege then null; end;
  begin update public.catalogos_sistema set nombre='Cambio'; raise exception 'UPDATE de miembro permitido'; exception when insufficient_privilege then null; end;
  begin delete from public.catalogos_sistema; raise exception 'DELETE de miembro permitido'; exception when insufficient_privilege then null; end;
end $$;
set qa.session = '';
do $$ begin if exists(select 1 from public.catalogos_sistema) then raise exception 'Sesión cerrada puede leer'; end if; end $$;
reset role;
set role anon;
do $$ begin begin perform 1 from public.catalogos_sistema; raise exception 'Anon puede leer'; exception when insufficient_privilege then null; end; end $$;
reset role;
set role service_role;
insert into public.catalogos_sistema(grupo,codigo,nombre,activo) values('medio_pago','billetera_mango','Billetera Mango',true);
insert into public.catalogos_sistema(grupo,codigo,nombre,es_default,activo) values('medio_pago','inactivo','Inactivo',true,false);
do $$ begin
  begin insert into public.catalogos_sistema(grupo,codigo,nombre) values('medio_pago','qr','Duplicado'); raise exception 'Código duplicado permitido'; exception when unique_violation then null; end;
  begin insert into public.catalogos_sistema(grupo,codigo,nombre,es_default) values('medio_pago','otro_default','Duplicado',true); raise exception 'Dos defaults activos permitidos'; exception when unique_violation then null; end;
  begin update public.catalogos_sistema set activo=true where codigo='inactivo'; raise exception 'Reactivación de otro default permitida'; exception when unique_violation then null; end;
end $$;
reset role;
set role authenticated;
set qa.session = '11111111-1111-4111-8111-111111111111';
do $$ begin
  if exists(select 1 from public.catalogos_sistema where not activo) then raise exception 'Miembro lee inactivos'; end if;
end $$;
insert into public.gastos(medio_pago) values('billetera_mango');
insert into public.gastos_programados(medio_pago) values('billetera_mango');
insert into public.deudas_maestras(medio_pago) values('billetera_mango');
do $$ begin
  begin insert into public.gastos(medio_pago) values('no_existe'); raise exception 'Medio inexistente permitido'; exception when check_violation then null; end;
end $$;
reset role;
set role service_role;
update public.catalogos_sistema set activo=false where codigo='billetera_mango';
reset role;
set role authenticated;
update public.gastos set medio_pago=medio_pago, nombre='Edición histórica';
do $$ begin
  begin insert into public.gastos(medio_pago) values('billetera_mango'); raise exception 'Medio inactivo permitido en alta'; exception when check_violation then null; end;
end $$;
set qa.admin = 'true';
do $$ begin
  if not exists(select 1 from public.catalogos_sistema where not activo) then raise exception 'Superadmin no puede consultar inactivos'; end if;
  begin insert into public.catalogos_sistema(grupo,codigo,nombre) values('medio_pago','directo','Directo'); raise exception 'Superadmin con escritura directa'; exception when insufficient_privilege then null; end;
end $$;
reset role;
