# Roadmap de Issues — Refactorización Frontend, Cajas, Deudas, Eventos y Movimientos

> **REFERENCIA OBLIGATORIA PARA TODOS LOS AGENTES:**
> El **Prototipo Definitivo Aprobado** (Issues #39 y #40 completados) se encuentra implementado en `src/prototypes/Prototipos.jsx` y `src/features/organizacion/components/` y documentado al detalle en [`docs/HANDOFF_PROTOTIPO_FINAL.md`](./HANDOFF_PROTOTIPO_FINAL.md).
> Al programar los Issues **#41 a #45**, todos los agentes deben **reutilizar exactamente** las vistas, componentes CSS Modules (`.module.css`), tokens OKLCH en modo claro verde esmeralda y blanco (`src/styles/theme.css`), ocultamiento de valores por defecto (`*****` con `useMontosOcultos`), perfil con etiqueta de apodo y fotos (`<IdentidadPersona />`, `<Avatar />`), filtros colapsables y separación de lista de Eventos / detalle de gastos del prototipo aprobado.

Este documento define las especificaciones funcionales, de UX/UI y arquitectura para la evolución de **ÑandeFinanza**, priorizando la simplicidad de lectura, vocabulario claro, reutilización de componentes del sistema de diseño (`src/styles/theme.css`, `src/shared/ui`) y flujos ágiles tanto para equipos de trabajo como para familias.

---

## 🔥 Issue 1 (PRIORIDAD 1 - URGENTE): Refactorización UX/UI del Frontend con Prototipos por Pantalla, Textos Cortos y Alertas Amigables

### Objetivo
Rediseñar y refactorizar el frontend para que sea directo, rápido y sin vueltas. Cada una de las 6 pantallas principales debe contar primero con su prototipo visual (escritorio y móvil) antes de su integración definitiva.

### Estructura de Navegación (Títulos de 1 sola palabra)
1. **`Inicio`**: Resumen de Cajas (Caja Principal, Cajas Individuales y Total Organización), botón **`+ Gasto rápido`** y actividad reciente.
2. **`Movimientos`**: Vista resumida y detallada de ingresos/egresos con filtros y paginación.
3. **`Ingresos`**: Sueldos automáticos y cuentas por cobrar de clientes.
4. **`Deudas`**: (Reemplaza el label *"Deudas Pro"*). Cuentas a pagar, gastos fijos, débito automático y reposición en el detalle.
5. **`Eventos`**: Viajes, fiestas o visitas con gastos agrupados, comprobantes y aprobación por check (`OK`).
6. **`Equipo`**: Integrantes, invitación rápida por enlace y permiso directo en la misma fila (`Admin` | `Cargar y ver` | `Solo ver`).

### Reglas de UX/UI, Código y Rendimiento
- **Cero textos largos:** Etiquetas cortas y directas; eliminar párrafos explicativos extensos en todas las pantallas.
- **Avisos de éxito y errores amigables:**
  - Mostrar modales breves o notificaciones claras cuando un registro se guardó exitosamente (ej. *"Guardado con éxito"*).
  - **Traductor de errores (`formatearErrorAmigable`)**: Jamás mostrar errores técnicos de base de datos, códigos SQL, stack traces o mensajes crudos de red al usuario. Traducir todo a mensajes humanos y breves (ej. *"No se pudo guardar. Revisá los datos e intentá de nuevo."*).
- **100% Tokens del Theme:** Prohibido definir colores sueltos por archivo (`#hex`, `slate-*`, etc.). Todo color debe provenir de las variables semánticas del theme en `src/index.css` y `tailwind.config.js`.
- **Reutilización y Protección Anti-Doble Clic:**
  - Reutilizar `Button`, `IconButton`, `Field`, `Input`, `Select`, `Card`, `Badge`, `Modal`, `SegmentedControl`.
  - Incorporar bloqueo automático contra doble clic en `Button` e `IconButton` mientras una acción asíncrona esté en curso.
- **Paginación, Scroll sin Bugs y Responsividad:**
  - Crear componente reutilizable `<Pagination />` en `src/shared/ui`.
  - Un único contenedor de scroll principal sin barras dobles ni bloqueos al cerrar modales o cambiar de pantalla.
  - Responsividad optimizada en móvil (`< 768px`, tarjetas sin scroll horizontal, botones de 44px), tablet y escritorio.

---

## 🔥 Issue 2 (PRIORIDAD 2): Catálogos y Enums Dinámicos desde el Backend (Database-Driven)

### Objetivo
Evitar valores fijos (*hardcodeados*) en los combobox del frontend para que agregar un nuevo medio de pago, estado o tipo de evento requiera únicamente un `INSERT` en la base de datos.

### Especificación
- Crear en el backend la tabla de catálogos del sistema (`catalogos_sistema` / opciones por grupo) con columnas: `id`, `grupo`, `codigo`, `nombre`, `es_default`, `orden`, `activo`.
- Realizar los `INSERT` iniciales en el backend para:
  - **Medios de pago (`medio_pago`):** `Transferencia` (`es_default = true`), `Efectivo`, `QR`, `Tarjeta de Débito`, `Tarjeta de Crédito`, `Cheque`.
  - **Tipos de evento (`tipo_evento`):** `Viaje`, `Visita a Cliente`, `Fiesta / Reunión`, `Otro`.
  - **Estados (`estado_registro`):** `Pendiente`, `Pagado / Cobrado`, `Vencido`, `Parcial`, `Anulado`.
- Crear servicio y hook en el frontend (`useCatalogos`) para poblar automáticamente los selectores (`Select` / `SegmentedControl`) desde el backend.

---

## Issue 3 (PRIORIDAD 3): Unificación en "Organización", Cajas Múltiples (Individuales + Caja Principal) y Gasto Rápido

### Objetivo
Unificar los conceptos de "Hogar" y "Organización" en un único modelo de **Organización** que sirva tanto para un equipo (con Caja Principal) como para una familia/pareja (con cajas individuales y total grupal).

### Especificación
- **Unificación:** Eliminar la dualidad "Crear hogar" / "Crear organización" en `/espacios`. Todo espacio es una **Organización**.
- **Cajas / Cuentas flexibles:**
  - Al crear una caja, permitir marcar **`[x] Es Caja Principal`** y asignar qué integrante la administra actualmente (ej. Fernando).
  - Permitir crear cajas individuales por integrante (ej. *Caja de Edison*, *Caja de Bianca*).
  - En **`Inicio`**, mostrar cuánto hay en cada caja individual, cuál es la Caja Principal y la **suma total de la organización**.
  - Permitir cambiar qué caja es la principal o transferir entre cajas en cualquier momento.
- **Botón `+ Gasto rápido` (Gastos diarios / imprevistos):**
  - Acción rápida desde **`Inicio`** para compras del momento (despensa, esquina, café, farmacia, etc.).
  - Solo pide: *Monto*, *Concepto corto*, *Caja de donde salió* y un check opcional *`[ ] Pedir reposición`*.

---

## Issue 4 (PRIORIDAD 4): Pantalla `Ingresos` (Sueldos Automáticos y Cuentas por Cobrar de Clientes)

### Objetivo
Gestionar en una sola pantalla simple tanto los ingresos fijos que caen automáticamente por fecha como las mensualidades/cuentas por cobrar de clientes.

### Especificación
- **Ingresos automáticos (Sueldos / Fijos):** Se configuran con día de cobro y caja destino; al llegar la fecha se acreditan automáticamente en esa caja.
- **Cuentas por Cobrar (Mensualidades de clientes):**
  - Listado con filtro rápido (*Pendientes*, *Vencidos*, *Cobrados*) y paginación.
  - Al tocar **`[Cobrar]`**, abrir un modal/panel corto con:
    1. **Caja destino:** Preseleccionada la `Caja Principal` (o editable a otra caja).
    2. **Medio de cobro:** Consumido del catálogo del backend, con **`Transferencia`** seleccionado por defecto.
    3. **Nro. de comprobante / transferencia:** Campo de texto **opcional**.
    4. **Adjunto (Foto/PDF):** **Opcional** (no bloquea el cobro).
  - Al confirmar, suma al saldo de la caja elegida, genera el movimiento de caja y muestra aviso amigable de éxito.

---

## Issue 5 (PRIORIDAD 5): Pantalla `Deudas` (Débito Automático por Caja y Reposición en el Detalle)

### Objetivo
Controlar las cuentas a pagar, cuotas y gastos fijos mensuales, permitiendo asignar débitos automáticos a la caja de un integrante y gestionar su reposición directamente desde el detalle de la deuda.

### Especificación
- **Formulario de Deuda Fija / Mensual:**
  - Mantener los campos simples existentes y agregar el check **`[ ] ¿Tiene débito automático?`**.
  - Si es **Sí**, mostrar el selector **`¿De qué caja/cuenta se debita?`** (ej. `Caja de Edison`, permitiendo crear la caja si no existe).
- **Ejecución del Débito Automático:**
  - En la fecha de pago, descontar automáticamente de la caja asignada (`Caja de Edison`) y registrar el movimiento.
- **Reposición directa en el Detalle de `Deudas`:**
  - Dentro del detalle de esa deuda, mostrar claramente: **`Debitado de: Caja de Edison`**.
  - Si la caja debitada no es la Caja Principal, mostrar ahí mismo los botones:
    - **`[Pagar / Reponer]`**: Descuenta de la Caja Principal (con medio de pago `Transferencia` por defecto, Nro. de comprobante opcional y foto opcional).
    - **`[Recibido]`**: El integrante (Edison) confirma que recibió la plata en su cuenta y la reposición queda cerrada.

---

## Issue 6 (PRIORIDAD 6): Pantalla `Eventos` (Viajes, Fiestas y Visitas con Gastos Agrupados y Aprobación por Check)

### Objetivo
Agrupar gastos de un viaje, visita a clientes o fiesta bajo un mismo Evento, con carga de imágenes de comprobantes, revisión por checks y liquidación desde la Caja Principal.

### Especificación
- **Crear Evento:** Nombre (ej. *"Viaje visita cliente"* o *"Fiesta fin de año"*), Tipo (desde catálogo backend), Fecha e **Integrantes involucrados** (ej. Edison y Cristian).
- **Lista de Gastos del Evento:**
  - Carga de cada gasto (combustible, comida, hospedaje, viático) con monto, integrante que pagó/solicita y foto/PDF del comprobante.
  - Tabla con **columna de Check (`[ ]`) por fila** y **`[ ] Seleccionar todo`** en la cabecera, más botón para ver la imagen del comprobante sin salir de la lista.
- **Regla de Aprobación (`Dar OK`):**
  - Ni el creador del gasto ni los integrantes involucrados en ese evento pueden darse el `OK` a sí mismos.
  - Con el **`OK` de 1 solo integrante no involucrado** (o el Admin de la organización), los gastos chequeados quedan aprobados.
- **Transferencia / Liquidación:**
  - Una vez aprobados (`OK`), botón **`[Transferir / Reponer]`** que descuenta de la Caja Principal y registra el envío al integrante correspondiente.

---

## Issue 7 (PRIORIDAD 7): Pantalla `Movimientos`, Permisos en 1 Clic (`Equipo`), Pruebas Unitarias y Escenario QA Real

### Objetivo
Proveer una vista profesional de movimientos con múltiples agrupaciones, simplificar los permisos de equipo y validar todo el sistema con pruebas unitarias y el escenario E2E real.

### Especificación
- **Pantalla `Movimientos`:**
  - Modos de vista: **`Resumido`** (totales de ingresos, egresos, balance y resumen por caja/persona) y **`Detallado`** (lista paginada con todos los datos y visor de comprobante).
  - Filtros combinables: **Por Integrante**, **Por Fecha**, **Por Evento**, **Por Caja** y **Por Tipo (Ingreso / Egreso / Reposición)** + exportación a Excel.
- **Pantalla `Equipo` y Acceso:**
  - Selector de permiso en la misma fila del integrante (sin pantallas de 64 casillas): **`Admin`**, **`Cargar y ver`** (Lectura y Escritura), **`Solo ver`** (Solo Lectura).
  - Invitación rápida por código/enlace con sesión JWT limpia.
- **Pruebas Unitarias y Escenario QA Final (Caso Real):**
  1. **Organización `CaninDevs`** con los 4 integrantes: **Fernando, Nelson, Cristian y Edison**.
  2. **Caja Principal** administrada por **Fernando** + **Caja de Edison**.
  3. **Ingresos:** Ingreso mensual automático que cae en caja + **Cuentas por Cobrar** (mensualidades de clientes) que al cobrarse por transferencia ingresan a la Caja Principal.
  4. **Deudas con Débito Automático:** Gasto de **Servidor** configurado con débito automático de la **Caja de Edison** → Se debita en fecha → En el detalle de `Deudas` figura *"Debitado de Caja de Edison"* → **Fernando** presiona *Reponer* desde Caja Principal → **Edison** presiona *Recibido*.
  5. **Eventos (Viajes / Viáticos):** **Edison y Cristian** crean un evento de viaje con gastos de comida, hospedaje y combustible con fotos → **Fernando** (o **Nelson**) selecciona los checks, revisa las imágenes, da el **`OK`** y transfiere desde la Caja Principal.
  6. **Caso Familiar (Edison y Bianca):** Verificación de cajas individuales (`Caja de Edison` y `Caja de Bianca`) + total grupal de la organización, gastos rápidos de la esquina y préstamos/reposiciones opcionales.
