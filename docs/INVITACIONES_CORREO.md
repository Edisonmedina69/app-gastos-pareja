# Invitaciones a la organización por correo

Implementación del 2/12/2026. Función publicada en ControlGastos
(`uyiyhmxezgekntyquksi`), con servidor, puerto y remitente SMTP configurados.
`SMTP_PASSWORD` fue cargada por el dueño el 2/12/2026. La función ya detecta la
configuración completa y Gmail aceptó un correo de prueba enviado desde el runtime
de Supabase a la cuenta del dueño. No se expuso ni se recuperó la contraseña.
El frontend está publicado mediante el PR #67 y Vercel. Auth no se modificó.

En Equipo → Invitar integrante se puede completar «Correo (opcional)» y elegir
«Cargar y ver» o «Solo ver». Sin correo se conserva el flujo por código/enlace.

La función `invitar-organizacion` crea una invitación de un uso con la RPC
existente, usando la sesión de quien invita. La RPC valida la sesión, el espacio
activo y el permiso `integrantes/invitar`; el rol de servicio se usa únicamente
para preparar el alta en Auth. Los permisos y la vigencia se vuelven a validar
al aceptar. No se agrega una membresía al mandar el correo.

- **Cuenta existente:** recibe `/invitacion#token=…`; ingresa con su cuenta y
  completa nombre, apodo y foto opcional y entra a la organización de la
  invitación. No se modifica su contraseña ni se inicia sesión por ella.
- **Persona nueva:** Auth genera el alta y un token de verificación. El correo
  abre `/activar-invitacion`, verifica el correo por una acción explícita,
  permite elegir contraseña y continúa al perfil inicial. Al guardarlo se acepta
  la invitación y se selecciona automáticamente su organización, sin pedir código
  ni mostrar el selector de espacios.
- **Fallo de Auth o SMTP después de crear el código:** la pantalla informa que
  el correo no salió y conserva el código/enlace. Para una persona nueva hay que
  reintentar el envío con otra invitación. No se informa un éxito falso.

Los tokens van en el fragmento del enlace, no en parámetros de consulta ni en
almacenamiento persistente propio de la app. El token de Auth no se devuelve a
quien invita. La verificación no se ejecuta al cargar la página: evita que un
escáner de enlaces consuma el acceso. Las invitaciones mantienen el modelo de
enlace compartible existente; no quedan restringidas al correo destinatario.

Se usa [generateLink de Supabase](https://supabase.com/docs/reference/javascript/auth-admin-generatelink)
para preparar el alta sin enviar un correo adicional de Auth.

## Publicación

Publicar primero `supabase/functions/invitar-organizacion` y después el frontend
de este cambio. La función se despliega con `--no-verify-jwt`, como comprobantes:
la RPC valida el JWT, la sesión y los permisos antes de crear datos.
No requiere migraciones SQL. Reutiliza los secretos del
transporte de avisos: `SMTP_HOST`, `SMTP_PORT` (465 para Gmail), `SMTP_USER`,
`SMTP_PASSWORD`, `SMTP_FROM` (opcional) y `APP_URL` (obligatoria, URL pública
HTTPS de la app). Supabase provee las claves internas de la función. No copiar
contraseñas a archivos del repositorio ni a registros.

La función requiere el JWT del usuario y además lo valida mediante la RPC.
La comprobación remota sin sesión devuelve HTTP 401. Después de cargar la
contraseña, la función dejó de devolver 503 por configuración incompleta. Gmail
aceptó el correo de prueba enviado desde Supabase a la cuenta del dueño. Esto
comprueba la aceptación SMTP; la llegada a bandeja o spam se confirma en el buzón.
La comprobación usó una función temporal protegida, eliminada al terminar.
La aceptación completa de invitaciones se probó con Auth y RPC reales en el
stack local. No se crearon cuentas nuevas ni se alteraron membresías de producción
para probar el alta.

## Verificación realizada

- `npm test`: 111 pruebas, incluidas siete de autorización, entrada inválida,
  cuentas nuevas/existentes, fallo de envío, CORS y protección de tokens.
- Sin configuración SMTP completa, la función responde 503 antes de crear una
  invitación o cuenta. La interfaz indica que se puede compartir el enlace sin correo.
- `npm run lint`, `npm run build` y
  `npx --yes deno check --no-lock supabase/functions/invitar-organizacion/index.ts`.
- Con el stack local de `qa/movil/levantar_stack.sh` ya levantado:
  `node qa/movil/invitaciones-integracion.mjs`. Usa Auth y RPC reales y sustituye
  el transporte SMTP por captura en memoria. Verifica alta, contraseña, unión,
  cuenta existente, rechazo de invitación por un integrante de lectura y
  reintento del alta pendiente tras un fallo SMTP. Solo
  crea datos sintéticos y los elimina al terminar; no reinicia el stack.
- Revisión visual del prototipo de Ingresos a 390 y 1440 px. Se mantienen las
  cuatro pestañas; «Nueva cuenta por cobrar» está en Por cobrar y «Programar
  ingreso» en Ingresos mensuales. La etiqueta del mes usa la fecha recibida y el
  listado vacío tiene un mensaje. El prototipo conserva su fecha de ejemplo.

## Acceso directo y perfil inicial

El contenedor de `/invitacion` permanece montado mientras se inicia sesión o se
recarga el contexto. Retiene el enlace en memoria y no deriva a la pantalla
«Elegí tu espacio». Primero pide nombre y apodo (obligatorios) y foto opcional;
la foto usa la reducción y validación existentes. Las cuentas existentes ven su
perfil actual y pueden ajustarlo antes de entrar.

Al guardar, la RPC resuelve la organización desde el token. Se selecciona ese
espacio, se guarda el perfil con `actualizar_perfil_org` y se recarga el contexto
antes de entrar al inicio. No se aceptan IDs de organización de la interfaz. Si
falla guardar el perfil, el reintento conserva la membresía ya aceptada sin
consumir otro uso. Los errores de selección o recarga no se consideran éxitos.
El ingreso manual por código también continúa al mismo perfil inicial.

`node qa/movil/invitacion-perfil-e2e.mjs` comprueba con el navegador Orca y Auth/RPC
locales reales: alta desde correo, contraseña, nombre/apodo/foto, entrada directa,
cuenta con otro espacio activo y conservación de la invitación durante el login.
También comprueba reabrir un correo ya verificado mediante «Ya elegí mi contraseña».
Los datos son sintéticos y se eliminan al terminar. No usa ni altera producción.
Las capturas son opcionales con `PERFIL_CAPTURAS=1`; un fallo del renderizador de
Orca al capturar no invalida las comprobaciones funcionales del navegador.

## Respaldo de la limpieza

`respaldo_limpieza_20261202` se eliminó de producción el 2/12/2026 con autorización
del dueño. Antes de borrarlo se verificaron 40 usuarios, 12 espacios y 56
operaciones en el respaldo, sin espacios ni operaciones superpuestos con los
datos actuales y sin funciones, vistas ni claves foráneas externas dependientes.

La eliminación se ejecutó en una transacción `repeatable read`, comparando antes
y después las huellas de todas las tablas públicas y de `auth.users`. Todas
conservaron los mismos datos. El esquema ya no existe; siguen 2 usuarios,
2 espacios (Familia Medina Bernal y CaninDevs (prueba)), 35 movimientos y 5 cajas.
