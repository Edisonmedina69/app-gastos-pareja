# Prototipos de las seis pantallas

La revisión de recetas, tokens físicos y conexión de controladores completos está documentada en [ISSUE39_STACK_Y_LOGICA.md](ISSUE39_STACK_Y_LOGICA.md), junto con las nuevas capturas de formularios y operaciones.

Esta revisión sustituye la primera maqueta por una composición completa sobre el shell real: navegación con iconos, perfil, organización activa, avisos, indicadores, tablas, tarjetas y formularios. Conserva los tokens y el lenguaje visual de la aplicación.

## Abrir y recorrer

Con el servidor de QA del repositorio, abrir `http://127.0.0.1:5175/qa/prototipos.html`:

```bash
npx vite --config qa/vite.config.js --port 5175 --strictPort
```

La navegación lateral aparece desde 1024 px; móvil y tablet usan `HeaderMovil` y la barra inferior con seis accesos. Los avisos se abren desde la campana del encabezado. El selector **Viendo como** permite probar la revisión de eventos y la recepción de Edison.

| Pantalla | Escritorio | Móvil |
| --- | --- | --- |
| Inicio | [1440 px](qa/issue39/inicio-1440.png) | [390 px](qa/issue39/inicio-390.png) |
| Movimientos | [1440 px](qa/issue39/movimientos-1440.png) | [390 px](qa/issue39/movimientos-390.png) |
| Ingresos | [1440 px](qa/issue39/ingresos-1440.png) | [390 px](qa/issue39/ingresos-390.png) |
| Deudas | [1440 px](qa/issue39/deudas-1440.png) | [390 px](qa/issue39/deudas-390.png) |
| Eventos | [1440 px](qa/issue39/eventos-1440.png) | [390 px](qa/issue39/eventos-390.png) |
| Equipo | [1440 px](qa/issue39/equipo-1440.png) | [390 px](qa/issue39/equipo-390.png) |

También hay capturas de todas las pantallas a 768 px en la misma carpeta.

## Detalles y estados abiertos

| Flujo | Escritorio | Móvil |
| --- | --- | --- |
| Nueva caja y principal | [Abrir](qa/issue39/nueva-caja-1440.png) | [Abrir](qa/issue39/nueva-caja-390.png) |
| Gasto rápido | [Abrir](qa/issue39/gasto-rapido-1440.png) | [Abrir](qa/issue39/gasto-rapido-390.png) |
| Gasto por voz/texto/foto | [Abrir](qa/issue39/gasto-ia-1440.png) | [Abrir](qa/issue39/gasto-ia-390.png) |
| Resumen de movimientos | [Abrir](qa/issue39/movimientos-resumido-1440.png) | [Abrir](qa/issue39/movimientos-resumido-390.png) |
| Cobrar mensualidad | [Abrir](qa/issue39/cobro-1440.png) | [Abrir](qa/issue39/cobro-390.png) |
| Sueldos automáticos | [Abrir](qa/issue39/ingresos-automaticos-1440.png) | [Abrir](qa/issue39/ingresos-automaticos-390.png) |
| Reponer desde principal | [Abrir](qa/issue39/reposicion-1440.png) | [Abrir](qa/issue39/reposicion-390.png) |
| Reposición enviada | [Abrir](qa/issue39/deuda-enviado-1440.png) | [Abrir](qa/issue39/deuda-enviado-390.png) |
| Reposición recibida | [Abrir](qa/issue39/deuda-recibido-1440.png) | [Abrir](qa/issue39/deuda-recibido-390.png) |
| Nueva deuda con débito | [Abrir](qa/issue39/nueva-deuda-1440.png) | [Abrir](qa/issue39/nueva-deuda-390.png) |
| Boleta del evento | [Abrir](qa/issue39/evento-boleta-1440.png) | [Abrir](qa/issue39/evento-boleta-390.png) |
| Involucrado sin permiso de aprobar | [Abrir](qa/issue39/evento-involucrado-1440.png) | [Abrir](qa/issue39/evento-involucrado-390.png) |
| Selección de gastos | [Abrir](qa/issue39/evento-seleccion-1440.png) | [Abrir](qa/issue39/evento-seleccion-390.png) |
| OK por Fernando | [Abrir](qa/issue39/evento-aprobado-1440.png) | [Abrir](qa/issue39/evento-aprobado-390.png) |
| Transferencia realizada | [Abrir](qa/issue39/evento-transferido-1440.png) | [Abrir](qa/issue39/evento-transferido-390.png) |
| Código y enlace de invitación | [Abrir](qa/issue39/invitacion-1440.png) | [Abrir](qa/issue39/invitacion-390.png) |

