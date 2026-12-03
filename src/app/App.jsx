import { lazy, Suspense, useMemo, useLayoutEffect } from 'react';
import { Link, useLocation } from 'react-router-dom';
import { Toaster } from 'react-hot-toast';
import { opcionesToaster } from '../shared/lib/avisos';
import { ArrowLeftRight } from '../shared/ui/Iconos';
import { useEspacios } from '../features/espacios/hooks/useEspacios';
import Login from '../features/auth/components/Login';
import RestablecerContrasena from '../features/auth/components/RestablecerContrasena';
import ActivarInvitacion from '../features/auth/components/ActivarInvitacion';
import CambiarContrasena from '../features/auth/components/CambiarContrasena';
import Espacios from '../features/espacios/components/Espacios';
import CompletarInvitacion from '../features/espacios/components/CompletarInvitacion';
import AvisoVersion from '../shared/ui/AvisoVersion';
const HogarApp = lazy(() => import('./HogarApp'));
// Toda organización usa la experiencia unificada aprobada (Inicio, Movimientos, Ingresos, Deudas, Eventos, Equipo).
const OrganizacionApp = lazy(() => import('../features/organizacion/components/OrganizacionApp'));

export default function App() {
  const contexto = useEspacios();
  const { pathname, hash } = useLocation();
  useLayoutEffect(() => { window.scrollTo({ top: 0, behavior: 'instant' }); }, [pathname]);
  const { session, activo, cargando } = contexto;
  const rutaEspacios = ['/espacios', '/crear-organizacion', '/invitacion'].includes(pathname);
  const datosHogar = useMemo(() => activo ? {
    ...activo.perfil, espacio_id: activo.id, espacios: activo.detalle,
    nombre_familia: activo.nombre,
    rol: activo.perfil.rol === 'superadmin' ? 'superadmin' : activo.membresia.rol_plantilla === 'admin' ? 'admin_hogar' : 'miembro',
  } : null, [activo]);
  return <div className="min-h-screen bg-background text-foreground">
    <Toaster position="top-center" toastOptions={opcionesToaster} /><AvisoVersion />
    {pathname === '/activar-invitacion' ? <ActivarInvitacion key={hash} /> : pathname === '/invitacion' ? <CompletarInvitacion {...contexto} /> : pathname === '/restablecer-contrasena' ? <RestablecerContrasena /> : session && pathname === '/cambiar-contrasena' ? <CambiarContrasena session={session} /> : cargando ? <div role="status" className="min-h-screen flex items-center justify-center text-muted-foreground">Cargando tus espacios…</div> : !session ? <Login /> : !activo || rutaEspacios ? <Espacios key={pathname} {...contexto} errorCarga={contexto.error} /> : activo.tipo === 'organizacion' ? <Suspense fallback={<p role="status" className="p-8 text-muted-foreground">Cargando espacio…</p>}>
      <OrganizacionApp key={`${session.user.id}:${activo.id}`} activo={activo} session={session} espacios={contexto.espacios} onSeleccionarEspacio={contexto.seleccionar} onRefrescarEspacios={contexto.refrescar} />
    </Suspense> : <>
      <div className="sticky top-0 z-[60] flex items-center justify-between gap-3 border-b border-border bg-background px-4 py-2 lg:pl-64">
        <span className="text-sm text-muted-foreground truncate">{activo.nombre}</span>
        <Link to="/espacios" className="inline-flex items-center gap-2 min-h-touch shrink-0 px-3 rounded-xl text-primary hover:bg-muted focus-visible:outline focus-visible:outline-2 focus-visible:outline-ring"><ArrowLeftRight size={16} aria-hidden="true" />Cambiar espacio</Link>
      </div>
      <Suspense fallback={<p role="status" className="p-8 text-muted-foreground">Cargando espacio…</p>}>
        <HogarApp key={`${session.user.id}:${activo.id}`} session={session} datosHogar={datosHogar} />
      </Suspense>
    </>}
  </div>;
}
