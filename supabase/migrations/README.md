# Migraciones

Las migraciones hasta `20260804000024` son el **historial** de cambios que se aplicaron a mano en el SQL Editor de Supabase. Antes vivían sueltos en `supabase/*.sql` y en `docs/SQL_FASE_*.md`.

La P0 `20261126120000_p0_aislamiento_espacios.sql` fue la primera migración nueva y ya está aplicada en producción. La etapa 1 `20261127120000_etapa1_membresias_compatibles.sql` agrega membresías compatibles; su aplicación requiere aprobación separada. Ambas tienen rollback en `../rollback/` y pruebas en `../tests/`.

- **Nombre:** `AAAAMMDDHHMMSS_descripcion.sql`. El timestamp (UTC) es la fecha del commit que agregó el script; así quedan en el orden en que se aplicaron. Cuando varios scripts entraron en el mismo commit, se separan por un segundo, en orden de dependencia.
- **Nada se ejecutó** al moverlos. El contenido es el original, con una cabecera que indica el archivo de origen y el commit.
- **Esquema vigente:** está en [`../schema.sql`](../schema.sql). El baseline se contrastó con el catálogo vivo en solo lectura el 27/11/2026; el archivo documenta el resultado de etapa 1, todavía no aplicada en producción. Las migraciones no se pueden reproducir desde cero: la primera menciona tablas anteriores al proyecto (`usuarios_espacios`, `metas_ahorro`).

## ⚠️ Producción

El 27/11/2026 se confirmó que **existe** `supabase_migrations.schema_migrations` y que P0 está aplicada. La advertencia anterior de ausencia de historial quedó desactualizada. Todavía hay SQL histórico destructivo (fase 7 con `DROP TABLE ... CASCADE`): no ejecutar `supabase db push` ni marcar todas las versiones como aplicadas sin contrastar individualmente el historial real.

La consulta de baseline solo comprobó la existencia de la tabla, no sus versiones. Antes de cualquier aplicación, leer las versiones registradas y verificar qué está efectivamente aplicado; registrar únicamente la migración autorizada cuando sea necesario. No reproducir las migraciones históricas desde cero.

Ver [auditoría, pruebas y plan de aplicación de etapa 1](../../docs/ETAPA1_MEMBRESIAS.md). Para pruebas locales, `bash supabase/tests/run_etapa1.sh` crea un stack aislado con réplica de esquema auditada y datos ficticios; no utiliza `db push` ni accede a producción.

## Item 54: tesorería y comprobantes

#36 está fusionado. Desde una base que termina en M6, no aplicar tesorería sin el complemento: usar la [entrega atómica](../../docs/APLICACION_ITEM54_TESORERIA.md), que evita exponer firmas antiguas sin comprobante. Conserva las migraciones fuente intactas y documenta sus hashes y correspondencia con la versión real registrada.

## Issues #41–#45: organización unificada

`20261130120000_organizacion_unificada.sql` agrega perfiles con apodo/foto, foto de organización, cajas con Caja Principal única y responsable, detalle de operaciones de caja (gasto rápido, cobros, ajustes con motivo), `cuentas_por_cobrar`, `org_deudas` con débito automático y reposición en 3 pasos, y eventos (`org_eventos`, `org_evento_participantes`, `org_evento_gastos`). Las deudas de organización usan `org_deudas` porque `deudas_maestras` es exclusiva de hogar. El libro sigue inmutable: ajustar = revertir + reemplazar. Rollback en `../rollback/`; `python3 supabase/tests/run_organizacion_unificada.py` lo prueba en Postgres local efímero sin red.

**Aplicadas en producción el 28/11/2026** (con autorización, por el conector de Supabase y sin las líneas `begin;`/`commit;`, porque el conector ya envuelve cada migración en una transacción): `20261129140000_catalogos_sistema` quedó registrada como versión `20261128204753` (`catalogos_sistema`) y `20261130120000_organizacion_unificada` como `20261128205504` (`organizacion_unificada`). Las 34 funciones coinciden byte a byte con este repositorio. La única excepción son 4 funciones (`ajustar_movimiento_caja_org`, `cobrar_cuenta_por_cobrar_org`, `confirmar_recepcion_deuda_org`, `registrar_gasto_evento_org`) que se aplicaron sin sus comentarios internos; ignorando los comentarios, son idénticas.

## Planes de cuentas por cobrar

`20261210120000_planes_cuentas_cobrar.sql` agrega proyectos en hasta 120 cuotas mensuales y planes de mensualidad cancelables. La cancelación conserva todas las facturas ya generadas y evita que el próximo cobro cree otra. Convierte las cadenas mensuales existentes a planes para hacerlas cancelables. Se aplicó y registró en producción el 1/12/2026 con autorización. Su rollback está en `../rollback/20261210120000_planes_cuentas_cobrar.down.sql`; conserva las cuentas y cobros como facturas individuales. `python3 supabase/tests/run_planes_cobrar.py` prueba la migración, las 67 verificaciones SQL y la restauración del esquema anterior.


## Adjuntos generales de organización

`20261211120000_adjuntos_generales_organizacion.sql` habilita adjuntos privados en cobros, reposiciones, gastos de caja y gastos de eventos. Los archivos se guardan en `org-adjuntos` y se pueden ver cuando están vinculados a un registro que el usuario puede consultar. Se aplicó en producción el 1/12/2026 al proyecto ControlGastos (`uyiyhmxezgekntyquksi`) mediante el conector de Supabase, dentro de una transacción. Supabase la registró como versión `20261201143709` (`adjuntos_generales_organizacion`); esa es la correspondencia real del historial, no volver a aplicarla ni usar `db push`. El SQL enviado al aplicarla tenía SHA-256 `aec3a6eeabd8cf9051737cb5c6af7e63c0c887614c255ee5f980806f24e76a03`. La fuente actual declara explícitamente el permiso de `service_role`, que ya existía en producción por los privilegios predeterminados; no se debe reaplicar. SHA-256 de la fuente actual: `ca37dcaf71da13960bc28a60e0c909ad608f756402eca03a61e02c8dcc446cd8`. Rollback disponible en `../rollback/20261211120000_adjuntos_generales_organizacion.down.sql`; antes de usarlo hay que respaldar los documentos y decidir sobre el bucket vacío que queda privado y bloqueado, ya que Supabase no permite borrar `storage.buckets` con SQL. Su eliminación física, si se desea, requiere Storage API/Dashboard.
