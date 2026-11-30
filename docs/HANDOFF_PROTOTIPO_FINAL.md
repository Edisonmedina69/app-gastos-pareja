# Entrega y Especificación Técnica Exacta (HANDOFF) — Prototipo Definitivo Aprobado y Guía Paso a Paso para Issues #41 a #45

> **REGLA DE ORO PARA CUALQUIER AGENTE DE IA (PROHIBIDO DIVAGAR O REDISEÑAR):**
> 1. **NO inventes nuevas pantallas, NO cambies el diseño visual, NO agregues Tailwind ni librerías nuevas, y NO modifiques la estructura de las 6 pantallas aprobadas.**
> 2. **El Prototipo Definitivo Aprobado por el usuario ya está construido y funcionando** en `src/prototypes/Prototipos.jsx` y en los componentes de `src/features/organizacion/components/`.
> 3. El trabajo de los Issues **#41, #42, #43, #44 y #45** consiste **EXCLUSIVAMENTE** en conectar estos mismos componentes (`InicioOrganizacion.jsx`, `MovimientosOrganizacion.jsx`, `IngresosOrganizacion.jsx`, `DeudasOrganizacion.jsx`, `EventosOrganizacion.jsx`, `EquipoOrganizacion.jsx`, `FormulariosPrototipo.jsx` y el modal de Perfil/Organización) con los servicios reales de Supabase, manteniendo **idéntica** la interfaz, los textos, los filtros, los colores y las interacciones del prototipo.

---

## 1. Objetivo
Documentar al milímetro cada componente, archivo, regla de negocio, contrato de datos y flujo visual del **Prototipo Definitivo Aprobado** (`http://127.0.0.1:5175/qa/prototipos.html`) para que cualquier agente que ejecute los Issues **#41 a #45** implemente la persistencia real sin desviarse en absoluto del prototipo decidido.

---

## 2. Reglas Inquebrantables de Diseño y Arquitectura (PROHIBIDO ALTERAR)

### 2.1. Tema Visual: Modo Claro Verde Esmeralda y Blanco por Defecto (`src/styles/theme.css`)
- **Variables raíz obligatorias (`:root`):**
  - `--brand-hue: 155` (Verde esmeralda).
  - `--radius-base: .75rem`.
  - `--density: 1`.
- **Tres capas de superficie en Modo Claro (NO dejar todo blanco plano):**
  1. `--bg-canvas: oklch(.962 .016 var(--brand-hue))` → Fondo general de la aplicación.
  2. `--bg-surface: oklch(.996 .004 var(--brand-hue))` → Superficie blanca luminosa con borde `--border-subtle` y `--shadow-surface` para:
     - El bloque protagonista de **Total organización y Cajas** (`.saldo` en `InicioOrganizacion.module.css`).
     - Las tarjetas de **KPIs / Métricas principales** (`.metricas` en `organizacion.module.css`).
     - Todos los controles interactivos **`Input`** y **`Select`** (`Controles.module.css` y `Select.module.css`).
  3. `--bg-elevated: oklch(.928 .026 var(--brand-hue))` → Superficie verde menta suave para resaltar:
     - El bloque de **Salud financiera e indicadores secundarios** en `Inicio` (`.metricas` en `InicioOrganizacion.module.css`).
     - Los contenedores de **búsqueda y filtros** en `Movimientos` y `Eventos` (`.filtros` y `.filtrosCompactos` en `organizacion.module.css`).
     - Menús flotantes (`Popover`) y barras flotantes de acción.
- **Modo Oscuro (`:root.dark`):** Se activa alternando la clase `.dark` en `document.documentElement` desde el botón `Modo oscuro / Modo claro` de la barra superior.

### 2.2. Privacidad Bancaria por Defecto (`Gs. *****`)
- **Archivo:** `src/shared/hooks/useMontosOcultos.js` + `src/shared/ui/Monto.jsx`.
- **Comportamiento obligatorio:**
  - `montosOcultos` inicia en **`true` por defecto**. Al abrir la app, todos los montos (`<Monto />`) muestran `Gs. *****` (o `USD *****` / `BRL *****`).
  - En la cabecera de `InicioOrganizacion.jsx` está el botón **`Mostrar valores` / `Ocultar valores`** (con ícono `Eye` / `EyeOff`) que llama a `alternarMontosOcultos()` y revela u oculta todos los importes en tiempo real con animación `NumberFlow`.
  - **PROHIBIDO** renderizar montos con `toLocaleString()` o texto suelto fuera de `<Monto valor={...} moneda={...} />`, porque rompería el ocultamiento bancario `*****` y la regla del prefijo de moneda a `0.75em` en `--text-muted`.

