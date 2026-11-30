# Recetas visuales y controladores completos

Esta entrega conecta las pantallas de revisión con los controladores y formularios completos existentes. Sustituye los permisos de lectura fijos y las altas reducidas de deuda y sueldo por los flujos originales, con sus servicios interceptados en el entorno de QA.

## Sistema visual

- `src/index.css`: iluminación superior, sombras de superficie/elevación, curvas de aceleración y animaciones de View Transitions con alternativa sin movimiento.
- `src/shared/ui/recipes.js`: motor declarativo con tipos JSDoc, variantes y defaults; no agrega dependencias. Centraliza las recetas de superficies, botones y estados.
- `Superficie` acepta `default`, `cajaPrincipal`, `destacada`, `sutil` y `alerta`. `Button`/`Boton` acepta `visual="solido|secundario|fantasma|peligro"`, conserva `variante` y el bloqueo asíncrono. `Estado` ofrece tonos financieros semánticos.
- `transicionar` confirma el cambio de React dentro de `document.startViewTransition`, cancela transiciones superpuestas y respeta `prefers-reduced-motion`. Sidebar, navegación móvil y `SegmentedControl` usan el mismo adaptador.
- Eventos usa una barra de selección flotante con `AnimatePresence` y `motion.div`. El desglose de tarjetas conserva los paneles expandibles animados originales.

## Qué se conecta

| Área | Controlador y operaciones |
| --- | --- |
| Deudas | `CuentasHogar`, exportado desde `Cuentas.jsx`: alta/edición, préstamos, tarjetas, flexible, cuotas, compras, abonos, cierre/deshacer cierre, alias/cuenta/titular/documento, fijos, plantillas y presupuestos. Usa los modales y reglas existentes. |
| Débito automático | `ModalDeuda` agrega selección de caja y creación rápida, conservando los tres pasos. Un callback de contexto recibe los datos adicionales después de guardar las cuotas; no agrega columnas inexistentes a las consultas actuales. |
| Reposición | El detalle de Hosting conserva envío desde principal y confirmación exclusiva de Edison. Los controles de las demás deudas se habilitan por propietario y rol del actor. |
| Ingresos | `IngresosHogar` expone sus acciones mediante una composición de contenido. `ModalIngreso` conserva programación, formato monetario, moneda, días hábiles, descuentos manuales/vinculados y edición con historial salarial. Añade caja destino y tasa manual visible. |
| Acreditación | `PanelIngresosFijos` recibe `confirmarRecepcion`, `abrirEdicion` y los permisos reales del controlador. El cobro ejecuta el registro de ingreso, retención y abono de la deuda vinculada. |
| Inicio | Salud individual/grupal derivada de `calcularSaludFinanciera`, aviso del 40%, presupuesto opcional en gasto manual y alerta de exceso en vivo. |
| Tesorería | `PantallaNuevaTransferencia` real con importes de origen/destino, monedas, tasa manual, advertencia de saldo y excepción con motivo. Reutiliza `validarTransferenciaOrg` y `validarTasaBaseOrg`. |
| Movimientos | Conserva filtros, resumen, exportación y paginación; añade edición por servicios de gastos/ingresos y reversión con motivo. `ModalReversionOrg` se extrae del diálogo de tesorería y se usa en ambos lugares, incluyendo sus errores y estado ocupado. |

Fernando se presenta como `admin_hogar`; Nelson y Cristian como miembros con carga; Edison opera como propietario de sus registros. No se fuerza `lectura` para ocultar acciones. El selector de actor también sigue bloqueando la aprobación del viaje a Edison y Cristian.

## Entorno y contratos

`qa/controladores-prototipo.js` prepara los datos compartidos para los servicios aislados de `qa/store.js`. La entrada del prototipo usa `MemoryRouter`: los formularios navegan con las rutas reales sin sustituir la entrada de QA ni abrir pantallas contra producción. Al guardar, el adaptador vuelve a leer las deudas, cuotas, gastos, ingresos, sueldos y presupuestos del almacén utilizado por esos servicios.

Las nuevas asociaciones de caja y débito se guardan como contexto del escenario de QA. Los servicios históricos mantienen sus columnas existentes; no se asumió una migración ya aplicada. Las nuevas operaciones de tesorería, invitaciones y reversión del libro organizativo siguen siendo demostraciones locales; la reversión de tesorería existente conserva su callback de dominio. La persistencia de los nuevos contratos y sus permisos en backend pertenece a las siguientes issues, sin despliegues en esta entrega.

## Evidencia visual

Las capturas generales y los diálogos a 390, 768 y 1440 px están en la [galería de prototipos](ISSUE39_PROTOTIPOS.md). Las capturas adicionales de lógica completa están en `docs/qa/issue39/`:

- [Presupuesto excedido](qa/issue39/gasto-presupuesto-excedido-1440.png).
- [Préstamo completo](qa/issue39/deuda-completa-prestamo-1440.png), [tabla de amortización](qa/issue39/prestamo-tabla-amortizacion-1440.png), [tarjeta](qa/issue39/deuda-completa-tarjeta-1440.png) y [crédito flexible](qa/issue39/deuda-completa-flexible-1440.png).
- [Compra con tarjeta](qa/issue39/tarjeta-compra-1440.png), [abono](qa/issue39/tarjeta-abono-1440.png) y [ciclo e intereses](qa/issue39/tarjeta-ciclo-intereses-1440.png).
- [Medio de pago completo](qa/issue39/medio-pago-cuenta-titular-1440.png), [alta de fijo](qa/issue39/gasto-fijo-completo-1440.png), [pago de fijo](qa/issue39/gasto-fijo-pago-completo-1440.png) y [previsión](qa/issue39/prevision-completa-1440.png).
- [Sueldo con días hábiles y descuento](qa/issue39/ingreso-dias-habiles-descuento-1440.png) e [historial salarial](qa/issue39/historial-salarial-1440.png).
- [Saldo insuficiente](qa/issue39/transferencia-saldo-insuficiente-1440.png) y [cambio de moneda](qa/issue39/transferencia-cambio-usd-1440.png).
- [Edición de monto](qa/issue39/movimiento-editar-monto-1440.png) y [reversión con motivo](qa/issue39/movimiento-reversion-motivo-1440.png).

## Verificación reproducible

Validación final: lint correcto, 54 pruebas unitarias aprobadas, build correcto y 40 verificaciones de navegador con 87 capturas. No hubo errores de consola/ejecución ni solicitudes externas. El build conserva las advertencias conocidas de tamaño de bundle y antigüedad de Browserslist.

```bash
npm run lint
npm test
npm run build
node qa/issue39-check.mjs
```

El último comando incluye `qa/issue39-rich-check.mjs`: comprueba creación de los tres tipos de deuda, amortización, compra, abono, cierre/deshacer cierre, datos bancarios, gasto fijo y su pago, presupuestos, sueldo vinculado, aumento salarial, acreditación y pago automático, transferencia, rechazo de tasa 1 y cambio PYG/USD, edición/reversión de movimientos y las regresiones de eventos/equipo. También comprueba las sombras calculadas y el uso de View Transitions cuando el navegador lo permite. Las fixtures no hacen solicitudes externas.

No se hicieron commits, push, migraciones ni despliegues.
