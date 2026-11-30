# Plan: un solo modelo (Organización) para familias y equipos

Estado: **aprobado por etapas** (28/11/2026). Cada etapa es un PR propio, con pruebas, revisión y OK explícito antes de tocar producción.

## Por qué hoy hay dos apps

| | Hogar (familiar) | Organización |
|---|---|---|
| Pantallas | `HogarApp.jsx` + `Inicio/Cuentas/Ingresos/Historial` (modo hogar) | `OrganizacionApp.jsx` (prototipo aprobado) |
| Datos | `gastos`, `ingresos_mensuales`, `deudas_maestras`, `cuotas_detalle`, `gastos_programados`, `ingresos_programados`, `historial_salarios`, `notificaciones` | `org_cuentas`, `org_operaciones`/`org_apuntes` (libro inmutable), `cuentas_por_cobrar`, `org_deudas`, `org_eventos*` |
| Bloqueo | Política "Solo hogar activo" + trigger `validar_escritura_hogar` | RPC con permisos por rol |

`App.jsx` elige la app según `espacios.tipo`; por eso un espacio familiar nunca ve el diseño nuevo.

## Datos reales en producción (28/11/2026)

17 hogares (19 integrantes activos, 10 con gastos) · 72 gastos (todos PYG, mayo→noviembre) · 25 ingresos · 22 deudas (15 fijas, 5 tarjetas, 2 flexibles) con 185 cuotas · 43 gastos fijos (3 son presupuestos) · 7 sueldos programados · 7 notificaciones.
Tablas sin uso en el código: `cuentas_pendientes` (43 filas viejas), `cuentas_maestras` (0), `prestamos_personales` (0).

## Etapa 1 — Paridad: Organización tiene todo lo de familiar

Cada función se marca ✅ solo cuando tiene RPC/tablas con prueba SQL, adaptador con prueba unitaria, pantalla del prototipo conectada y captura QA a 390/768/1440 px.

