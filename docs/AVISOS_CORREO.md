# Avisos por correo

## Qué se avisa

| Aviso | Cuándo | Para quién |
|---|---|---|
| **Vence mañana**: cuota de préstamo o pago de tarjeta | El día anterior al vencimiento | Todos los integrantes |
| **Cuota vencida** | El día siguiente al vencimiento, si sigue sin pagar | Todos |
| **Tarjeta vencida** | Pago vencido (hasta 30 días) con saldo sin cubrir | Todos |
| **Gasto fijo mañana** | El día anterior; con débito automático dice de qué caja sale | Todos |
| **Gasto fijo vencido** | Gasto fijo de pago manual vencido | Todos |
| **Cobro mañana** | Cuenta por cobrar que vence mañana | Todos |
| **Cobro vencido** | Cliente que no pagó a tiempo | Todos |
| **Ingreso mañana** / **Ingreso acreditado** | El día anterior y al acreditarse | El beneficiario (o todos si no tiene) |
| **Previsión excedida** | Al superar el límite del mes | Todos |
| **Movimiento registrado o anulado**: pago, cobro, transferencia, aporte, reembolso, retiro, ajuste o anulación | Al confirmarse la operación (trigger diferido `tr_avisar_movimiento_org`, migración `20261220120000`) | Todos |

Las fechas son las de Paraguay (`public.hoy_py()`), no las de UTC: después de las 21:00 de Paraguay, la fecha UTC
ya pasó al día siguiente.

- **"Todos"** son los integrantes activos con permiso para ver las finanzas, es decir, los mismos que ven la campana
  de la app. Los usuarios internos (`@nandefinanza.com`) no tienen casilla y no reciben correos.
- **Un correo por integrante y organización:** quien está en dos organizaciones recibe dos correos, nunca mezclados.
  Lo vencido va primero.
- **Cada aviso se manda una sola vez:** queda registrado en `org_aviso_correos`. Si el SMTP falla, se reintenta hasta 5
  veces, y los avisos de más de 3 días ya no se mandan.
- **Al instante:** `pg_cron` ejecuta `public.disparar_avisos_correo()` cada 5 minutos. Esa función llama por
  `pg_net` a la Edge Function `avisos-correo`, que genera los avisos de **todas** las organizaciones (aunque nadie
  abra la app) y envía los nuevos.
- **Seguridad:** la función no usa JWT, sino una clave aleatoria guardada solo en Vault (`avisos_correo_clave`). Las funciones de
  la cola solo las puede ejecutar `service_role`.
- Los avisos anteriores a la migración se marcan como enviados, así que solo se mandan los nuevos.

## Puesta en producción

1. Aplicar `20261216120000_avisos_correo.sql`. Activa `pg_cron` y `pg_net`, crea la clave en Vault y programa la tarea.
2. Publicar la función `avisos-correo` con `verify_jwt = false`.
3. Cargar los secretos de la función (Dashboard → Edge Functions → Secrets):
   `SMTP_HOST=smtp.gmail.com`, `SMTP_PORT=465`, `SMTP_USER=pruebaedisondesarrollo@gmail.com`,
   `APP_URL=https://app-gastos-cyan-six.vercel.app` y **`SMTP_PASSWORD`**, que es la contraseña de aplicación de Gmail y la carga el
   usuario. Supabase bloquea el puerto 587 en las funciones, así que va el **465**.
4. Guardar la URL de la función en Vault:
   `select vault.create_secret('https://uyiyhmxezgekntyquksi.supabase.co/functions/v1/avisos-correo', 'avisos_correo_url');`
   Mientras no exista esta URL, la tarea no hace nada.

Para pausar los correos: `select cron.unschedule('avisos-correo');`. El rollback completo está en
`supabase/rollback/20261216120000_avisos_correo.down.sql`.

## Verificar el envío sin tocar datos

Con la clave de Vault, la función acepta `{"prueba": "correo@dominio"}`. Envía un único correo de verificación,
sin generar ni registrar avisos. Desde SQL, sin exponer la clave:

```sql
select net.http_post(url := (select decrypted_secret from vault.decrypted_secrets where name = 'avisos_correo_url'),
  body := '{"prueba":"edisonmedina415@gmail.com"}'::jsonb,
  headers := jsonb_build_object('Content-Type','application/json','x-avisos-clave',
    (select decrypted_secret from vault.decrypted_secrets where name = 'avisos_correo_clave')));
-- luego: select status_code, content from net._http_response order by id desc limit 1;
```

## Pruebas

- `python3 supabase/tests/run_uso_real.py --avisos`: **47 OK** (incluye el aviso por movimiento: cobro, reintento, transferencia, pago, anulación con motivo y operación deshecha). Cubre cada tipo de aviso, los destinatarios por
  organización, los internos, las bajas, el ingreso personal, los reintentos, los permisos, Vault y la tarea.
- `python3 supabase/tests/run_avisos_correo.py`: la migración y el rollback dejan el esquema exacto.
- `node --test supabase/tests/avisos_correo.test.mjs`: armado del correo (agrupación, asunto, escapado y orden).
- `bash qa/movil/levantar_stack.sh` + `node qa/movil/avisos-e2e.mjs`: **9 OK** en Supabase local completo
  (pg_cron → pg_net → función → SMTP → Mailpit): **11 OK**, incluidos la tarea programada que envía sola, un pago real que llega a todos los integrantes y el modo prueba.
