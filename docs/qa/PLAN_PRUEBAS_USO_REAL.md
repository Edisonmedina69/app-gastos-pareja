# Plan de pruebas de uso real — ÑandeFinanza (hogar de Edison + CaninDevs)

Fecha: 1/12/2026. Estado: **solo auditoría de lectura y plan**. No se hizo ninguna escritura.
Tarea Orca `task_49d2f2552aba`.

## 1. Ambiente detectado (lectura, sin secretos ni datos financieros)

| Dato | Resultado |
|---|---|
| Proyectos Supabase visibles por el conector | **1 solo**: ControlGastos `uyiyhmxezgekntyquksi`, `sa-east-1`, Postgres 17, `ACTIVE_HEALTHY` |
| Ramas (branching) / staging / copia aislada | **Ninguna** (`list_branches` vacío). No hay otro proyecto. **El conector apunta a producción.** |
| Historial de migraciones | 19 versiones registradas; la mayor es `20261210120000`. Coincide con el README (adjuntos registrada como `20261201143709`). |
| Buckets | `org-comprobantes` y `org-adjuntos`, ambos privados. |
| Tipos de espacio | Los 14 espacios son `organizacion` (la unificación hogar→organización ya corrió). No existe un "hogar" de tipo distinto. |

### Espacios que coinciden por nombre

| Espacio | Tipo | Integrantes activos (nombre de perfil, rol) | Caja Principal | Eventos activos |
|---|---|---|---|---|
| Familia Medina Bernal (hogar de Edison) | organizacion, límite 2 | Edison (admin), Bianca (miembro) | 1 | 0 |
| **Canindevs** | organizacion, límite 5 | Ferson (admin), Cortex (miembro), Edison (miembro) | 1 | 0 |
| CaninDevs | organizacion, límite 2 | "Invitado" (admin) | 1 | 0 |
| CaninDevs (prueba) | organizacion, límite 10 | Edison (admin) | 1 | 1 |
| CaninDevs (QA) | organizacion, límite 3 | Admin (admin), Dev, Dev | 1 | 0 |

Otras personas: existen perfiles de **Cristian** (admin de su propio espacio familiar) y **Nelson** (admin de su propio espacio familiar), pero **ninguno es integrante de Canindevs ni del hogar de Edison**. No hay perfil llamado **Fernando**; podría ser "Ferson" (a confirmar).

### Diferencias contra la composición descrita
- El roadmap (Issue 7) describe CaninDevs con Fernando, Nelson, Cristian y Edison, y Caja Principal administrada por Fernando. En producción, Canindevs tiene 3 integrantes (Ferson, Cortex, Edison); Nelson y Cristian no están.
- El brief pide "Edison en Caja Principal" y el roadmap dice Fernando. Hay que definir quién es responsable.
- Hay **cuatro espacios con nombre CaninDevs**. Hay que confirmar cuál es el real; "CaninDevs (prueba)" y "(QA)" parecen restos de pruebas anteriores.

## 2. Bloqueantes de diseño detectados en el código (lectura de RPC)

1. **Participantes = integrantes activos.** `crear_evento_org` rechaza participantes que no sean miembros activos del espacio. Para un viaje con Cristian, Nelson, Fernando y Edison, los cuatro deben ser integrantes de la organización. Hoy eso implica **invitar o dar de alta personas reales**, que es un cambio de membresía y está prohibido sin autorización.
2. **Aprobación por no participante.** `aprobar_gastos_evento_org` y `transferir_gastos_evento_org` rechazan a **cualquier** participante, incluido el admin. Si los cuatro viajan, se necesita un **quinto integrante** con permisos `gastos.editar` y `gastos.pagar` que no participe. Canindevs tiene límite 5. Alternativa: que viajen tres y el cuarto apruebe.
3. **Transferir exige caja del pagador.** La transferencia busca la caja cuyo `responsable_id` sea el integrante que pagó; si no tiene, falla con "no tiene una caja asignada". Se necesita una caja por persona, o probar este error a propósito.
4. **Libro inmutable.** `org_operaciones`, `org_apuntes` y `org_movimientos_socios` tienen triggers que bloquean UPDATE/DELETE. `org_cuentas` y `org_adjuntos` están protegidas. Todo ajuste es **reversa + reemplazo**, visible en el historial.
5. **Borrado lógico.** `eliminar_evento_org` marca `eliminado_at` y anula gastos (pide motivo si hubo transferencias). No borra. `cancelar_plan_cobro_org` conserva las facturas generadas.

