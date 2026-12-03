# Carga histórica y formularios legibles · item74

Backend aplicado y verificado en producción el **03/12/2026**, antes de publicar el frontend. La migración es `supabase/migrations/20261221120000_fechas_reales_historicos.sql`; `schema.sql` conserva el historial y agrega su contenido exacto al final. El HANDOFF original conserva la evidencia de preparación local; este documento registra el release posterior autorizado.

## Aplicación productiva del 03/12/2026

- Proyecto ControlGastos `uyiyhmxezgekntyquksi`, PostgreSQL 17.6. Se aplicó únicamente esta mejora mediante `supabase db query --remote=uyiyhmxezgekntyquksi --yes --file`, con la autorización explícita del propietario para commit, push, PR, migración, despliegue y merge. No se usó `db push` ni se reprodujo el historial.
- Versión registrada: **`20261221120000`**, nombre `fechas_reales_historicos`. SHA-256 de la fuente y de `schema_migrations.statements[1]`: **`f38f907414ca97223cf386f4dba15817204558ffd2bd0ad70c73a5d8b34acca5`**.
- El payload conservó la transacción y los timeouts de la fuente, agregó guardas de los ocho hashes previos y registró solo esta versión en la misma transacción. SHA-256 del payload: `752266dca4fc35748cd0cb90259dbd021d2dd79922c63164ec453b99c2a74a31`.
- Las ocho firmas previas (incluida la variante antigua de débito) coincidieron byte por byte con el catálogo local. Después, las diez definiciones resultantes coincidieron byte por byte con una aplicación aislada en Postgres 17. Se comprobaron RLS, privilegios por rol, firmas, índice de cursor, trigger de inmutabilidad y hash del SQL registrado.
- Operaciones y apuntes permanecieron en **34/34**, con hashes completos idénticos antes y después: `278d6ce9aa8e0cb68c3970c7b16531c2` y `df316fc1355aaf233561b508829967af`. La nueva tabla de períodos quedó vacía. No se crearon movimientos, fixtures, cuentas ni avisos productivos.
- Respaldos de esquema y datos de `public` en `/tmp/item74-release`, directorio 0700 y archivos 0600, fuera del repositorio. Sus hashes se registran en la evidencia. El dump de datos advierte referencias circulares entre cuentas por cobrar: su restauración requiere desactivar temporalmente triggers o restaurar esquema/datos/constraints en orden; no se ensayó una restauración productiva.
- Evidencia sin datos personales ni credenciales: [release-sql.json](qa/historicos/release-sql.json). Las validaciones funcionales y visuales aisladas están en el [HANDOFF](HANDOFF_HISTORICOS_ITEM74.md); el CI del PR vuelve a validar el head publicado.

La CLI de Vercel informó literalmente `> Logged out.`. El despliegue automático se verifica mediante los deployment statuses de GitHub y comprobaciones HTTP del artefacto del merge; no se solicitan tokens.

## Corrección previa al merge: fecha local por defecto

La revisión final encontró que movimiento directo conservaba `current_date` como predeterminado y como sustituto de `null`: al cambiar el día UTC, una llamada sin fecha podía rechazarse o asentarse en el día siguiente de Paraguay. Se agregó y aplicó únicamente la migración correctiva **`20261221120100_movimiento_fecha_local.sql`**, sin reescribir la primera migración registrada. La fecha omitida o nula ahora se resuelve en Paraguay tanto para el asiento como para el hash; una fecha explícita futura sigue rechazada.

Fuente/SQL registrado SHA-256: `68666b73a891cc924ac9e2709da540e5fdf53933e4c0b8c1ee504ad9fdbbae45`; payload con guarda del hash previo y registro atómico: `330b49050b20018f395d2aa5c1e52504f4bbf800f2aeab1ca6b17b63cd6c5b65`. Prueba adicional con sesión en `Pacific/Kiritimati`: fecha omitida, fecha nula, reintento idempotente y rechazo del día futuro de Paraguay. El runner completo pasó **240 verificaciones SQL**, reaplicación y rollback del release; la versión anterior permanece registrada con su SQL original. Evidencia final: [release-fecha-local.json](qa/historicos/release-fecha-local.json).

Para revertir solamente esta corrección, existe `20261221120100_movimiento_fecha_local.down.sql`; para revertir el release completo, el rollback principal ya restaura el cuerpo anterior y mantiene su bloqueo cuando hay períodos auditados.

## Antes del release autorizado

