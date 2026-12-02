/** La organización viene exclusivamente de la RPC que valida el token, nunca de un selector. */
export async function completarInvitacion({ token, perfil, espacioAceptado }, acciones) {
  const nombre = perfil.nombre.trim();
  const apodo = perfil.apodo.trim();
  const validacion = mensaje => Object.assign(new Error(mensaje), { code: '22023' });
  if (!nombre || nombre.length > 80) throw validacion('Ingresá tu nombre, de hasta 80 caracteres.');
  if (!apodo || apodo.length > 40) throw validacion('Elegí un apodo, de hasta 40 caracteres.');
  const comprobarSesion = () => {
    if (!acciones.vigente()) throw validacion('Tu sesión cambió. Volvé a abrir la invitación con tu cuenta.');
  };
  comprobarSesion();
  let id = espacioAceptado;
  if (!id) {
    const r = await acciones.aceptar(token);
    comprobarSesion();
    if (r.error) throw r.error;
    if (r.data?.error) throw validacion(r.data.error);
    id = r.data?.espacio_id;
    if (!id) throw validacion('No se pudo identificar la organización de la invitación.');
    acciones.alAceptar(id);
  }
  if (await acciones.seleccionar(id) === false) throw validacion('No se pudo abrir la organización. Intentá de nuevo.');
  comprobarSesion();
  const guardado = await acciones.guardarPerfil(id, { nombre, apodo, fotoUrl: perfil.foto || null });
  comprobarSesion();
  if (guardado.error) throw guardado.error;
  if (await acciones.refrescar() === false) throw validacion('No se pudo cargar tu perfil. Intentá de nuevo.');
  comprobarSesion();
  return id;
}