## 3. ¿Se puede restaurar "como si nada"?

**En producción, no.** Cada cobro, pago, transferencia, débito o ajuste deja operaciones y apuntes inmutables. La reversa los compensa (el saldo vuelve) pero ambos quedan visibles en Movimientos, en la auditoría (`org_auditoria`), en los avisos (`org_avisos`) y en los reportes por fecha. Los eventos y cuentas por cobrar quedan con borrado lógico o anulados. Los archivos subidos a `org-adjuntos` u `org-comprobantes` no se pueden borrar desde SQL.

Qué se puede revertir y qué deja rastro:

| Registro de QA | En producción | En copia descartable |
|---|---|---|
| Gasto rápido / cobro / pago / transferencia de caja | Reversa visible (`revertir_operacion_caja_org`, `ajustar_movimiento_caja_org`) | Se descarta con la copia |
| Evento + participantes + gastos | `eliminar_evento_org` → borrado lógico, gastos anulados; si se transfirió, reversa visible | Ídem |
| Cuenta por cobrar / plan de cuotas | `eliminar_cuenta_por_cobrar_org` (solo si no tiene cobros); `cancelar_plan_cobro_org` conserva facturas | Ídem |
| Deuda org / cuotas / débito automático / reposición | `archivar_deuda_org`; pagos y débitos inmutables | Ídem |
| Avisos generados, lecturas, auditoría | Persisten | Ídem |
| Adjuntos / comprobantes | Fila protegida; objeto en Storage borrable solo por Storage API o Dashboard | Ídem |
| Invitaciones / altas de integrantes | Quedan en auditoría; la baja deja `desactivado_at` | Ídem |
| Tareas automáticas (ingresos programados, débitos en fecha) | Pueden dispararse solas mientras dura la prueba | Controlable |

**Recomendación:** hacer las pruebas en una **copia aislada**. Hay dos caminos:
- **A (recomendada, costo $0):** stack local efímero con los runners existentes (`supabase/tests/run_*.py`, réplica de esquema auditada, sin red) y la app apuntando a él. Datos 100 % sintéticos. Al terminar se destruye.
- **B:** rama de Supabase (`create_branch`) o proyecto de staging. **Tiene costo**; requiere aprobación explícita y no copia datos de producción (solo el esquema, y el historial irreproducible del README puede fallar). Hay que validarlo antes.
- **C (solo si el usuario acepta rastros):** producción, dentro de un espacio de prueba dedicado (por ejemplo, reutilizar "CaninDevs (QA)" o "(prueba)"). Nunca en Familia Medina Bernal ni en Canindevs real, que conservarían reversas visibles para siempre.

## 4. Preflight / snapshot (antes de escribir)

1. Confirmar el ambiente (A, B o C) y el espacio destino por nombre.
2. Registrar el **conteo de filas por tabla** del espacio destino (sin montos) y `max(created_at)` por tabla. Esa es la línea base para la limpieza.
3. En C: comprobar que no haya ingresos programados o débitos automáticos con fecha dentro de la ventana de prueba en el espacio destino; si los hay, ejecutar las pruebas fuera de esa fecha.
4. Prefijar todo lo creado con `QA-<fecha>-` (nombres, conceptos, clientes) y usar referencias `QA` para poder encontrarlo y revertirlo.
5. Usuarios de prueba: en A/B, cuentas sintéticas `qa-edison`, `qa-cristian`, `qa-nelson`, `qa-fernando`, `qa-aprobador`. En C: no usar cuentas reales de terceros sin su consentimiento.
6. Notificaciones: confirmar que los avisos son solo internos (`org_avisos`) y que no salen correos ni push a terceros. Si hay push, desactivarlo en la copia.

## 5. Datos sintéticos

- Moneda PYG; montos redondos con casos de borde: 100.000, 333.333 (redondeo de 3 cuotas), 1 Gs, 0 (debe fallar), negativo (debe fallar), 9.999.999.999.
- Una cuenta en USD con `tasa_base` sintética (por ejemplo, 7.300) para probar la conversión.
- Clientes ficticios: `QA Cliente Alfa SA`, `QA Cliente Beta`, `QA Cliente Gamma` (sin RUC real).
- Comprobantes: PNG/PDF generados (1 KB, 4.9 MB, 6 MB para el límite, un `.exe` renombrado para el rechazo).
- Proveedores ficticios: `QA Hosting`, `QA Contador`.

