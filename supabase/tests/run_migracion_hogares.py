"""Etapa 2 (migración de hogares) en Postgres local efímero (sin red): schema.sql previo + migración + pruebas + rollback."""
import subprocess
import time
import uuid
from pathlib import Path

root = Path(__file__).resolve().parents[2]
MINIMO = 38
container = 'migracion-hogares-' + uuid.uuid4().hex[:10]
version = '20261209120000_migracion_hogares'
# Sustitutos mínimos de auth/storage/extensions; el resto sale del esquema documentado.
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
    return '\n'.join(l for l in run(['docker', 'exec', container, 'pg_dump', '-U', 'postgres', '--schema-only', '-n', 'public']).stdout.splitlines() if not l.startswith('\\'))

schema = (root / 'supabase/schema.sql').read_text()
migration = (root / f'supabase/migrations/{version}.sql').read_text()
rollback = (root / f'supabase/rollback/{version}.down.sql').read_text()
assert migration in schema, 'schema.sql debe documentar la migración'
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
    sql(stubs)
    sql(schema.split(migration)[0])
    # Como en producción: el esquema respaldo ya existe con respaldos anteriores que nunca se tocan.
    sql("create schema respaldo; create table respaldo.espacios_20261127(id uuid); insert into respaldo.espacios_20261127 values (gen_random_uuid());")
    antes = dump()
    sql(migration)
    salida = sql((root / 'supabase/tests/migracion_hogares_test.sql').read_text())
    oks = salida.stderr.count('NOTICE:  OK')
    assert oks >= MINIMO, f'Se esperaban {MINIMO} verificaciones, hubo {oks}'
    sql(rollback)
    assert dump() == antes, 'El rollback no restauró el esquema previo'
    assert sql('select count(*) from respaldo.espacios_20261127;').stdout.strip().splitlines()[-2].strip() == '1', 'El rollback tocó respaldos anteriores'
    sql(migration)
    sql(rollback)
    print(f'OK: {oks} verificaciones de la migración de hogares; rollback restaura el esquema previo')
finally:
    run(['docker', 'rm', '-f', container])
