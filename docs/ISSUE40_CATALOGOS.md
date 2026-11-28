# Issue #40 · Catálogos dinámicos

Los medios de pago, tipos de evento y estados de registro se consultan desde `public.catalogos_sistema`. Los selectores envían el código estable y muestran el nombre del backend. Agregar una opción activa requiere un `INSERT` y actualizar las opciones en la interfaz, sin editar componentes.

## Base de datos

Migración: [20261129140000_catalogos_sistema.sql](../supabase/migrations/20261129140000_catalogos_sistema.sql). Se ordena después de las migraciones existentes de tesorería/comprobantes y requiere el baseline con `sesion_auth_id()` y `es_superadmin()`.

- Tabla con UUID, grupo, código, nombre, default, orden, activo y fecha de creación.
- Unicidad `(grupo,codigo)` y un único default **activo** por grupo mediante índice parcial.
- Índice `(grupo,activo,orden,nombre)` para lectura ordenada.
- Quince semillas con upsert: seis medios, cuatro tipos y cinco estados. Los defaults son `transferencia`, `viaje` y `pendiente`.
- RLS: una sesión vigente puede leer opciones activas; el superadmin puede consultar inactivos mediante su política administrativa. `service_role` dispone de administración privilegiada.
- Se revocan las escrituras directas de `anon` y `authenticated`, incluyendo usuarios con JWT de superadmin. La política administrativa no concede privilegios SQL por sí sola: los cambios se realizan por SQL autorizado o desde un backend privilegiado. No se agrega una clave de servicio al frontend.
- La migración completa usa transacción, `lock_timeout='5s'` y `statement_timeout='60s'`.

Se encontró una incompatibilidad con el objetivo: `gastos`, `gastos_programados` y `deudas_maestras` tenían checks limitados a transferencia/efectivo. Poblar un selector nuevo sin cambiar esos checks habría permitido elegir una opción que la base rechazaría. La migración los reemplaza por un trigger común que valida códigos activos del grupo `medio_pago` al insertar o cambiar el medio. Un registro histórico puede conservar su código aunque se desactive después; no se aceptan nuevas altas con ese código. Se mantienen las políticas y guardas de autorización de esas tablas.

El resultado está incorporado al final de [schema.sql](../supabase/schema.sql). El runner de regresión aplica también la nueva migración antes de comparar el catálogo consolidado; el payload anterior de release y sus hashes no se modifican.

## Servicio, normalización y caché

- `src/services/catalogos.service.js`: `listarCatalogosSistema(grupo)` filtra activos, permite consultar un grupo o todos y ordena por grupo/orden/nombre. Solo esta capa importa el cliente de Supabase.
- `src/shared/lib/catalogos.js`: normaliza datos sin mutarlos, descarta filas incompletas, ordena y entrega opciones `{value,label,esDefault}`. `obtenerDefaultCatalogo` devuelve un código: el default explícito activo o la primera opción activa; devuelve `''` si no hay ninguna.
- `useCatalogos`: expone `catalogos`, `opcionesPorGrupo`, `defaultPorGrupo`, `cargando`, `error` y `refrescar`. Deduplica solicitudes de componentes simultáneos y comparte actualizaciones entre selectores y etiquetas.
- La caché solo vive en memoria y cambia al renovar/cerrar/iniciar sesión o cambiar el contexto de espacio. La clave es una generación opaca; no guarda JWT ni credenciales. Las respuestas anteriores a un refresco no sobrescriben el resultado más reciente.
- `useValorCatalogo` conserva valores de registros existentes. Las altas siguen el default del backend hasta que el usuario elige otra opción.
- `SelectorCatalogo` muestra carga, error amigable, reintento y vacío; no inventa opciones. Un alta sin opciones queda inválida para el formulario. El botón **Actualizar opciones** refresca todas las instancias del mismo contexto. No se requiere Realtime ni una publicación de tablas.

## Formularios integrados

`FormulariosPrototipo` elimina el array de medios y la lista fija de tipos de evento. Cobros, reposiciones, gastos del evento y gasto rápido usan el selector común. El alta de evento guarda el código y muestra el nombre del catálogo. Movimientos agrega el filtro de estado de registro y resuelve los nombres de medios para su lectura.