## 6. Orden de ejecución y matriz

Roles: **ADM** = admin; **CV** = Cargar y ver; **SV** = Solo ver; **NP** = no participante del evento; **EXT** = usuario de otro espacio.

### Fase 0 — Configuración (copia aislada)
| # | Flujo | Rol | Criterio de éxito |
|---|---|---|---|
| 0.1 | Crear la org QA con 5 integrantes (Edison, Cristian, Nelson, Fernando, Aprobador) | ADM | Límite respetado; el 6.º es rechazado |
| 0.2 | Caja Principal con Edison como responsable + caja por persona | ADM | Solo una Principal; una segunda marca falla |
| 0.3 | Permisos en 1 clic: Cristian=CV, Nelson=SV, Aprobador=CV+pagar | ADM | SV no ve botones de alta; RLS rechaza la escritura directa |

### Fase 1 — Hogar de Edison (Edison + Bianca)
| # | Flujo | Rol | Criterio de éxito |
|---|---|---|---|
| 1.1 | Gasto rápido desde la caja de Edison | ADM | El saldo baja; aparece en Movimientos y en el total grupal |
| 1.2 | Gasto en 3 cuotas de 333.333 | ADM | Suma de cuotas = total exacto; la última absorbe el residuo |
| 1.3 | Ajustar un gasto (monto mal) | ADM | Reversa + reemplazo; el original sigue visible como anulado |
| 1.4 | Bianca intenta editar el registro de Edison | Miembro | Según permiso: permitido o 42501, sin cambios parciales |
| 1.5 | Usuario de otro espacio intenta leer el hogar | EXT | Vacío / 42501 |

### Fase 2 — Viaje de 4 integrantes
| # | Flujo | Rol | Criterio de éxito |
|---|---|---|---|
| 2.1 | Crear evento `QA-Viaje` tipo viaje con Cristian, Nelson, Fernando y Edison | CV | Creado; un participante que no es integrante es rechazado |
| 2.2 | Cada uno carga comida, hospedaje y combustible con comprobante | CV | Cada gasto queda con su pagador; el comprobante es privado (otro espacio no lo abre) |
| 2.3 | Un participante intenta dar OK (propio y ajeno) | Participante | Rechazo "Los involucrados…" |
| 2.4 | El Aprobador (NP) da OK a una selección y luego a "todos" | NP | Solo los seleccionados pasan a aprobado |
| 2.5 | Transferir aprobados desde la Caja Principal | NP | Débito en Principal, crédito en la caja de cada pagador; los gastos pasan a transferido |
| 2.6 | Doble clic / reintento con la misma clave de idempotencia | NP | Una sola operación |
| 2.7 | Transferir con saldo insuficiente | NP | Error claro, sin efectos parciales |
| 2.8 | Pagador sin caja asignada | NP | Error "no tiene una caja asignada" |
| 2.9 | Editar un gasto ya transferido | CV | Bloqueado o reversa explícita |
| 2.10 | Conciliación | ADM | Σ gastos aprobados = débito de Principal = Σ créditos; el reporte por evento cuadra |
| 2.11 | Eliminar el evento con transferencias | ADM | Pide motivo; revierte; el evento sale de la lista y queda en el historial |

### Fase 3 — CaninDevs: clientes y cuentas por cobrar
| # | Flujo | Rol | Criterio de éxito |
|---|---|---|---|
| 3.1 | 3 clientes; mensualidad, proyecto en 12 cuotas y cargo único | ADM | Cuotas generadas; Σ = total (redondeo) |
| 3.2 | Cobro por transferencia con comprobante → Caja Principal | CV | Saldo sube; la factura pasa a cobrada; el adjunto se ve solo dentro del espacio |
| 3.3 | Cobro parcial y sobrecobro | CV | Parcial: saldo pendiente correcto. Sobrecobro: rechazado |
| 3.4 | Cobro en USD con tasa | CV | Importe en PYG = USD × tasa, redondeo consistente |
| 3.5 | Cancelar el plan de mensualidad | ADM | Las facturas ya generadas se conservan; el próximo cobro no crea otra |
| 3.6 | Editar cuotas pendientes del plan | ADM | Solo las pendientes cambian |
| 3.7 | Eliminar una cuenta por cobrar con cobros | ADM | Rechazado; sin cobros: permitido |
| 3.8 | Doble envío del cobro (red lenta) | CV | Una sola operación |

