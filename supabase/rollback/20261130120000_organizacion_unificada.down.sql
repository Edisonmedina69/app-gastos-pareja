-- Revierte 20261130120000_organizacion_unificada.sql. Borra cuentas por cobrar, deudas,
-- eventos y el detalle de operaciones: exportar antes si ya hay datos reales.
-- Aborta si existen operaciones registradas con las RPC nuevas (el libro es inmutable).
begin;
set local lock_timeout = '5s';
set local statement_timeout = '60s';

do $$ begin
  if exists (select 1 from public.org_operaciones where concepto is not null or reemplaza_a is not null) then
    raise exception 'Hay operaciones de caja asentadas con la organización unificada; no se puede revertir sin perder su detalle'
      using errcode = '55000';
  end if;
end $$;

drop function public.ajustar_movimiento_caja_org(uuid,uuid,uuid,text,numeric);
drop function public.eliminar_evento_org(uuid,uuid,uuid,text);
drop function public.transferir_gastos_evento_org(uuid,uuid,uuid,uuid[]);
drop function public.aprobar_gastos_evento_org(uuid,uuid,uuid[]);
drop function public.editar_gasto_evento_org(uuid,uuid,text,numeric,boolean);
drop function public.registrar_gasto_evento_org(uuid,uuid,text,numeric,text,numeric,uuid,text,text,text);
drop function public.crear_evento_org(uuid,text,text,date,uuid[]);
drop function public.confirmar_recepcion_deuda_org(uuid,uuid,uuid);
drop function public.reponer_deuda_org(uuid,uuid,uuid,text,text);
drop function public.debitar_deuda_org(uuid,uuid,uuid,numeric);
drop function public.archivar_deuda_org(uuid,uuid);
drop function public.pagar_deuda_org(uuid,uuid,uuid,uuid,text,text,numeric);
drop function public.validar_pago_unico_periodo_org(uuid,uuid);
drop function public.guardar_deuda_org(uuid,uuid,text,numeric,date,boolean,uuid,text,text);
drop function public.cobrar_cuenta_por_cobrar_org(uuid,uuid,uuid,uuid,text,text,numeric);
drop function public.eliminar_cuenta_por_cobrar_org(uuid,uuid);
drop function public.guardar_cuenta_por_cobrar_org(uuid,uuid,text,text,numeric,date,text,text);
drop function public.registrar_movimiento_caja_org(uuid,uuid,text,uuid,numeric,text,text,text,numeric,date,boolean);
drop function public.crear_caja_org(uuid,text,text,uuid,boolean,numeric);
drop function public.configurar_caja_org(uuid,uuid,boolean,uuid,boolean,numeric);
drop function public.obtener_foto_espacio_org(uuid);
drop function public.listar_equipo_org(uuid);
drop function public.actualizar_perfil_org(uuid,text,text,text,text,boolean);
drop function public.revertir_operacion_caja_org(uuid,uuid,uuid,text);
drop function public.importe_en_caja_org(uuid,uuid,numeric);
drop function public.asentar_apunte_org(uuid,uuid,uuid,numeric,numeric);
drop function public.asentar_operacion_org(uuid,text,uuid,text,date,text,text,text,uuid,text,uuid,boolean);
drop function public.miembro_actual_org(uuid);
drop function public.caja_principal_org(uuid);
drop function public.saldo_cuenta_org(uuid,uuid);
drop function public.validar_medio_org(text);
drop function public.clave_derivada_org(uuid,text);

drop table public.org_evento_gastos;
drop table public.org_evento_participantes;
drop table public.org_eventos;
drop table public.org_deudas;
drop table public.cuentas_por_cobrar;

drop view public.org_movimientos_caja;
drop view public.org_saldos_cuentas;
create view public.org_saldos_cuentas
with (security_invoker = true) as
select
  c.id,
  c.espacio_id,
  c.nombre,
  c.tipo,
  c.moneda,
  c.titular_miembro_id,
  p.nombre as titular_nombre,
  c.referencia,
  c.activa,
  c.created_at,
  coalesce(sum(a.importe_firmado), 0)::numeric(20,6) as saldo,
  coalesce(sum(a.importe_base_firmado), 0)::numeric(20,6) as saldo_base_historico,
  count(a.id)::integer as cantidad_movimientos
from public.org_cuentas c
left join public.espacio_miembros m on m.espacio_id = c.espacio_id and m.id = c.titular_miembro_id
left join public.perfiles p on p.id = m.usuario_id
left join public.org_apuntes a on a.espacio_id = c.espacio_id and a.cuenta_id = c.id
where c.espacio_id = public.mi_espacio_id()
  and public.tiene_permiso(c.espacio_id, 'finanzas', 'ver')
  and public.tiene_permiso(c.espacio_id, 'cuentas', 'ver')
group by c.id, p.nombre;
revoke all on table public.org_saldos_cuentas from public, anon, authenticated, service_role;
grant select on table public.org_saldos_cuentas to authenticated, service_role;

alter table public.org_operaciones
  drop constraint org_operaciones_reemplaza_fkey,
  drop column pedir_reposicion,
  drop column reemplaza_a,
  drop column persona_id,
  drop column comprobante_nro,
  drop column medio_codigo,
  drop column concepto;

drop index public.org_cuentas_una_principal;
alter table public.org_cuentas
  drop constraint org_cuentas_responsable_fkey,
  drop column tasa_base,
  drop column responsable_id,
  drop column es_principal,
  alter column moneda drop default;

alter table public.espacios drop column foto_url;
alter table public.perfiles drop column foto_url, drop column apodo;
drop function public.foto_valida_org(text);
commit;
