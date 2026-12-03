"""Auth efímero aislado con imágenes ya instaladas; no usa configuración productiva."""
import json
import os
import secrets
import subprocess
import time
import urllib.request
from pathlib import Path

root = Path(__file__).resolve().parents[1]
prefix = 'foco-auth-' + secrets.token_hex(4)
network, database, auth = prefix, prefix + '-db', prefix + '-api'
password = secrets.token_urlsafe(32)
env = {**os.environ, 'QA_AUTH_PASSWORD': password}
vite = None


def run(*args):
    result = subprocess.run(args, capture_output=True, text=True)
    if result.returncode:
        # No imprimir argv/env: pueden incluir credenciales efímeras.
        raise RuntimeError(result.stderr)
    return result.stdout.strip()


try:
    run('docker', 'network', 'create', '--opt', 'com.docker.network.bridge.enable_ip_masquerade=false', network)
    run('docker', 'run', '--rm', '-d', '--pull=never', '--network', network,
        '--name', database, '-e', 'POSTGRES_PASSWORD=' + password, 'postgres:17')
    for _ in range(100):
        ready = subprocess.run(['docker', 'exec', database, 'pg_isready', '-U', 'postgres'], capture_output=True)
        if ready.returncode == 0:
            break
        time.sleep(.2)
    run('docker', 'exec', database, 'psql', '-U', 'postgres', '-c',
        'create schema auth; alter role postgres set search_path = auth, public;')
    settings = {
        'GOTRUE_API_HOST': '0.0.0.0', 'GOTRUE_API_PORT': '9999',
        'API_EXTERNAL_URL': 'http://127.0.0.1:5178/auth/v1',
        'GOTRUE_SITE_URL': 'http://127.0.0.1:5178',
        'GOTRUE_DB_DRIVER': 'postgres', 'GOTRUE_DB_NAMESPACE': 'auth',
        'GOTRUE_DB_DATABASE_URL': f'postgres://postgres:{password}@{database}:5432/postgres?sslmode=disable',
        'GOTRUE_JWT_SECRET': secrets.token_urlsafe(40), 'GOTRUE_JWT_EXP': '120',
        'GOTRUE_JWT_ADMIN_ROLES': 'service_role', 'GOTRUE_JWT_AUD': 'authenticated',
        'GOTRUE_JWT_DEFAULT_GROUP_NAME': 'authenticated',
        'GOTRUE_EXTERNAL_EMAIL_ENABLED': 'true', 'GOTRUE_MAILER_AUTOCONFIRM': 'true',
        'GOTRUE_DISABLE_SIGNUP': 'false', 'GOTRUE_RATE_LIMIT_EMAIL_SENT': '100',
    }
    args = ['docker', 'run', '--rm', '-d', '--pull=never', '--network', network,
            '--name', auth, '-p', '127.0.0.1:55881:9999']
    for key, value in settings.items():
        args += ['-e', key + '=' + value]
    run(*args, 'public.ecr.aws/supabase/gotrue:v2.198.0')
    for _ in range(100):
        try:
            with urllib.request.urlopen('http://127.0.0.1:55881/health', timeout=1) as response:
                assert response.status == 200
            break
        except Exception:
            time.sleep(.2)
    else:
        diagnostics = subprocess.run(['docker', 'logs', auth], capture_output=True, text=True)
        detail = (diagnostics.stdout + diagnostics.stderr).replace(password, '[redacted]').replace(settings['GOTRUE_JWT_SECRET'], '[redacted]')
        print(detail[-6000:])
        raise RuntimeError('Auth local no inició; no se probó autenticación')
    log = open('/tmp/foco-auth-vite.log', 'w')
    vite = subprocess.Popen(['node', 'node_modules/vite/bin/vite.js', '--config',
                             'qa/vite.config.js', '--mode', 'foco-auth', '--port',
                             '5178', '--strictPort'], cwd=root, stdout=log, stderr=log)
    for _ in range(100):
        try:
            urllib.request.urlopen('http://127.0.0.1:5178/qa/foco.html', timeout=1).close()
            break
        except Exception:
            if vite.poll() is not None:
                raise RuntimeError('Vite no inició; ver /tmp/foco-auth-vite.log')
            time.sleep(.2)
    result = subprocess.run(['node', 'qa/foco-auth-check.mjs'], cwd=root, env=env)
    if result.returncode:
        raise SystemExit(result.returncode)
    print(json.dumps({'authLocalAislado': True, 'sinCambiosProductivos': True}))
finally:
    if vite:
        vite.terminate()
        vite.wait(timeout=10)
    subprocess.run(['docker', 'rm', '-fv', auth, database], capture_output=True)
    subprocess.run(['docker', 'network', 'rm', network], capture_output=True)