### Fase 4 — CaninDevs: deudas, gastos en cuotas, contador
| # | Flujo | Rol | Criterio de éxito |
|---|---|---|---|
| 4.1 | Deuda `QA Hosting` con débito automático en la caja de Edison | ADM | En la fecha se debita; el detalle dice "Debitado de Caja de Edison" |
| 4.2 | Reponer desde Principal → Edison confirma "Recibido" | ADM / Edison | 3 pasos; solo el responsable confirma |
| 4.3 | Honorarios del contador en 6 cuotas; pagar la 1.ª con comprobante | CV | Cuota pagada; el resto pendiente; aviso de vencimiento |
| 4.4 | Pagar la cuota dos veces | CV | Segundo intento rechazado |
| 4.5 | Compra con tarjeta + ajuste | ADM | `ajustar_compra_tarjeta_org` deja la reversa visible |
| 4.6 | Archivar la deuda con saldo | ADM | Comportamiento documentado (rechazo o confirmación) |
| 4.7 | Balance general | ADM | Cajas + por cobrar − deudas cuadra con los totales del dashboard |

### Fase 5 — Transversales
| # | Caso | Criterio |
|---|---|---|
| 5.1 | Corte de red a mitad de un envío (DevTools offline) y reintento | Sin duplicados; mensaje claro; el formulario conserva los datos |
| 5.2 | Doble clic en todos los botones de envío | Botón deshabilitado + idempotencia |
| 5.3 | Comprobante privado: URL directa sin sesión / desde otro espacio | 400/403 |
| 5.4 | Archivos inválidos o pesados | Rechazo con mensaje |
| 5.5 | Listas largas: paginación, filtros por integrante, fecha, evento, caja y tipo; exportación a Excel | Totales filtrados correctos |
| 5.6 | Móvil 390 px y escritorio 1440 px: hoja inferior, sin scroll horizontal, objetivos de 44 px | Capturas con Playwright |
| 5.7 | Rol SV en todas las pantallas | Sin botones de escritura; RLS rechaza la llamada directa |
| 5.8 | Cambio de espacio durante una operación (`p_espacio_id_esperado`) | Rechazo por espacio no coincidente |

## 7. Limpieza segura
- **A:** destruir el stack local. Nada que limpiar en producción.
- **B:** `delete_branch` / eliminar el proyecto staging (con aprobación). Confirmar que no quedó ningún archivo en buckets compartidos.
- **C:** en orden inverso: revertir operaciones (`revertir_*` con motivo `QA`), eliminar eventos, cancelar planes, eliminar cuentas por cobrar sin cobros, archivar deudas, dar de baja a los integrantes de QA y borrar los objetos de Storage por Dashboard. Después, comparar los conteos con la línea base: la diferencia esperada son solo filas anuladas, de auditoría o de avisos. **Nunca** `DELETE` sobre tablas inmutables ni deshabilitar triggers.

## 8. Decisiones pendientes del usuario
1. Ambiente: A (local), B (rama/staging con costo) o C (producción con rastros visibles en un espacio QA).
2. Cuál de los cuatro "CaninDevs" es el real; si "Ferson" es Fernando.
3. Si se autoriza sumar integrantes (Cristian, Nelson y un aprobador) a algún espacio, o si se usan usuarios sintéticos.
4. Responsable de la Caja Principal: Edison (brief) o Fernando (roadmap).
5. Composición del viaje: 4 participantes + 1 aprobador, o 3 participantes + el 4.º aprueba.

## 9. Ejecución en entorno local (1/12/2026)

Decisión del usuario: **entorno local con datos inventados**. Comando:

```bash
python3 supabase/tests/run_uso_real.py
```

Levanta `postgres:16` en Docker **sin red**, carga stubs de `auth`/`storage` y `supabase/schema.sql` completo, corre
`supabase/tests/uso_real_test.sql` y destruye el contenedor. No toca producción. Usuarios ficticios (`@example.invalid`):
Edison, Bianca, Cristian, Nelson, Fernando, un revisor que no viaja, contador, solo ver y un externo.
Con `USO_REAL_SALIDA=<archivo>` se guarda la salida completa.

