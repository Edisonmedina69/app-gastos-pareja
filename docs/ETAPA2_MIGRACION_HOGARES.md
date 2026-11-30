# Etapa 2 — Migración de hogares a organización

Estado: **herramientas listas y ensayadas en local con datos sintéticos** (`supabase/tests/run_migracion_hogares.py`, 33 verificaciones). No se ejecutó nada en producción.

## Qué hace `migrar_hogar_org(espacio)`

Un hogar por llamada, todo en una transacción (si algo falla, no queda nada a medias):

1. **Respaldo** exacto de sus filas en el esquema `respaldo` (espacio, perfiles, membresías, gastos, ingresos, deudas, cuotas, programados, historial y notificaciones).
2. **Organización**: `espacios.tipo = 'organizacion'` en PYG. `admin_hogar` → Admin; `miembro` → Cargar y ver (permisos efectivos con `aplicar_plantilla_miembro`). Si no había admin, el integrante más antiguo pasa a Admin.
3. **Cajas**: Caja Principal (responsable: el admin) y "Caja de {nombre}" por integrante.
4. **Deudas**: `fija` → préstamo fijo, `flexible` → préstamo flexible, `tarjeta_credito` → tarjeta (ciclos; el abierto cierra en el próximo día de cierre, nunca vencido). Medio de pago y datos de cuenta incluidos.
   - "X (Tarjeta: T)" (compra con tarjeta en la app familiar) → compra en el ciclo de la tarjeta, **no** sale de una caja.
   - "Pago Deuda: T" → pago desde la caja, vinculado a la cuota que estaba por vencer (las tarjetas no se cuentan dos veces).
5. **Gastos programados**: `[PRESUPUESTO] X` → previsión (PYG); el resto → gasto fijo. **Sueldos** (PYG) con descuento e **historial salarial**.
6. **Gastos e ingresos**: pagos y cobros en la caja de quien pagó/cobró (monto × tasa en PYG), con su fecha. `[B: X]` queda vinculado a la previsión X; `[FIJO] X` del mes deja el fijo pagado y el sueldo acreditado (no se cobra dos veces).
7. **Saldo de apertura**: cada caja queda en Gs. 0 con un asiento tipo `ajuste` y motivo; el admin recibe el aviso "Confirmá el saldo real de tus cajas". El asiento se anula o ajusta desde Movimientos con el permiso de cuentas.
8. **Verificación** (`verificar_migracion_hogar_org`): conteos y sumas por mes, persona y moneda; libro en PYG = monto × tasa; compras; total y abonado por deuda; nada sin destino; cajas en cero. **Cualquier diferencia aborta el hogar.**

Lo que no tiene equivalente queda **omitido y trazado** (`org_migracion_origen` con destino nulo y motivo en `org_migraciones.resumen`): deudas sin cuotas con monto, gastos fijos de monto variable, previsiones o sueldos en otra moneda. Las notificaciones viejas no se migran (los avisos nuevos se generan solos). Un hogar sin integrantes activos no se migra.

## Procedimiento en producción (requiere OK explícito)

Prerrequisitos: pila #46 → #57 fusionada, migraciones de la etapa 1 aplicadas, cliente desplegado y esta migración (`20261209120000_migracion_hogares.sql`) aplicada.

1. **Ensayo con copia anonimizada** (pendiente de autorización): restaurar una copia de producción en local, anonimizar nombres, emails y conceptos, correr `migrar_hogar_org` en los 17 hogares y revisar cada resumen.
2. **Simulación en producción** (no deja cambios):
   ```sql
   begin;
   select public.migrar_hogar_org('<espacio_id>');  -- devuelve el resumen o aborta con las diferencias
   rollback;
   ```
3. **Ejecución**, de a un hogar, avisando antes a la familia:
   ```sql
   select public.migrar_hogar_org('<espacio_id>');
   select resumen, verificacion from public.org_migraciones where espacio_id = '<espacio_id>';
   ```
4. Revisar en la app con la familia: cajas, deudas, Movimientos y el aviso de saldos.

## Reversión

Antes de confirmar: el `rollback` de la transacción. Después de migrar, el libro de organización es inmutable por diseño: una reversión requiere un procedimiento manual con el respaldo del esquema `respaldo` (no automatizado). Por eso cada hogar se simula primero y se migra de a uno. El rollback de la migración solo quita las herramientas si todavía no se migró ningún hogar.
