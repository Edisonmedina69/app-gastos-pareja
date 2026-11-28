import styles from "./organizacion.module.css";
import { Monto } from "../../../shared/ui/Monto";
import { obtenerCotizacion } from '../../../services/cotizaciones.service';
import ModalReversionOrg from './ModalReversionOrg';
import { formatearErrorAmigable } from "../../../shared/lib/erroresAmigables";
import { AdjuntarComprobanteOrg, VerComprobanteOrg } from './ComprobanteOrg';
import { useEffect, useMemo, useState } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { ArrowLeft, ArrowLeftRight, Plus, RotateCcw, Wallet } from '../../../shared/ui/Iconos';
import { Badge, Button, Field, Input, Modal, Select } from '../../../shared/ui';
import { MONEDAS_ORG, TIPOS_CUENTA_ORG, TIPOS_OPERACION_ORG,  parsearImporteOrg, validarTasaBaseOrg, validarTransferenciaOrg } from '../lib/tesoreria';
function generarUuid() {
  if (typeof crypto !== 'undefined' && crypto.randomUUID) return crypto.randomUUID();
  return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, c => {
    const r = Math.random() * 16 | 0;
    return (c === 'x' ? r : r & 0x3 | 0x8).toString(16);
  });
}
function hoyIso() {
  const d = new Date();
  const yyyy = d.getFullYear();
  const mm = String(d.getMonth() + 1).padStart(2, '0');
  const dd = String(d.getDate()).padStart(2, '0');
  return `${yyyy}-${mm}-${dd}`;
}
function PantallaFormularioOrg({
  titulo,
  descripcion,
  onVolver,
  resumen,
  children
}) {
  return <section aria-label={titulo} className={styles.paginaFormulario}>
      <header className={styles.acciones}>
        <button type="button" onClick={onVolver} aria-label="Volver" className={styles.volver}>
          <ArrowLeft size={20} />
        </button>
        <div>
          <h2 className={styles.tituloPagina}>{titulo}</h2>
          {descripcion && <p className={styles.meta}>{descripcion}</p>}
        </div>
      </header>
      <div className={styles.grillaFormulario}>
        <div className={styles.contenidoFormulario}>{children}</div>
        <aside aria-label="Resumen del registro" className={styles.resumenFormulario}>
          <h3 className={styles.nombre}>Resumen</h3>
          {resumen}
          <p className={styles.ayuda}>
            Revisá las cajas y los importes antes de confirmar.
          </p>
        </aside>
      </div>
    </section>;
}
export function VistaCuentas({
  cuentas,
  puedeCrearCuenta,
  puedeTransferir
}) {
  const totalesPorMoneda = useMemo(() => {
    const mapa = {
      PYG: 0,
      USD: 0,
      BRL: 0,
      baseTotal: 0
    };
    for (const c of cuentas) {
      if (!c.activa) continue;
      mapa[c.moneda] = (mapa[c.moneda] || 0) + Number(c.saldo || 0);
      mapa.baseTotal += Number(c.saldo_base_historico || 0);
    }
    return mapa;
  }, [cuentas]);
  return <div className={styles.pagina}>
      <div className={styles.barra}>
        <div>
          <h2 className={styles.tituloPagina}>Cuentas de tesorería</h2>
          <p className={styles.ayuda}>
            Todas las cuentas arrancan en cero. El saldo se calcula únicamente desde los apuntes contabilizados.
          </p>
        </div>
        <div className={styles.acciones}>
          {puedeTransferir && cuentas.filter(c => c.activa).length >= 2 && <Link to="/org/transferencias/nueva" className={styles.enlaceSecundario}>
              <ArrowLeftRight size={16} aria-hidden="true" />
              Transferir o cambiar moneda
            </Link>}
          {puedeCrearCuenta && <Link to="/org/cuentas/nueva" className={styles.enlacePrimario}>
              <Plus size={16} aria-hidden="true" />
              Nueva cuenta
            </Link>}
        </div>
      </div>

      <section aria-label="Posición consolidada por moneda" className={styles.metricas}>
        <div>
          <p className={styles.secundario}>Disponible en PYG</p>
          <p className={styles.saldoGrande}>{<Monto valor={totalesPorMoneda.PYG} moneda={'PYG'} />}</p>
        </div>
        <div>
          <p className={styles.secundario}>Disponible en USD</p>
          <p className={styles.saldoGrande}>{<Monto valor={totalesPorMoneda.USD} moneda={'USD'} />}</p>
        </div>
        <div>
          <p className={styles.secundario}>Disponible en BRL</p>
          <p className={styles.saldoGrande}>{<Monto valor={totalesPorMoneda.BRL} moneda={'BRL'} />}</p>
        </div>
        <div>
          <p className={styles.secundario}>Equivalente histórico base (PYG)</p>
          <p className={styles.saldoGrande}>{<Monto valor={totalesPorMoneda.baseTotal} moneda={'PYG'} />}</p>
        </div>
      </section>

      {cuentas.length === 0 ? <section className={styles.vacio}>
          <Wallet size={28} className={styles.silenciado} aria-hidden="true" />
          <h3 className={styles.titulo}>Todavía no hay cuentas registradas</h3>
          <p className={styles.ayuda}>
            Creá las cuentas operativas de banco, billetera, efectivo o las cuentas de custodia empresarial por socio. Todas inician con saldo cero.
          </p>
          {puedeCrearCuenta && <Link to="/org/cuentas/nueva" className={styles.enlacePrimario}>
              <Plus size={16} aria-hidden="true" />
              Crear primera cuenta
            </Link>}
        </section> : <>
          <ul className={styles.tablaMovil}>
            {cuentas.map(c => <li key={c.id} className={styles.registroMovil}>
                <div className={styles.barra}>
                  <div>
                    <Link to={`/org/cuentas/${c.id}`} className={styles.nombre}>
                      {c.nombre}
                    </Link>
                    <p className={styles.meta}>
                      {TIPOS_CUENTA_ORG[c.tipo] || c.tipo}
                      {c.titular_nombre ? ` · ${c.titular_nombre}` : ''}
                      {` · ${c.moneda}`}
                    </p>
                  </div>
                  <p className={styles.importe}>
                    {<Monto valor={c.saldo} moneda={c.moneda} />}
                    {c.moneda !== 'PYG' && <span className={styles.meta}>
                        Base: {<Monto valor={c.saldo_base_historico} moneda={'PYG'} />}
                      </span>}
                  </p>
                </div>
                <div className={styles.pieRegistro}>
                  <span className={styles.meta}>
                    {c.cantidad_movimientos || 0} apuntes
                  </span>
                  <Link to={`/org/cuentas/${c.id}`} className={styles.enlace}>
                    Ver movimientos
                  </Link>
                </div>
              </li>)}
          </ul>

          <div className={styles.tablaEscritorio}>
            <table className={styles.tabla}>
              <thead>
                <tr className={styles.filaTabla}>
                  <th className={styles.celda}>Cuenta</th>
                  <th className={styles.celda}>Tipo / Titular</th>
                  <th className={styles.celda}>Moneda</th>
                  <th className={styles.celdaDerecha}>Saldo actual</th>
                  <th className={styles.celdaDerecha}>Equivalente histórico PYG</th>
                  <th className={styles.celdaDerecha}>Detalle</th>
                </tr>
              </thead>
              <tbody className={styles.lista}>
                {cuentas.map(c => <tr key={c.id} className={styles.filaTabla}>
                    <td className={styles.celda}>
                      <Link to={`/org/cuentas/${c.id}`} className={styles.nombre}>
                        {c.nombre}
                      </Link>
                      {c.referencia && <p className={styles.meta}>{c.referencia}</p>}
                    </td>
                    <td className={styles.celda}>
                      {TIPOS_CUENTA_ORG[c.tipo] || c.tipo}
                      {c.titular_nombre ? ` · ${c.titular_nombre}` : ''}
                      {!c.activa && <Badge tono="warning" className={styles.estado}>Inactiva</Badge>}
                    </td>
                    <td className={styles.celdaNumero}>{c.moneda}</td>
                    <td className={styles.celdaImporte}>
                      {<Monto valor={c.saldo} moneda={c.moneda} />}
                    </td>
                    <td className={styles.celdaImporte}>
                      {<Monto valor={c.saldo_base_historico} moneda={'PYG'} />}
                    </td>
                    <td className={styles.celdaDerecha}>
                      <Link to={`/org/cuentas/${c.id}`} className={styles.enlace}>
                        Ver movimientos ({c.cantidad_movimientos || 0})
                      </Link>
                    </td>
                  </tr>)}
              </tbody>
            </table>
          </div>
        </>}
    </div>;
}
export function PantallaNuevaCuenta({
  miembros,
  alCrear
}) {
  const navigate = useNavigate();
  const [nombre, setNombre] = useState('');
  const [tipo, setTipo] = useState('efectivo');
  const [moneda, setMoneda] = useState('PYG');
  const [titularId, setTitularId] = useState('');
  const [referencia, setReferencia] = useState('');
  const [error, setError] = useState('');
  const [ocupado, setOcupado] = useState(false);
  const miembrosActivos = useMemo(() => miembros.filter(m => m.activo), [miembros]);
  async function enviar(e) {
    e.preventDefault();
    setError('');
    if (!nombre.trim()) {
      setError('Ingresá el nombre de la cuenta.');
      return;
    }
    if (tipo === 'socio' && !titularId) {
      setError('Seleccioná el socio titular de los fondos en custodia.');
      return;
    }
    setOcupado(true);
    try {
      const id = await alCrear({
        nombre: nombre.trim(),
        tipo,
        moneda,
        titularMiembroId: tipo === 'socio' ? titularId : null,
        referencia: referencia.trim() || null
      });
      if (id) navigate(`/org/cuentas/${id}`);else navigate('/org/cuentas');
    } catch (err) {
      setError(formatearErrorAmigable(err));
    } finally {
      setOcupado(false);
    }
  }
  return <PantallaFormularioOrg titulo="Nueva cuenta de organización" descripcion="Cada cuenta opera en una sola moneda y arranca con saldo 0. Para cuentas de tipo socio, representa únicamente fondos de la organización bajo custodia de esa persona (nunca su saldo bancario personal)." onVolver={() => navigate('/org/cuentas')} resumen={<div className={styles.grupoCompacto}>
          <p className={styles.secundario}>
            Cuenta: <strong className={styles.texto}>{nombre.trim() || 'Sin nombre'}</strong>
          </p>
          <p className={styles.secundario}>
            Tipo: <strong className={styles.texto}>{TIPOS_CUENTA_ORG[tipo]}</strong>
          </p>
          <p className={styles.secundario}>
            Moneda: <strong className={styles.texto}>{moneda}</strong>
          </p>
          <p className={styles.secundario}>
            Saldo inicial: <strong className={styles.texto}>{<Monto valor={0} moneda={moneda} />}</strong> (fijo en cero)
          </p>
        </div>}>
      <form onSubmit={enviar} className={styles.paginaFormulario}>
        {error && <p role="alert" className={styles.error}>
            {error}
          </p>}
        <div className={styles.columnasDos}>
          <Field label="Nombre de la cuenta" ayuda="Ej: Caja operativa PYG, Banco Itaú USD o Custodia Ana PYG.">
            {props => <Input {...props} name="nombre" required maxLength={100} value={nombre} onChange={e => setNombre(e.target.value)} placeholder="Ej: Caja operativa PYG" />}
          </Field>
          <Field label="Tipo de cuenta">
            {props => <Select {...props} name="tipo" value={tipo} onChange={e => {
            setTipo(e.target.value);
            if (e.target.value !== 'socio') setTitularId('');
          }}>
                {Object.entries(TIPOS_CUENTA_ORG).map(([clave, etiqueta]) => <option key={clave} value={clave}>
                    {etiqueta}
                  </option>)}
              </Select>}
          </Field>
          <Field label="Moneda de la cuenta" ayuda="La moneda es inmutable una vez creada la cuenta.">
            {props => <Select {...props} name="moneda" value={moneda} onChange={e => setMoneda(e.target.value)}>
                {MONEDAS_ORG.map(m => <option key={m} value={m}>
                    {m === 'PYG' ? 'PYG — Guaraní (base)' : m === 'USD' ? 'USD — Dólar estadounidense' : 'BRL — Real brasileño'}
                  </option>)}
              </Select>}
          </Field>
          {tipo === 'socio' && <Field label="Socio titular en custodia" ayuda="Obligatorio para cuentas de custodia de socio.">
              {props => <Select {...props} name="titular_miembro_id" required value={titularId} onChange={e => setTitularId(e.target.value)}>
                  <option value="">Seleccioná un integrante activo…</option>
                  {miembrosActivos.map(m => <option key={m.id} value={m.id}>
                      {m.nombre}
                    </option>)}
                </Select>}
            </Field>}
          <Field className={styles.completo} label="Referencia o alias (opcional)" ayuda="Número de cuenta, alias o descripción breve (sin contraseñas ni claves).">
            {props => <Input {...props} name="referencia" maxLength={160} value={referencia} onChange={e => setReferencia(e.target.value)} placeholder="Ej: Alias PIX o Nro. de cuenta" />}
          </Field>
        </div>
        <div className={styles.accionesFormulario}>
          <Button type="submit" cargando={ocupado}>
            Crear cuenta en cero
          </Button>
          <Button variante="secondary" disabled={ocupado} onClick={() => navigate('/org/cuentas')}>
            Cancelar
          </Button>
        </div>
      </form>
    </PantallaFormularioOrg>;
}
export function PantallaDetalleCuenta({
  cuenta,
  apuntes,
  operacionesPorId,
  puedeTransferir,
  puedeRevertir,
  alRevertir
}) {
  const navigate = useNavigate();
  const puedeAnular = [...operacionesPorId.values()].some(puedeRevertir);
  const [revertirOp, setRevertirOp] = useState(null);
  const [motivoReversion, setMotivoReversion] = useState('');
  const [idempotenciaRev, setIdempotenciaRev] = useState(() => generarUuid());
  const [errorRev, setErrorRev] = useState('');
  const [ocupado, setOcupado] = useState(false);
  if (!cuenta) {
    return <section className={styles.grupo}>
        <p className={styles.secundario}>La cuenta solicitada no existe o no pertenece a este espacio.</p>
        <Button variante="secondary" onClick={() => navigate('/org/cuentas')}>
          Volver a cuentas
        </Button>
      </section>;
  }
  async function confirmarReversion(e) {
    e.preventDefault();
    if (!motivoReversion.trim()) {
      setErrorRev('Ingresá el motivo de la reversión.');
      return;
    }
    setOcupado(true);
    setErrorRev('');
    try {
      await alRevertir({
        idempotencia: idempotenciaRev,
        operacionId: revertirOp.id,
        motivo: motivoReversion.trim()
      });
      setRevertirOp(null);
      setMotivoReversion('');
      setIdempotenciaRev(generarUuid());
    } catch (err) {
      setErrorRev(formatearErrorAmigable(err));
    } finally {
      setOcupado(false);
    }
  }
  return <div className={styles.pagina}>
      <div className={styles.barra}>
        <div className={styles.acciones}>
          <button type="button" onClick={() => navigate('/org/cuentas')} aria-label="Volver a cuentas" className={styles.volver}>
            <ArrowLeft size={20} />
          </button>
          <div>
            <h2 className={styles.tituloPagina}>{cuenta.nombre}</h2>
            <p className={styles.meta}>
              {TIPOS_CUENTA_ORG[cuenta.tipo] || cuenta.tipo}
              {cuenta.titular_nombre ? ` · Titular: ${cuenta.titular_nombre}` : ''}
              {` · Moneda ${cuenta.moneda}`}
              {cuenta.referencia ? ` · ${cuenta.referencia}` : ''}
            </p>
          </div>
        </div>
        {puedeTransferir && <Link to="/org/transferencias/nueva" className={styles.enlacePrimario}>
            <ArrowLeftRight size={16} aria-hidden="true" />
            Nueva transferencia
          </Link>}
      </div>

      <section className={styles.metricas}>
        <div>
          <p className={styles.secundario}>Saldo calculado ({cuenta.moneda})</p>
          <p className={styles.saldoGrande}>{<Monto valor={cuenta.saldo} moneda={cuenta.moneda} />}</p>
        </div>
        <div>
          <p className={styles.secundario}>Equivalente histórico base (PYG)</p>
          <p className={styles.saldoGrande}>{<Monto valor={cuenta.saldo_base_historico} moneda={'PYG'} />}</p>
        </div>
        <div>
          <p className={styles.secundario}>Apuntes contabilizados</p>
          <p className={styles.saldoGrande}>{cuenta.cantidad_movimientos || 0}</p>
        </div>
      </section>

      <section>
        <h3 className={styles.titulo}>Libro de movimientos de la cuenta</h3>
        <p className={styles.ayuda}>
          Los apuntes contabilizados son inmutables. Para corregir un asiento se registra una reversión referenciada con su motivo.
        </p>
        {apuntes.length === 0 ? <p className={styles.vacio}>
            Esta cuenta aún no registra movimientos. Su saldo parte de 0.
          </p> : <>
            <ul className={styles.tablaMovil}>
              {apuntes.map(a => {
            const op = operacionesPorId.get(a.operacion_id);
            const yaRevertida = op && Array.from(operacionesPorId.values()).some(o => o.reversa_de === op.id);
            const esPositivo = Number(a.importe_firmado) > 0;
            return <li key={a.id} className={styles.registroMovil}>
                    <div className={styles.barra}>
                      <div>
                        <p className={styles.nombre}>
                          {TIPOS_OPERACION_ORG[op?.tipo] || op?.tipo || 'Asiento'}
                        </p>
                        <p className={styles.meta}>
                          {op?.fecha_efectiva || new Date(a.created_at).toLocaleDateString('es-PY')}
                          {` · Tasa ${Number(a.tasa_base).toLocaleString('es-PY', {
                      maximumFractionDigits: 4
                    })}`}
                        </p>
                      </div>
                      <p className={"" + " " + styles.importe + " " + (esPositivo ? styles.positivo : styles.texto)}>
                        {esPositivo ? '+' : ''}
                        {<Monto valor={a.importe_firmado} moneda={cuenta.moneda} />}
                        <span className={styles.meta}>
                          Base: {esPositivo ? '+' : ''}
                          {<Monto valor={a.importe_base_firmado} moneda={'PYG'} />}
                        </span>
                      </p>
                    </div>
                    {op?.motivo && <p className={styles.meta}>{op.motivo}</p>}
                    <div className={styles.pieRegistro}>
                      <div>
                        {yaRevertida && <Badge tono="warning">Revertida</Badge>}
                        {op?.reversa_de && <Badge tono="neutral">Reversa #{String(op.reversa_de).slice(0, 8)}</Badge>}
                      </div>
                      {puedeRevertir(op) && op && op.tipo !== 'reversion' && !yaRevertida && <Button variante="secondary" tamano="sm" onClick={() => {
                  setErrorRev('');
                  setMotivoReversion('');
                  setIdempotenciaRev(generarUuid());
                  setRevertirOp(op);
                }}>
                          <RotateCcw size={14} aria-hidden="true" />
                          Revertir
                        </Button>}
                    </div>
                  </li>;
          })}
            </ul>

            <div className={styles.tablaEscritorio}>
              <table className={styles.tabla}>
                <thead>
                  <tr className={styles.filaTabla}>
                    <th className={styles.celda}>Fecha</th>
                    <th className={styles.celda}>Operación / Motivo</th>
                    <th className={styles.celdaDerecha}>Importe ({cuenta.moneda})</th>
                    <th className={styles.celdaDerecha}>Tasa base</th>
                    <th className={styles.celdaDerecha}>Equivalente base (PYG)</th>
                    {puedeAnular && <th className={styles.celdaDerecha}>Acción</th>}
                  </tr>
                </thead>
                <tbody className={styles.lista}>
                  {apuntes.map(a => {
                const op = operacionesPorId.get(a.operacion_id);
                const yaRevertida = op && Array.from(operacionesPorId.values()).some(o => o.reversa_de === op.id);
                const esPositivo = Number(a.importe_firmado) > 0;
                return <tr key={a.id} className={styles.filaTabla}>
                        <td className={styles.celdaNumero}>
                          {op?.fecha_efectiva || new Date(a.created_at).toLocaleDateString('es-PY')}
                        </td>
                        <td className={styles.celda}>
                          <span className={styles.nombre}>
                            {TIPOS_OPERACION_ORG[op?.tipo] || op?.tipo || 'Asiento'}
                          </span>
                          {yaRevertida && <Badge tono="warning" className={styles.estado}>
                              Revertida
                            </Badge>}
                          {op?.reversa_de && <Badge tono="neutral" className={styles.estado}>
                              Reversa #{String(op.reversa_de).slice(0, 8)}
                            </Badge>}
                          {op?.motivo && <p className={styles.meta}>{op.motivo}</p>}
                        </td>
                        <td className={"" + " " + styles.celdaImporte + " " + (esPositivo ? styles.positivo : styles.texto)}>
                          {esPositivo ? '+' : ''}
                          {<Monto valor={a.importe_firmado} moneda={cuenta.moneda} />}
                        </td>
                        <td className={styles.celdaImporte}>
                          {Number(a.tasa_base).toLocaleString('es-PY', {
                      maximumFractionDigits: 4
                    })}
                        </td>
                        <td className={styles.celdaImporte}>
                          {esPositivo ? '+' : ''}
                          {<Monto valor={a.importe_base_firmado} moneda={'PYG'} />}
                        </td>
                        {puedeAnular && <td className={styles.celdaDerecha}>
                            {puedeRevertir(op) && op && op.tipo !== 'reversion' && !yaRevertida && <Button variante="secondary" tamano="sm" onClick={() => {
                      setErrorRev('');
                      setMotivoReversion('');
                      setIdempotenciaRev(generarUuid());
                      setRevertirOp(op);
                    }}>
                                <RotateCcw size={14} aria-hidden="true" />
                                Revertir
                              </Button>}
                          </td>}
                      </tr>;
              })}
                </tbody>
              </table>
            </div>
          </>}
      </section>

      {revertirOp && <ModalReversionOrg error={errorRev} motivo={motivoReversion} onMotivo={setMotivoReversion} ocupado={ocupado} onClose={() => setRevertirOp(null)} onConfirm={confirmarReversion} />}

    </div>;
}
export function PantallaNuevaTransferencia({
  cuentas,
  alTransferir,
  onClose
}) {
  const navigate = useNavigate();
  const cuentasActivas = useMemo(() => cuentas.filter(c => c.activa), [cuentas]);
  const [origenId, setOrigenId] = useState(() => cuentasActivas[0]?.id || '');
  const [destinoId, setDestinoId] = useState(() => cuentasActivas[1]?.id || '');
  const [importeOrigen, setImporteOrigen] = useState('');
  const [importeDestino, setImporteDestino] = useState('');
  const [tasaOrigenBase, setTasaOrigenBase] = useState('');
  const [tasaDestinoBase, setTasaDestinoBase] = useState('');
  const [tasaConfirmada, setTasaConfirmada] = useState(false);
  useEffect(() => {
    let vigente = true;
    const moneda = cuentasActivas.find(c => c.id === origenId)?.moneda;
    setTasaConfirmada(false);
    if (moneda && moneda !== 'PYG') obtenerCotizacion(moneda, 'PYG').then(t => {
      if (vigente) setTasaOrigenBase(t > 1 ? String(t) : '');
    });
    return () => {
      vigente = false;
    };
  }, [origenId, cuentasActivas]);
  useEffect(() => {
    let vigente = true;
    const moneda = cuentasActivas.find(c => c.id === destinoId)?.moneda;
    if (moneda && moneda !== 'PYG') obtenerCotizacion(moneda, 'PYG').then(t => {
      if (vigente) setTasaDestinoBase(t > 1 ? String(t) : '');
    });
    return () => {
      vigente = false;
    };
  }, [destinoId, cuentasActivas]);
  const [fechaEfectiva, setFechaEfectiva] = useState(hoyIso);
  const [motivo, setMotivo] = useState('');
  const [confirmarSaldoInsuficiente, setConfirmarSaldoInsuficiente] = useState(false);
  const [idempotencia] = useState(() => generarUuid());
  const [error, setError] = useState('');
  const [ocupado, setOcupado] = useState(false);
  const cuentaOrigen = cuentasActivas.find(c => c.id === origenId);
  const cuentaDestino = cuentasActivas.find(c => c.id === destinoId);
  const esCambio = cuentaOrigen && cuentaDestino && cuentaOrigen.moneda !== cuentaDestino.moneda;
  const requiereTasaOrigen = cuentaOrigen && cuentaOrigen.moneda !== 'PYG';
  const requiereTasaDestino = cuentaDestino && cuentaDestino.moneda !== 'PYG' && esCambio;
  const impOrigNum = cuentaOrigen ? parsearImporteOrg(importeOrigen, cuentaOrigen.moneda) : NaN;
  const saldoInsuficiente = cuentaOrigen && Number.isFinite(impOrigNum) && impOrigNum > 0 && Number(cuentaOrigen.saldo || 0) < impOrigNum;
  async function enviar(e) {
    e.preventDefault();
    setError('');
    if ((requiereTasaOrigen || requiereTasaDestino) && !tasaConfirmada) {
      setError('Confirmá explícitamente la tasa manual en PYG antes de registrar una operación en moneda extranjera.');
      return;
    }
    const validacion = validarTransferenciaOrg({
      cuentaOrigen,
      cuentaDestino,
      importeOrigen,
      importeDestino: esCambio ? importeDestino : importeOrigen,
      tasaOrigenBase: requiereTasaOrigen ? Number(tasaOrigenBase) : 1,
      tasaDestinoBase: requiereTasaDestino ? Number(tasaDestinoBase) : cuentaDestino?.moneda === 'PYG' ? 1 : Number(tasaOrigenBase),
      confirmarSaldoInsuficiente,
      motivo
    });
    if (!validacion.valida) {
      setError(validacion.error);
      return;
    }
    setOcupado(true);
    try {
      await alTransferir({
        idempotencia,
        cuentaOrigenId: cuentaOrigen.id,
        cuentaDestinoId: cuentaDestino.id,
        importeOrigen: validacion.importeOrigen,
        importeDestino: validacion.importeDestino,
        fechaEfectiva,
        tasaOrigenBase: validacion.tasaOrigenBase,
        tasaDestinoBase: validacion.tasaDestinoBase,
        fuenteTasa: 'manual_confirmada',
        motivo: motivo.trim() || null,
        confirmarSaldoInsuficiente
      });
      navigate(`/org/cuentas/${cuentaDestino.id}`);
    } catch (err) {
      setError(formatearErrorAmigable(err));
    } finally {
      setOcupado(false);
    }
  }
  return <PantallaFormularioOrg titulo="Nueva transferencia o cambio de moneda" descripcion="Transferencia interna entre cajas sin afectar ingresos ni gastos." onVolver={() => onClose ? onClose() : navigate('/org/cuentas')} resumen={<div className={styles.grupoCompacto}>
          <p className={styles.secundario}>
            Origen:{' '}
            <strong className={styles.texto}>
              {cuentaOrigen ? `${cuentaOrigen.nombre} (${cuentaOrigen.moneda})` : '—'}
            </strong>
          </p>
          <p className={styles.secundario}>
            Destino:{' '}
            <strong className={styles.texto}>
              {cuentaDestino ? `${cuentaDestino.nombre} (${cuentaDestino.moneda})` : '—'}
            </strong>
          </p>
          <p className={styles.secundario}>
            Modalidad:{' '}
            <strong className={styles.texto}>
              {esCambio ? `Cambio de moneda (${cuentaOrigen.moneda} → ${cuentaDestino.moneda})` : 'Transferencia misma moneda'}
            </strong>
          </p>
        </div>}>
      <form onSubmit={enviar} className={styles.paginaFormulario}>
        {error && <p role="alert" className={styles.error}>
            {error}
          </p>}
        <div className={styles.columnasDos}>
          <Field label="Cuenta de origen (salida)">
            {props => <Select {...props} name="cuenta_origen_id" value={origenId} onChange={e => setOrigenId(e.target.value)}>
                {cuentasActivas.map(c => <option key={c.id} value={c.id}>
                    {c.nombre} ({c.moneda}) · {<Monto valor={c.saldo} moneda={c.moneda} />}
                  </option>)}
              </Select>}
          </Field>
          <Field label="Cuenta de destino (entrada)">
            {props => <Select {...props} name="cuenta_destino_id" value={destinoId} onChange={e => setDestinoId(e.target.value)}>
                {cuentasActivas.map(c => <option key={c.id} value={c.id}>
                    {c.nombre} ({c.moneda}) · {<Monto valor={c.saldo} moneda={c.moneda} />}
                  </option>)}
              </Select>}
          </Field>

          <Field label={`Importe de salida (${cuentaOrigen?.moneda || 'PYG'})`}>
            {props => <Input {...props} name="importe_origen" required inputMode="decimal" value={importeOrigen} onChange={e => setImporteOrigen(e.target.value)} placeholder={cuentaOrigen?.moneda === 'PYG' ? 'Ej: 400000' : 'Ej: 100.00'} />}
          </Field>

          {esCambio && <Field label={`Importe acreditado en destino (${cuentaDestino?.moneda})`}>
              {props => <Input {...props} name="importe_destino" required inputMode="decimal" value={importeDestino} onChange={e => setImporteDestino(e.target.value)} placeholder={cuentaDestino?.moneda === 'PYG' ? 'Ej: 750000' : 'Ej: 100.00'} />}
            </Field>}

          {requiereTasaOrigen && <Field label={`Tasa manual confirmada (PYG por 1 ${cuentaOrigen.moneda})`}>
              {props => <Input {...props} name="tasa_origen_base" required inputMode="decimal" value={tasaOrigenBase} onChange={e => setTasaOrigenBase(e.target.value)} placeholder={cuentaOrigen.moneda === 'USD' ? 'Ej: 7500' : 'Ej: 1500'} />}
            </Field>}

          {requiereTasaDestino && <Field label={`Tasa manual confirmada (PYG por 1 ${cuentaDestino.moneda})`}>
              {props => <Input {...props} name="tasa_destino_base" required inputMode="decimal" value={tasaDestinoBase} onChange={e => setTasaDestinoBase(e.target.value)} placeholder={cuentaDestino.moneda === 'USD' ? 'Ej: 7500' : 'Ej: 1500'} />}
            </Field>}

          {(requiereTasaOrigen || requiereTasaDestino) && <label className={styles.checkbox}>
              <input type="checkbox" name="confirmar_tasa_manual" checked={tasaConfirmada} onChange={e => setTasaConfirmada(e.target.checked)} className={styles.check} />
              Confirmo que la tasa en PYG es la real pactada.
            </label>}

          <Field label="Fecha efectiva">
            {props => <Input {...props} name="fecha_efectiva" type="date" required value={fechaEfectiva} onChange={e => setFechaEfectiva(e.target.value)} />}
          </Field>

          <Field label={saldoInsuficiente ? 'Motivo (obligatorio por saldo insuficiente)' : 'Concepto o referencia (opcional)'}>
            {props => <Input {...props} name="motivo" maxLength={300} required={Boolean(saldoInsuficiente)} value={motivo} onChange={e => setMotivo(e.target.value)} placeholder="Ej: Reposición de caja o cambio de divisas" />}
          </Field>

          {saldoInsuficiente && <div role="region" aria-label="Alerta de saldo insuficiente" className={styles.aviso}>
              <p className={styles.advertencia}>
                Saldo insuficiente en {cuentaOrigen.nombre} (disponible:{' '}
                {<Monto valor={cuentaOrigen.saldo} moneda={cuentaOrigen.moneda} />}).
              </p>
              <label className={styles.checkbox}>
                <input type="checkbox" name="confirmar_saldo_insuficiente" checked={confirmarSaldoInsuficiente} onChange={e => setConfirmarSaldoInsuficiente(e.target.checked)} className={styles.check} />
                Autorizo registrar el movimiento con descubierto temporal y dejé constancia del motivo.
              </label>
            </div>}
        </div>

        <div className={styles.accionesFormulario}>
          <Button type="submit" cargando={ocupado}>
            Confirmar transferencia
          </Button>
          <Button variante="secondary" disabled={ocupado} onClick={() => onClose ? onClose() : navigate('/org/cuentas')}>
            Cancelar
          </Button>
        </div>
      </form>
    </PantallaFormularioOrg>;
}
export function VistaSocios({
  espacioId,
  reporteSocios,
  cuentas,
  miembros,
  operaciones,
  movimientosSocios,
  miembroActualId,
  puedePagarGasto,
  puedeOperarSocios,
  puedeRevertir,
  alRegistrarPagoPersonal,
  alRegistrarMovimientoSocio,
  alRevertir
}) {
  const puedeAnular = operaciones.some(puedeRevertir);
  const [modoFormulario, setModoFormulario] = useState(null); // 'pago_personal' | 'reembolso_socio' | 'retiro_socio'
  const [miembroId, setMiembroId] = useState(miembroActualId || '');
  const [cuentaId, setCuentaId] = useState('');
  const [importe, setImporte] = useState('');
  const [tasaBase, setTasaBase] = useState('');
  const [tasaConfirmada, setTasaConfirmada] = useState(false);
  const [fechaEfectiva, setFechaEfectiva] = useState(hoyIso);
  const [motivo, setMotivo] = useState('');
  const [confirmarSaldo, setConfirmarSaldo] = useState(false);
  const [idempotencia, setIdempotencia] = useState(() => generarUuid());
  const [comprobanteId, setComprobanteId] = useState(null);
  const [errorForm, setErrorForm] = useState('');
  const [ocupado, setOcupado] = useState(false);
  const cuentasSocioElegido = useMemo(() => cuentas.filter(c => c.activa && c.tipo === 'socio' && c.titular_miembro_id === miembroId), [cuentas, miembroId]);
  const cuentasEmpresaActivas = useMemo(() => cuentas.filter(c => c.activa), [cuentas]);
  const cuentaSeleccionada = useMemo(() => cuentas.find(c => c.id === cuentaId), [cuentas, cuentaId]);
  const operacionesPorId = useMemo(() => new Map(operaciones.map(o => [o.id, o])), [operaciones]);
  const miembrosPorId = useMemo(() => new Map(miembros.map(m => [m.id, m])), [miembros]);
  function abrirFormulario(modo, socioPreseleccionado = miembroActualId) {
    const mId = socioPreseleccionado || miembros[0]?.id || '';
    setComprobanteId(null);
    setModoFormulario(modo);
    setMiembroId(mId);
    if (modo === 'pago_personal') {
      const cSocio = cuentas.find(c => c.activa && c.tipo === 'socio' && c.titular_miembro_id === mId);
      setCuentaId(cSocio?.id || '');
    } else {
      const cEmp = cuentas.find(c => c.activa && c.tipo !== 'socio') || cuentas.find(c => c.activa);
      setCuentaId(cEmp?.id || '');
    }
    setImporte('');
    setTasaBase('');
    setTasaConfirmada(false);
    setMotivo('');
    setConfirmarSaldo(false);
    setErrorForm('');
    setIdempotencia(generarUuid());
  }
  async function enviarMovimientoSocio(e) {
    e.preventDefault();
    setErrorForm('');
    if (!cuentaSeleccionada) {
      setErrorForm('Seleccioná una cuenta activa.');
      return;
    }
    const imp = parsearImporteOrg(importe, cuentaSeleccionada.moneda);
    if (!Number.isFinite(imp) || imp <= 0) {
      setErrorForm(`Ingresá un importe válido en ${cuentaSeleccionada.moneda}.`);
      return;
    }
    const requiereTasa = cuentaSeleccionada.moneda !== 'PYG';
    if (requiereTasa && !tasaConfirmada) {
      setErrorForm('Confirmá la tasa manual en PYG antes de continuar.');
      return;
    }
    const valTasa = validarTasaBaseOrg(cuentaSeleccionada.moneda, requiereTasa ? Number(tasaBase) : 1);
    if (!valTasa.valida) {
      setErrorForm(valTasa.error);
      return;
    }
    if (!motivo.trim()) {
      setErrorForm('El concepto o motivo es obligatorio.');
      return;
    }
    if (!comprobanteId) {
      setErrorForm('Adjuntá y verificá el comprobante antes de confirmar.');
      return;
    }
    if (ocupado) return;
    setOcupado(true);
    try {
      if (modoFormulario === 'pago_personal') {
        await alRegistrarPagoPersonal({
          idempotencia,
          comprobanteId,
          miembroId,
          cuentaSocioId: cuentaSeleccionada.id,
          importe: imp,
          tasaBase: valTasa.tasa,
          fuenteTasa: 'manual_confirmada',
          fechaEfectiva,
          motivo: motivo.trim()
        });
      } else {
        await alRegistrarMovimientoSocio({
          idempotencia,
          comprobanteId,
          tipo: modoFormulario,
          miembroId,
          cuentaId: cuentaSeleccionada.id,
          importe: imp,
          tasaBase: valTasa.tasa,
          fuenteTasa: 'manual_confirmada',
          fechaEfectiva,
          motivo: motivo.trim(),
          confirmarSaldoInsuficiente: confirmarSaldo
        });
      }
      setModoFormulario(null);
    } catch (err) {
      setErrorForm(formatearErrorAmigable(err));
    } finally {
      setOcupado(false);
    }
  }
  if (modoFormulario) {
    const titulo = modoFormulario === 'pago_personal' ? 'Registrar pago con dinero personal del socio' : modoFormulario === 'reembolso_socio' ? 'Reembolsar deuda al socio desde caja' : 'Registrar retiro personal de socio';
    return <PantallaFormularioOrg titulo={titulo} onVolver={() => setModoFormulario(null)} resumen={<div className={styles.grupoCompacto}>
            <p className={styles.secundario}>
              Operación: <strong className={styles.texto}>{titulo}</strong>
            </p>
            <p className={styles.secundario}>
              Efecto contable:{' '}
              <strong className={styles.texto}>
                {modoFormulario === 'pago_personal' ? 'Custodia neta sin cambio (+financiación y −gasto) y aumenta lo que la empresa debe al socio.' : modoFormulario === 'reembolso_socio' ? 'Reduce caja empresarial y reduce lo que la empresa debe al socio, sin repetir gasto.' : 'Reduce caja empresarial y aumenta lo que el socio debe a la empresa.'}
              </strong>
            </p>
          </div>}>
        <form onSubmit={enviarMovimientoSocio} className={styles.paginaFormulario}>
          {errorForm && <p role="alert" className={styles.error}>
              {errorForm}
            </p>}
          <fieldset disabled={ocupado} className={styles.columnasDos}>
            <Field label="Socio">
              {props => <Select {...props} name="miembro_id" value={miembroId} onChange={e => {
              const nuevoId = e.target.value;
              setComprobanteId(null);
              setMiembroId(nuevoId);
              if (modoFormulario === 'pago_personal') {
                const cSocio = cuentas.find(c => c.activa && c.tipo === 'socio' && c.titular_miembro_id === nuevoId);
                setCuentaId(cSocio?.id || '');
              }
            }}>
                  {miembros.filter(m => m.activo && (puedeOperarSocios || m.id === miembroActualId)).map(m => <option key={m.id} value={m.id}>
                        {m.nombre}
                      </option>)}
                </Select>}
            </Field>

            <Field label={modoFormulario === 'pago_personal' ? 'Cuenta de custodia del socio' : 'Cuenta empresarial de salida'} ayuda={modoFormulario === 'pago_personal' && cuentasSocioElegido.length === 0 ? 'Este socio aún no tiene una cuenta de tipo socio. Creala primero en Cuentas.' : undefined}>
              {props => <Select {...props} name="cuenta_id" required value={cuentaId} onChange={e => setCuentaId(e.target.value)}>
                  <option value="">Seleccioná una cuenta…</option>
                  {(modoFormulario === 'pago_personal' ? cuentasSocioElegido : cuentasEmpresaActivas).map(c => <option key={c.id} value={c.id}>
                      {c.nombre} ({c.moneda}) · Saldo: {<Monto valor={c.saldo} moneda={c.moneda} />}
                    </option>)}
                </Select>}
            </Field>

            <Field label={`Importe (${cuentaSeleccionada?.moneda || 'PYG'})`}>
              {props => <Input {...props} name="importe" required inputMode="decimal" value={importe} onChange={e => setImporte(e.target.value)} placeholder={cuentaSeleccionada?.moneda === 'PYG' ? 'Ej: 100000' : 'Ej: 50.00'} />}
            </Field>

            <Field label="Fecha efectiva">
              {props => <Input {...props} name="fecha_efectiva" type="date" required value={fechaEfectiva} onChange={e => setFechaEfectiva(e.target.value)} />}
            </Field>

            {cuentaSeleccionada && cuentaSeleccionada.moneda !== 'PYG' && <>
                <Field label={`Tasa manual confirmada (PYG por 1 ${cuentaSeleccionada.moneda})`} ayuda="Obligatoria. Prohibido usar 1 como fallback.">
                  {props => <Input {...props} name="tasa_base" required inputMode="decimal" value={tasaBase} onChange={e => setTasaBase(e.target.value)} placeholder="Ej: 7500" />}
                </Field>
                <label className={styles.checkbox}>
                  <input type="checkbox" name="confirmar_tasa_socio" checked={tasaConfirmada} onChange={e => setTasaConfirmada(e.target.checked)} className={styles.check} />
                  Confirmo la tasa manual en PYG para este movimiento.
                </label>
              </>}

            <Field className={styles.completo} label="Concepto o motivo" ayuda="Queda registrado en la operación y en la auditoría.">
              {props => <Input {...props} name="motivo" required maxLength={300} value={motivo} onChange={e => setMotivo(e.target.value)} placeholder={modoFormulario === 'pago_personal' ? 'Ej: Pago de multa o trámite con dinero personal' : modoFormulario === 'reembolso_socio' ? 'Ej: Reembolso de gasto pagado por el socio' : 'Ej: Retiro personal a cuenta'} />}
            </Field>

            {modoFormulario !== 'pago_personal' && <label className={styles.checkbox}>
                <input type="checkbox" name="confirmar_saldo_insuficiente" checked={confirmarSaldo} onChange={e => setConfirmarSaldo(e.target.checked)} className={styles.check} />
                Autorizar excepción si el saldo disponible en la cuenta seleccionada es insuficiente.
              </label>}
          </fieldset>

          <AdjuntarComprobanteOrg key={`${modoFormulario}-${miembroId}-${idempotencia}`} espacioId={espacioId} tipo={modoFormulario === 'pago_personal' ? 'financiacion_socio' : modoFormulario} miembroId={miembroId} bloqueado={ocupado} alVerificar={setComprobanteId} />
          <div className={styles.accionesFormulario}>
            <Button type="submit" cargando={ocupado} disabled={!comprobanteId}>
              Confirmar operación
            </Button>
            <Button variante="secondary" disabled={ocupado} onClick={() => setModoFormulario(null)}>
              Cancelar
            </Button>
          </div>
        </form>
      </PantallaFormularioOrg>;
  }
  return <div className={styles.pagina}>
      <div className={styles.barra}>
        <div>
          <h2 className={styles.tituloPagina}>Custodia y cuenta corriente de socios</h2>
          <p className={styles.ayuda}>
            Las tres columnas se muestran por separado y sin compensación automática: fondos de la empresa en custodia del socio, lo que la empresa le debe al socio y lo que el socio le debe a la empresa.
          </p>
        </div>
        <div className={styles.acciones}>
          {puedePagarGasto && <Button variante="secondary" onClick={() => abrirFormulario('pago_personal')}>
              Pago personal de socio
            </Button>}
          {puedeOperarSocios && <>
              <Button variante="secondary" onClick={() => abrirFormulario('reembolso_socio')}>
                Reembolsar a socio
              </Button>
              <Button variante="primary" onClick={() => abrirFormulario('retiro_socio')}>
                Retiro de socio
              </Button>
            </>}
        </div>
      </div>

      <ul className={styles.tablaMovil}>
        {reporteSocios.map(fila => <li key={`${fila.miembro_id}-${fila.moneda}`} className={styles.registroMovil}>
            <div className={styles.barra}>
              <span className={styles.nombre}>
                {fila.socio_nombre}
                {!fila.activo && <Badge tono="warning" className={styles.estado}>Inactivo</Badge>}
              </span>
              <span className={styles.secundario}>{fila.moneda}</span>
            </div>
            <div className={styles.columnasTres}>
              <div>
                <p className={styles.secundario}>Custodia</p>
                <p className={styles.importe}>
                  {<Monto valor={fila.custodia} moneda={fila.moneda} />}
                </p>
              </div>
              <div>
                <p className={styles.secundario}>Empresa le debe</p>
                <p className={styles.importe}>
                  {<Monto valor={fila.empresa_debe_al_socio} moneda={fila.moneda} />}
                </p>
              </div>
              <div>
                <p className={styles.secundario}>Socio le debe</p>
                <p className={styles.importe}>
                  {<Monto valor={fila.socio_debe_a_empresa} moneda={fila.moneda} />}
                </p>
              </div>
            </div>
          </li>)}
      </ul>

      <div className={styles.tablaEscritorio}>
        <table className={styles.tabla}>
          <thead>
            <tr className={styles.filaTabla}>
              <th className={styles.celda}>Socio</th>
              <th className={styles.celda}>Moneda</th>
              <th className={styles.celdaDerecha}>Custodia (fondos empresa)</th>
              <th className={styles.celdaDerecha}>La empresa le debe</th>
              <th className={styles.celdaDerecha}>El socio le debe</th>
            </tr>
          </thead>
          <tbody className={styles.lista}>
            {reporteSocios.map(fila => <tr key={`${fila.miembro_id}-${fila.moneda}`} className={styles.filaTabla}>
                <td className={styles.celda}>
                  {fila.socio_nombre}
                  {!fila.activo && <Badge tono="warning" className={styles.estado}>Inactivo</Badge>}
                </td>
                <td className={styles.celdaNumero}>{fila.moneda}</td>
                <td className={styles.celdaImporte}>
                  {<Monto valor={fila.custodia} moneda={fila.moneda} />}
                </td>
                <td className={styles.celdaImporte}>
                  {<Monto valor={fila.empresa_debe_al_socio} moneda={fila.moneda} />}
                </td>
                <td className={styles.celdaImporte}>
                  {<Monto valor={fila.socio_debe_a_empresa} moneda={fila.moneda} />}
                </td>
              </tr>)}
          </tbody>
        </table>
      </div>

      <section>
        <h3 className={styles.titulo}>Historial de movimientos de deuda con socios</h3>
        {movimientosSocios.length === 0 ? <p className={styles.vacio}>
            No hay préstamos, reembolsos ni retiros registrados todavía. Todos los saldos parten de cero.
          </p> : <>
            <ul className={styles.tablaMovil}>
              {movimientosSocios.map(ms => {
            const op = operacionesPorId.get(ms.operacion_id);
            const socio = miembrosPorId.get(ms.miembro_id);
            const yaRevertida = op && operaciones.some(o => o.reversa_de === op.id);
            const aFavorSocio = Number(ms.importe_deuda_firmado) > 0;
            return <li key={ms.id} className={styles.registroMovil}>
                    <div className={styles.barra}>
                      <div>
                        <p className={styles.nombre}>
                          {socio?.nombre || 'Socio'} · <span className={styles.secundario}>{ms.clase}</span>
                        </p>
                        <p className={styles.meta}>
                          {op?.fecha_efectiva || new Date(ms.created_at).toLocaleDateString('es-PY')}
                        </p>
                      </div>
                      <p className={styles.importe}>
                        {aFavorSocio ? '+' : ''}
                        {<Monto valor={ms.importe_deuda_firmado} moneda={ms.moneda} />}
                      </p>
                    </div>
                    <VerComprobanteOrg espacioId={espacioId} adjuntoId={op?.comprobante_id} />
                    {op?.motivo && <p className={styles.meta}>{op.motivo}</p>}
                    <div className={styles.pieRegistro}>
                      <span className={styles.meta}>
                        {aFavorSocio ? 'Empresa debe al socio' : 'Reduce deuda / Socio debe'}
                      </span>
                      {puedeRevertir(op) && op && op.tipo !== 'reversion' && !yaRevertida && <Button variante="secondary" tamano="sm" onClick={async () => {
                  await alRevertir({
                    idempotencia: generarUuid(),
                    operacionId: op.id,
                    motivo: `Reversión de ${ms.clase}`
                  });
                }}>
                          <RotateCcw size={14} aria-hidden="true" />
                          Revertir
                        </Button>}
                    </div>
                  </li>;
          })}
            </ul>

            <div className={styles.tablaEscritorio}>
              <table className={styles.tabla}>
                <thead>
                  <tr className={styles.filaTabla}>
                    <th className={styles.celda}>Fecha</th>
                    <th className={styles.celda}>Socio</th>
                    <th className={styles.celda}>Operación / Motivo</th>
                    <th className={styles.celdaDerecha}>Variación deuda</th>
                    {puedeAnular && <th className={styles.celdaDerecha}>Acción</th>}
                  </tr>
                </thead>
                <tbody className={styles.lista}>
                  {movimientosSocios.map(ms => {
                const op = operacionesPorId.get(ms.operacion_id);
                const socio = miembrosPorId.get(ms.miembro_id);
                const yaRevertida = op && operaciones.some(o => o.reversa_de === op.id);
                const aFavorSocio = Number(ms.importe_deuda_firmado) > 0;
                return <tr key={ms.id} className={styles.filaTabla}>
                        <td className={styles.celdaNumero}>
                          {op?.fecha_efectiva || new Date(ms.created_at).toLocaleDateString('es-PY')}
                        </td>
                        <td className={styles.celda}>{socio?.nombre || 'Socio'}</td>
                        <td className={styles.celda}>
                          <span className={styles.nombre}>{ms.clase}</span>
                          {yaRevertida && <Badge tono="warning" className={styles.estado}>Revertida</Badge>}
                          <VerComprobanteOrg espacioId={espacioId} adjuntoId={op?.comprobante_id} />
                    {op?.motivo && <p className={styles.meta}>{op.motivo}</p>}
                        </td>
                        <td className={styles.celdaImporte}>
                          {aFavorSocio ? '+' : ''}
                          {<Monto valor={ms.importe_deuda_firmado} moneda={ms.moneda} />}
                          <span className={styles.meta}>
                            {aFavorSocio ? 'Empresa debe al socio' : 'Reduce deuda / Socio debe'}
                          </span>
                        </td>
                        {puedeAnular && <td className={styles.celdaDerecha}>
                            {puedeRevertir(op) && op && op.tipo !== 'reversion' && !yaRevertida && <Button variante="secondary" tamano="sm" onClick={async () => {
                      await alRevertir({
                        idempotencia: generarUuid(),
                        operacionId: op.id,
                        motivo: `Reversión de ${ms.clase}`
                      });
                    }}>
                                <RotateCcw size={14} aria-hidden="true" />
                                Revertir
                              </Button>}
                          </td>}
                      </tr>;
              })}
                </tbody>
              </table>
            </div>
          </>}
      </section>
    </div>;
}
