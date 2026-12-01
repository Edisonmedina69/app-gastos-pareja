import { formatearErrorAmigable } from "../../../shared/lib/erroresAmigables";
import { useState } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import { Building2, Home, ArrowRight, LogOut } from '../../../shared/ui/Iconos';
import { Button, Field, Input } from '../../../shared/ui';
import { crearOrganizacion, aceptarInvitacion } from '../../../services/espacios.service';
import { crearEspacioPropio, unirseAEspacio } from '../../../services/hogar.service';
import { cerrarSesion } from '../../../services/auth.service';

export default function Espacios({ espacios, seleccionar, errorCarga, refrescar, activo }) {
  const { pathname } = useLocation();
  const navigate = useNavigate();
  const [error, setError] = useState('');
  const [ocupado, setOcupado] = useState(false);
  // El fragmento nunca se copia a localStorage ni a query params; se retiene en memoria si entró por /invitacion#token=...
  const [token, setToken] = useState(() => new URLSearchParams(window.location.hash.slice(1)).get('token') || '');
  const [hogar, setHogar] = useState(false);
  const [unir, setUnir] = useState(false);
  const crear = pathname === '/crear-organizacion';
  const invitacion = pathname === '/invitacion';

  async function enviar(e) {
    e.preventDefault();
    const valores = new FormData(e.currentTarget);
    setOcupado(true); setError('');
    try {
      let resultado;
      if (crear) resultado = await crearOrganizacion(valores.get('nombre'));
      else if (invitacion) resultado = await aceptarInvitacion(token);
      else if (hogar) resultado = await crearEspacioPropio(valores.get('nombre'));
      else resultado = await unirseAEspacio(valores.get('codigo'));
      if (resultado.error) throw resultado.error;
      // Las RPC de espacios devuelven {error} con un texto para el usuario: se muestra como validación.
      if (resultado.data?.error) throw Object.assign(new Error(resultado.data.error), { code: '22023' });
      const id = resultado.data?.espacio_id || resultado.data;
      if (invitacion) {
        setToken('');
        window.history.replaceState(null, '', '/invitacion');
      }
      await seleccionar(id);
      navigate('/');
    } catch (e) { setError(formatearErrorAmigable(e)); }
    finally { setOcupado(false); }
  }

  const formulario = crear || invitacion || hogar || unir;
  return <main className="mx-auto w-full max-w-3xl px-4 py-8 sm:px-8 sm:py-16">
    <div className="flex items-center justify-between gap-4 mb-10">
      <Link to="/espacios" className="inline-flex items-center gap-3 min-h-touch rounded-lg text-foreground focus-visible:outline focus-visible:outline-2 focus-visible:outline-ring"><span aria-hidden="true" className="grid place-items-center w-9 h-9 rounded-xl border border-border bg-card text-primary text-2xl leading-none" style={{ fontFamily: 'var(--font-serif)' }}>Ñ</span><span className="text-lg font-semibold tracking-tight">ÑandeFinanza</span></Link>
      <Button variante="ghost" onClick={() => cerrarSesion()}><LogOut size={16} aria-hidden="true" />Salir</Button>
    </div>
    <h1 className="text-foreground text-[2.25rem] sm:text-[2.75rem] leading-[1.1] tracking-[-0.02em] [text-wrap:balance]" style={{ fontFamily: 'var(--font-serif)' }}>{crear ? 'Crear organización' : invitacion ? 'Unirte a una organización' : hogar ? 'Crear hogar' : unir ? 'Unirte a un hogar' : 'Elegí tu espacio'}</h1>
    <p className="text-muted-foreground mt-3 mb-8 max-w-prose leading-relaxed">{crear ? 'Una organización tiene su propio equipo. Tu hogar sigue disponible.' : invitacion ? 'Pegá el código o abrí el enlace que te compartió un integrante.' : formulario ? 'Organizá tus finanzas familiares en un espacio propio.' : 'Tu cuenta puede participar en hogares y organizaciones. Podés cambiar de espacio cuando quieras.'}</p>
    {(error || errorCarga) && <div role="alert" className="mb-6 flex flex-wrap items-center justify-between gap-3 text-destructive bg-destructive/10 border border-destructive/30 rounded-xl p-4"><span>{error || errorCarga}</span>{errorCarga && <Button variante="ghost" onClick={refrescar}>Reintentar</Button>}</div>}
    {formulario ? <form onSubmit={enviar} className="space-y-6">
      {invitacion ? <Field label="Código de invitación" ayuda="Los códigos vencen a los 7 días.">{props => <Input {...props} required value={token} onChange={e => setToken(e.target.value)} autoComplete="off" spellCheck={false} />}</Field> : unir ? <Field label="Código del hogar">{props => <Input {...props} name="codigo" required autoComplete="off" />}</Field> : <Field label={crear ? 'Nombre de la organización' : 'Nombre del hogar'}>{props => <Input {...props} name="nombre" maxLength={100} required autoComplete="organization" />}</Field>}
      {crear && <div className="border-y border-border py-5 flex flex-wrap gap-x-12 gap-y-3 text-sm text-muted-foreground"><p>Moneda base <strong className="text-foreground">Guaraní · PYG</strong></p><p>Capacidad <strong className="text-foreground">10 integrantes</strong></p></div>}
      <div className="flex flex-wrap gap-3"><Button type="submit" cargando={ocupado}>{crear || hogar ? 'Crear y entrar' : 'Aceptar y entrar'}</Button><Button variante="secondary" onClick={() => { setHogar(false); setUnir(false); navigate('/espacios'); }}>Volver a espacios</Button></div>
    </form> : <>
      <ul className="grid gap-3">
        {espacios.map(espacio => {
          const Icono = espacio.tipo === 'hogar' ? Home : Building2;
          const actual = activo?.id === espacio.id;
          return <li key={espacio.id}><button type="button" disabled={ocupado} aria-current={actual || undefined} onClick={async () => { setOcupado(true); await seleccionar(espacio.id); navigate('/'); }} className={`group flex w-full min-h-touch items-center gap-4 rounded-2xl border bg-card p-4 sm:p-5 text-left text-foreground shadow-[var(--shadow-surface)] transition-colors duration-150 hover:border-primary hover:bg-primary/10 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-ring disabled:opacity-50 disabled:cursor-wait ${actual ? 'border-primary/60' : 'border-border'}`}>
            <span className="grid place-items-center w-12 h-12 shrink-0 rounded-xl bg-primary/10 text-primary"><Icono size={24} aria-hidden="true" /></span><span className="flex-1 min-w-0"><span className="block text-lg font-semibold break-words">{espacio.nombre}</span><span className="text-sm text-muted-foreground">{espacio.tipo === 'hogar' ? 'Hogar' : 'Organización'}{actual && <> · <span className="text-primary">Espacio actual</span></>}</span></span><ArrowRight size={20} className="shrink-0 text-muted-foreground transition-transform duration-200 group-hover:translate-x-1 group-hover:text-primary" aria-hidden="true" />
          </button></li>;
        })}
      </ul>
      {espacios.length === 0 && <p className="py-8 text-muted-foreground">Todavía no tenés espacios. Creá un hogar o usá una invitación para empezar.</p>}
      <div className="flex flex-wrap gap-3 mt-8"><Link className="min-h-touch inline-flex items-center px-4 rounded-xl bg-primary text-primary-foreground font-semibold transition-colors duration-150 hover:bg-primary/90 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-ring" to="/crear-organizacion">Crear organización</Link><Link className="min-h-touch inline-flex items-center px-4 rounded-xl border border-border bg-card text-foreground font-semibold transition-colors duration-150 hover:border-primary hover:bg-primary/10 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-ring" to="/invitacion">Tengo una invitación</Link></div>
      <div className="flex flex-wrap gap-4 mt-6"><Button variante="ghost" onClick={() => setHogar(true)}>Crear un hogar</Button><Button variante="ghost" onClick={() => setUnir(true)}>Unirme a un hogar</Button></div>
    </>}
  </main>;
}
