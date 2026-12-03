# Verificación de interfaz aislada

Los prototipos de #39 se abren en `/qa/prototipos.html` con este mismo servidor.
El plan, las capturas y el comando para probarlos están en
[ISSUE39_IMPLEMENTACION.md](../docs/ISSUE39_IMPLEMENTACION.md).

Este servidor sustituye `useHogar` y los servicios por datos sintéticos en
`sessionStorage`. Bloquea la carga del cliente de Supabase y no necesita `.env`.
No está conectado al `vite.config.js` de la aplicación ni al build de producción.
El mock sirve para comprobar la interfaz; no prueba contratos ni permisos reales
de Supabase.

```bash
npx vite --config qa/vite.config.js --port 5173
npx vite --config qa/vite.config.js --mode before --port 5174
```

El modo `before` sirve las fuentes del commit `bac4f70`, manteniendo las mismas
fixtures. Abrir ambos servidores con `orca tab create --url ... --json` y usar sus
IDs para ejecutar la prueba en el navegador de Orca:

```bash
QA_BROWSER_PAGE=<pagina-5173> QA_BEFORE_PAGE=<pagina-5174> python3 qa/browser-check.py 390
QA_BROWSER_PAGE=<pagina-5173> QA_BEFORE_PAGE=<pagina-5174> python3 qa/browser-check.py 768
QA_BROWSER_PAGE=<pagina-5173> QA_BEFORE_PAGE=<pagina-5174> python3 qa/browser-check.py 1440
```

`ORCA_CLI_COMMAND` selecciona la CLI instalada por Orca. El script guarda las
comprobaciones y capturas en `docs/qa`. Las confirmaciones y los prompts cortos se
aceptan mediante un stub del navegador durante esta prueba. Los formularios se
rellenan por eventos DOM reales de React y se envían con validación HTML.

La edición y eliminación de gastos e ingresos en la tabla y la lista se verifican
con `python3 qa/browser-ledger-check.py` (las mismas variables de páginas).

Para la revisión adicional de tipografía, contraste con axe-core, navegación y
visibilidad por rol:

```bash
npm pack axe-core --pack-destination /tmp --silent
# Sustituir la versión por la que devuelve el comando anterior.
tar -xOf /tmp/axe-core-4.14.1.tgz package/axe.min.js > qa/axe.min.cjs
QA_BROWSER_PAGE=<pagina-5173> python3 qa/browser-a11y-check.py
rm qa/axe.min.cjs
```

El audit fija la opacidad final de las animaciones en la fixture antes de medir
el contraste, porque el navegador embebido puede suspender los cuadros en segundo plano. Se revisan las reglas de contraste de texto; no representa una
certificación de accesibilidad de toda la aplicación.

Para renovar las capturas y medir que el shell llene el ancho a 390, 768, 1440 y
1920 px, ejecutar después del flujo CRUD:

```bash
QA_BROWSER_PAGE=<pagina-5173> QA_BEFORE_PAGE=<pagina-5174> python3 qa/browser-layout-check.py 1920
```

Se puede pasar cualquiera de los cuatro anchos o ejecutar sin argumento para
revisarlos todos. Registra medidas en `docs/qa/layout-fluido.json`, verifica que
la tabla no tenga fechas vacías y renueva las capturas de Dashboard, gasto manual
y Libro Mayor. Usa capturas completas para evitar la suspensión de cuadros de
algunas ventanas de Orca en segundo plano.

## Capturas con Chromium headless

Cuando el navegador de Orca no dibuja cuadros para sus capturas, se puede usar
el fallback autorizado de Playwright contra los mismos servidores de QA. No es
una dependencia de la aplicación: instalarlo en una carpeta temporal y señalar
el módulo y el ejecutable de Chromium que ya esté instalado:

```bash
npm install --prefix /tmp/gastos-playwright --no-save playwright
PLAYWRIGHT_MODULE=file:///tmp/gastos-playwright/node_modules/playwright/index.mjs \
CHROMIUM_EXECUTABLE="$HOME/.cache/ms-playwright/chromium_headless_shell-1255/chrome-headless-shell-linux64/chrome-headless-shell" \
node qa/capture-playwright.mjs
```

