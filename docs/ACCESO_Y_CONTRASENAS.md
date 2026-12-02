# Acceso: recuperar y cambiar contraseña

## Qué hace la app

| Flujo | Dónde | Qué pasa |
|---|---|---|
| **Olvidé mi contraseña** | Login → "¿Olvidaste tu contraseña?" | Pide usuario o correo y Supabase Auth envía un enlace que vence en una hora y sirve una sola vez. La respuesta es la misma exista o no la cuenta, así no se revela quién está registrado. Los usuarios internos (`@nandefinanza.com`) no tienen casilla: la app les pide que el administrador les restablezca la contraseña. |
| **Elegir contraseña nueva** | `/restablecer-contrasena` (destino del enlace) | Solo funciona con un enlace de recuperación de esa misma carga (`enlaceInicial.js` lo captura antes de que Supabase limpie la URL). El token se borra de la barra de direcciones. Al guardar se cierran las otras sesiones del usuario. |
| **Cambiar contraseña** | Menú de perfil (celular) o barra lateral → "Cambiar contraseña" (`/cambiar-contrasena`) | Pide la contraseña actual y la comprueba con un cliente sin sesión, sin tocar la sesión abierta. Al cambiarla se cierran las demás sesiones; la de ese dispositivo sigue abierta. |

Reglas: al menos 8 caracteres, letras y números, máximo 72 bytes (límite de bcrypt) y distinta de la actual
(`src/features/auth/lib/contrasena.js`, con tests).

## Configuración pendiente en Supabase (producción)

En Dashboard → **Authentication**:

1. **URL Configuration**
   - Site URL: `https://app-gastos-cyan-six.vercel.app`
   - Redirect URLs: `https://app-gastos-cyan-six.vercel.app/restablecer-contrasena`. Si se quieren probar los
     despliegues de vista previa, agregar también `https://*-edisonmedina69s-projects.vercel.app/restablecer-contrasena`.
2. **SMTP propio** (Emails → SMTP Settings). El servicio de correo incluido en Supabase solo entrega a los
   integrantes del equipo del proyecto y con un límite muy bajo por hora, así que sin SMTP propio los usuarios no
   reciben el enlace. Usar el mismo servidor SMTP de ÑandeKuatia (host, puerto 587, usuario y contraseña de
   aplicación). Remitente sugerido: `ÑandeFinanza <no-responder@…>`. Las credenciales se cargan solo en el panel.
3. **Plantilla "Reset password"** (Emails → Templates): pegar `supabase/templates/recuperar-contrasena.html` (fondo claro, enlace visible y aviso de seguridad, para que los filtros de spam la traten mejor),
   con el asunto "Tu enlace para cambiar la contraseña de ÑandeFinanza".
4. **Contraseñas** (Sign In / Providers → Email): largo mínimo **8**, igual que la app.

## Pruebas

`bash qa/movil/levantar_stack.sh` levanta Supabase local; los correos quedan en Mailpit (`http://127.0.0.1:55624`).
Con la app en `:5177` apuntando al stack, `node qa/movil/acceso-e2e.mjs docs/qa/movil` recorre en un iPhone 13:
el usuario sin correo, el pedido del enlace, el correo inexistente (misma respuesta), elegir una contraseña nueva desde
el enlace (validación, el token no queda en la URL), entrar con la nueva y no con la vieja, reusar el enlace,
`/restablecer-contrasena` sin enlace, cambiarla con la sesión abierta (con la actual incorrecta y la correcta) y
el cierre de las otras sesiones. Resultado: **11 OK**.