Las capturas de diálogo usan el viewport real para que el panel y el fondo bloqueado se vean juntos. Las pantallas de contenido usan captura completa para mostrar también lo que queda debajo del pliegue.

## Reutilización real

| Pieza existente | Uso en esta revisión |
| --- | --- |
| `Sidebar`, `HeaderMovil`, `Navegacion` | Shell compartido, tokenizado, con secciones y acciones inyectables; el flujo familiar mantiene sus rutas y servicios de sesión. |
| `Inicio` | Compone `InicioOrganizacion` cuando recibe datos de organización. Reutiliza `calcularSaludFinanciera` y el formato monetario de tesorería para las cajas y métricas. |
| `IngresoMagico` | Componente real, con modal compartido, entrada por dictado cuando el navegador lo permite, texto, foto y resultado confirmable. El intérprete se puede inyectar; la demo usa uno local. |
| `Historial` | Compone la vista de organización con búsqueda, filtros combinables, vista resumida/detallada, exportación real XLSX y `Pagination`. |
| `Ingresos`, `PanelIngresosFijos`, `PanelHistorialIngresos` | Composición de clientes, sueldos y cobros; reutiliza `calcularFechaCobroReal` para días hábiles y `sueldosPendientesDeAcreditar`. |
| `Cuentas`, `TarjetaDeuda`, `ListaGastosFijos`, `ListaPrevisiones` | Tarjetas reales, progreso y desglose de cuotas, fijos y presupuestos; añade el detalle del débito y la reposición. |
| `ComprobanteOrg` | Incorpora una vista reutilizable del documento normalizado, con renglones, fecha, importe y referencia de transferencia. |
| UI compartida | `Button`, `IconButton`, `Field`, `Input`, `Select`, `Modal`, `Badge`, `SegmentedControl`, `Pagination`. |

Las nuevas composiciones viven en `src/features/organizacion/components`; los adaptadores de las pantallas existentes las cargan de forma diferida. `src/prototypes` conserva solo las fixtures, estado de demostración, formularios locales y composición del shell. No se copiaron versiones independientes de las tarjetas ni de los paneles existentes.

## Interacciones y límites

Los flujos locales actualizan el estado: registrar gasto modifica la caja; cobrar cambia el cliente y registra el movimiento; reponer pasa de pendiente a enviado y solo Edison puede confirmar recepción; los gastos del evento requieren OK individual o múltiple antes de transferir. Edison y Cristian no pueden aprobar su propio viaje. Los permisos se cambian en la misma fila y las invitaciones producen código y enlace copiables.

Los datos, importes, fechas, cotizaciones del selector y catálogos son ejemplos locales. El selector de organización cambia el rótulo del shell; el escenario de datos de esta revisión es CaninDevs. Los comprobantes iniciales se representan como tickets de ejemplo sin validez tributaria. Los archivos opcionales se eligen y previsualizan localmente. No se implementan aquí la autorización de backend, el envío de invitaciones, el almacenamiento de archivos, el cron de sueldos ni las migraciones de #40–#45.

## Comprobación

Resultado de esta revisión: lint correcto, 52 pruebas unitarias aprobadas, build correcto y 29 verificaciones de navegador aprobadas, con 69 capturas a 390, 768 y 1440 px. El build conserva las advertencias conocidas de tamaño de bundle y antigüedad de Browserslist. No hubo errores de consola/ejecución ni solicitudes externas en el recorrido aislado.

Ejecutar `npm run lint`, `npm test`, `npm run build` y `node qa/issue39-check.mjs`. El runner acepta `QA_URL`, `PLAYWRIGHT_MODULE` y `CHROMIUM_EXECUTABLE`; si Playwright no está instalado en el proyecto usa la instalación temporal de QA ya existente en esta máquina. Sin esa instalación, seguir la alternativa documentada en [qa/README.md](../qa/README.md).

El navegador de Orca se utilizó para inspeccionar el shell; las capturas usan el fallback Chromium permitido por la documentación de QA. [resultados.json](qa/issue39/resultados.json) registra los resultados funcionales y la ausencia de errores de ejecución o solicitudes a servicios externos. Las pruebas incluyen selección individual/múltiple, bloqueo de involucrados, reposición completa, filtros, exportación XLSX, permisos en fila y las regresiones de doble clic, modales y paginación.
