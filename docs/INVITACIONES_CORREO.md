# Invitaciones a la organización por correo

Implementación del 2/12/2026. Función publicada en ControlGastos
(`uyiyhmxezgekntyquksi`), con servidor, puerto y remitente SMTP configurados.
Falta cargar `SMTP_PASSWORD`: la API de Auth devuelve un valor ocultado que Gmail
rechaza (535); se retiró ese valor de los secretos de la función. Auth no se modificó.
El frontend se publica por la integración de GitHub y Vercel al fusionar el PR.

En Equipo → Invitar integrante se puede completar «Correo (opcional)» y elegir
«Cargar y ver» o «Solo ver». Sin correo se conserva el flujo por código/enlace.

La función `invitar-organizacion` crea una invitación de un uso con la RPC
existente, usando la sesión de quien invita. La RPC valida la sesión, el espacio
activo y el permiso `integrantes/invitar`; el rol de servicio se usa únicamente
para preparar el alta en Auth. Los permisos y la vigencia se vuelven a validar
al aceptar. No se agrega una membresía al mandar el correo.

- **Cuenta existente:** recibe `/invitacion#token=…`; ingresa con su cuenta y
  confirma la unión. No se modifica su contraseña ni se inicia sesión por ella.
- **Persona nueva:** Auth genera el alta y un token de verificación. El correo
  abre `/activar-invitacion`, verifica el correo por una acción explícita,
  permite elegir contraseña y continúa a la confirmación de la organización.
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
de este cambio. No requiere migraciones SQL. Reutiliza los secretos del
transporte de avisos: `SMTP_HOST`, `SMTP_PORT` (465 para Gmail), `SMTP_USER`,
`SMTP_PASSWORD`, `SMTP_FROM` (opcional) y `APP_URL` (obligatoria, URL pública
HTTPS de la app). Supabase provee las claves internas de la función. No copiar
contraseñas a archivos del repositorio ni a registros.

La función requiere el JWT del usuario y además lo valida mediante la RPC.
La comprobación remota sin sesión devuelve HTTP 401. La prueba SMTP real no
pudo enviar: falta la contraseña de aplicación real. La aceptación completa se probó
con Auth y RPC reales en el stack local. No se crearon cuentas nuevas ni se
alteraron membresías de producción para probar el alta.

## Verificación realizada

- `npm test`: 104 pruebas, incluidas siete de autorización, entrada inválida,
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

## Respaldo de la limpieza

`respaldo_limpieza_20261202` se eliminó de producción el 2/12/2026 con autorización
del dueño. Antes de borrarlo se verificaron 40 usuarios, 12 espacios y 56
operaciones en el respaldo, sin espacios ni operaciones superpuestos con los
datos actuales y sin funciones, vistas ni claves foráneas externas dependientes.

La eliminación se ejecutó en una transacción `repeatable read`, comparando antes
y después las huellas de todas las tablas públicas y de `auth.users`. Todas
conservaron los mismos datos. El esquema ya no existe; siguen 2 usuarios,
2 espacios (Familia Medina Bernal y CaninDevs (prueba)), 35 movimientos y 5 cajas.
