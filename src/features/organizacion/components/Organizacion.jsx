import { suscribirCambiosEspacio } from '../../../services/hogar.service';
import styles from "./organizacion.module.css";
import { Monto } from "../../../shared/ui/Monto";
import { formatearErrorAmigable } from "../../../shared/lib/erroresAmigables";
import { useCallback, useEffect, useMemo, useState } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import { ArrowLeftRight, Building2, Copy, Users, Wallet } from '../../../shared/ui/Iconos';
import { Button, Field, Input, Select, Modal } from '../../../shared/ui';
import { actualizarMiembro, crearInvitacion, listarIntegrantes, listarInvitaciones, listarPermisos, revocarInvitacion, salirDeEspacio, vigenciaContexto } from '../../../services/espacios.service';
import { crearCuentaOrg, listarApuntesCuentaOrg, listarMovimientosSociosOrg, listarOperacionesOrg, listarReporteSociosOrg, listarSaldosCuentasOrg, registrarMovimientoSocioOrg, registrarPagoPersonalSocioOrg, revertirOperacionOrg, transferirOrg } from '../../../services/tesoreria.service';
import { puedeRevertirOperacionOrg } from '../lib/tesoreria';
import { PantallaDetalleCuenta, PantallaNuevaCuenta, PantallaNuevaTransferencia, VistaCuentas, VistaSocios } from './TesoreriaOrg';
const roles = {
  admin: 'Administrador',
  miembro: 'Miembro',
  contador: 'Contador',
  lectura: 'Lectura'
};
const recursos = ['finanzas', 'gastos', 'ingresos', 'cuentas', 'socios', 'catalogos', 'recurrencias', 'integrantes'];
const acciones = ['ver', 'crear', 'editar', 'anular', 'pagar', 'cobrar', 'configurar', 'invitar'];
const nombres = {
  finanzas: 'Finanzas',
  gastos: 'Gastos',
  ingresos: 'Ingresos',
  cuentas: 'Cuentas',
  socios: 'Socios',
  catalogos: 'Catálogos',
  recurrencias: 'Recurrencias',
  integrantes: 'Integrantes'
};
export default function Organizacion({
  activo,
  refrescarEspacios
}) {
  const {
    pathname
  } = useLocation();
  const navigate = useNavigate();
  const [datos, setDatos] = useState({
    miembros: [],
    permisos: [],
    invitaciones: [],
    cuentas: [],
    apuntesCuenta: [],
    operaciones: [],
    reporteSocios: [],
    movimientosSocios: []
  });
  const [error, setError] = useState('');
  const [mensaje, setMensaje] = useState('');
  const [cargando, setCargando] = useState(true);
  const [ocupado, setOcupado] = useState(false);
  const [token, setToken] = useState(null);
  const [confirmar, setConfirmar] = useState(null);
  const esAdmin = activo.membresia.rol_plantilla === 'admin';
  const propios = datos.permisos.filter(p => p.miembro_id === activo.membresia.id);
  const tiene = (recurso, accion) => propios.some(p => p.recurso === recurso && p.accion === accion && p.permitido);
  const puedeVerFinanzas = tiene('finanzas', 'ver');
  const puedeVerCuentas = puedeVerFinanzas && tiene('cuentas', 'ver');
  const puedeCrearCuenta = tiene('cuentas', 'crear');
  const puedeTransferir = tiene('cuentas', 'pagar') && tiene('cuentas', 'cobrar');
  const puedeRevertir = operacion => puedeRevertirOperacionOrg(operacion, propios);
  const puedeVerSocios = puedeVerFinanzas && tiene('socios', 'ver');
  const puedePagarGasto = tiene('gastos', 'pagar');
  const puedeOperarSocios = tiene('cuentas', 'pagar') && tiene('socios', 'pagar');
  const puedeInvitar = tiene('integrantes', 'invitar');
  const editandoMiembroId = pathname.match(/^\/org\/integrantes\/([^/]+)$/)?.[1];
  const miembro = datos.miembros.find(m => m.id === editandoMiembroId);
  const invitando = pathname === '/org/invitaciones/nueva';
  const integrantes = pathname === '/org/integrantes';
  const enCuentas = pathname === '/org/cuentas';
  const enNuevaCuenta = pathname === '/org/cuentas/nueva';
  const cuentaDetalleId = !enNuevaCuenta ? pathname.match(/^\/org\/cuentas\/([^/]+)$/)?.[1] : null;
  const enNuevaTransferencia = pathname === '/org/transferencias/nueva';
  const enSocios = pathname === '/org/socios';
  const cargar = useCallback(async () => {
    const esVigente = vigenciaContexto();
    const [miembros, permisos, invitaciones] = await Promise.all([listarIntegrantes(activo.id), listarPermisos(activo.id), esAdmin ? listarInvitaciones(activo.id) : Promise.resolve({
      data: []
    })]);
    if (miembros.error || permisos.error || invitaciones.error) {
      throw miembros.error || permisos.error || invitaciones.error;
    }
    const listaPermisos = permisos.data || [];
    const propiosActuales = listaPermisos.filter(p => p.miembro_id === activo.membresia.id);
    const verFin = propiosActuales.some(p => p.recurso === 'finanzas' && p.accion === 'ver' && p.permitido);
    const verCtas = verFin && propiosActuales.some(p => p.recurso === 'cuentas' && p.accion === 'ver' && p.permitido);
    const verSoc = verFin && propiosActuales.some(p => p.recurso === 'socios' && p.accion === 'ver' && p.permitido);
    const [cuentasRes, operacionesRes, sociosRes, movSociosRes, apuntesRes] = await Promise.all([verCtas ? listarSaldosCuentasOrg(activo.id) : Promise.resolve({
      data: []
    }), verCtas || verSoc ? listarOperacionesOrg(activo.id) : Promise.resolve({
      data: []
    }), verSoc ? listarReporteSociosOrg(activo.id) : Promise.resolve({
      data: []
    }), verSoc ? listarMovimientosSociosOrg(activo.id) : Promise.resolve({
      data: []
    }), verCtas && cuentaDetalleId ? listarApuntesCuentaOrg(activo.id, cuentaDetalleId) : Promise.resolve({
      data: []
    })]);
    const errTesoreria = cuentasRes.error || operacionesRes.error || sociosRes.error || movSociosRes.error || apuntesRes.error;
    if (errTesoreria) throw errTesoreria;
    if (!esVigente()) return null;
    return {
      miembros: miembros.data || [],
      permisos: listaPermisos,
      invitaciones: invitaciones.data || [],
      cuentas: cuentasRes.data || [],
      operaciones: operacionesRes.data || [],
      reporteSocios: sociosRes.data || [],
      movimientosSocios: movSociosRes.data || [],
      apuntesCuenta: apuntesRes.data || []
    };
  }, [activo.id, activo.membresia.id, esAdmin, cuentaDetalleId]);
  useEffect(() => {
    let vigente = true;
    cargar().then(d => {
      if (vigente && d) {
        setDatos(d);
        setCargando(false);
      }
    }).catch(e => {
      if (vigente) {
        setError(formatearErrorAmigable(e));
        setCargando(false);
      }
    });
    return () => {
      vigente = false;
    };
  }, [cargar, pathname]);
  useEffect(()=>{
    let vigente=true;
    const cancelar=suscribirCambiosEspacio(activo.id,()=>{cargar().then(d=>{if(vigente&&d)setDatos(d);}).catch(e=>{if(vigente)setError(formatearErrorAmigable(e));});});
    return()=>{vigente=false;cancelar();};
  },[activo.id,cargar]);
  async function ejecutar(fn, exito) {
    setOcupado(true);
    setError('');
    setMensaje('');
    try {
      const resultado = await fn();
      if (resultado?.error) throw resultado.error;
      const nuevos = await cargar();
      if (nuevos) setDatos(nuevos);
      if (exito) setMensaje(exito);
      return resultado?.data ?? true;
    } catch (e) {
      setError(formatearErrorAmigable(e));
      throw e;
    } finally {
      setOcupado(false);
    }
  }
  async function invitar(e) {
    e.preventDefault();
    const valores = new FormData(e.currentTarget);
    try {
      await ejecutar(async () => {
        const r = await crearInvitacion(activo.id, valores.get('rol'), Number(valores.get('usos')));
        if (!r.error) setToken(r.data[0]);
        return r;
      }, 'Invitación creada. Copiá el código o enlace antes de salir de esta pantalla.');
    } catch {
      /* error ya expuesto en estado */
    }
  }
  async function guardarPermisos(e) {
    e.preventDefault();
    const campos = new FormData(e.currentTarget);
    const permisos = recursos.flatMap(recurso => acciones.map(accion => ({
      recurso,
      accion,
      permitido: campos.has(`${recurso}.${accion}`)
    })));
    try {
      await ejecutar(() => actualizarMiembro(activo.id, miembro.id, {
        permisos
      }), 'Permisos guardados. El cambio ya está activo.');
    } catch {
      /* error ya expuesto en estado */
    }
  }
  async function copiar(texto) {
    try {
      await navigator.clipboard.writeText(texto);
      setMensaje('Copiado. Compartilo con la persona que vas a invitar.');
    } catch {
      setError('No pudimos copiar. Seleccioná el código y copialo manualmente.');
    }
  }
  const operacionesPorId = useMemo(() => new Map(datos.operaciones.map(o => [o.id, o])), [datos.operaciones]);
  const listaMiembros = <ul className={styles.lista}>
      {datos.miembros.map(m => <li key={m.id} className={styles.fila}>
          <div className={styles.concepto}>
            <p className={styles.nombre}>
              {m.nombre}
              {m.usuario_id === activo.perfil.id ? ' (vos)' : ''}
            </p>
            <p className={styles.meta}>
              {roles[m.rol_plantilla]}
              {!m.activo && ' · Inactivo'}
            </p>
          </div>
          {esAdmin && <Link to={`/org/integrantes/${m.id}`} className={styles.enlace}>
              Gestionar
            </Link>}
        </li>)}
    </ul>;
  const navItems = [['/org/resumen', 'Resumen', pathname === '/org/resumen' || pathname === '/'], ...(puedeVerCuentas ? [['/org/cuentas', 'Cuentas', pathname.startsWith('/org/cuentas') || pathname.startsWith('/org/transferencias')]] : []), ...(puedeVerSocios ? [['/org/socios', 'Socios', pathname.startsWith('/org/socios')]] : []), ['/org/integrantes', 'Integrantes', pathname.startsWith('/org/integrantes')]];
  return <main className={styles.pagina}>
      <header className={styles.barra}>
        <div className={styles.concepto}>
          <h1 className={styles.tituloPagina}>{activo.nombre}</h1>
          <p className={styles.meta}>Organización · Guaraní (PYG) · Hasta 10 integrantes</p>
        </div>
        <Building2 className={styles.silenciado} size={32} aria-hidden="true" />
      </header>

      <nav aria-label="Organización" className={styles.navegacion}>
        {navItems.map(([ruta, texto, activa]) => <Link key={ruta} to={ruta} aria-current={activa ? 'page' : undefined} className={"" + " " + styles.enlace + " " + (activa ? styles.enlaceActivo : styles.silenciado)}>
            {texto}
          </Link>)}
        {puedeInvitar && <Link to="/org/invitaciones/nueva" aria-current={invitando ? 'page' : undefined} className={"" + " " + styles.enlace + " " + (invitando ? styles.enlaceActivo : styles.silenciado)}>
            Invitar integrantes
          </Link>}
      </nav>

      {error && <p role="alert" className={styles.error}>
          {error}
        </p>}
      {mensaje && <p role="status" className={styles.exito}>
          {mensaje}
        </p>}

      {cargando ? <p role="status" className={styles.ayuda}>
          Cargando organización y tesorería…
        </p> : enNuevaCuenta ? <PantallaNuevaCuenta miembros={datos.miembros} alCrear={payload => ejecutar(() => crearCuentaOrg(activo.id, payload), 'Cuenta creada en cero.')} /> : cuentaDetalleId ? <PantallaDetalleCuenta cuenta={datos.cuentas.find(c => c.id === cuentaDetalleId)} apuntes={datos.apuntesCuenta} operacionesPorId={operacionesPorId} puedeTransferir={puedeTransferir} puedeRevertir={puedeRevertir} alRevertir={payload => ejecutar(() => revertirOperacionOrg(activo.id, payload), 'Operación revertida.')} /> : enNuevaTransferencia ? <PantallaNuevaTransferencia cuentas={datos.cuentas} alTransferir={payload => ejecutar(() => transferirOrg(activo.id, payload), 'Transferencia contabilizada.')} /> : enCuentas ? <VistaCuentas cuentas={datos.cuentas} puedeCrearCuenta={puedeCrearCuenta} puedeTransferir={puedeTransferir} /> : enSocios ? <VistaSocios espacioId={activo.id} reporteSocios={datos.reporteSocios} cuentas={datos.cuentas} miembros={datos.miembros} operaciones={datos.operaciones} movimientosSocios={datos.movimientosSocios} miembroActualId={activo.membresia.id} puedePagarGasto={puedePagarGasto} puedeOperarSocios={puedeOperarSocios} puedeRevertir={puedeRevertir} alRegistrarPagoPersonal={payload => ejecutar(() => registrarPagoPersonalSocioOrg(activo.id, payload), 'Pago personal del socio contabilizado.')} alRegistrarMovimientoSocio={payload => ejecutar(() => registrarMovimientoSocioOrg(activo.id, payload), 'Movimiento con socio contabilizado.')} alRevertir={payload => ejecutar(() => revertirOperacionOrg(activo.id, payload), 'Operación revertida.')} /> : invitando ? <section className={styles.paginaFormulario}>
          <h2 className={styles.titulo}>Invitar al equipo</h2>
          <p className={styles.ayuda}>
            El código y el enlace permiten unirse durante 7 días. Podés revocarlos en cualquier momento.
          </p>
          {!puedeInvitar ? <p>No tenés permiso para invitar.</p> : <form onSubmit={invitar} className={styles.grupo}>
              <Field label="Permisos iniciales">
                {props => <Select {...props} name="rol" defaultValue="lectura">
                    {Object.entries(roles).filter(([rol]) => esAdmin || rol === 'lectura').map(([rol, texto]) => <option key={rol} value={rol}>
                          {texto}
                        </option>)}
                  </Select>}
              </Field>
              <Field label="Personas que pueden usar esta invitación" ayuda="Cada aceptación consume un uso.">
                {props => <Input {...props} name="usos" type="number" min="1" max="10" defaultValue="1" required />}
              </Field>
              <Button type="submit" cargando={ocupado}>
                Generar invitación
              </Button>
            </form>}
          {token && <div className={styles.grupo}>
              <p className={styles.nombre}>Guardá esta invitación</p>
              <p className={styles.meta}>
                El código se muestra una sola vez. Vence el{' '}
                {new Date(token.vence_at).toLocaleDateString('es-PY')}.
              </p>
              <Input aria-label="Código generado" value={token.token} readOnly onFocus={e => e.target.select()} />
              <div className={styles.acciones}>
                <Button variante="secondary" onClick={() => copiar(token.token)}>
                  <Copy size={16} aria-hidden="true" />
                  Copiar código
                </Button>
                <Button variante="secondary" onClick={() => copiar(`${window.location.origin}/invitacion#token=${token.token}`)}>
                  Copiar enlace
                </Button>
              </div>
            </div>}
        </section> : editandoMiembroId ? <section className={styles.paginaFormulario}>
          {!esAdmin ? <p>Solo administradores pueden gestionar integrantes.</p> : !miembro ? <p>El integrante ya no está disponible.</p> : <>
              <h2 className={styles.titulo}>Permisos de {miembro.nombre}</h2>
              <p className={styles.ayuda}>
                Aplicá una plantilla o ajustá permisos individuales. Los cambios tienen efecto inmediato.
              </p>
              <div className={styles.acciones}>
                {Object.entries(roles).map(([rol, texto]) => <Button key={rol} variante="secondary" disabled={ocupado} onClick={() => setConfirmar({
            tipo: 'plantilla',
            miembro,
            rol,
            texto: `Aplicar la plantilla ${texto} a ${miembro.nombre} reemplaza sus permisos actuales.`
          })}>
                    Aplicar {texto}
                  </Button>)}
              </div>
              <form key={JSON.stringify(datos.permisos.filter(p => p.miembro_id === miembro.id))} onSubmit={guardarPermisos}>
                <div className={styles.columnasDos}>
                  {recursos.map(recurso => <fieldset key={recurso} className={styles.recursos}>
                      <legend className={styles.nombre}>{nombres[recurso]}</legend>
                      <div className={styles.accionesPermiso}>
                        {acciones.map(accion => <label key={accion} className={styles.checkbox}>
                            <input type="checkbox" name={`${recurso}.${accion}`} className={styles.check} defaultChecked={datos.permisos.some(p => p.miembro_id === miembro.id && p.recurso === recurso && p.accion === accion && p.permitido)} />
                            {accion}
                          </label>)}
                      </div>
                    </fieldset>)}
                </div>
                <div className={styles.accionesFormulario}>
                  <Button type="submit" cargando={ocupado}>
                    Guardar permisos
                  </Button>
                  <Button variante="secondary" onClick={() => navigate('/org/integrantes')}>
                    Volver a integrantes
                  </Button>
                  <Button variante="destructive" disabled={ocupado} onClick={() => setConfirmar({
              tipo: 'activo',
              miembro,
              texto: `${miembro.activo ? 'Desactivar' : 'Reactivar'} a ${miembro.nombre} en esta organización.`
            })}>
                    {miembro.activo ? 'Desactivar integrante' : 'Reactivar integrante'}
                  </Button>
                </div>
              </form>
            </>}
        </section> : integrantes ? <div className={styles.columnasDos}>
          <section>
            <h2 className={styles.titulo}>Integrantes</h2>
            {listaMiembros}
            {!puedeVerFinanzas && !esAdmin && <p className={styles.ayuda}>
                No tenés acceso al equipo. Pedí al administrador que revise tus permisos.
              </p>}
          </section>
          {esAdmin && <section>
              <h2 className={styles.titulo}>Invitaciones</h2>
              {datos.invitaciones.length === 0 ? <p className={styles.ayuda}>
                  No hay invitaciones. Generá una para sumar personas.
                </p> : <ul className={styles.lista}>
                  {datos.invitaciones.map(i => <li key={i.id} className={styles.fila}>
                      <div>
                        <p className={styles.nombre}>
                          {roles[i.rol]} · {i.usos}/{i.max_usos} usos
                        </p>
                        <p className={styles.meta}>
                          {i.revocada_at ? 'Revocada' : new Date(i.vence_at) <= new Date() ? 'Vencida' : `Vence ${new Date(i.vence_at).toLocaleDateString('es-PY')}`}
                        </p>
                      </div>
                      {!i.revocada_at && <Button variante="secondary" disabled={ocupado} onClick={() => setConfirmar({
              tipo: 'revocar',
              id: i.id,
              texto: 'Revocar esta invitación impide nuevas aceptaciones. Las personas que ya se unieron conservan su membresía.'
            })}>
                          Revocar
                        </Button>}
                    </li>)}
                </ul>}
            </section>}
        </div> : <div className={styles.columnasDos}>
          <section className={styles.grupo}>
            <div>
              <Wallet size={32} className={styles.positivo} aria-hidden="true" />
              <h2 className={styles.titulo}>Tesorería y saldos de caja</h2>
              <p className={styles.ayuda}>
                {puedeVerFinanzas ? 'Gestioná cuentas operativas, custodia de socios y transferencias multimoneda PYG/USD/BRL desde cero.' : 'Tu membresía está activa. No tenés permiso para ver finanzas; pedí al administrador que revise tus permisos.'}
              </p>
            </div>
            {puedeVerCuentas && <div className={styles.metricas}>
                <div>
                  <p className={styles.secundario}>Cuentas activas</p>
                  <p className={styles.saldoGrande}>
                    {datos.cuentas.filter(c => c.activa).length}
                  </p>
                </div>
                <div>
                  <p className={styles.secundario}>Caja base histórica</p>
                  <p className={styles.saldoGrande}>
                    {<Monto valor={datos.cuentas.filter(c => c.activa).reduce((acc, c) => acc + Number(c.saldo_base_historico || 0), 0)} moneda={'PYG'} />}
                  </p>
                </div>
                <div>
                  <p className={styles.secundario}>Operaciones</p>
                  <p className={styles.saldoGrande}>{datos.operaciones.length}</p>
                </div>
              </div>}
            <div className={styles.acciones}>
              {puedeVerCuentas && <Link to="/org/cuentas" className={styles.enlaceSecundario}>
                  <Wallet size={16} aria-hidden="true" />
                  Ver cuentas
                </Link>}
              {puedeTransferir && datos.cuentas.filter(c => c.activa).length >= 2 && <Link to="/org/transferencias/nueva" className={styles.enlacePrimario}>
                  <ArrowLeftRight size={16} aria-hidden="true" />
                  Transferir
                </Link>}
              {puedeVerSocios && <Link to="/org/socios" className={styles.enlacePrimario}>
                  <Users size={16} aria-hidden="true" />
                  Reporte de socios
                </Link>}
              {puedeInvitar && <Link to="/org/invitaciones/nueva" className={styles.enlace}>
                  Invitar a una persona
                </Link>}
            </div>
          </section>
          <section>
            <h2 className={styles.titulo}>Integrantes del equipo</h2>
            {listaMiembros}
          </section>
        </div>}

      <footer className={styles.pie}>
        <Button variante="ghost" disabled={ocupado} onClick={() => setConfirmar({
        tipo: 'salir',
        texto: 'Salir de esta organización desactiva solo tu membresía aquí. Tus otros espacios siguen disponibles.'
      })}>
          Salir de esta organización
        </Button>
      </footer>

      {confirmar && <Modal titulo="Confirmar cambio" onClose={() => setConfirmar(null)}>
          <p className={styles.texto}>{confirmar.texto}</p>
          <div className={styles.acciones}>
            <Button variante="destructive" cargando={ocupado} onClick={async () => {
          const cambio = confirmar;
          try {
            await ejecutar(() => cambio.tipo === 'revocar' ? revocarInvitacion(activo.id, cambio.id) : cambio.tipo === 'salir' ? salirDeEspacio(activo.id) : actualizarMiembro(activo.id, cambio.miembro.id, cambio.tipo === 'plantilla' ? {
              plantilla: cambio.rol
            } : {
              activo: !cambio.miembro.activo
            }), 'Cambio guardado.');
            setConfirmar(null);
            if (cambio.tipo === 'salir' || cambio.miembro?.id === activo.membresia.id) {
              await refrescarEspacios();
            }
          } catch {
            /* error ya expuesto */
          }
        }}>
              Confirmar
            </Button>
            <Button variante="secondary" disabled={ocupado} onClick={() => setConfirmar(null)}>
              Cancelar
            </Button>
          </div>
        </Modal>}
    </main>;
}
