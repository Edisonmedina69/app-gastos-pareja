import { FechaReal } from '../shared/ui/FechaReal';
import styles from "./FormulariosPrototipo.module.css";
import { Monto } from "../shared/ui/Monto";
import { obtenerCajaUsuario } from '../shared/lib/cajas';
import { formatarInput, desformatearInput } from '../shared/lib/formatters';
import { Cotizacion } from '../shared/ui/Cotizacion';
import { useCotizacion } from '../shared/hooks/useCotizacion';
import { useEffect, useState, useRef } from 'react';
import { ArrowRight, Check, Copy, UploadCloud, ShieldCheck, Wallet, Link2, CalendarClock } from '../shared/ui/Iconos';
import { Button, Field, Input, Select, Modal, SelectorCatalogo } from '../shared/ui';
import { Avatar, Estado } from '../features/organizacion/components/FinanzasUI';
import { avisarExito, avisarError } from '../shared/lib/avisos';
import { personas as personasEjemplo } from './datos';
import { fechaLocal } from '../features/organizacion/lib/adaptadores';
import { calcularCuotas, fechasCuotas } from '../features/organizacion/lib/planesCobro';
const titulos = {
  gasto: 'Gasto rápido',
  gastoEvento: 'Agregar gasto al evento',
  caja: 'Nueva caja',
  cobro: 'Cobrar mensualidad',
  reponer: 'Reponer a Edison',
  evento: 'Nuevo evento',
  invitacion: 'Invitar integrante',
  programar: 'Programar ingreso',
  deuda: 'Nueva deuda / fijo',
  cuentaCobrar: 'Nueva cuenta por cobrar'
};
export default function FormulariosPrototipo({
  tipo,
  datos,
  cajas,
  invitacion,
  onGuardar,
  onClose,
  previsiones = [],
  gastos = [],
  actor,
  eventos = [],
  clientes = [],
  personas = personasEjemplo,
  reposicion = { titulo: 'Servidor Cloud / Hosting', titular: 'Edison', caja: 'Caja de Edison', monto: 320000 },
  demo = true
}) {
  const bloqueo = useRef(false);
  const titulo = tipo === 'reponer' ? `Reponer a ${reposicion.titular}` : tipo === 'deuda' && datos?.id ? 'Editar deuda / fijo' : tipo === 'programar' && datos?.id ? 'Editar ingreso programado' : titulos[tipo];
  const editandoDeuda = tipo === 'deuda' && datos?.id ? datos : null;
  // Edición de un ingreso programado (datos reales): precarga concepto, monto, caja, responsable, día y descuento.
  const editandoProgramado = tipo === 'programar' && datos?.id ? datos : null;
  const [guardando, setGuardando] = useState(false);
  const [archivo, setArchivo] = useState(null);
  const [preview, setPreview] = useState('');
  const [debito, setDebito] = useState(() => tipo === 'deuda' && datos?.id ? Boolean(datos.debito_automatico) : true);
  const [fechaReal, setFechaReal] = useState(fechaLocal);
  const [eventoGasto, setEventoGasto] = useState(datos?.id || '');
  const [presupuesto, setPresupuesto] = useState('');
  const [moneda, setMoneda] = useState(() => tipo === 'deuda' && datos?.id ? datos.moneda || 'PYG' : 'PYG');
  // Deudas: USD/BRL admiten 2 decimales. En PYG, una coma (p. ej. al pasar de USD a PYG) se lee como decimal para avisar en vez de redondear.
  const formatoMonto = tipo === 'deuda' && moneda !== 'PYG' ? moneda : 'PYG';
  const [montoFormateado, setMontoFormateado] = useState(() => (tipo === 'deuda' || tipo === 'programar') && datos?.id ? formatarInput(String(datos.monto), tipo === 'deuda' ? datos.moneda || 'PYG' : 'PYG') : '');
  const montoGasto = desformatearInput(montoFormateado, tipo === 'deuda' && (moneda !== 'PYG' || montoFormateado.includes(',')) ? 'USD' : 'PYG') || 0;
  const [tasaManual, setTasaManual] = useState(null);
  const {
    tasa
  } = useCotizacion(moneda);
  const [participantes, setParticipantes] = useState([]);
  const [persona, setPersona] = useState('');
  const [tipoPlanCobro, setTipoPlanCobro] = useState('unica');
  const [cantidadCuotas, setCantidadCuotas] = useState('3');
  const [cantidadMesesCobrar, setCantidadMesesCobrar] = useState(1);
  const [fechaInicioCobro, setFechaInicioCobro] = useState(fechaLocal());
  const esMensualidadActiva = tipo === 'cobro'
    && (datos?.tipoPlan === 'mensual' || (!datos?.tipoPlan && datos?.frecuencia === 'mensual'))
    && Boolean(datos?.planId)
    && datos?.planActivo !== false;
  const montosPeriodos = esMensualidadActiva
    ? clientes.filter(c => c.planId === datos.planId && c.vencimiento >= datos.vencimiento && c.estado !== 'Cobrado' && c.planActivo !== false)
      .sort((a, b) => a.vencimiento.localeCompare(b.vencimiento)).map(c => Number(c.monto))
    : [];
  const totalCobro = tipo === 'cobro'
    ? Array.from({ length: cantidadMesesCobrar }, (_, i) => montosPeriodos[i] ?? montosPeriodos.at(-1) ?? Number(datos?.monto || 0)).reduce((total, monto) => total + monto, 0)
    : Number(reposicion?.monto || 0);
  const prevision = previsiones.find(p => p.id === presupuesto);
  // Con datos reales la previsión trae su consumo del mes; el prototipo lo calcula por el prefijo del concepto.
  const consumido = prevision ? prevision.consumidoPorMes ? prevision.consumidoPorMes[fechaReal.slice(0, 7)] || 0 : prevision.consumido ?? gastos.filter(g => g.fecha?.startsWith(fechaReal.slice(0, 7)) && g.concepto.startsWith(`[B: ${prevision.concepto.replace('[PRESUPUESTO] ', '')}]`)).reduce((s, g) => s + Number(g.monto), 0) : 0;
  const exceso = prevision ? consumido + montoGasto * (moneda === 'PYG' ? 1 : Number(tasaManual ?? tasa) || 1) - prevision.monto : 0;
  const [error, setError] = useState('');
  useEffect(() => () => {
    if (preview) URL.revokeObjectURL(preview);
  }, [preview]);
  async function copiar(texto) {
    try {
      await navigator.clipboard.writeText(texto);
      avisarExito('Copiado');
    } catch (e) {
      avisarError(e);
    }
  }
  const campo = (label, name, props = {}) => <Field label={label}>{accesibles => <Input {...accesibles} name={name} {...props} />}</Field>;
  const selectorCaja = <Field label={tipo === 'deuda' ? '¿De qué caja se debita?' : tipo === 'cobro' ? 'Caja destino' : 'Caja'}>{props => <Select {...props} name="caja" defaultValue={editandoDeuda?.caja_debito_id || editandoProgramado?.caja_id || obtenerCajaUsuario(cajas, actor)}>{cajas.map(c => <option key={c.id} value={c.id}>{c.nombre} · {c.responsable}</option>)}</Select>}</Field>;
  const responsable = <Field label="Responsable">{props => <Select {...props} name="responsable" defaultValue={editandoProgramado?.beneficiario || undefined}>{personas.map(p => <option key={p}>{p}</option>)}</Select>}</Field>;
  const adjunto = <div className={styles.adjunto}><label className={styles.cargarArchivo}><UploadCloud size={24} className={styles.secundario} /><span className={styles.archivoInfo}><span className={styles.nombre}>{archivo ? archivo.name : 'Adjuntar comprobante'}</span><span className={styles.meta}>Opcional · Imagen o PDF</span></span><input aria-label="Adjunto (opcional)" type="file" accept="image/*,application/pdf" className={styles.oculto} onChange={e => {
        const nuevo = e.target.files[0] || null;
        setPreview(nuevo?.type.startsWith('image/') ? URL.createObjectURL(nuevo) : '');
        setArchivo(nuevo);
      }} /></label>{preview && <img className={styles.preview} src={preview} alt="Archivo elegido" />}</div>;
  return <Modal titulo={titulo} onClose={onClose} ancho="xl" className={styles.modalFormulario}>
    {tipo === 'invitacion' && invitacion ? <div className={styles.contenido}><div className={styles.aviso}><ShieldCheck className={styles.exito} size={24} /><div><p className={styles.nombre}>{invitacion.enviado ? 'Invitación enviada' : 'Invitación lista'}</p><p className={styles.meta}>{invitacion.rol}{demo ? ' · Acceso de ejemplo' : ''}</p></div></div>{invitacion.correo && <p role={invitacion.enviado ? 'status' : 'alert'} className={styles.texto}>{invitacion.enviado ? `Enviamos la invitación a ${invitacion.correo}.` : 'La invitación se creó, pero el correo no se pudo enviar. Compartí el código o enlace con quien ya tenga cuenta. Para una persona nueva, intentá enviar otra invitación.'}</p>}<Field label="Código"><div className={styles.copiar}><Input readOnly value={invitacion.codigo} aria-label="Código de invitación" className={styles.codigo} /><Button variante="secondary" aria-label="Copiar código" onClick={() => copiar(invitacion.codigo)}><Copy size={16} /></Button></div></Field><Field label="Enlace"><div className={styles.copiar}><Input readOnly value={invitacion.enlace || `${location.origin}/invitacion?codigo=${invitacion.codigo}`} aria-label="Enlace de invitación" /><Button variante="secondary" aria-label="Copiar enlace" onClick={() => copiar(invitacion.enlace || `${location.origin}/invitacion?codigo=${invitacion.codigo}`)}><Link2 size={16} /></Button></div></Field>{demo ? <p className={styles.secundario}>Código local de demostración. No otorga acceso real.</p> : <p className={styles.secundario}>{invitacion.vence ? `Vence ${invitacion.vence} · ` : ''}Se muestra una sola vez.</p>}<Button className={styles.completo} onClick={onClose}>Listo <Check size={16} /></Button></div> : <form className={styles.formulario} onSubmit={async e => {
      e.preventDefault();
      if (bloqueo.current) return;
      const valores = new FormData(e.currentTarget);
      if (valores.has('monto')) valores.set('monto', String(montoGasto));
      if (tipo === 'deuda' && moneda === 'PYG' && !Number.isInteger(montoGasto)) {
        setError('Los importes en guaraníes no llevan centavos. Elegí USD/BRL o quitá los decimales.');
        return;
      }
      if (tipo === 'gasto' || tipo === 'gastoEvento') {
        valores.set('moneda', moneda);
        
      }
      if (tipo === 'deuda') valores.set('moneda', moneda);
      if (tipo === 'cuentaCobrar') {
        valores.set('tipoPlan', tipoPlanCobro);
        valores.set('cantidadCuotas', cantidadCuotas);
        valores.set('frecuencia', tipoPlanCobro === 'mensual' ? 'mensual' : 'unica');
      }
      valores.set('tasa', String(tasaManual || tasa || ''));
      if (['gasto', 'gastoEvento', 'caja'].includes(tipo) && moneda !== 'PYG' && !(Number(tasaManual || tasa) > 1)) {
        setError('Indicá una cotización válida.');
        return;
      }
      if (tipo === 'evento' && !valores.getAll('integrantes').length) {
        setError('Elegí al menos un integrante.');
        return;
      }
      bloqueo.current = true;
      setGuardando(true);
      try {
        await onGuardar(tipo, valores, archivo);
      } catch (err) {
        avisarError(err);
      } finally {
        bloqueo.current = false;
        setGuardando(false);
      }
    }}>
      {(tipo === 'cobro' || tipo === 'reponer') && <div className={styles.resumenCobro}><div className={styles.persona}><Avatar nombre={tipo === 'cobro' ? datos.nombre : reposicion.titular} /><div className={styles.archivoInfo}><p className={styles.nombre}>{tipo === 'cobro' ? datos.nombre : reposicion.titulo}</p><p className={styles.meta}>{tipo === 'cobro' ? datos.concepto : `${cajas.find(c => c.principal)?.nombre || 'Caja Principal'} → ${reposicion.caja}`}</p></div></div><div className={styles.total}><span className={styles.secundario}>Total {tipo === 'cobro' ? 'a cobrar' : 'a reponer'}</span><strong className={styles.importe}><Monto valor={tipo === 'cobro' ? totalCobro : reposicion.monto} moneda={tipo === 'cobro' ? datos.moneda : undefined} /></strong></div></div>}
      {(tipo === 'cobro' || (tipo === 'gasto' && !eventoGasto)) && <FechaReal cobro={tipo === 'cobro'} value={fechaReal} onChange={e => setFechaReal(e.target.value)} />}
      {tipo === 'cobro' && <p className={styles.ayuda}>Vencimiento de la cuenta: {datos.vencimiento}. Si recibiste pagos en días distintos, registrá cada cobro por separado.</p>}
      {esMensualidadActiva && <><Field label="Meses a cobrar">{props => <Input {...props} name="meses" type="number" min="1" max="12" step="1" inputMode="numeric" required value={cantidadMesesCobrar} onChange={e => setCantidadMesesCobrar(Number(e.target.value))} />}</Field><p className={styles.ayuda}><CalendarClock size={15} />Incluye esta mensualidad y las siguientes. Se registra un solo ingreso por el total y queda creado el próximo vencimiento.</p></>}
      {['gasto', 'gastoEvento', 'programar', 'deuda', 'cuentaCobrar'].includes(tipo) && <div className={styles.filaConcepto}><div className={styles.concepto}>{campo('Concepto', 'concepto', {
            placeholder: 'Ej. Compra de insumos',
            required: true,
            defaultValue: editandoDeuda?.concepto ?? editandoProgramado?.descripcion,
            maxLength: 100
        })}</div>{campo(tipo === 'cuentaCobrar' && tipoPlanCobro === 'cuotas' ? 'Total del proyecto' : tipoPlanCobro === 'mensual' && tipo === 'cuentaCobrar' ? 'Importe mensual' : 'Monto', 'monto', {
          value: montoFormateado,
          onChange: e => setMontoFormateado(formatarInput(e.target.value, formatoMonto)),
          required: true,
          placeholder: tipo === 'deuda' && moneda !== 'PYG' ? 'Ej. 17,49' : '0',
          inputMode: tipo === 'deuda' && moneda !== 'PYG' ? 'decimal' : 'numeric',
          className: styles.montoInput
        })}</div>}
      {tipo === 'gasto' && <><div className={styles.grilla}>{selectorCaja}<Field label="Medio de pago">{props => <SelectorCatalogo {...props} grupo="medio_pago" name="medio" />}</Field><Field label="Moneda">{props => <Select {...props} value={moneda} onChange={e => {
              setMoneda(e.target.value);
              setTasaManual(null);
            }}><option>PYG</option><option>USD</option><option>BRL</option></Select>}</Field><Cotizacion moneda={moneda} value={tasaManual ?? tasa ?? ''} onChange={setTasaManual} /><Field label="Previsión (opcional)">{props => <Select {...props} name="presupuesto" value={presupuesto} onChange={e => setPresupuesto(e.target.value)}><option value="">Sin previsión</option>{previsiones.map(p => <option key={p.id} value={p.id}>{p.concepto}</option>)}</Select>}</Field><Field label="Evento (opcional)">{props => <Select {...props} searchable name="evento" value={eventoGasto} onChange={e => setEventoGasto(e.target.value)}><option value="">Sin evento / Gasto diario</option>{eventos.map(ev => <option key={ev.id} value={ev.id}>{ev.nombre}</option>)}</Select>}</Field></div>{exceso > 0 && <p role="alert" className={styles.alerta}>¡Alerta! Este gasto superará el límite de la previsión por {<Monto valor={exceso} />}.</p>}{campo('Nro. de comprobante (opcional)', 'comprobante')}{adjunto}</>}
      {tipo === 'cuentaCobrar' && <><Field label="Persona o cliente">{props => <Select {...props} searchable value={persona} onChange={e => setPersona(e.target.value)} name="persona"><option value="">Crear persona o cliente</option>{[...new Set(clientes.map(c => c.nombre))].map(n => <option key={n}>{n}</option>)}</Select>}</Field>{!persona && campo('Nombre de persona o cliente', 'nombrePersona', {
          required: true,
          placeholder: 'Ej. Juan Pérez'
        })}<div className={styles.grilla}><Field label="Tipo de cobro">{props => <Select {...props} value={tipoPlanCobro} onChange={e => setTipoPlanCobro(e.target.value)}><option value="unica">Una sola vez</option><option value="cuotas">Proyecto en cuotas</option><option value="mensual">Mensualidad hasta cancelar</option></Select>}</Field>{campo('Primer vencimiento', 'vencimiento', {
            type: 'date',
            required: true,
            value: fechaInicioCobro,
            onChange: e => setFechaInicioCobro(e.target.value)
          })}{tipoPlanCobro === 'cuotas' && <Field label="Cantidad de cuotas">{props => <Input {...props} type="number" min="1" max="120" step="1" value={cantidadCuotas} onChange={e => setCantidadCuotas(e.target.value)} required />}</Field>}</div>{tipoPlanCobro === 'cuotas' && <div className={styles.ayuda}><CalendarClock size={15} />Cuotas mensuales; se usa el mismo día y en meses más cortos el último día. El resto se ajusta en la última cuota.{calcularCuotas(montoGasto, cantidadCuotas).length > 0 && <span> · {calcularCuotas(montoGasto, cantidadCuotas).map((x, i) => `${i + 1} (${fechasCuotas(fechaInicioCobro, cantidadCuotas)[i]}): ${formatarInput(String(x))}`).join(' · ')}</span>}</div>}{tipoPlanCobro === 'mensual' && <div className={styles.ayuda}><CalendarClock size={15} />Se genera cada mes y podés cancelarlo cuando quieras; lo ya vencido seguirá pendiente de cobro.</div>}</>}
      {tipo === 'caja' && <>{campo('Nombre de la caja', 'nombre', {
          placeholder: 'Ej. Caja de Cristian',
          required: true
        })}{responsable}<Field label="Moneda de la caja">{props => <Select {...props} name="moneda" value={moneda} onChange={e=>{setMoneda(e.target.value);setTasaManual(null);}}><option>PYG</option><option>USD</option><option>BRL</option></Select>}</Field><Cotizacion moneda={moneda} value={tasaManual ?? tasa ?? ''} onChange={setTasaManual}/><label className={styles.checkbox}><input type="checkbox" role="switch" name="principal" /><span><span className={styles.nombre}>Es Caja Principal</span><span className={styles.secundario}>Caja predeterminada para cobros y reposiciones.</span></span></label><div className={styles.ayuda}><Wallet size={15} />Se crea con saldo cero.</div></>}
      {tipo === 'deuda' && <>{campo('Vencimiento', 'fecha', {
          type: 'date',
          required: true,
          defaultValue: editandoDeuda?.vencimiento || (demo ? '2026-12-05' : fechaLocal())
        })}<Field label="Moneda de la deuda">{props => <Select {...props} value={moneda} onChange={e => { const nueva = e.target.value; setMoneda(nueva); setTasaManual(null); if (montoFormateado && (nueva !== 'PYG' || Number.isInteger(montoGasto))) setMontoFormateado(formatarInput(nueva === 'PYG' ? String(montoGasto) : String(montoGasto).replace('.', ','), nueva)); }}><option value="PYG">PYG · Guaraníes</option><option value="USD">USD · Dólares</option><option value="BRL">BRL · Reales</option></Select>}</Field><Cotizacion moneda={moneda} />{moneda !== 'PYG' && tasa > 1 && <p className={styles.ayuda}>La deuda se guarda en {moneda}. Al registrar el débito se aplicará la cotización vigente en ese momento; referencia de hoy: <Monto valor={montoGasto * tasa} moneda="PYG" />.</p>}<label className={styles.checkbox}><input type="checkbox" name="debito" checked={debito} onChange={e => setDebito(e.target.checked)} /><span className={styles.texto}>Se debita desde una caja al registrar el pago</span></label>{debito && selectorCaja}{editandoDeuda?.comprobanteUrl && <p className={styles.ayuda}>Esta deuda ya tiene un comprobante. Se conservará al guardar.</p>}{adjunto}</>}
      {['gastoEvento', 'cobro', 'programar'].includes(tipo) && selectorCaja}
      {tipo === 'reponer' && <div className={styles.cajaOrigen}><span className={styles.secundario}>Caja origen</span><span>{cajas.find(c => c.principal)?.nombre}</span></div>}
      {tipo === 'gasto' && <label className={styles.checkbox}><input type="checkbox" name="reposicion" />Pedir reposición</label>}
      {(tipo === 'cobro' || tipo === 'reponer' || tipo === 'gastoEvento') && <><Field label="Medio de pago">{props => <SelectorCatalogo {...props} grupo="medio_pago" name="medio" />}</Field>{tipo !== 'gasto' && <>{campo('Nro. de comprobante (opcional)', 'comprobante', {
            placeholder: 'Ej. 84920'
          })}{adjunto}</>}</>}
      {tipo === 'programar' && <>{responsable}{campo('Día de cobro', 'dia', {
          type: 'number',
          min: 1,
          max: 31,
          required: true,
          defaultValue: editandoProgramado?.dia_recurrencia ?? 5
        })}<p className={styles.ayuda}><CalendarClock size={15} />Ajuste al día hábil anterior.</p>{!demo && <div className={styles.grilla}>{campo('Descuento automático (opcional)', 'descuento', {
          inputMode: 'numeric',
          placeholder: '0',
          defaultValue: editandoProgramado?.monto_descuento ? formatarInput(String(editandoProgramado.monto_descuento)) : ''
        })}{campo('Concepto del descuento', 'conceptoDescuento', {
          placeholder: 'Ej. Cuota del préstamo',
          maxLength: 120,
          defaultValue: editandoProgramado?.concepto_descuento || ''
        })}</div>}</>}
      {tipo === 'evento' && <>{campo('Nombre del evento', 'nombre', {
          required: true,
          placeholder: 'Ej. Visita a cliente'
        })}<Field label="Tipo">{props => <SelectorCatalogo {...props} grupo="tipo_evento" name="tipo" />}</Field>{campo('Fecha', 'fecha', {
          type: 'date',
          required: true,
          defaultValue: demo ? '2026-11-27' : fechaLocal()
        })}<fieldset><legend className={styles.legend}>Participantes</legend><div className={styles.participantes}>{participantes.map(p => <span key={p} className={styles.chip}><Avatar nombre={p} className={styles.avatar} /><span className={styles.texto}>{p}</span><button type="button" aria-label={`Quitar a ${p}`} onClick={() => setParticipantes(ps => ps.filter(n => n !== p))} className={styles.quitar}>×</button><input type="hidden" name="integrantes" value={p} /></span>)}</div><Select searchable aria-label="Agregar participante" className={styles.agregarParticipante} value="" onChange={e => {
            if (e.target.value) setParticipantes(ps => [...ps, e.target.value]);
          }}><option value="" disabled>+ Agregar participante</option>{personas.filter(p => !participantes.includes(p)).map(p => <option key={p}>{p}</option>)}</Select></fieldset>{error && <p role="alert" className={styles.error}>{error}</p>}</>}
      {tipo === 'invitacion' && <><p className={styles.texto}>Invitá por correo o compartí un enlace para sumar a tu equipo.</p>{!demo && campo('Correo (opcional)', 'correo', { type: 'email', maxLength: 254, autoComplete: 'email', placeholder: 'persona@ejemplo.com' })}<Field label="Permiso inicial">{props => <Select {...props} name="rol"><option>Cargar y ver</option><option>Solo ver</option></Select>}</Field><div className={styles.ayuda}><ShieldCheck size={18} />El permiso se puede cambiar después.</div></>}
      <div className={styles.acciones}><Button variante="ghost" onClick={onClose}>Cancelar</Button><Button type="submit" cargando={guardando}>{tipo === 'cobro' ? cantidadMesesCobrar > 1 && esMensualidadActiva ? `Confirmar cobro de ${cantidadMesesCobrar} meses` : 'Confirmar cobro' : tipo === 'reponer' ? 'Confirmar reposición' : tipo === 'invitacion' ? 'Generar invitación' : 'Guardar'}<ArrowRight size={16} /></Button></div>
      {error && tipo !== 'evento' && <p role="alert" className={styles.error}>{error}</p>}
      {demo && (tipo === 'cobro' || tipo === 'reponer') && <div className={styles.centro}><Estado>Operación de ejemplo</Estado></div>}
    </form>}
  </Modal>;
}
