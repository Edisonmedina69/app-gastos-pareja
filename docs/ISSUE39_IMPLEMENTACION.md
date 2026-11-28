# Inicio de #39 y plan de implementación

La revisión visual actual está en [ISSUE39_PROTOTIPOS.md](ISSUE39_PROTOTIPOS.md): reemplaza la maqueta inicial por las seis composiciones con el shell y componentes reales, y regenera las capturas de pantallas, formularios, comprobantes y estados del flujo.

Esta entrega inicia #39: incorpora la base compartida y seis prototipos navegables antes de integrar las pantallas definitivas. La especificación de las siete prioridades está en [ISSUES_ROADMAP.md](ISSUES_ROADMAP.md); sus apartados 1–7 corresponden a #39–#45.

Documentación consultada: `README.md`, `docs/ARQUITECTURA.md`, `docs/ISSUES_ROADMAP.md`, `docs/ETAPA2_MULTI_ESPACIO.md`, `docs/ETAPA3_TESORERIA.md` y `qa/README.md`, junto con los componentes, tokens y servicios pertinentes. Los documentos históricos ya resumidos en la entrega inicial se conservaron como contexto, sin repetir su exploración.

## Plan técnico

| Issue | Entrega | Dependencias y criterio de cierre |
| --- | --- | --- |
| #39 | Componentes compartidos, textos breves, tokens, avisos, scroll y prototipos | Revisar los seis prototipos en móvil/escritorio e integrar gradualmente las vistas sobre los contratos existentes. No reemplazar rutas funcionales por simulaciones. |
| #40 | Tabla de catálogos, semillas y `useCatalogos` | Servicio en `src/services`, RLS por contexto y consumo sin listas fijas en formularios definitivos. Defaults únicos por grupo y tratamiento de catálogos vacíos/inactivos. |
| #41 | Organización, cajas e ingreso rápido de gastos | Definir migración compatible del hogar: hoy sus tablas y permisos están separados de organización. Reusar apuntes de tesorería; marcar principal por organización/moneda y registrar cambios de saldo mediante operaciones atómicas. |
| #42 | Ingresos fijos y cobro de clientes | Depende de #40 y #41. Idempotencia por periodo y transacción de cobro; número y archivo opcionales. La ejecución automática debe funcionar aunque nadie abra la aplicación. |
| #43 | Débitos y reposiciones en la deuda | Depende de #41 y #42 para calendario/idempotencia. Registrar débito, envío y recepción como estados distintos; preservar auditoría y evitar pagos repetidos. |
| #44 | Eventos y revisión por selección | Depende de catálogos, cajas y comprobantes. Validar en backend que quien aprueba pueda hacerlo, con exclusión de involucrados según la regla acordada. Liquidación atómica de los gastos aprobados. |
| #45 | Movimientos consolidados y permisos simples | Integrar #41–#44; paginar/filtrar en backend al crecer los datos. Mapear los tres permisos visibles a las plantillas existentes sin elevar acceso accidentalmente. Ejecutar QA de equipo y familia. |

Orden: cerrar la base y validar prototipos de #39 → #40 → #41 → #42 → #43 → #44 → #45. Cada etapa conserva aislamiento por espacio, permisos, comprobantes y trazabilidad; las migraciones y su aplicación son entregas separadas del prototipo.

## Implementado en esta entrega

- `Button` e `IconButton` bloquean inmediatamente la reentrada cuando `onClick` devuelve una promesa y mantienen bloqueo/spinner hasta que termina. La referencia evita el segundo clic antes del siguiente render. Tras un rechazo muestran un aviso seguro y permiten reintentar.
- `Pagination` compartida, con límites, estado vacío y controles de 44 px. Historial la usa y ajusta la página visible cuando desaparece la última fila.
- `formatearErrorAmigable` devuelve únicamente mensajes propios: restricciones conocidas, permisos, sesión, conexión o mensaje genérico. `avisarError` y `avisarExito` centralizan avisos; los errores técnicos de formularios, acceso, tesorería, archivos y administración pasan por el traductor.
- Los componentes compartidos modificados y las superficies globales usan colores semánticos. Los avisos del shell usan tokens de fondo, texto, borde e iconos.
- Navegación familiar: `Inicio`, `Deudas`, `Ingresos`, `Movimientos`; mantiene las rutas existentes y los accesos adicionales. Se retiró “Pro” de las vistas de deuda.
- El documento conserva el scroll principal; navegar vuelve al inicio. Los modales restauran el `overflow` previo tras cerrar el último diálogo, contienen el foco y Escape actúa sobre el superior.
- Prototipos de las seis pantallas sobre el shell y componentes reales, con controles locales y datos ficticios aislados de Supabase; las entradas y fixtures de QA quedan fuera del build de producción y las composiciones reutilizables se cargan de forma diferida.