| # | Función familiar (origen) | En Organización | Estado |
|---|---|---|---|
| 1a | Tarjetas de crédito: línea, cierre, ciclo, intereses, pago mínimo, compras (`TarjetaDeuda`, `ModalCompra`, `ciclosTarjeta.js`) | `org_deudas` tipo tarjeta + `org_deuda_cuotas` (ciclos) + compras y pagos vinculados al libro | ✅ Verificada (36 pruebas SQL, prueba unitaria, navegador). Sin aplicar en producción |
| 1b | Préstamos fijos/flexibles con cuotas, abonos parciales, cargos, mora y tabla de amortización (`ModalDeuda`, `ModalAbono`) | `org_deudas` tipo `prestamo_fijo`/`prestamo_flexible` + `org_deuda_cuotas` (con cargos) + pagos vinculados al libro | ✅ Verificada (41 pruebas SQL, prueba unitaria, navegador 390/1440). Sin aplicar en producción |
| 1c | Gastos fijos con medio de pago y pago del mes (`ListaGastosFijos`, `ModalPagarFijo`, `ModalMedioPago`) | `org_deudas` manual (hecho en #46) + medio de pago y datos de cuenta + pago del mes con monto real, caja y medio | ✅ Verificada (24 pruebas SQL, prueba unitaria, navegador 390/1440). Sin aplicar en producción |
| 1d | Previsiones/presupuestos con consumo y alerta de exceso (`ListaPrevisiones`, `ModalPrevision`) | `org_previsiones` + `org_prevision_gastos` (vínculo explícito, hereda ajustes) + selector en gasto rápido | ✅ Verificada (25 pruebas SQL, prueba unitaria, navegador 390/1440). Sin aplicar en producción |
| 1e | Sueldos automáticos por día hábil e historial salarial (`sueldosProgramados.js`, `PanelHistorialSalarial`) | `org_ingresos_programados` + `org_ingreso_acreditaciones` (una por mes) + `org_historial_salarios`; acreditación automática al abrir y cobro manual | ✅ Verificada (31 pruebas SQL, prueba unitaria, navegador 1440). Sin aplicar en producción |
| 1f | Salud financiera Yo / Familia (`saludFinanciera.js`) | Inicio con préstamos y tarjetas reales; "Yo" reparte la deuda del equipo entre integrantes y usa sueldos propios y cobros en mis cajas | ✅ Verificada (prueba unitaria, navegador 390/1440). Sin cambios de base de datos |
| 1g | Gasto IA (voz/foto) y Asistente IA (`IngresoMagico`, `AsistenteGemini`, `ia.service`) | Asistente IA en organización (contexto compacto: 60 días, compromisos y salud real); gasto IA con cotización para USD/BRL | ✅ Verificada (prueba unitaria, navegador 390/1440). Sin cambios de base de datos |
| 1h | Notificaciones (`notificaciones.service`) | `org_avisos` + `org_aviso_lecturas`: generados en el servidor (vencimientos, atrasos, fijos, previsiones excedidas, sueldos acreditados), sin duplicados y leído por persona | ✅ Verificada (17 pruebas SQL, prueba unitaria, navegador 390/1440). Sin aplicar en producción |
| 1i | Superadmin: espacios, usuarios, mantenimiento (`SuperadminPanel`) | Pestaña "Organizaciones" (también en la app de organización): métricas, integrantes, plantilla, baja con motivo y renombrar vía RPC con `es_superadmin()` y auditoría; sin "vaciar transacciones" (libro inmutable) | ✅ Verificada (16 pruebas SQL, navegador 390/1440). Sin aplicar en producción |
| 1j | Crear/unirse a espacio (`Espacios.jsx`, `ConfiguracionHogar`) | Crear organización e invitación por enlace (ya existían) + invitaciones vigentes con revocar, renombrar (admin) y salir en Equipo; el último admin no puede salir dejando integrantes | ✅ Verificada (8 pruebas SQL, prueba unitaria, navegador 390/1440). Sin aplicar en producción |

## Etapa 2 — Migrar los 17 hogares

Estado (30/11/2026): **herramientas listas y ensayadas en local** (`migrar_hogar_org`, 33 verificaciones sintéticas). Procedimiento y alcance en `docs/ETAPA2_MIGRACION_HOGARES.md`. Pendiente: ensayo con copia anonimizada y ejecución en producción, cada uno con OK explícito.

Por cada hogar, en una transacción y con respaldo previo en el esquema `respaldo`:
1. `espacios.tipo = 'organizacion'`; integrantes → plantilla (`admin_hogar` → Admin, `miembro` → Cargar y ver) con `aplicar_plantilla_miembro`.
2. Cajas: una por integrante + Caja Principal (responsable: el admin).
3. `gastos` → `pago` en la caja del pagador · `ingresos_mensuales` → `cobro` · deudas/cuotas/tarjetas → tablas de la etapa 1 · `gastos_programados` → gastos fijos / previsiones · `ingresos_programados` + `historial_salarios` → sueldos.
4. Verificación automática por hogar: cantidades y sumas por mes, persona y moneda iguales antes y después.

Se ensaya primero en réplica local con copia anonimizada.

**Decisión de saldos (28/11/2026):** el historial completo se importa tal cual (Movimientos, reportes y salud financiera siguen mostrando lo de siempre), pero ninguna caja hereda un saldo inventado:
- Al final de la migración, cada caja recibe un asiento **"Saldo de apertura"** que la deja exactamente en Gs. 0. Ninguna caja queda negativa por datos que la app familiar nunca controló.
- El primer ingreso de un admin muestra el aviso "Confirmá el saldo real de tus cajas". Cada familia carga lo que realmente tiene con un ingreso "Saldo inicial", usando el flujo existente de la caja (sin pantallas nuevas).
- Los asientos de apertura quedan en el libro con motivo y se pueden ajustar o anular con el flujo de auditoría, como cualquier otro registro.

## Etapa 3 — Limpieza (repo sin duplicados)

Se borra recién con la etapa 2 verificada en producción:
- Código: `HogarApp.jsx`, modo hogar de `Inicio/Cuentas/Ingresos/Historial`, `useHogar`, `ConfiguracionHogar`, `Organizacion.jsx` y `TesoreriaOrg.jsx` viejos (salvo la transferencia, que pasa a su propio archivo), servicios `gastos/ingresos/deudas/gastosProgramados/hogar/demo` y estilos Tailwind que queden sin uso.
- Prototipo: `Prototipos.jsx` pasa a ser `OrganizacionApp` con datos de ejemplo (un solo árbol de pantallas).
- Base de datos (con rollback y tras período de respaldo): tablas familiares, `cuentas_pendientes`, `cuentas_maestras`, `prestamos_personales` y RPC familiares.
- QA, lint, tests y build en verde en cada paso.
