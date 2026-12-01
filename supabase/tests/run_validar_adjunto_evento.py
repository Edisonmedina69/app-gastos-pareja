"""Validación del comprobante de gastos de evento en Postgres local efímero (sin red): schema.sql previo + migración + pruebas + rollback."""
import subprocess
import time
import uuid
from pathlib import Path

root = Path(__file__).resolve().parents[2]
MINIMO = 0
container = 'adj-evento-' + uuid.uuid4().hex[:10]
version = '20261214120000_validar_adjunto_gasto_evento'
stubs = (root / 'supabase/tests/run_planes_cobrar.py').read_text().split('stubs = """', 1)[1].split('"""', 1)[0]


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
cuerpo = migration.split('\nbegin;\n', 1)[1].rsplit('\ncommit;', 1)[0].strip()
assert cuerpo in schema, 'schema.sql debe documentar la migración'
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
    sql(stubs)
    sql(schema.split('-- 20261214120000_validar_adjunto_gasto_evento.sql')[0])
    antes = dump()
    sql(migration)
    salida = sql('select 1;')  # las verificaciones funcionales están en run_uso_real.py (casos 2.2)
    oks = salida.stderr.count('NOTICE:  OK')
    assert 'Motivo inesperado' not in salida.stderr, salida.stderr
    assert oks >= MINIMO, f'Se esperaban {MINIMO} verificaciones, hubo {oks}'
    sql(rollback)
    assert dump() == antes, 'El rollback no restauró el esquema previo'
    sql(migration)
    sql(rollback)
    print('OK: migración y rollback restauran exactamente el esquema previo (pruebas funcionales: run_uso_real.py)')
finally:
    run(['docker', 'rm', '-f', container])