**Resultado: 79 OK · 3 FALLO · 0 ERROR.** Los saldos finales cuadran a mano (hogar: Edison 4.041.666, Bianca 3.455.000).

### Fallos (bug real, confirmado también en la definición de producción por lectura)

`registrar_gasto_evento_org` guarda `p_comprobante_url` sin validarlo (a diferencia de los cobros y pagos, que usan
`@archivo:` + `puede_subir_adjunto_org` + existencia en Storage). Un integrante con `gastos.crear` puede:
1. adjuntar a su gasto el comprobante de **otro** integrante;
2. referenciar una ruta que **no existe**;
3. guardar una **URL https externa**. `VerAdjuntoOperacionOrg` la muestra tal cual en `<iframe>`/`<img>` y en "Descargar",
   así que quien revisa (el que da el OK) termina abriendo contenido externo dentro de la app (phishing o rastreo).

**Corregido en el repo** (`20261214120000_validar_adjunto_gasto_evento.sql`, aplicada en producción el 1/12/2026 como versión `20261201194712`; la corrida actual da 88 OK · 0 FALLO). Corrección: validar en la RPC igual que `asentar_operacion_org` (ruta `org_adjunto_path_valido`,
`eventos/<evento>/<auth.uid()>/…`, objeto existente en `org-adjuntos`) y quitar el atajo `https://` del visor.

### Verificado OK (resumen)
- Hogar: límite de 2 integrantes, gastos rápidos, ajuste = reversa + reemplazo, miembro no anula, transferencia entre cajas,
  préstamo en 3 cuotas con pago idempotente y sin doble pago, aislamiento frente a otro espacio.
- Viaje: 4 participantes; no se admite un participante ajeno; ningún participante, ni siquiera el admin, da el OK; el revisor aprueba
  por selección; sin OK no se transfiere; saldo insuficiente sin efectos parciales; reintento y doble clic sin duplicar;
  USD 50 × 7.300 repuesto como 365.000 Gs; conciliación principal = Σ cajas; transferido no editable; eliminar exige
  permiso de anular y motivo, revierte todo y deja 6 reversas con motivo visibles.
- Cobros: cuotas 1.000.000/3 y 100/3 suman exacto; 2 Gs en 3 cuotas se rechaza; cobro idempotente y no duplicable;
  comprobante del cobro visible para Solo ver, invisible para otro espacio y para anónimo, y no borrable una vez
  vinculado; USD 100 × 7.300 = 730.000 Gs; cancelar el plan conserva la factura generada y no crea más; cobrada no se
  elimina ni se edita; misma clave con otro contenido rechazada.
- Deudas: débito automático único en el mes; reposición en 3 pasos y solo el responsable confirma; honorarios del contador
  en 6 cuotas con comprobante y sin doble pago; el rol contador anula con motivo y no invita; importe negativo rechazado;
  no se opera otro espacio sin seleccionarlo; `org_operaciones`/`org_apuntes` inmutables; cada transferencia suma 0.