El bloqueo automático requiere **devolver la promesa**: `onClick={() => guardar()}` o `onClick={guardar}`. Un wrapper `onClick={() => { guardar(); }}` no expone su duración. En formularios que envían mediante `onSubmit`, el dominio debe seguir controlando `cargando` y su guarda de envío; esta entrega no sustituye las claves de idempotencia del backend.

## Ver los prototipos

```bash
npx vite --config qa/vite.config.js --port 5175 --strictPort
```

Abrir `/qa/prototipos.html`: Inicio, Movimientos, Ingresos, Deudas, Eventos y Equipo. El shell usa cabecera y barra inferior en móvil/tablet, y navegación lateral desde 1024 px. Todo cambio del prototipo se pierde al recargar; las acciones de cobro, reposición, selección y permisos solo ilustran la interacción. No implementan conciliación, autorización, archivos ni automatizaciones reales. `/qa/controles.html` es una fixture técnica de concurrencia y diálogos.

Capturas a 390, 768 y 1440 px:

| Pantalla | Móvil | Escritorio |
| --- | --- | --- |
| Inicio | [390 px](qa/issue39/inicio-390.png) | [1440 px](qa/issue39/inicio-1440.png) |
| Movimientos | [390 px](qa/issue39/movimientos-390.png) | [1440 px](qa/issue39/movimientos-1440.png) |
| Ingresos | [390 px](qa/issue39/ingresos-390.png) | [1440 px](qa/issue39/ingresos-1440.png) |
| Deudas | [390 px](qa/issue39/deudas-390.png) | [1440 px](qa/issue39/deudas-1440.png) |
| Eventos | [390 px](qa/issue39/eventos-390.png) | [1440 px](qa/issue39/eventos-1440.png) |
| Equipo | [390 px](qa/issue39/equipo-390.png) | [1440 px](qa/issue39/equipo-1440.png) |

## Verificación

`npm run lint`, `npm test` (52 pruebas) y `npm run build`. El build conserva advertencias por tamaño de bundle y antigüedad de Browserslist.

El navegador de Orca permitió inspeccionar el prototipo, pero no dibujó el cuadro solicitado para captura. Se utilizó el fallback Chromium headless ya documentado en [qa/README.md](../qa/README.md):

```bash
QA_URL=http://127.0.0.1:5175 \
PLAYWRIGHT_MODULE=file:///tmp/gastos-playwright/node_modules/playwright/index.mjs \
CHROMIUM_EXECUTABLE=/home/edisonubutun/.cache/ms-playwright/chromium_headless_shell-1255/chrome-headless-shell-linux64/chrome-headless-shell \
node qa/issue39-check.mjs
```

El recibo reproducible está en [resultados.json](qa/issue39/resultados.json): tamaños, ausencia de desborde horizontal, botones de 44 px, gasto de ejemplo, doble clic en ambos botones, recuperación tras rechazo, modales anidados, restauración de foco/scroll y paginación del historial con servicios aislados. No hubo errores de ejecución ni solicitudes a servicios externos. El detector de diseño no encontró incidencias en los componentes revisados.

## Pendiente para cerrar #39

Integrar las seis vistas definitivas después de revisar los prototipos; migrar los colores y textos heredados de todas las pantallas, incluidas las clases de color antiguas del historial y formularios. Reemplazar gradualmente botones HTML y wrappers que no devuelven sus promesas, revisar las guardas de `onSubmit`, probar navegación atrás/adelante y scroll en dispositivos reales, y completar estados vacíos/carga/error de cada pantalla integrada. Las rutas reales de Eventos y Equipo y los flujos financieros nuevos dependen de las siguientes issues; los prototipos no adelantan su implementación de backend.

No se hicieron commits, despliegues ni cambios de base de datos. `docs/ISSUES_ROADMAP.md` ya estaba sin seguimiento al comenzar y se preservó.
