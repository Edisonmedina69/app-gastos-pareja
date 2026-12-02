"""Deuda en moneda extranjera con comprobante, en Postgres local efímero (sin red).

Carga schema.sql hasta la migración, quita hoy_py() (no existe en producción), aplica la migración,
corre deuda_usd_comprobante_test.sql y comprueba que el rollback restaura exactamente el esquema previo.
"""
import re
import subprocess
import time
import uuid
from pathlib import Path

root = Path(__file__).resolve().parents[2]
MINIMO = 18
container = 'deuda-usd-' + uuid.uuid4().hex[:10]
version = '20261219120000_deuda_usd_comprobante'
stubs = (root / 'supabase/tests/run_planes_cobrar.py').read_text().split('stubs = """', 1)[1].split('"""', 1)[0]
plataforma = (root / 'supabase/tests/run_uso_real.py').read_text().split('STUBS_PLATAFORMA = """', 1)[1].split('"""', 1)[0]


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


def dump():
    return '\n'.join(l for l in run(['docker', 'exec', container, 'pg_dump', '-U', 'postgres', '--schema-only', '-n', 'public']).stdout.splitlines() if not l.startswith('\\'))


schema = (root / 'supabase/schema.sql').read_text()
schema = schema.replace('create extension if not exists pg_cron;', '').replace('create extension if not exists pg_net with schema extensions;', '')
migration = (root / f'supabase/migrations/{version}.sql').read_text()
rollback = (root / f'supabase/rollback/{version}.down.sql').read_text()
assert migration in schema, 'schema.sql debe documentar la migración'
assert 'hoy_py' not in migration, 'la migración no puede depender de hoy_py(): no existe en producción'
try:
    started = run(['docker', 'run', '--rm', '-d', '--network', 'none', '--name', container, '-e', 'POSTGRES_HOST_AUTH_METHOD=trust', 'postgres:16'])
    if started.returncode:
        raise RuntimeError(started.stderr)
    for _ in range(150):
        if run(['docker', 'exec', container, 'cat', '/proc/1/comm']).stdout.strip() == 'postgres' and not run(['docker', 'exec', container, 'pg_isready', '-U', 'postgres']).returncode:
            break
        time.sleep(.1)
    else:
        raise RuntimeError('Postgres local no inició')
    sql(stubs + plataforma)
    sql(schema.split(f'-- {version}.sql')[0])
    sql('alter function public.hoy_py() rename to hoy_py_ausente;')
    antes = dump()
    sql(migration)
    salida = sql((root / 'supabase/tests/deuda_usd_comprobante_test.sql').read_text(), stop=False)
    lineas = (salida.stderr + salida.stdout).splitlines()
    ok = [l for l in lineas if re.search(r'NOTICE:\s+OK ', l)]
    fallos = [l for l in lineas if re.search(r'NOTICE:\s+(FALLO|Motivo inesperado)', l) or 'ERROR:' in l]
    for l in ok + fallos:
        print(l)
    assert not fallos, 'Hay verificaciones fallidas'
    assert len(ok) >= MINIMO, f'Se esperaban {MINIMO} verificaciones, hubo {len(ok)}'
    sql('delete from public.org_deuda_debitos;')
    sql(rollback)
    restaurado = dump()
    # El rollback se corre sobre un esquema con datos de prueba borrados de org_deuda_debitos; el esquema debe ser idéntico.
    assert restaurado == antes, 'El rollback no restauró el esquema previo'
    print(f'OK: {len(ok)} verificaciones; migración y rollback restauran exactamente el esquema previo')
finally:
    run(['docker', 'rm', '-f', container])