### 2.3. Perfil del Usuario (Nombre, Apodo como Etiqueta y Foto) + Foto de la Organización
- **Componentes obligatorios (`src/features/organizacion/components/FinanzasUI.jsx`):**
  - `<Avatar nombre={...} foto={...} />`: Si recibe `foto` (URL o DataURL), muestra `<img src={foto} />` circular; si no, muestra las 2 iniciales.
  - `<IdentidadPersona nombre={...} perfil={...} />`: Renderiza el nombre del usuario y, si `perfil.apodo` existe, renderiza al lado la etiqueta/píldora `.apodo` (ej. `Fernando` `@fer`, `Edison` `@edi`, `Nelson` `@nel`, `Cristian` `@cris`).
- **Foto de la Organización (`datosHogar.foto_organizacion`):**
  - En `src/app/layout/Sidebar.jsx` y `src/app/layout/HeaderMovil.jsx`, el cuadro `.marca` junto al nombre del espacio activo muestra `<img src={datosHogar.foto_organizacion} />` (o `'Ñ'` si aún no tiene imagen).
- **Modal `Perfil y organización` (ver implementación exacta en `src/prototypes/Prototipos.jsx` líneas 610-650):**
  - Se abre desde el botón **`Editar perfil y fotos`** del `Sidebar` / `HeaderMovil` o desde el botón **`Mi perfil y organización`** en `EquipoOrganizacion.jsx`.
  - Campos exactos:
    1. Vista previa con `<Avatar />`, nombre, etiqueta de apodo y texto `Integrante activo en {espacio}`.
    2. `Nombre del usuario` (`Input` requerido).
    3. `Apodo (aparece como etiqueta al lado del nombre)` (`Input` opcional, ej. `@edi`).
    4. Botón `Cambiar foto del usuario` (dispara `<input type="file" accept="image/*" />` oculto).
    5. Botón `Cambiar foto de {espacio}` (dispara `<input type="file" accept="image/*" />` oculto).
    6. Botones `Cancelar` y `Guardar perfil`.

### 2.4. Notificaciones / Alertas (`src/shared/lib/avisos.js`)
- Usar siempre `avisarExito(mensaje)` y `avisarError(error)` junto con `<Toaster position="top-center" toastOptions={opcionesToaster} />`.
- Cada llamada ejecuta `toast.dismiss()` antes de mostrar el nuevo aviso para que nunca se apilen múltiples alertas en pantalla.
- **PROHIBIDO** mostrar errores crudos de SQL o Supabase; todo error pasa por `formatearErrorAmigable(error)`.

---

## 3. Mapa Exacto de las 6 Pantallas (Qué hace cada una y qué NO cambiar)

