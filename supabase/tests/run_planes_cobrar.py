"""Prueba planes de cuentas por cobrar en un Postgres efímero sin red."""
import subprocess
import time
import uuid
import difflib
import re
from pathlib import Path

root = Path(__file__).resolve().parents[2]
container = 'planes-cobrar-' + uuid.uuid4().hex[:10]
version_base = '20261130120000_organizacion_unificada'
version_planes = '20261210120000_planes_cuentas_cobrar'
version_cobro_meses = '20261217120000_cobro_meses_cuenta_cobrar'
stubs = """
create role anon; create role authenticated; create role service_role bypassrls;
create schema auth; create schema extensions; create schema storage;
create extension pgcrypto schema extensions;
grant usage on schema auth, extensions, storage to authenticated, service_role, anon;
create table auth.users(id uuid primary key, email text, raw_user_meta_data jsonb default '{}');
create table auth.sessions(id uuid primary key, user_id uuid);
create function auth.uid() returns uuid language sql stable as $$select nullif(nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub','')::uuid$$;
create function auth.jwt() returns jsonb language sql stable as $$select coalesce(nullif(current_setting('request.jwt.claims',true),'')::jsonb,'{}'::jsonb)$$;
create function auth.role() returns text language sql stable as $$select coalesce(nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'role','service_role')$$;
create table storage.buckets(id text primary key, name text, public boolean, file_size_limit bigint, allowed_mime_types text[], owner uuid, created_at timestamptz default now(), updated_at timestamptz default now());
create table storage.objects(id uuid primary key default gen_random_uuid(), bucket_id text, name text, owner uuid, metadata jsonb, created_at timestamptz default now(), updated_at timestamptz default now());
alter table storage.objects enable row level security;
create function storage.foldername(name text) returns text[] language sql immutable as $$select (string_to_array(name,'/'))[1:array_length(string_to_array(name,'/'),1)-1]$$;
"""

def run(args, **kwargs):
    return subprocess.run(args, text=True, capture_output=True, **kwargs)

def sql(text):
    result = run(['docker', 'exec', '-i', container, 'psql', '-U', 'postgres', '-v', 'ON_ERROR_STOP=1'], input=text)
    if result.returncode:
        raise RuntimeError(result.stderr)
    return result

def dump():
    result = run(['docker', 'exec', container, 'pg_dump', '-U', 'postgres', '--schema-only', '--no-owner', '--no-privileges'])
    if result.returncode:
        raise RuntimeError(result.stderr)
    return re.sub(r'(?m)^\\(un)?restrict .*$', r'\\\1restrict <normalized>', result.stdout)

try:
    started = run(['docker', 'run', '--rm', '-d', '--network', 'none', '--name', container, '-e', 'POSTGRES_HOST_AUTH_METHOD=trust', 'postgres:16'])
    if started.returncode:
        raise RuntimeError(started.stderr)
    for _ in range(100):
        if run(['docker', 'exec', container, 'cat', '/proc/1/comm']).stdout.strip() == 'postgres' and not run(['docker', 'exec', container, 'pg_isready', '-U', 'postgres']).returncode:
            break
        time.sleep(.1)
    else:
        raise RuntimeError('Postgres local no inició')

    schema = (root / 'supabase/schema.sql').read_text()
    migration_base = (root / f'supabase/migrations/{version_base}.sql').read_text()
    migration_planes = (root / f'supabase/migrations/{version_planes}.sql').read_text()
    migration_cobro_meses = (root / f'supabase/migrations/{version_cobro_meses}.sql').read_text()
    assert migration_base in schema, 'schema.sql debe documentar la migración base'
    body_planes = migration_planes.split('\n', 1)[1].rsplit('\ncommit;', 1)[0].strip()
    assert body_planes in schema, 'schema.sql debe documentar los planes de cobro'
    body_cobro_meses = migration_cobro_meses.split('\n', 1)[1].rsplit('\ncommit;', 1)[0].strip()
    assert body_cobro_meses in schema, 'schema.sql debe documentar el cobro de varios meses'
    sql(stubs)
    sql(schema.split(migration_base, 1)[0])
    sql(migration_base)
    esquema_anterior = dump()
    sql(migration_planes)
    esquema_planes = dump()
    sql(migration_cobro_meses)

    prueba_base = (root / 'supabase/tests/organizacion_unificada_test.sql').read_text()
    prueba_planes = (root / 'supabase/tests/planes_cobrar_test.sql').read_text()
    assert prueba_base.rstrip().endswith('rollback;'), 'la prueba base debe terminar en rollback'
    combinado = prueba_base.rstrip()[:-len('rollback;')] + '\n' + prueba_planes + '\nrollback;\n'
    salida = sql(combinado)
    verificaciones = salida.stderr.count('NOTICE:  OK')
    assert verificaciones >= 77, f'Se esperaban al menos 77 verificaciones, hubo {verificaciones}'
    print(f'OK: {verificaciones} verificaciones de organización, planes y cobros agrupados en Postgres aislado')

    rollback_cobro_meses = (root / f'supabase/rollback/{version_cobro_meses}.down.sql').read_text()
    sql(rollback_cobro_meses)
    esquema_sin_cobro_meses = dump()
    if esquema_sin_cobro_meses != esquema_planes:
        diferencia = ''.join(difflib.unified_diff(esquema_planes.splitlines(True), esquema_sin_cobro_meses.splitlines(True), fromfile='planes', tofile='rollback-cobro-meses'))
        raise AssertionError(f'el rollback debe restaurar exactamente el esquema previo al cobro agrupado:\n{diferencia}')
    print('OK: rollback del cobro agrupado restaura exactamente el esquema de planes')

    rollback_planes = (root / f'supabase/rollback/{version_planes}.down.sql').read_text()
    sql(rollback_planes)
    esquema_restaurado = dump()
    if esquema_restaurado != esquema_anterior:
        diferencia = ''.join(difflib.unified_diff(esquema_anterior.splitlines(True), esquema_restaurado.splitlines(True), fromfile='antes', tofile='rollback'))
        raise AssertionError(f'el rollback debe restaurar exactamente el esquema anterior:\n{diferencia}')
    print('OK: rollback restaura exactamente el esquema previo a los planes de cobro')
finally:
    run(['docker', 'rm', '-f', container])