También se conectan las altas/ediciones reales de deuda y fijo, el pago de fijo, la edición de medio de pago y el gasto manual del inicio familiar. Se conservan alias/cuenta/titular/documento para el código `transferencia`; los nuevos medios no se confunden con ausencia de medio. El gasto con IA utiliza el default cargado en lugar de una opción fija.

Los estados internos de cuotas (`pendiente`/`pagado`), deudas y aprobación de eventos conservan sus reglas de negocio. El catálogo `estado_registro` alimenta el filtro general; insertar una etiqueta no modifica las reglas contables ni concede permisos nuevos.

## Ejemplo de extensión

```sql
insert into public.catalogos_sistema (grupo,codigo,nombre,orden)
values ('medio_pago','billetera_mango','Billetera Mango',70);

insert into public.catalogos_sistema (grupo,codigo,nombre,orden)
values ('tipo_evento','visita_rural','Visita Rural',50);
```

Estos `INSERT` se ejecutan con un rol administrativo autorizado. En la app, **Actualizar opciones** incorpora las filas. Transferencia permanece como default mientras no se cambie `es_default` en la base.

## QA y verificación

Resultado: lint y build correctos, 60 pruebas unitarias aprobadas y 45 verificaciones de navegador con 92 capturas, sin errores de consola ni solicitudes externas. Pasaron el test SQL específico y la regresión completa de etapa 3 con Auth/Storage/Edge local, rollback y equivalencia exacta del esquema. El build conserva las advertencias conocidas de tamaño de bundle y antigüedad de Browserslist.

El store de QA carga sus semillas desde la migración SQL mediante un módulo virtual de Vite. Evita mantener una segunda lista de opciones en los componentes o una copia manual de las semillas. `qa/catalogos.service.js` proporciona el adaptador aislado, incluyendo cambios de contexto y altas administrativas ficticias para las pruebas.

```bash
npm run lint
npm test
npm run build
node qa/issue39-check.mjs
python3 supabase/tests/run_catalogos.py
SKIP_PLAYWRIGHT_E2E=1 bash supabase/tests/run_etapa3.sh
```

`qa/issue39-check.mjs` invoca la prueba de #40. Inserta Billetera Mango y Visita Rural en el servicio de QA, comprueba su aparición y uso en formularios sin cambios de código y conserva Transferencia como default. También valida un nuevo estado, deduplicación/cambio de contexto, error sin SQL expuesto, reintento y catálogo vacío sin un envío válido.

Las pruebas unitarias cubren orden, defaults, grupos, entradas inválidas, inactivos, caché concurrente, respuestas fuera de orden y recuperación. La prueba SQL específica crea un Postgres efímero sin puertos públicos; comprueba semillas, RLS/privilegios, unicidad, medios nuevos en las tablas existentes, historia y rollback. Sus funciones de sesión son fixtures de contrato; la regresión de etapa 3 ejecuta además Auth/Storage/Edge reales en un stack Supabase local, prueba concurrencia y contrasta migraciones, esquema y release.

Capturas adicionales:

- [Medio de pago insertado](qa/issue39/catalogos-medio-dinamico-1440.png).
- [Tipo de evento insertado](qa/issue39/catalogos-tipo-evento-dinamico-1440.png).
- [Estado insertado](qa/issue39/catalogos-estado-dinamico-1440.png).
- [Error amigable](qa/issue39/catalogos-error-amigable-1440.png).
- [Catálogo vacío](qa/issue39/catalogos-vacio-1440.png).

## Rollback y aplicación

[20261129140000_catalogos_sistema.down.sql](../supabase/rollback/20261129140000_catalogos_sistema.down.sql) restaura primero los checks originales y retira triggers, función y tabla en la misma transacción. Si ya existen registros con medios nuevos, aborta completamente para protegerlos; no convierte ni elimina datos. Antes de un rollback real hay que resolver esos registros y las dependencias de migraciones posteriores.

La migración debe aplicarse según el proceso de release antes de desplegar este frontend. Esta entrega prepara y verifica los archivos; **no aplica cambios en producción, no hace commits ni push**. Los nuevos flujos contables y automatizaciones de #41–#45 siguen fuera del alcance.
