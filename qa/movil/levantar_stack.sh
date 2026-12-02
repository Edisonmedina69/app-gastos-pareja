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
  cp -R supabase/functions/comprobantes "$local_dir/supabase/functions/"
  "${cli[@]}" start --workdir "$local_dir" -x studio,imgproxy,logflare,vector,supavisor >"$local_dir/start.log" 2>&1 \
    || { tail -20 "$local_dir/start.log"; exit 1; }
fi
sql() { docker exec -i "$container" psql -U postgres -v ON_ERROR_STOP=1 "$@"; }
sql < supabase/tests/comprobantes_reset_schema.sql >"$local_dir/reset.log" 2>&1 || { cat "$local_dir/reset.log"; exit 1; }
sql < supabase/schema.sql >"$local_dir/schema.log" 2>&1 || { tail -20 "$local_dir/schema.log"; exit 1; }
sql < qa/movil/semilla.sql >"$local_dir/semilla.log" 2>&1 || { tail -20 "$local_dir/semilla.log"; exit 1; }
grep -E 'NOTICE' "$local_dir/semilla.log" | sed 's/^.*NOTICE:  //' || true
"${cli[@]}" status --workdir "$local_dir" -o env 2>/dev/null | grep -E '^(API_URL|ANON_KEY)=' > "$local_dir/env"
echo "OK: stack listo. Variables en $local_dir/env"
