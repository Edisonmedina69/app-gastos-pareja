"""Avisos por correo en Postgres local efímero (sin red): pruebas funcionales y rollback exacto del esquema."""
import subprocess
import sys
import time
import uuid
from pathlib import Path

root = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(root / 'supabase/tests'))
container = 'avisos-correo-' + uuid.uuid4().hex[:10]
# Por defecto la migración de avisos; con argumento, otra (p. ej. 20261220120000_avisos_movimientos).
version = sys.argv[1] if len(sys.argv) > 1 else '20261216120000_avisos_correo'
marca = f'-- {version}.sql'
stubs = (root / 'supabase/tests/run_planes_cobrar.py').read_text().split('stubs = """', 1)[1].split('"""', 1)[0]
plataforma = (root / 'supabase/tests/run_uso_real.py').read_text().split('STUBS_PLATAFORMA = """', 1)[1].split('"""', 1)[0]
sin_ext = lambda t: t.replace('create extension if not exists pg_cron;', '').replace('create extension if not exists pg_net with schema extensions;', '')


def run(args, **kwargs):
    return subprocess.run(args, text=True, capture_output=True, **kwargs)


def sql(text):
    r = run(['docker', 'exec', '-i', container, 'psql', '-U', 'postgres', '-X', '-v', 'ON_ERROR_STOP=1'], input=text)
    if r.returncode:
        raise RuntimeError(r.stderr[-1500:])
    return r


def dump():
    return '\n'.join(l for l in run(['docker', 'exec', container, 'pg_dump', '-U', 'postgres', '--schema-only', '-n', 'public']).stdout.splitlines() if not l.startswith('\\'))


esquema = (root / 'supabase/schema.sql').read_text()
migracion = (root / f'supabase/migrations/{version}.sql').read_text()
rollback = (root / f'supabase/rollback/{version}.down.sql').read_text()
assert marca in esquema, 'schema.sql debe documentar la migración'
try:
    r = run(['docker', 'run', '--rm', '-d', '--network', 'none', '--name', container, '-e', 'POSTGRES_HOST_AUTH_METHOD=trust', 'postgres:16'])
    if r.returncode:
        raise RuntimeError(r.stderr)
    for _ in range(150):
        if run(['docker', 'exec', container, 'cat', '/proc/1/comm']).stdout.strip() == 'postgres' and not run(['docker', 'exec', container, 'pg_isready', '-U', 'postgres']).returncode:
            break
        time.sleep(.1)
    else:
        raise RuntimeError('Postgres local no inició')
    sql(stubs + plataforma)
    sql(sin_ext(esquema.split(marca)[0]))
    antes = dump()
    sql(sin_ext(migracion))
    sql(rollback)
    assert dump() == antes, 'El rollback no restauró el esquema previo'
    if version.endswith('_avisos_correo'):
        assert sql('select count(*) from cron.job;').stdout.split()[2] == '0', 'el rollback debe quitar la tarea'
    sql(sin_ext(migracion))
    print('OK: migración y rollback restauran exactamente el esquema previo; se puede reaplicar')
finally:
    run(['docker', 'rm', '-f', container])