| # | Título (1 palabra) | Componente Exacto a Reutilizar | Reglas Visuales y de Interacción Obligatorias |
|---|---|---|---|
| 1 | **`Inicio`** | `src/features/organizacion/components/InicioOrganizacion.jsx` | • Cabecera superior con selector de moneda (`PYG`, `USD`, `BRL`), cotización en vivo (`<Cotizacion />`), botón `Gasto IA (Voz/Foto)` y botón primario `+ Gasto rápido`.<br>• Bloque `.saldo` (`--bg-surface`): `Total organización`, botón `Mostrar valores` / `Ocultar valores` (inicia en `*****`), `Transferir / Cambiar moneda`, `Nueva caja`, y grilla horizontal de cajas (`Caja Principal`, `Caja de Edison`, `Caja de Nelson`, etc.) mostrando `<IdentidadPersona />` con el apodo del responsable y aviso `Reposición pendiente` si corresponde.<br>• Bloque `.metricas` (`--bg-elevated`): `Salud financiera` con selector `Yo` / `Organización`, `Ingresos del mes`, `Por cobrar` y `Por reponer`.<br>• Dos listas inferiores sin bordes de caja: `Próximos vencimientos` y `Últimos movimientos`. |
| 2 | **`Movimientos`** | `src/features/organizacion/components/MovimientosOrganizacion.jsx` | • 4 KPIs arriba (`Ingresos`, `Egresos`, `Por reponer`, `Balance neto`) dentro de `.metricas` (`--bg-surface`).<br>• Selector `Detallado` / `Resumido` + botón `Exportar Excel`.<br>• **Filtros ocultos por defecto:** Barra `.filtros` (`--bg-elevated`) solo con buscador `Buscar por concepto…` y botón `Filtros (N)`. Al pulsar `Filtros (N)` se despliegan los combobox (`Integrante`, `Caja`, `Evento`, `Tipo`, `Estado` desde `SelectorCatalogo grupo="estado_registro"`, `Desde`, `Hasta`).<br>• Cada fila muestra `<IdentidadPersona />` (nombre + apodo) y botones de comprobante, `Editar / Ajustar` y `Revertir / Anular`. |
| 3 | **`Ingresos`** | `src/features/organizacion/components/IngresosOrganizacion.jsx` | • 3 KPIs arriba (`Por cobrar`, `Vencido`, `Cobrado este mes`).<br>• Pestañas exactas: **`Por cobrar`** (NUNCA poner "Por cobrar (Clientes)") e **`Ingresos mensuales`** (NUNCA poner "Automáticos (Sueldos)") + `Historial cobrado` + `Historial salarial`.<br>• En `Por cobrar`: selector `Persona o cliente` (`Todas las personas y clientes` o filtrar una persona específica viendo su `Total pendiente`), filtro de estado (`Todos`, `Pendientes`, `Vencidos`, `Cobrados`) y botón `Nueva cuenta por cobrar`.<br>• Al crear una cuenta por cobrar: permite elegir una persona existente o `Crear persona o cliente` ingresando su nombre, concepto, monto, vencimiento y frecuencia (`Única` / `Mensual`).<br>• Mientras una cuenta por cobrar está pendiente (no cobrada), tiene botones `Editar` y `Eliminar` directos. |
| 4 | **`Deudas`** | `src/features/organizacion/components/DeudasOrganizacion.jsx` + `src/features/deudas/components/Cuentas.jsx` | • 3 KPIs arriba (`Próximas cuotas`, `Por reponer`, `Pagado este mes`).<br>• **UNA SOLA barra de pestañas arriba:** `Activas` \| `Fijos` \| `Reposiciones` \| `Previsiones` \| `Archivadas` + botón `+ Nueva deuda / fijo`. (**PROHIBIDO** volver a mostrar la segunda barra de pestañas dentro de `CuentasHogar` cuando recibe `pestanaControlada`).<br>• Tarjeta de reposición por débito automático (ej. `Servidor Cloud / Hosting` debitado de `Caja de Edison`) con barra de 3 pasos (`Debitado` → `Enviado` → `Recibido`), botón `Pagar / Reponer` (para el Admin/Caja Principal) y botón `Recibido` (habilitado solo para el titular de la caja debitada cuando está en `Enviado`).<br>• En préstamos/deudas con pagos registrados: botones `Ajustar pago` y `Eliminar` pasan por el flujo de auditoría con motivo obligatorio, ajustando la cuota y el saldo de la caja. |
| 5 | **`Eventos`** | `src/features/organizacion/components/EventosOrganizacion.jsx` | • **PROHIBIDO mostrar los gastos debajo de la lista de eventos en la misma vista.** La pantalla tiene **2 vistas separadas** controladas por `detalleId`:<br>  1. **Vista Lista de Eventos (`detalleId === null`):** Buscador compacto `Buscar evento…`, botón `Filtros` (oculto por defecto; al abrir muestra `Tipo de evento` y `Estado del evento`), botón `+ Nuevo evento`, y lista paginada (4 eventos por página). Cada fila tiene botón `Ver detalles →` (también abre con doble clic en la fila) y botón `Eliminar`.<br>  2. **Vista Detalle de Gastos del Evento (`detalleId !== null`):** Cabecera con botón `← Volver a eventos`, título/fecha/tipo del evento y botón `Eliminar evento`. Panel `Gastos de {evento}` con avatares y `<IdentidadPersona />` de involucrados, estado de revisión, `Seleccionar todo`, filas de gastos con check individual, `Ver foto boleta`, `Editar` y `Eliminar`, y barra flotante inferior con `Dar OK a seleccionados` y `Transferir desde Caja Principal`.<br>• **PROHIBIDO** poner un botón "Agregar gasto" dentro de `Eventos`: los gastos de un evento se cargan desde el formulario único `+ Gasto rápido` seleccionando el campo `Evento (opcional)`. |
| 6 | **`Equipo`** | `src/features/organizacion/components/EquipoOrganizacion.jsx` | • 3 paneles de resumen arriba (`Integrantes`, `Administración`, `Invitaciones`).<br>• Cabecera `Tu equipo` con botón `Mi perfil y organización` y botón `Invitar integrante`.<br>• Lista de integrantes: en cada fila va `<Avatar foto={...} />`, `<IdentidadPersona />` (nombre + etiqueta de apodo), nombre de su caja asignada, badge `Activo`, `<Select>` de permiso directo (`Admin` \| `Cargar y ver` \| `Solo ver`) y botón `Quitar` (para integrantes que no sean Admin ni el usuario activo). |