El script guarda 24 capturas completas: Dashboard anterior/actual, gasto manual
anterior/actual, Libro Mayor y deuda con opciones avanzadas, a los cuatro anchos.
Comprueba fechas no vacías, ancho fluido, ausencia de scroll horizontal, errores
de consola y peticiones externas. El recibo guarda locale y zona horaria.

## Regresión de foco, sesión y reposición

`foco` conserva App, useEspacios, cliente/contexto, servicios y formularios reales;
sustituye únicamente el SDK de Supabase por `foco-sdk.js`, sin transporte de red.
Las acreditaciones/avisos automáticos también se resuelven en memoria sintética.
No necesita `.env` ni cuentas. `foco-antes` reproduce las fuentes del merge
`83d1d626583fdeb0bdd30d48126f615826fce468` con el mismo SDK aislado.

```bash
npx vite --config qa/vite.config.js --mode foco --port 5178 --strictPort
npx vite --config qa/vite.config.js --mode foco-antes --port 5179 --strictPort
node qa/foco-check.mjs
QA_BASE=http://127.0.0.1:5179 QA_ANTES=1 node qa/foco-check.mjs
```

El runner usa `ORCA_CLI_COMMAND`, crea/cierra su pestaña y registra resultados en
`docs/qa/foco-reposicion/`. Ejercita retorno visible, SIGNED_IN/TOKEN_REFRESHED,
conservación del nodo/archivo, logout/cambio de identidad/organización, baja y
revocación, permisos efectivos y reintento con comprobante e idempotencia.
Orca fija `visibilityState=visible`: el retorno se dispara por evento DOM.

Si Orca no dibuja cuadros, el fallback documentado usa las mismas fuentes:

```bash
PLAYWRIGHT_MODULE=file:///tmp/gastos-playwright/node_modules/playwright/index.mjs \
CHROMIUM_EXECUTABLE="$HOME/.cache/ms-playwright/chromium_headless_shell-1255/chrome-headless-shell-linux64/chrome-headless-shell" \
node qa/foco-visual.mjs
```

Genera seis capturas a 390/1440 px y prueba valores de campos, catálogo no
predeterminado y PDF adjunto, sin solicitudes externas. Alterna dos páginas;
Chromium headless las mantiene visibles, por lo que también simula hidden/visible
mediante eventos DOM reales. No reemplaza una prueba manual con Auth real en staging.
Los permisos, caja origen, archivo privado y aislamiento reales de SQL se prueban con
`python3 supabase/tests/run_historicos.py`, que incorpora `reposicion_permisos_test.sql`
en un contenedor efímero sin red y revierte todas las fixtures.

### Auth real aislado

Con Docker, las imágenes `postgres:17` y
`public.ecr.aws/supabase/gotrue:v2.198.0` ya disponibles, Playwright temporal y
Chrome con pantalla (`DISPLAY`), se puede verificar Auth sin credenciales externas:

```bash
PLAYWRIGHT_MODULE=file:///tmp/gastos-playwright/node_modules/playwright/index.mjs \
python3 qa/foco-auth-local.py
```

El runner crea y elimina Postgres/GoTrue locales, usuarios ficticios y secretos
efímeros; no descarga imágenes ni instala dependencias. Usa puertos 5178 y 55881
solo en loopback, red Docker propia sin masquerade y correo noop. El modo
`foco-auth` conserva el SDK y proveedor Auth reales; consultas financieras,
archivos y permisos de UI siguen siendo fixtures sintéticas. Las reglas SQL
se prueban aparte con el runner anterior. No equivale a un E2E financiero en
staging remoto o producción.

`foco-auth-check.mjs` desactiva la emulación de foco de Playwright e intenta observar
hidden/visible reales, sin redefinir `visibilityState` ni disparar esos eventos.
Si Chrome conserva ambas páginas visibles, lo registra como límite de evidencia;
el cambio de espacio se comprueba mediante BroadcastChannel real.
Comprueba borrador/PDF/catálogo, SIGNED_IN, renovación HTTP del token, logout
entre pestañas, cambio directo de identidad y cambio de espacio. La evidencia
se guarda en `docs/qa/foco-reposicion/auth-real-local.{json,png}`, sin tokens.
