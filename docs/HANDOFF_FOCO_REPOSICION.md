# Entrega

## Objetivo

Investigar la pérdida de formularios al volver de otra pestaña y el rechazo de una
reposición, y preparar correcciones locales revisables. Trabajo individual en
`Edisonmedina69/corregir-foco-reposicion`, sin commits, push, PR, merge, despliegue ni
migraciones remotas. No se accedió al UI, datos ni catálogo productivo, ni se
ejecutaron pagos/acreditaciones/avisos reales. Todas las fixtures son locales.

## Hallazgos y decisiones

- Base verificada: HEAD y `git ls-remote origin refs/heads/main` coinciden en
  `83d1d626583fdeb0bdd30d48126f615826fce468` (merge PR82). Las migraciones
  `20261221120000`/`20261221120100` están presentes; no se modificaron ni reaplicaron
  remotamente. Se consultó el HANDOFF del release anterior sin repetir su exploración.
- Se inspeccionó la captura real en
  `/tmp/orca-paste-1796299344874-8c86a2b2-3db2-4829-addc-aadfae2321d2.jpg`:
  Servidor contabo, Caja Fernando → Caja Edison, Gs. 111.062, transferencia,
  comprobante adjunto y toast de permiso. No hay video adjunto y no se afirma haberlo visto.
- **Causa confirmada de pérdida del borrador:** el listener `visibilitychange` de
  `useEspacios` llama `cargar`, que antes ponía `activo=null,cargando=true` y borraba
  el contexto. App sustituía toda la organización por el cargador: se destruían
  `pantalla`, `modal`, campos y `File`. El listener `SIGNED_IN` de la misma identidad
  recorría el mismo camino. La fixture con fuentes del merge anterior reproduce ambos.
- El refresco financiero propio de OrganizacionApp ya evita iniciar lecturas con un
  modal abierto; no evita el desmontaje provocado por el hook superior. Además,
  supabaseClient invalidaba la generación de catálogos ante cualquier evento Auth,
  incluido TOKEN_REFRESHED, y al volver a fijar el mismo espacio: podía restablecer
  la selección de un catálogo aun conservando el formulario.
- **Corrección:** revalidación en segundo plano sin desmontar para la misma identidad;
  solo se invalida el contexto ante cambios reales. Se mantienen membresía/contexto
  como autoridad del servidor, secuencias contra respuestas tardías, descarte
  inmediato en logout/cambio de usuario, claves React por usuario+espacio y descarte
  en cambio de organización, baja o rechazo de autorización. Los errores de red
  conservan el borrador; las operaciones siguen pasando la autorización del servidor.
  Los borradores/archivos viven solo en memoria: no se introdujo persistencia tras
  logout ni recuperación después de recargar por completo el navegador.
- **Reposición:** la RPC existente exige `tiene_permiso(espacio,'cuentas','pagar')`,
  no el nombre del rol ni ser titular de la caja debitada. Por plantilla, miembro y
  contador carecen de ese permiso; admin lo tiene, pero también admite revocación
  efectiva. La UI anterior habilitaba Pagar / Reponer para todos salvo Solo ver.
  Esa incoherencia está reproducida; el rechazo de un miembro sin permiso es legítimo.
  La captura sola no identifica el usuario ni sus permisos efectivos y el toast
  agrupa errores 42501 de RPC/adjunto: no prueba que el actor real deba estar autorizado.
- La UI ahora consulta la misma RPC `tiene_permiso`, deshabilita la acción con una
  explicación y vuelve a validar antes de subir el adjunto. No se cambiaron reglas,
  roles, grants, RLS ni Storage; el servidor sigue siendo la última autoridad.
  `cuentas/pagar` también habilita el adjunto propio en la política existente de
  `org-adjuntos`; no necesita abrir otro permiso. Se conserva el archivo en un
  rechazo y se reutilizan subida e idempotencia al reintentar.
- **Caja origen:** la RPC resuelve `caja_principal_org`; no usa la caja por defecto
  del usuario. La UI muestra esa principal. SQL comprueba salida única de la
  principal, aunque el actor autorizado sea titular de otra caja; la recepción
  continúa siendo una acción separada del titular de la caja debitada.

## Archivos relevantes

- `src/features/espacios/hooks/useEspacios.js`, `src/services/supabaseClient.js` y
  `src/app/App.jsx`: revalidación, generación de contexto y límites de identidad.
- `src/services/organizacion.service.js`, `src/features/organizacion/components/OrganizacionApp.jsx`,
  `DeudasOrganizacion.jsx` y `src/features/organizacion/lib/adaptadores.js`: permiso
  efectivo, explicación, control previo de subida y reintento.