---

## 4. Reglas Exactas de Formularios y Lógica Financiera (Verificadas en Tests)

1. **Caja por defecto del usuario logueado (`src/shared/lib/cajas.js` → `obtenerCajaUsuario(cajas, actor)`):**
   - Todo formulario (`Gasto rápido`, `Registrar ingreso`, `Programar ingreso`, `Nueva deuda / fijo` con débito automático) preselecciona automáticamente la caja cuyo responsable es el usuario logueado (ej. `Edison` → `Caja de Edison`, `Nelson` → `Caja de Nelson`). Si el usuario no tiene caja individual asignada (ej. `Cristian`), hace fallback a la `Caja Principal`.
2. **Multimoneda y Cotizaciones (`src/services/cotizaciones.service.js` + `src/shared/ui/Cotizacion.jsx`):**
   - Al elegir `USD` o `BRL` en cualquier formulario o transferencia, se consulta `obtenerCotizacion(moneda, 'PYG')` (que usa la API key configurada y fallback seguro) y se muestra el bloque `<Cotizacion />` permitiendo confirmar o ajustar la tasa manual (> 1).
   - `normalizarMovimientoCaja` convierte correctamente el importe a la moneda de la caja afectada sin doble conversión.
3. **Participantes en `Nuevo evento` (`src/prototypes/FormulariosPrototipo.jsx` líneas 152-162):**
   - No mostrar una lista fija de checkboxes para todos los miembros. Usar el `<Select searchable label="Agregar participante">` con buscador integrado: al elegir un integrante, se agrega como chip con botón `×` para quitarlo y un `<input type="hidden" name="integrantes" value={p} />`.
4. **Regla de eliminación y edición con Auditoría (`src/features/organizacion/lib/auditoria.js` → `calcularAjusteMovimiento`):**
   - **Registro pendiente (aún no movió saldo de caja:** gasto de evento en `Pendiente de OK` o `OK por ...`, cuenta por cobrar `Pendiente`, o evento sin gastos transferidos): se puede editar o eliminar directamente con confirmación simple.
   - **Registro contabilizado (ya movió saldo de caja:** gasto directo, ingreso cobrado, pago de deuda, gasto de evento `Transferido`, o evento que contiene gastos transferidos): **NUNCA se borra físicamente sin rastro**. Abre el modal de `Editar / Ajustar` o `Anular / Eliminar` que **exige motivo obligatorio**, calcula los deltas inversos con `calcularAjusteMovimiento`, restaura el saldo de las cajas involucradas (origen y destino) y agrega la entrada en `auditoria: [{ accion: 'Ajustado' | 'Anulado', actor, motivo }]`.

---

## 5. Plan de Trabajo Paso a Paso para los Agentes (Issues #41 a #45)

### Paso 1 — Issue #41: Unificación en Organización, Perfiles/Apodos/Fotos, Cajas y Gasto Rápido
1. **Migración SQL en `supabase/migrations/` (con su rollback en `supabase/rollback/`):**
   - En `perfiles`: asegurar columnas `apodo text` y `foto_url text`.
   - En `espacios`: asegurar columna `foto_url text` y unificar el tipo de espacio para que todos operen bajo el modelo de **Organización** (soportando tanto equipos como `CaninDevs` como familias como `Familia Medina`).
   - En `org_cuentas` (o cajas del espacio): asegurar columna `es_principal boolean default false` (con índice único parcial por espacio cuando `es_principal = true`), `responsable_id uuid`, `moneda text default 'PYG'` y `tasa_base numeric default 1`.
