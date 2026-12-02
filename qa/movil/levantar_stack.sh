#!/usr/bin/env bash
# Stack Supabase local y efímero para pruebas en celular y de acceso (los correos de Auth quedan en Mailpit, :55624), con el esquema actual (schema.sql) y datos inventados.
# No usa URLs ni datos de producción. Uso:
#   bash qa/movil/levantar_stack.sh            # levanta, siembra y deja corriendo; imprime URL y clave anónima
#   bash qa/movil/levantar_stack.sh --detener  # detiene y borra el stack
set -euo pipefail
cd "$(dirname "$0")/../.."
local_dir=/tmp/movil-qa-stack
cli=(npx --yes supabase@3.4.0)
if [[ "${1:-}" == "--detener" ]]; then
  "${cli[@]}" stop --workdir "$local_dir" --no-backup >/dev/null 2>&1 || true
  rm -rf "$local_dir"; echo 'Stack detenido.'; exit 0
fi
mkdir -p "$local_dir"
container="supabase_db_$(basename "$local_dir")"
if ! docker ps --format '{{.Names}}' | grep -qx "$container"; then
  [[ -d "$local_dir/supabase" ]] || "${cli[@]}" init --workdir "$local_dir" >"$local_dir/init.log" 2>&1
  python3 - "$local_dir/supabase/config.jsonc" "$local_dir/supabase/config.toml" <<'PY'
import sys, os
for p in sys.argv[1:]:
    if not os.path.exists(p): continue
    s = open(p).read()
    for a, b in [('54321','55621'),('54322','55622'),('54320','55620'),('54323','55623'),('54324','55624'),('54327','55627'),('54329','55629')]:
        s = s.replace(a, b)
    # Los enlaces de los correos de Auth (recuperar contraseña) vuelven a la app de pruebas.
    for sep in (' = ', '": '):
        clave = (lambda k: f'{k}{sep}') if sep == ' = ' else (lambda k: f'"{k}{sep}')
        s = s.replace(clave('site_url') + '"http://127.0.0.1:3000"', clave('site_url') + '"http://127.0.0.1:5177"')
        s = s.replace(clave('additional_redirect_urls') + '["https://127.0.0.1:3000"]', clave('additional_redirect_urls') + '["http://127.0.0.1:5177/**"]')
    open(p, 'w').write(s)
PY
  mkdir -p "$local_dir/supabase/functions"
  cp -R supabase/functions/comprobantes supabase/functions/avisos-correo "$local_dir/supabase/functions/"
  # Avisos por correo: la función manda a Mailpit (sin TLS) y la llama pg_cron sin JWT (valida su propia clave).
  python3 - "$local_dir/supabase/config.jsonc" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
s = s.replace('"deno_version": 2,', '"deno_version": 2,\n    "secrets": { "SMTP_HOST": "supabase_inbucket_movil-qa-stack", "SMTP_PORT": "1025", "SMTP_USER": "avisos@example.invalid", "APP_URL": "http://127.0.0.1:5177" },', 1)
cuerpo = s.rstrip()
assert cuerpo.endswith('}')
cuerpo = cuerpo[:-1].rstrip()
s = cuerpo + ('' if cuerpo.endswith(',') else ',') + '\n  "functions": { "avisos-correo": { "verify_jwt": false } }\n}\n'
open(p, 'w').write(s)
PY
  "${cli[@]}" start --workdir "$local_dir" -x studio,imgproxy,logflare,vector,supavisor >"$local_dir/start.log" 2>&1 \
    || { tail -20 "$local_dir/start.log"; exit 1; }
fi
# El resolvedor de Deno no usa el DNS interno de Docker: la función de avisos manda a Mailpit por IP.
ip_mailpit=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' supabase_inbucket_movil-qa-stack)
if ! grep -q "\"SMTP_HOST\": \"$ip_mailpit\"" "$local_dir/supabase/config.jsonc"; then
  sed -i -E "s/\"SMTP_HOST\": \"[^\"]*\"/\"SMTP_HOST\": \"$ip_mailpit\"/" "$local_dir/supabase/config.jsonc"
  "${cli[@]}" stop --workdir "$local_dir" >/dev/null 2>&1
  "${cli[@]}" start --workdir "$local_dir" -x studio,imgproxy,logflare,vector,supavisor >"$local_dir/start.log" 2>&1 || { tail -20 "$local_dir/start.log"; exit 1; }
fi
sql() { docker exec -i "$container" psql -U postgres -v ON_ERROR_STOP=1 "$@"; }
# Copia el código actual de las funciones y reinicia el runtime para que no quede una versión vieja en memoria.
cp -R supabase/functions/comprobantes supabase/functions/avisos-correo "$local_dir/supabase/functions/"
docker restart supabase_edge_runtime_movil-qa-stack >/dev/null
sql < supabase/tests/comprobantes_reset_schema.sql >"$local_dir/reset.log" 2>&1 || { cat "$local_dir/reset.log"; exit 1; }
sql < supabase/schema.sql >"$local_dir/schema.log" 2>&1 || { tail -20 "$local_dir/schema.log"; exit 1; }
sql < qa/movil/semilla.sql >"$local_dir/semilla.log" 2>&1 || { tail -20 "$local_dir/semilla.log"; exit 1; }
# La tarea de avisos llama a la función por la red interna de Docker.
sql -c "select vault.create_secret('http://supabase_kong_movil-qa-stack:8000/functions/v1/avisos-correo', 'avisos_correo_url') where not exists (select 1 from vault.secrets where name = 'avisos_correo_url');" >/dev/null
grep -E 'NOTICE' "$local_dir/semilla.log" | sed 's/^.*NOTICE:  //' || true
"${cli[@]}" status --workdir "$local_dir" -o env 2>/dev/null | grep -E '^(API_URL|ANON_KEY)=' > "$local_dir/env"
echo "OK: stack listo. Variables en $local_dir/env"
