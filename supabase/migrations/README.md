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

**Aplicadas en producción el 30/11/2026** (con autorización): `20261201120000_org_tarjetas_credito` a `20261209120000_migracion_hogares` (etapas 1a–1j y herramientas de la etapa 2), con la CLI de Supabase (`supabase db query --remote -f <archivo>`), enviando cada archivo tal cual —con su `begin;`/`commit;`— y registrándolo en `supabase_migrations.schema_migrations` con la misma versión del repositorio. Verificación: las 41 funciones creadas o modificadas coinciden (md5 de `pg_get_functiondef`) con una base armada desde `schema.sql`, sin funciones de más. El esquema `respaldo` ya existía con respaldos del 27/11/2026 (`espacios_20261127`, `perfiles_pre_e2`, …), que se conservan intactos.

**Simulación de la etapa 2 en producción (30/11/2026)**: `migrar_hogar_org` sobre los 17 hogares dentro de una transacción abortada al final (sin cambios): 13 migrarían sin diferencias, 4 se omiten por no tener integrantes activos, 0 errores. Ningún hogar fue migrado todavía.

**Migración real de hogares (30/11/2026, con autorización)**: `migrar_hogar_org` en los 13 hogares con integrantes activos, uno por transacción (primero los de prueba, al final las familias). 13 de 13 migrados con verificación sin diferencias, todas las cajas en Gs. 0, 13 avisos "Confirmá el saldo real de tus cajas" y 16 pagos de deuda vinculados a su cuota; respaldo de cada hogar en el esquema `respaldo` (los respaldos del 27/11 siguen intactos). Quedan como hogar, sin migrar, los 4 sin integrantes: tres vacíos y una copia de demostración ("Hogar Demo 🧪", 5658…); se eliminan en la etapa 3.

**Hogares sin integrantes eliminados (30/11/2026, con autorización)**: los 4 que quedaron sin migrar (dos "Familia Medina QA Test", "Hogar de Prueba (Demo)" y la copia "Hogar Demo 🧪") se borraron en una transacción con guarda de dependencias, después de copiar al esquema `respaldo` sus espacios y los datos de la copia de demostración (15 gastos, 6 ingresos y 8 gastos fijos). Producción queda con 0 hogares y 14 organizaciones.
