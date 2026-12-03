# Foco, borrador y reposición · item76

Revisión y publicación autorizadas por el dueño mediante «Podes aplicar»,
incluidos commit, push, PR, merge y despliegue del frontend. Se conserva la
preparación del [HANDOFF original](HANDOFF_FOCO_REPOSICION.md). No se modifican
migraciones, SQL productivo, RLS, grants, roles ni permisos de usuarios. Tampoco
se ejecutan pagos, movimientos ni avisos productivos.

## Resultado de la revisión

La revalidación de la misma identidad conserva el árbol React y sus campos y
archivos en memoria. La secuencia de lecturas impide que una respuesta anterior
reponga un contexto descartado. Logout y cambio de identidad invalidan el
contexto antes de la lectura diferida; usuario y espacio forman las claves de
los árboles de organización y hogar. Una membresía ausente o un rechazo de
autorización descarta el borrador; un fallo transitorio de red lo conserva.
No se promete conservar archivos después de recargar por completo el navegador.

Reposición usa `tiene_permiso(espacio,'cuentas','pagar')`, la misma comprobación
de la RPC. El control se repite antes de subir el archivo; el servidor conserva
la autoridad final. El reintento conserva clave y subida; la caja de salida es
la principal. La captura original no identifica el permiso efectivo del actor
productivo: no justifica conceder permisos ni cambiar políticas.

El contraste final detectó un filtro adicional por plantilla: «Solo ver» ocultaba
la reposición incluso con `cuentas/pagar` explícitamente concedido. SQL ya permite
esa delegación. El PR complementario permite iniciar/enviar la reposición con ese
permiso, sin habilitar Recibido ni las otras acciones filtradas por rol. Agrega
casos positivos y de revocación tanto en UI como en SQL, sin cambiar reglas.

`main` seguía en
`83d1d626583fdeb0bdd30d48126f615826fce468` durante la validación; antes del merge
se vuelve a contrastar. No hay migraciones nuevas que aplicar ni se reaplican
las antiguas.

## Evidencia adicional del release

- Lint, **125 pruebas JS**, build y `git diff --check` correctos.
- **255 comprobaciones SQL** (111+24+25+36+41+18), rollback exacto,
  reaplicación y bloqueo del rollback con períodos auditados, en Postgres efímero
  sin red. Las quince verificaciones de reposición cubren permiso efectivo,
  rechazo exacto 42501, caja principal, archivo propio, idempotencia y aislamiento.
- Se volvieron a ejecutar las **20 regresiones de navegador Orca** sobre los
  componentes y servicios reales con SDK sintético. Se conservan las cuatro
  reproducciones del comportamiento anterior y las seis capturas a 390/1440 px
  de la preparación inicial. [Resultados](qa/foco-reposicion/validacion.json).
- Se agregó un entorno local efímero con **GoTrue v2.198.0 y supabase-js reales**,
  Postgres separado, usuarios ficticios, correo noop y secretos nuevos solo en
  memoria del ejecutor. Usa imágenes y herramientas ya instaladas, loopback y
  una red Docker propia sin masquerade; se elimina al terminar. No usa cuentas
  ni configuración de un proyecto remoto. Instrucciones: [QA](../qa/README.md).
- En Chrome con pantalla se verificaron siete escenarios: conservación del
  formulario/PDF/catálogo al cambiar de página, SIGNED_IN real de la misma
  identidad, renovación HTTP real con token distinto y TOKEN_REFRESHED, logout
  propagado a la otra pestaña, login de otra identidad sin recuperación del
  borrador, cambio directo de identidad y cambio de espacio por BroadcastChannel.
  No se envió ningún formulario financiero. [Evidencia sin tokens](qa/foco-reposicion/auth-real-local.json)
  y [captura inspeccionada](qa/foco-reposicion/auth-real-local.png).

## Límites y decisión

No había credenciales de staging remoto en este checkout. El entorno local
prueba Auth real; consultas financieras y archivos siguen siendo fixtures
sintéticas. Los permisos y reglas financieras reales se prueban por separado
en SQL aislado. Esto no equivale a un E2E financiero autenticado en producción.

Orca, Chromium headless y Chrome con pantalla reportaron ambas páginas como
`visible` al alternarlas, incluso desactivando la emulación de foco y usando
un perfil temporal. No se acredita hidden/visible real: los listeners de retorno
están cubiertos con eventos DOM en las regresiones anteriores. La prueba Auth
no redefine visibilityState ni inyecta SIGNED_IN/TOKEN_REFRESHED; el cambio de
espacio usa BroadcastChannel real. El formulario específico de hogar no tiene
una nueva prueba visual en esta entrega; comparte el hook y la clave por identidad.

La puesta en marcha inicial de GoTrue devolvió exactamente
`Database error finding user`: se corrigió el search_path del Postgres efímero
de QA, sin tocar una base externa ni eludir autenticación. Las altas y logins
posteriores y la renovación terminaron correctamente. No hubo intento de
autenticación productiva.

Se publica con estos límites explícitos porque la causa original está
reproducida, las regresiones y Auth real pasan y no se comprobó un bloqueo
material. La verificación del release debe unir el head final, CI verde, ausencia
de solicitudes pendientes, merge SHA, deployment Production y recursos HTTP reales.
Esos identificadores se registran en el HANDOFF final para evitar autorreferencia
del hash del commit en sus propios archivos.
