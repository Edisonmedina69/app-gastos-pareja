begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

create table public.catalogos_sistema (
  id uuid primary key default gen_random_uuid(),
  grupo text not null,
  codigo text not null,
  nombre text not null,
  es_default boolean not null default false,
  orden integer not null default 10,
  activo boolean not null default true,
  created_at timestamptz not null default now(),
  constraint catalogos_sistema_grupo_codigo_key unique (grupo, codigo)
);
create unique index catalogos_sistema_un_default_por_grupo
  on public.catalogos_sistema (grupo) where es_default and activo;
create index catalogos_sistema_lectura_ordenada
  on public.catalogos_sistema (grupo, activo, orden, nombre);
alter table public.catalogos_sistema enable row level security;
revoke all on public.catalogos_sistema from public, anon, authenticated, service_role;
grant select on public.catalogos_sistema to authenticated;
grant all on public.catalogos_sistema to service_role;
create policy catalogos_sistema_lectura on public.catalogos_sistema
  for select to authenticated
  using (activo and (select public.sesion_auth_id()) is not null);
create policy catalogos_sistema_administracion on public.catalogos_sistema
  for all to authenticated, service_role
  using ((select public.es_superadmin()) or (select auth.role()) = 'service_role')
  with check ((select public.es_superadmin()) or (select auth.role()) = 'service_role');

insert into public.catalogos_sistema (grupo,codigo,nombre,es_default,orden,activo) values
  ('medio_pago','transferencia','Transferencia',true,10,true),
  ('medio_pago','efectivo','Efectivo',false,20,true),
  ('medio_pago','qr','QR',false,30,true),
  ('medio_pago','tarjeta_debito','Tarjeta de Débito',false,40,true),
  ('medio_pago','tarjeta_credito','Tarjeta de Crédito',false,50,true),
  ('medio_pago','cheque','Cheque',false,60,true),
  ('tipo_evento','viaje','Viaje',true,10,true),
  ('tipo_evento','visita_cliente','Visita a Cliente',false,20,true),
  ('tipo_evento','fiesta_reunion','Fiesta / Reunión',false,30,true),
  ('tipo_evento','otro','Otro',false,40,true),
  ('estado_registro','pendiente','Pendiente',true,10,true),
  ('estado_registro','pagado_cobrado','Pagado / Cobrado',false,20,true),
  ('estado_registro','vencido','Vencido',false,30,true),
  ('estado_registro','parcial','Parcial',false,40,true),
  ('estado_registro','anulado','Anulado',false,50,true)
on conflict (grupo,codigo) do update set nombre=excluded.nombre,
  es_default=excluded.es_default,orden=excluded.orden,activo=excluded.activo;

-- Sustituye las listas cerradas sin invalidar el medio histórico si luego se desactiva.
create function public.validar_medio_pago_catalogo()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and new.medio_pago is not distinct from old.medio_pago then return new; end if;
  if new.medio_pago is not null and not exists (
    select 1 from public.catalogos_sistema where grupo='medio_pago' and codigo=new.medio_pago and activo
  ) then raise exception 'Medio de pago no disponible' using errcode='23514'; end if;
  return new;
end $$;
revoke all on function public.validar_medio_pago_catalogo() from public,anon,authenticated,service_role;
alter table public.gastos drop constraint gastos_medio_pago_check;
alter table public.gastos_programados drop constraint gastos_programados_medio_pago_check;
alter table public.deudas_maestras drop constraint deudas_maestras_medio_pago_check;
create trigger validar_catalogo_gastos before insert or update of medio_pago on public.gastos
  for each row execute function public.validar_medio_pago_catalogo();
create trigger validar_catalogo_gastos_programados before insert or update of medio_pago on public.gastos_programados
  for each row execute function public.validar_medio_pago_catalogo();
create trigger validar_catalogo_deudas_maestras before insert or update of medio_pago on public.deudas_maestras
  for each row execute function public.validar_medio_pago_catalogo();
commit;
