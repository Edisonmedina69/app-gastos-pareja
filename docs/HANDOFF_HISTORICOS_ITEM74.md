# Entrega

## Objetivo

Implementar localmente la carga histórica y formularios legibles del diagnóstico item73, con autorización para fecha real editable y labels grandes. Trabajo realizado en `/home/edisonubutun/orca/workspaces/app-gastos-pareja/verificar-historicos`, sobre HEAD `4be8714c47eb6f809bd2987339e59a79f51072ad`, sin commits, push, PR, merge, despliegues ni acceso a datos productivos. Sin otros workers.

## Hallazgos y decisiones

- Se agregó “Fecha real de cobro/pago”, con hoy local como predeterminado, editable hasta hoy, en cobros individuales/agrupados, gasto directo/con previsión, pago de fijo, registro de débito y abono de cuota. El flujo de evento conserva su circuito de revisión; no muestra una fecha de caja que ese circuito no puede respetar.
- La fecha viaja por UI → servicio → RPC → `fecha_efectiva`. Se conservan `created_at` y actor actuales, comprobantes, cajas, permisos y el libro inmutable. El servidor rechaza fechas infinitas o futuras. El vencimiento de cuentas/cuotas se conserva separado y los siguientes períodos siguen partiendo del vencimiento, no del día de carga.
- En los fijos, el bloqueo anterior dependía del mes de carga. Las llamadas nuevas con fecha pagan el vencimiento pendiente mostrado; se agrega `org_deuda_periodos_pagados`, con RLS de lectura e inmutabilidad, para conservar ese vencimiento asociado al asiento sin modificar el libro. Dos períodos distintos pueden pagarse el mismo día. Los clientes anteriores sin fecha conservan su bloqueo mensual.
- La fecha explícita forma parte del hash de idempotencia; una clave repetida con otra fecha es rechazada. Las firmas nuevas admiten fecha opcional y conservan los hashes anteriores cuando no llega fecha. La clave de la UI ahora dura toda la apertura del formulario, también tras un error de red; el comprobante ya subido se reutiliza al reintentar el mismo archivo y evento.
- Los KPIs “Ingresos del mes” y “Cobrado este mes” filtran por mes/año de fecha real y excluyen anulados. El consumo y alerta de previsión usa el mes real elegido; un gasto pasado no incrementa artificialmente la previsión de diciembre.
- Se quitó el corte total de 500 movimientos: ahora se recorren páginas de hasta 500 con cursor estable `(created_at,id)` y un índice correspondiente. Un error en cualquier página aborta la lectura completa. La vista conserva su orden por fecha efectiva; filtros y Excel reciben el conjunto completo, con reversiones/reemplazos necesarios para su auditoría.
- Las etiquetas compartidas y de los formularios de registro son de 16 px, con mayor peso/contraste. Ayuda de fecha a 14 px, asociada por `aria-describedby`; inputs y selects con etiqueta visible y nombre accesible. Concepto/monto pasan a una columna en móvil y se conserva el diseño existente. Se corrigieron las asociaciones ARIA de caja/medio en el pago de fijo.
- La migración es aditiva para datos y no reclasifica asientos existentes. Incluye timeouts, privilegios explícitos y recarga PostgREST. El rollback restaura el esquema anterior si todavía no hay períodos auditados; si existen, aborta para no perder trazabilidad. El procedimiento de release está preparado y no se ejecutó.

Documentos consultados: `/tmp/HANDOFF-historicos-canin-devs.md` (incluye el diagnóstico item73 y la exploración previa, que no se repitió), AGENTS proporcionado por el encargo (no hay AGENTS de repositorio en el checkout; los AGENTS bajo skills son internos a esas skills), README.md, `supabase/migrations/README.md`, `qa/README.md`, `.github/workflows/ci.yml`, plantilla `/home/edisonubutun/agent-context/templates/HANDOFF.md`; skills orchestration y orca-cli con sus guías de la versión instalada, impeccable (context, clarify y craft-floor), React best practices y Supabase Postgres best practices (paginación e índices). No se volvió a buscar una ficha del proyecto: el coordinador ya comprobó que no existe.

## Archivos relevantes

- UI: `src/shared/ui/FechaReal.jsx`, `Field.jsx`, `Controles.module.css`, `Registros.module.css`; `src/prototypes/FormulariosPrototipo.jsx` y su CSS; `src/features/deudas/components/modales/ModalPagarFijo.jsx`, `ModalDebitoFijo.jsx`, `ModalAbono.jsx`.
- Integración y reportes: `src/features/organizacion/components/OrganizacionApp.jsx`, `InicioOrganizacion.jsx`, `IngresosOrganizacion.jsx`; `src/services/organizacion.service.js`; `src/features/organizacion/lib/historicos.js`, `historicos.test.js`, `adaptadores.js`.
- SQL: `supabase/migrations/20261221120000_fechas_reales_historicos.sql`, su espejo al final de `supabase/schema.sql` y `supabase/rollback/20261221120000_fechas_reales_historicos.down.sql`.
- Pruebas: `supabase/tests/run_historicos.py`, `historicos_test.sql`, `.github/workflows/ci.yml` (incorpora el runner a CI); `qa/historicos.html`, `historicos.jsx`, `historicos-check.mjs` (fixture de componentes reales bajo servidor QA, servicios sustituidos y sin acceso a Supabase).
- Release: [RELEASE_HISTORICOS_ITEM74.md](RELEASE_HISTORICOS_ITEM74.md), `supabase/migrations/README.md`.
- Evidencia: [validacion.json](qa/historicos/validacion.json), [resultados.txt](qa/historicos/resultados.txt), [estado-diff.txt](qa/historicos/estado-diff.txt). El diff completo y todos los archivos nuevos permanecen locales, sin staging ni commits; `git diff --check` pasa.

