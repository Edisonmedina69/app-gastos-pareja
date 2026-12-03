"""Migración, datos históricos, regresiones y rollback en Postgres efímero sin red."""
import difflib
import re
import subprocess
import time
import uuid
from pathlib import Path

root = Path(__file__).resolve().parents[2]
container = 'historicos-' + uuid.uuid4().hex[:10]
version = '20261221120000_fechas_reales_historicos'
stubs = (root / 'supabase/tests/run_planes_cobrar.py').read_text().split('stubs = """', 1)[1].split('"""', 1)[0]
plataforma = (root / 'supabase/tests/run_uso_real.py').read_text().split('STUBS_PLATAFORMA = """', 1)[1].split('"""', 1)[0]


def run(args, **kwargs):
    return subprocess.run(args, text=True, capture_output=True, **kwargs)


def sql(source):
    result = run(['docker', 'exec', '-i', container, 'psql', '-U', 'postgres', '-X', '-v', 'ON_ERROR_STOP=1'], input=source)
    if result.returncode:
        raise RuntimeError(result.stderr)
    return result


def dump():
    result = run(['docker', 'exec', container, 'pg_dump', '-U', 'postgres', '--schema-only', '--no-owner', '--no-privileges'])
    assert not result.returncode, result.stderr
    return re.sub(r'(?m)^\\(un)?restrict .*$', '', result.stdout)


try:
    started = run(['docker', 'run', '--rm', '-d', '--network', 'none', '--name', container, '-e', 'POSTGRES_HOST_AUTH_METHOD=trust', 'postgres:16'])
    assert not started.returncode, started.stderr
    for _ in range(150):
        if run(['docker', 'exec', container, 'cat', '/proc/1/comm']).stdout.strip() == 'postgres' and not run(['docker', 'exec', container, 'pg_isready', '-U', 'postgres']).returncode:
            break
        time.sleep(.1)
    else:
        raise RuntimeError('Postgres aislado no inició')
    sql(stubs + plataforma)
    schema = (root / 'supabase/schema.sql').read_text().replace('create extension if not exists pg_cron;', '').replace('create extension if not exists pg_net with schema extensions;', '')
    migration = (root / f'supabase/migrations/{version}.sql').read_text()
    migration += '\n-- 20261221120100_movimiento_fecha_local.sql\n' + (root / 'supabase/migrations/20261221120100_movimiento_fecha_local.sql').read_text()
    assert schema.endswith(migration), 'schema.sql debe contener la migración exacta'
    sql(schema.split(f'-- {version}.sql')[0])
    sql('alter function public.hoy_py() rename to hoy_py_ausente;')
    antes = dump()
    sql(migration)
    base = (root / 'supabase/tests/organizacion_unificada_test.sql').read_text().rstrip()
    assert base.endswith('rollback;')
    tests = base[:-len('rollback;')] + '\n' + (root / 'supabase/tests/reposicion_permisos_test.sql').read_text() + '\n' + (root / 'supabase/tests/historicos_test.sql').read_text() + '\nrollback;'
    salida = sql(tests)
    print(f"OK: {salida.stderr.count('NOTICE:  OK')} verificaciones de organización e históricos")
    for fixture in ['org_fijos_test.sql', 'org_previsiones_test.sql', 'org_tarjetas_test.sql', 'org_prestamos_test.sql', 'deuda_usd_comprobante_test.sql']:
        prueba = (root / 'supabase/tests' / fixture).read_text()
        if fixture == 'org_prestamos_test.sql':
            # La fixture original antecede al bloqueo de archivo con cuotas pendientes (#68).
            prueba = prueba.replace("select public.archivar_deuda_org(:'org',:'px');\nselect pg_temp.check((select not activa from public.org_deudas where id=:'px'),'un préstamo se puede eliminar (queda archivado con su historial)');", "select pg_temp.check(pg_temp.rechaza(format($$select public.archivar_deuda_org(%L,%L)$$,:'org',:'px'),'cuotas pendientes'),'se conserva el bloqueo de archivo con cuotas pendientes');")
        # Algunas suites terminan en rollback; otras necesitan que el runner lo agregue.
        if not re.search(r'(?m)^begin;', prueba):
            prueba = 'begin;\n' + prueba
        result = sql(prueba if prueba.rstrip().endswith('rollback;') else prueba + '\nrollback;')
        assert 'FALLO' not in result.stderr and 'ERROR:' not in result.stderr, result.stderr
        print(f"OK: regresión {fixture} ({result.stderr.count('NOTICE:  OK')} verificaciones)")
    sql((root / f'supabase/rollback/{version}.down.sql').read_text())
    despues = dump()
    assert antes == despues, ''.join(difflib.unified_diff(antes.splitlines(True), despues.splitlines(True)))
    sql(migration)
    print('OK: rollback restaura esquema anterior y migración reaplica correctamente')
    sql(tests.rsplit('rollback;', 1)[0] + '\ncommit;')
    try:
        sql((root / f'supabase/rollback/{version}.down.sql').read_text())
        raise AssertionError('El rollback no debe eliminar períodos auditados')
    except RuntimeError as error:
        assert 'Hay períodos históricos registrados' in str(error), str(error)
    assert sql('select count(*) from public.org_deuda_periodos_pagados;').stdout
    print('OK: rollback bloqueado con períodos registrados; datos conservados')
finally:
    run(['docker', 'rm', '-f', container])
