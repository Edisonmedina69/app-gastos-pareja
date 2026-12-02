"""Escenarios de uso real en un Postgres efímero sin red, con datos inventados.

Sin argumentos corre hogar + CaninDevs (uso_real_test.sql); con --ampliado, préstamos, tarjetas,
pagos de deudas, previsiones, sueldos, avisos, cuentas en otra moneda y equipo (uso_real_ampliado_test.sql);
con --avisos, los avisos por correo (avisos_correo_test.sql).
"""
import os
import re
import subprocess
import sys
import time
import uuid
from pathlib import Path

root = Path(__file__).resolve().parents[2]
container = 'uso-real-' + uuid.uuid4().hex[:10]
stubs = (root / 'supabase/tests/run_planes_cobrar.py').read_text().split('stubs = """', 1)[1].split('"""', 1)[0]


STUBS_PLATAFORMA = """
create schema cron; create schema net; create schema vault;
create table cron.job(jobid bigserial primary key, jobname text unique, schedule text, command text);
create function cron.schedule(n text, s text, c text) returns bigint language sql as $$ insert into cron.job(jobname, schedule, command) values (n, s, c) on conflict (jobname) do update set schedule = excluded.schedule, command = excluded.command returning jobid $$;
create function cron.unschedule(n text) returns boolean language sql as $$ delete from cron.job where jobname = n returning true $$;
create table net.pedidos(id bigserial primary key, url text, headers jsonb, body jsonb);
create function net.http_post(url text, body jsonb default '{}', params jsonb default '{}', headers jsonb default '{}', timeout_milliseconds int default 5000) returns bigint
  language sql as $$ insert into net.pedidos(url, headers, body) values (url, headers, body) returning id $$;
create table vault.secrets(id uuid primary key default gen_random_uuid(), name text unique, secret text, description text);
create view vault.decrypted_secrets as select id, name, secret as decrypted_secret, description from vault.secrets;
create function vault.create_secret(s text, n text, d text default '') returns uuid language sql as $$ insert into vault.secrets(name, secret, description) values (n, s, d) returning id $$;
"""


def run(args, **kwargs):
    return subprocess.run(args, text=True, capture_output=True, **kwargs)


def sql(text, stop=True):
    args = ['docker', 'exec', '-i', container, 'psql', '-U', 'postgres', '-X', '-b']
    if stop:
        args += ['-v', 'ON_ERROR_STOP=1']
    result = run(args, input=text)
    if stop and result.returncode:
        raise RuntimeError(result.stderr)
    return result


try:
    started = run(['docker', 'run', '--rm', '-d', '--network', 'none', '--name', container,
                   '-e', 'POSTGRES_HOST_AUTH_METHOD=trust', 'postgres:16'])
    if started.returncode:
        raise RuntimeError(started.stderr)
    for _ in range(150):
        if run(['docker', 'exec', container, 'cat', '/proc/1/comm']).stdout.strip() == 'postgres' \
                and not run(['docker', 'exec', container, 'pg_isready', '-U', 'postgres']).returncode:
            break
        time.sleep(.1)
    else:
        raise RuntimeError('Postgres local no inició')
    sql(stubs + STUBS_PLATAFORMA)
    # pg_cron y pg_net no existen en postgres:16: se reemplazan por sustitutos mínimos (la tarea real se prueba en
    # el stack de Supabase local, qa/movil/avisos-e2e.mjs).
    esquema = (root / 'supabase/schema.sql').read_text()
    esquema = esquema.replace('create extension if not exists pg_cron;', '').replace('create extension if not exists pg_net with schema extensions;', '')
    sql(esquema)
    prueba = 'uso_real_ampliado_test.sql' if '--ampliado' in sys.argv else 'avisos_correo_test.sql' if '--avisos' in sys.argv else 'uso_real_test.sql'
    salida = sql((root / 'supabase/tests' / prueba).read_text(), stop=False)
    if os.environ.get('USO_REAL_SALIDA'):
        Path(os.environ['USO_REAL_SALIDA']).write_text(salida.stdout + '\n--- stderr ---\n' + salida.stderr)
    lineas = (salida.stderr + salida.stdout).splitlines()
    ok = [l for l in lineas if re.search(r'NOTICE:\s+OK ', l)]
    fallos = [l for l in lineas if re.search(r'NOTICE:\s+(FALLO|Motivo inesperado)', l)]
    errores = [l for l in lineas if 'ERROR:' in l]
    contexto = [l for l in lineas if l.startswith('STATEMENT')]
    for l in fallos + errores + contexto:
        print(l)
    print(salida.stdout.split('=== Saldos finales', 1)[-1] if '=== Saldos finales' in salida.stdout else '')
    print(f'Resultado: {len(ok)} OK · {len(fallos)} FALLO · {len(errores)} ERROR')
    sys.exit(1 if fallos or errores else 0)
finally:
    run(['docker', 'rm', '-f', container])