### Observaciones (no son fallos de la prueba)
- **Edison como responsable de la Caja Principal no puede recibir reposición de sus gastos de viaje** ("no tiene una caja
  asignada") hasta que se le crea una caja personal. Hay que decidir si eso es lo esperado.
- Edison sin caja personal no recibe la reposición de sus gastos de viaje: **el usuario decidió dejarlo así**.
- Archivar una deuda con cuotas pendientes: **el usuario decidió que no se pueda**. Migración `20261212120000` **aplicada en producción el 1/12/2026** (versión `20261201181722`); la corrida da 81 OK · 3 FALLO (los 3 del comprobante).
- `aceptar_invitacion_org` informa el límite de usuarios devolviendo `{"error": …}`. `Espacios.jsx` lee ese campo y lo
  muestra como validación (verificado en el código, no en pantalla).
- Las organizaciones nuevas nacen con límite 10; el hogar migrado en producción tiene 2 (la fixture lo replica).

### No cubierto por esta corrida
Interfaz, móvil, cortes de red reales en el navegador y subida real a Storage (aquí `storage.objects` es un stub con las
mismas políticas). Para eso se necesita el stack local completo de Supabase (PostgREST + Auth + Storage) o el servidor de
QA con mocks (`qa/README.md`), que no prueba permisos reales.

## 10. Escenario ampliado y pruebas en celular (1/12/2026)

### Base de datos: todas las funciones (`python3 supabase/tests/run_uso_real.py --ampliado`)
**81 OK · 0 FALLO.** Cubre préstamos de cuota fija y flexibles (orden, monto exacto, abonos parciales, ajuste, anulación,
edición con pagos, bloqueo de archivo con cuotas pendientes), tarjetas (línea, compras, ajuste y anulación de compras,
pagos, cierre con interés, deshacer cierre, cierre automático, archivo con saldo), deudas fijas (pago mensual,
anulación, débito automático con reposición), previsiones, sueldos con descuento, avisos, cuentas en USD con
transferencia y reversión, invitaciones revocadas, último admin y acciones de superadmin.

Regresión de todas las pruebas por módulo (`supabase/tests/run_*.py`): todas pasan. `org_sueldos_test.sql` fallaba
**solo el día 1 de cada mes**, porque suponía que el día 1 ya había pasado; se corrigió la prueba, no la app (un sueldo creado en su día de
cobro se acredita ese mismo día, como corresponde). Las pruebas de etapa 2 y 3 pasan en SQL, Auth, Storage y Edge;
sus recorridos de navegador (`qa/etapa*-e2e.mjs`) son de la interfaz anterior y quedaron desactualizados.

### Celular (iPhone 13, 390×844, táctil) contra Supabase local completo
`bash qa/movil/levantar_stack.sh` levanta Auth, Storage, API y base con `schema.sql` y `qa/movil/semilla.sql`
(4 usuarios inventados). Con la app en `:5177` apuntando a ese stack, `node qa/movil/movil-e2e.mjs <carpeta>`.

**16 OK · 2 FALLO.** Funciona en el celular: las 6 pestañas sin desborde horizontal; gasto rápido; doble toque sin
duplicar; sin red avisa, no guarda y conserva lo escrito, y al volver la red guarda una sola vez; cobro con
comprobante adjunto; pago de cuota de préstamo; compra con tarjeta; pago de deuda fija; gasto de viaje con foto
(pasa la nueva validación de comprobantes); el revisor ve la foto, da OK y transfiere (la caja de Cristian recibe
630.000 exactos); Solo ver que intenta cargar recibe "sin permiso" y no se guarda nada. Capturas en `docs/qa/movil/`.

Fallos (de interfaz; el servidor ya bloquea estas acciones):
1. **Solo ver ve botones de acciones que no puede hacer** en las 6 pestañas: gasto rápido, nueva caja, transferir,
   editar/anular movimientos, cobrar, registrar ingresos, nueva deuda, abonar, cargar compra, pagar, nuevo/eliminar
   evento, invitar. Al tocarlos recibe "No tenés permiso".
2. **El viaje sugiere como revisora a quien solo puede ver** ("Revisa Nelson o Bianca"): Bianca no puede dar OK.

Otros hallazgos:
- Cualquier integrante con permiso de editar puede **borrar del todo** el gasto de viaje de otro mientras no fue
  transferido (`editar_gasto_evento_org` con eliminar hace `delete`): no queda rastro y el archivo adjunto queda huérfano.
- En Movimientos, los ingresos (por ejemplo, "Fondo inicial") aparecen con la categoría "Gastos Diarios".

### Correcciones (1/12/2026, rama `Edisonmedina69/pruebas-ampliadas`)
- **Solo ver:** la interfaz ya no ofrece acciones de carga, cobro, pago, edición, eventos, invitaciones ni cambio de
  permisos. Sigue viendo todo, incluidos los comprobantes. En Equipo, el selector de permisos queda habilitado solo para el admin.
- **Revisores del viaje:** ya no se sugiere a quien tiene Solo ver.
- **Eliminar un gasto de viaje** lo deja anulado y visible con quién lo eliminó (migración `20261215120000`, aplicada).
- **Datos de otros integrantes:** la organización vuelve a leer al cambiar de sección, al volver a la app y cada minuto
  (antes había que recargar para ver lo que cargaban los demás). Producción no tiene tablas en la publicación de Realtime.
- **Aviso de bienvenida duplicado:** había dos `Toaster` y una copia no se cerraba nunca; queda uno solo.
- **Movimientos:** los cobros se agrupan como "Ingresos", no como "Gastos Diarios".

Resultado final: SQL de uso real **91 OK**, ampliado **81 OK**, celular **21 OK · 0 FALLO**, `npm test` 87/87, lint y build OK.