## Validación realizada

- `npm run lint`: pasa.
- `npm test`: **125/125**. Nuevos casos verifican mes/año local, historial de 1201 filas con empates e inserciones concurrentes sin perder originales, error de página que no entrega un subconjunto exportable y consumo de previsiones por mes con anulaciones.
- `npm run build`: pasa. Advertencias: base Browserslist antigua y chunk mayor de 500 kB; no son fallos del build.
- `python3 supabase/tests/run_historicos.py`: **236 verificaciones SQL** en Docker Postgres 16 efímero con `--network none`, sin `hoy_py()` y con sustitutos locales de auth/storage/cron/net/vault. Incluye 92 de organización e históricos (32 históricas nuevas), fijos 24, previsiones 25, tarjetas 36, préstamos 41 y moneda/comprobantes 18. Se verifica cuota de septiembre cobrada el 20/10 y cargada en diciembre, fechas de gastos anteriores, saldos y reportes por mes, agrupación y vencimiento siguiente, fijos de dos períodos pagados el mismo día, débito, cuota, reintentos, cambio de fecha con misma clave, fechas futuras/infinitas, comprobante inválido, inmutabilidad, Solo ver y aislamiento entre organizaciones.
- El runner adapta únicamente la expectativa de archivo al final de la fixture antigua de préstamos: esa prueba precede al bloqueo posterior por cuotas pendientes; con el esquema completo se espera el rechazo actual. La fixture original permanece intacta. Las pruebas sin transacción propia se envuelven en una transacción local y se revierten.
- Migración y rollback: el esquema restaurado coincide con el anterior; la migración reaplica. Después de confirmar datos sintéticos, se comprueba que el rollback aborta sin borrar períodos registrados. La base efímera se elimina al terminar.
- `qa/historicos-check.mjs`: **10 escenarios**, cinco formularios a **390 y 1440 px**, fecha actual fijada al 03/12/2026 y envío de fecha real 20/10/2026. Verifica 16 px mínimos para etiquetas, conexiones label/control o ARIA, ayuda de fecha asociada, ausencia de desborde horizontal, errores JS y solicitudes externas. Cobro agrupado envía 2 meses y gasto envía previsión seleccionada.
- **14 capturas**: cinco formularios por ancho, más cuatro mostrando el área de comprobante tras desplazar el contenido. Se revisaron visualmente capturas de cobro, gasto, fijo, cuota y débito. Orca abrió e inspeccionó las páginas, pero `screenshot` falló en dos páginas por “page did not draw a frame”; se utilizó el fallback Playwright explícitamente autorizado en `qa/README.md`, con Chromium headless ya instalado. No se instaló Playwright en las dependencias de la app.
- Detector impeccable sobre los archivos de UI: `[]` (sin hallazgos mecánicos). Revisión visual conserva tipografía, paleta, formularios y controles existentes.

Capturas principales:

| Flujo | Móvil | Escritorio |
| --- | --- | --- |
| Cobro histórico agrupado | [390 px](qa/historicos/cobro-390.png) | [1440 px](qa/historicos/cobro-1440.png) |
| Gasto con previsión | [390 px](qa/historicos/gasto-390.png) | [1440 px](qa/historicos/gasto-1440.png) |
| Pago de fijo | [390 px](qa/historicos/fijo-390.png) | [1440 px](qa/historicos/fijo-1440.png) |
| Pago de cuota | [390 px](qa/historicos/cuota-390.png) | [1440 px](qa/historicos/cuota-1440.png) |
| Registro de débito | [390 px](qa/historicos/debito-390.png) | [1440 px](qa/historicos/debito-1440.png) |

Reproducción visual: iniciar `npm run dev -- --config qa/vite.config.js --host 127.0.0.1 --port 5177`, luego `PLAYWRIGHT_MODULE=file:///tmp/gastos-playwright/node_modules/playwright/index.mjs CHROMIUM_EXECUTABLE=/home/edisonubutun/.cache/ms-playwright/chromium_headless_shell-1255/chrome-headless-shell-linux64/chrome-headless-shell node qa/historicos-check.mjs`. Los paths del navegador corresponden a esta máquina.

## Pendientes

La implementación local está completa y revisable. Quedan revisión del coordinador/propietario, contraste de catálogo SQL de destino y autorización independiente del release siguiendo el documento; no se aplicó ni desplegó nada. La evidencia valida capas por separado (UI con servicios aislados y RPC en Postgres aislado), no una sesión autenticada sobre staging/producción con PostgREST/Storage reales. No se ejecutó el workflow remoto ni una auditoría WCAG integral.

No se reconstruyen automáticamente fechas de movimientos ya cargados con fecha incorrecta, no se agregan cobros parciales ni períodos de servicio nuevos y no se modifica el circuito de eventos/reposiciones. Agrupar períodos admite una sola fecha real; fechas diferentes requieren cobros separados. Los fijos pagan el vencimiento pendiente mostrado. La consulta completa elimina el truncamiento, pero su memoria/tiempo crece con el historial; para volumen muy alto conviene un reporte de servidor futuro. Las cotizaciones históricas deben confirmarse con respaldo, no inferirse de la sugerencia actual. La carga histórica genera los avisos/correos existentes por cada movimiento; esta tarea no envió ninguno.