1. Contrastar el catálogo y las versiones reales de la base de destino en solo lectura. Los timestamps del repositorio no coinciden siempre con las versiones registradas: seguir `supabase/migrations/README.md`, sin ejecutar el historial completo ni `supabase db push`.
2. Verificar las definiciones vigentes de las siete RPC modificadas contra la base local anterior a esta migración, especialmente las firmas de cobro agrupado y débito de seis argumentos. El rollback conserva los cuerpos anteriores del repositorio; no se ha contrastado el catálogo productivo durante esta tarea.
3. Repetir en staging `python3 supabase/tests/run_historicos.py`, `npm run lint`, `npm test`, `npm run build` y los escenarios de este HANDOFF. El runner SQL crea su propio Postgres efímero sin red: no usa configuración de Supabase ni datos reales.
4. Respaldar el esquema y los datos antes de aplicar. Elegir una ventana de baja actividad: se crea un índice de cursor y se reemplazan firmas dentro de una transacción, con `lock_timeout=5s` y `statement_timeout=60s`; un timeout aborta todo y exige revisión antes de otro intento.

## Aplicación autorizada

1. Aplicar **solo** la nueva migración por el mecanismo aprobado y registrar su versión real. Si ese mecanismo ya envuelve el SQL en una transacción, omitir únicamente `begin;`/`commit;` exteriores como en las migraciones precedentes; mantener los timeouts locales y el `notify pgrst`.
2. Verificar firmas, privilegios y caché PostgREST: cobro individual de ocho argumentos, agrupado de nueve, fijo de nueve, cuota de nueve, previsión de once y débito de siete; se conserva la variante antigua de débito de cuatro. La RPC de movimiento directo mantiene su firma de once argumentos. `anon` no ejecuta estas RPC, y las comprobaciones de contexto/permisos siguen dentro de ellas.
3. Publicar después el frontend autorizado. Las firmas con fecha opcional aceptan las llamadas anteriores; una UI nueva contra una base sin esta migración fallará al resolver las RPC con `p_fecha_efectiva`.
4. Comprobar con una organización sintética: cuota con vencimiento septiembre y cobro octubre cargado en diciembre, gasto de octubre, gasto con previsión de septiembre, fijos de períodos distintos pagados el mismo día, y pago de cuota. Revisar saldo, filtros de mes y Excel con más de 500 registros, reintento con igual clave, rechazo de fecha futura y permisos de Solo ver.

## Reversión

El archivo `supabase/rollback/20261221120000_fechas_reales_historicos.down.sql` restaura funciones e índice anteriores, con prueba de esquema idéntico en una base aislada. Se niega a ejecutarse si `org_deuda_periodos_pagados` tiene filas: no debe perderse esa auditoría. Tras empezar a registrar períodos, usar una corrección hacia adelante o preparar una reversión específica que conserve la tabla y su política; no quitar el bloqueo para forzar el rollback. Revertir primero el frontend si fuera necesario. Los movimientos históricos ya asentados conservan `fecha_efectiva`, `created_at` y actor: no se reescriben fechas ni se reconstruyen asientos anteriores.

## Uso y límites

La fecha real es el día del dinero, hasta hoy inclusive; vencimiento y período se mantienen aparte. Agrupar meses crea un solo ingreso con una sola fecha: si los cobros ocurrieron en días diferentes, registrarlos por separado. En un fijo se paga el vencimiento pendiente mostrado y se avanza al siguiente, aunque se carguen varios períodos hoy; para llamadas antiguas sin fecha permanece el bloqueo mensual anterior.

Los comprobantes, medios, caja, cotizaciones y permisos mantienen sus validaciones. Una cotización actual sugerida no acredita una tasa histórica: confirmar la tasa que se usó realmente, con fuente manual cuando corresponda. Los eventos siguen su circuito de revisión/reposición y no pasan a ser gastos de caja directos. Las acreditaciones programadas, transferencias y reposiciones no reciben un campo histórico en esta entrega.

El historial se carga completo en páginas con cursor `(created_at,id)` y se ordena por fecha efectiva en la vista. Los filtros y Excel operan sobre ese conjunto completo; una página con error cancela la carga en vez de entregar filas parciales. No se estableció un límite total arbitrario: el costo de memoria y tiempo crece con el historial y puede requerir informes en servidor para organizaciones de gran volumen. Un movimiento nuevo durante una lectura aparecerá en el siguiente refresco; no se certifica un cierre contable mientras haya escrituras concurrentes.

La carga histórica puede generar los avisos/correos habituales por cada movimiento, tal como documenta `docs/AVISOS_CORREO.md`. Esta tarea no abrió una sesión productiva, no modificó configuración de correo y no envió mensajes reales.
