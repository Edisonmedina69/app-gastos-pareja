"""Postgres local efímero, sin puertos publicados ni conexiones a bases existentes."""
import subprocess
import time
import uuid
from pathlib import Path

root = Path(__file__).resolve().parents[2]
container = 'issue40-catalogos-' + uuid.uuid4().hex[:10]
def run(args, **kwargs):
    return subprocess.run(args, text=True, capture_output=True, **kwargs)
def sql(text, ok=True):
    result = run(['docker','exec','-i',container,'psql','-U','postgres','-v','ON_ERROR_STOP=1'], input=text)
    if ok and result.returncode:
        raise RuntimeError(result.stderr)
    if not ok and not result.returncode:
        raise AssertionError('Se esperaba rechazo SQL')
    return result

try:
    started = run(['docker','run','--rm','-d','--network','none','--name',container,'-e','POSTGRES_HOST_AUTH_METHOD=trust','postgres:16'])
    if started.returncode:
        raise RuntimeError(started.stderr)
    for _ in range(100):
        if run(['docker','exec',container,'cat','/proc/1/comm']).stdout.strip() == 'postgres' and not run(['docker','exec',container,'pg_isready','-U','postgres']).returncode:
            break
        time.sleep(.1)
    else:
        raise RuntimeError('Postgres local no inició')
    sql("""
      create role anon; create role authenticated; create role service_role bypassrls;
      create schema auth; grant usage on schema auth to authenticated,service_role;
      create function auth.role() returns text language sql stable as $$select current_setting('request.jwt.claim.role',true)$$;
      create function public.sesion_auth_id() returns uuid language sql stable as $$select nullif(current_setting('qa.session',true),'')::uuid$$;
      create function public.es_superadmin() returns boolean language sql stable as $$select public.sesion_auth_id() is not null and coalesce(current_setting('qa.admin',true)='true',false)$$;
    """)
    for table in ['gastos','gastos_programados','deudas_maestras']:
        sql(f"create table public.{table}(id uuid primary key default gen_random_uuid(), nombre text, medio_pago text default 'transferencia', constraint {table}_medio_pago_check check(medio_pago in ('transferencia','efectivo'))); grant all on public.{table} to authenticated;")
    migration = (root/'supabase/migrations/20261129140000_catalogos_sistema.sql').read_text()
    rollback = (root/'supabase/rollback/20261129140000_catalogos_sistema.down.sql').read_text()
    sql(migration)
    sql((root/'supabase/tests/catalogos_sistema_test.sql').read_text())
    sql(rollback, ok=False)
    sql("do $$begin if to_regclass('public.catalogos_sistema') is null then raise exception 'Rollback parcial'; end if; end $$;")
    for table in ['gastos','gastos_programados','deudas_maestras']:
        sql(f"update public.{table} set medio_pago='transferencia';")
    sql(rollback)
    sql("do $$begin if to_regclass('public.catalogos_sistema') is not null then raise exception 'Rollback incompleto'; end if; end $$;")
    sql(migration)
    sql(rollback)
    assert migration in (root/'supabase/schema.sql').read_text()
    print('OK: semillas, RLS/privilegios, defaults únicos, medios dinámicos/históricos y rollback transaccional/reaplicación.')
finally:
    run(['docker','rm','-f',container])