- `qa/foco{.html,.jsx,-sdk.js,-check.mjs,-visual.mjs}`, `qa/vite.config.js` y
  `qa/README.md`: reproducción de fuentes anteriores y actuales con servicios reales
  sobre SDK sintético, sin red. El modo es optativo y no entra al build productivo.
- `supabase/tests/reposicion_permisos_test.sql`, incluido por `run_historicos.py`:
  autorización efectiva, origen, comprobante propio, rechazo ajeno e aislamiento.
- `docs/qa/foco-reposicion/{antes,validacion,visual}.json` y seis capturas PNG.
- Copia de entrega: `/tmp/HANDOFF_FOCO_REPOSICION.md`; diff binario completo de
  archivos modificados y nuevos: `/tmp/foco-reposicion.diff` (sin stage ni commit).

Documentos consultados: AGENTS proporcionado (sin AGENTS específico de repositorio),
README, docs/ARQUITECTURA, ETAPA3_TESORERIA, COMPROBANTES_TESORERIA, QA README,
supabase/migrations/README, CI, `/tmp/HANDOFF_RELEASE_HISTORICOS_ITEM74.md` y plantilla
`/home/edisonubutun/agent-context/templates/HANDOFF.md`. No se buscó nuevamente ficha
de proyecto: la revisión previa documenta su ausencia. Skills: orchestration y
orca-cli con guías de esta versión, vercel-react-best-practices y
supabase-postgres-best-practices. No se lanzaron workers adicionales.

## Validación realizada

- `npm ci --no-audit --no-fund`, sin modificar lock/dependencias del proyecto.
- `npm run lint`, `npm test`: **125/125**, `npm run build` y `git diff --check` pasan.
  Build conserva avisos de Browserslist antiguo y bundles >500 kB; no bloquean.
- Orca aislado: **4 reproducciones anteriores**, **17 comprobaciones actuales**;
  retorno visible/focus, SIGNED_IN, TOKEN_REFRESHED, mismo nodo/valor/archivo,
  error de red, cambio remoto de organización, logout con lectura pendiente,
  login/cambio directo de usuario, baja y revocación, permisos por fila efectiva,
  revocación antes de subir, rechazo RPC y reintento sin duplicar subida/clave.
- Chromium fallback: seis capturas a **390/1440 px**, campos y catálogo no
  predeterminado conservados con PDF, caja origen y permiso explicado; sin errores
  JS, solicitudes externas ni desborde del documento. Capturas inspeccionadas.
- Limitación del navegador: Orca fija visibilityState=visible y su screenshot falla
  con «page did not draw a frame». Chromium headless también mantiene visibles
  ambas páginas al alternarlas; se ejercita hidden/visible mediante eventos DOM
  sobre componentes reales. Los eventos Auth se inyectan desde el SDK sintético,
  no desde una sesión productiva. No se presenta como E2E de proveedor Auth real.
- `python3 supabase/tests/run_historicos.py`: **252 verificaciones SQL**
  (108+24+25+36+41+18), Postgres efímero sin red; incluye 12 nuevas verificaciones
  de reposición y regresión de comprobantes. Rechazo exacto 42501 para miembro,
  admin revocado y otra organización; permiso explícito sin ascender rol,
  archivo ajeno rechazado, comprobante propio/número conservados, caja principal,
  idempotencia y ausencia de cambios ante rechazo. Rollback y reaplicación pasan;
  rollback con períodos auditados sigue bloqueado.

## Pendientes

**Actualización del release autorizado (03/12/2026):** el dueño autorizó
commit/push/PR/merge/deploy con «Podes aplicar». La revisión y validación adicional
se documentan en [RELEASE_FOCO_REPOSICION_ITEM76.md](RELEASE_FOCO_REPOSICION_ITEM76.md).
Los párrafos siguientes describen los pendientes de la preparación original;
el reporte HANDOFF final del release registra PR, CI y despliegue efectivos.

Solo preparación local: revisión humana y autorización nueva antes de publicar.
No se concedió ningún rol ni permiso productivo. Si quien reportó esperaba poder
reponer, un administrador debe revisar el permiso efectivo **cuentas/pagar** de ese
actor y el espacio activo; no habilitarlo por ser destinatario de la reposición.
Si el actor sí posee ese permiso y el problema persiste, capturar el error de la
solicitud concreta (RPC frente a Storage) en staging, sin exponer JWT ni archivo.

Para publicar después de revisión/autorización: revisar el diff completo y las
capturas, probar manualmente pestaña real/renovación de sesión en staging con PDF o
imagen y dos identidades, abrir PR con lint/tests/build y runner SQL, y desplegar
el frontend mediante el flujo habitual. No hay migraciones nuevas que aplicar.
La validación manual pendiente es un límite de evidencia, no una razón para abrir
permisos. Probar también gasto de hogar si se usa esa modalidad: comparte el hook,
pero la reproducción visual preparada se centra en organización.