2. **Frontend:**
   - En `src/app/App.jsx`, renderizar la experiencia unificada basada en la estructura de `Prototipos.jsx` / `Organizacion.jsx` usando los componentes ya creados (`InicioOrganizacion`, `FormulariosPrototipo`, modal `Perfil y organización`).
   - Conectar `onGuardar('caja')`, `onGuardar('gasto')` y `Guardar perfil` a los servicios de Supabase manteniendo `useEstadoOptimista` (`useOptimistic`).

### Paso 2 — Issue #42: Conectar `IngresosOrganizacion.jsx` a Supabase
1. Crear o extender la tabla/servicio de `cuentas_por_cobrar` (`id`, `espacio_id`, `cliente_nombre`, `concepto`, `monto`, `moneda`, `fecha_vencimiento`, `frecuencia`, `estado`, `movimiento_id`).
2. Conectar `IngresosOrganizacion.jsx` (sin tocar su JSX ni su CSS Module) para listar, filtrar por persona específica, crear cuenta por cobrar, editar/eliminar pendientes y registrar el cobro (`onCobrar`) acreditando en la caja elegida con medio de pago del catálogo (`useCatalogos`).

### Paso 3 — Issue #43: Conectar `DeudasOrganizacion.jsx` (Débito Automático y Reposición)
1. Asegurar en `deudas` las columnas `debito_automatico boolean default false`, `caja_debito_id uuid`, `estado_reposicion text default 'Pendiente'` (`'Pendiente' | 'Enviado' | 'Recibido'`) y `reposicion_movimiento_id uuid`.
2. Conectar `DeudasOrganizacion.jsx` y `Cuentas.jsx` para que el flujo `Debitado` → `Pagar / Reponer` (descuenta de Caja Principal) → `Recibido` (acredita en la caja del integrante que sufrió el débito) persista en Supabase.

### Paso 4 — Issue #44: Conectar `EventosOrganizacion.jsx` (Lista y Detalle de Gastos con Check `OK`)
1. Crear tablas `org_eventos` (`id`, `espacio_id`, `nombre`, `tipo_codigo`, `fecha`), `org_evento_participantes` (`evento_id`, `usuario_id`) y `org_evento_gastos` (`id`, `evento_id`, `concepto`, `monto`, `moneda`, `tasa`, `pagador_id`, `caja_id`, `medio_codigo`, `comprobante_nro`, `comprobante_url`, `estado`, `movimiento_id`, `auditoria jsonb`).
2. Conectar `EventosOrganizacion.jsx` manteniendo las **2 vistas separadas** (lista paginada de eventos → vista de detalle de gastos del evento al hacer clic en `Ver detalles` o doble clic), el bloqueo de `Dar OK` para participantes involucrados, la transferencia grupal desde Caja Principal y la eliminación de evento con reversión de saldos si tenía gastos transferidos.

### Paso 5 — Issue #45: Conectar `MovimientosOrganizacion.jsx`, `EquipoOrganizacion.jsx` y Ejecutar QA Final
1. Conectar la edición/ajuste y anulación/reversión de movimientos con motivo obligatorio y ajuste de saldos en base de datos.
2. Conectar `EquipoOrganizacion.jsx` para actualizar en 1 clic el rol del integrante (`Admin` | `Cargar y ver` | `Solo ver`), generar invitaciones y quitar integrantes conservando su historial.
3. Ejecutar la suite completa de validación (`node qa/issue39-check.mjs && npm run lint && npm test && npm run build`).

---

## 6. Comandos de Verificación Obligatorios antes de Cerrar Cualquier Tarea
Todo agente que modifique el repositorio debe ejecutar y dejar en verde:
```bash
# 1. Levantar servidor QA (si no está corriendo en el puerto 5175)
npx vite --config qa/vite.config.js --host 127.0.0.1 --port 5175 --strictPort

# 2. Ejecutar las 55 verificaciones E2E de Playwright (390px, 768px, 1440px)
node qa/issue39-check.mjs

# 3. Ejecutar linter, pruebas unitarias y build de producción
npm run lint && npm test && npm run build
```
Si alguno de los 55 checks de `node qa/issue39-check.mjs` falla, significa que el agente alteró un comportamiento o regla visual del prototipo aprobado y debe revertir esa desviación antes de continuar.
