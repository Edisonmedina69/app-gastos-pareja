import { Field, Select, Input, Button, SegmentedControl } from '../../../shared/ui';
import { FormPage } from '../../../shared/ui/FormPage';
import { Cotizacion } from '../../../shared/ui/Cotizacion';
import { Monto } from '../../../shared/ui/Monto';
import { formatarInput, desformatearInput } from '../../../shared/lib/formatters';
import { Link2, ArrowRight, ArrowLeft } from '../../../shared/ui/Iconos';
import styles from '../../../shared/ui/Formularios.module.css';
export default function ModalIngreso(p) {
 const {mostrarModal,tipoRegistro,pasoIngreso,cajas,cajaDestino,setCajaDestino,tasaCambio,setTasaCambio,CATEGORIAS_INGRESO,categoria,setCategoria,concepto,setConcepto,moneda,setMoneda,montoFormateado,setMontoFormateado,fechaEfectiva,setFechaEfectiva,diaRecurrencia,setDiaRecurrencia,guardando,registrarIngreso,setMostrarModal,resetForm,setPasoIngreso,soloDiasHabiles,setSoloDiasHabiles,ajusteDiaHabil,setAjusteDiaHabil,modoDescuento,setModoDescuento,deudaVinculadaId,setDeudaVinculadaId,deudas,conceptoDescuento,setConceptoDescuento,montoDescuentoFormateado,setMontoDescuentoFormateado,montoAnterior}=p;
 if(!mostrarModal)return null;
 const cerrar=()=>{setMostrarModal(false);resetForm();};
 return <FormPage ariaLabel={tipoRegistro==='variable'?'Registrar ingreso':tipoRegistro==='fijo'?'Programar sueldo':'Ajustar sueldo'} onClose={cerrar} resumen={<><p>{concepto||'Ingreso'}</p><p className={styles.resumen}><Monto valor={desformatearInput(montoFormateado)} moneda={moneda}/></p><p>{categoria}</p></>}>
  {tipoRegistro!=='variable'&&<div className={styles.paso}><span>Paso {pasoIngreso} de 2</span><progress max="2" value={pasoIngreso}/></div>}
  <form onSubmit={registrarIngreso} className={styles.formulario}>
   {(pasoIngreso===1||tipoRegistro==='variable')&&<>
    <div className={styles.grillaIngreso}>
     <Field label="Concepto" className={styles.concepto}>{props=><Input {...props} placeholder="Honorarios proyecto, Sueldo…" value={concepto} onChange={e=>setConcepto(e.target.value)} required/>}</Field>
     <Field label="Monto" className={styles.monto}>{props=><Input {...props} inputMode="numeric" value={montoFormateado} onChange={e=>setMontoFormateado(formatarInput(e.target.value))} className={styles.montoInput} placeholder="0" required/>}</Field>
     <Field label="Moneda" className={styles.moneda}>{props=><Select {...props} value={moneda} onChange={e=>setMoneda(e.target.value)} disabled={tipoRegistro==='edicion'}><option>PYG</option><option>USD</option><option>BRL</option></Select>}</Field>
     <div className={styles.completo}><Cotizacion moneda={moneda} value={tasaCambio} onChange={setTasaCambio}/></div>
     {cajas&&<Field label="Caja destino" className={styles.destino}>{props=><Select {...props} value={cajaDestino} onChange={e=>setCajaDestino(e.target.value)}>{cajas.map(c=><option key={c.id} value={c.id}>{c.nombre} · {c.responsable}</option>)}</Select>}</Field>}
     <Field label="Categoría" className={styles.destino}>{props=><Select {...props} value={categoria} onChange={e=>setCategoria(e.target.value)}>{CATEGORIAS_INGRESO.map(c=><option key={c}>{c}</option>)}</Select>}</Field>
     {tipoRegistro==='variable'?<Field label="Fecha" className={styles.destino}>{props=><Input {...props} type="date" value={fechaEfectiva} onChange={e=>setFechaEfectiva(e.target.value)} required/>}</Field>:<Field label="Día de cobro" className={styles.destino}>{props=><Input {...props} type="number" min="1" max="31" value={diaRecurrencia} onChange={e=>setDiaRecurrencia(e.target.value)} required/>}</Field>}
    </div>
    <div className={`form-actions ${styles.acciones}`}><Button visual="secundario" onClick={cerrar}>Cancelar</Button>{tipoRegistro==='variable'?<Button type="submit" cargando={guardando}>Guardar ingreso</Button>:<Button disabled={!concepto.trim()||!montoFormateado} onClick={()=>setPasoIngreso(2)}>Siguiente: Reglas y Descuentos<ArrowRight size={16}/></Button>}</div>
   </>}
   {pasoIngreso===2&&tipoRegistro!=='variable'&&<>
    <section className={styles.reglas}><label className={styles.checkbox}>Solo días hábiles<input aria-label="Solo días hábiles" type="checkbox" checked={soloDiasHabiles} onChange={e=>setSoloDiasHabiles(e.target.checked)}/></label>{soloDiasHabiles&&<Field label="Ajuste al día hábil">{props=><Select {...props} value={ajusteDiaHabil} onChange={e=>setAjusteDiaHabil(e.target.value)}><option value="anterior">Anticipar al viernes anterior</option><option value="siguiente">Postergar al lunes siguiente</option></Select>}</Field>}</section>
    <section className={styles.seccion}><h2 className={styles.titulo}><Link2 size={17}/>Descuento automático</h2><SegmentedControl etiqueta="Descuento" opciones={[{valor:'ninguno',etiqueta:'Ninguno'},{valor:'vinculado',etiqueta:'Deuda existente'},{valor:'manual',etiqueta:'Manual'}]} valor={modoDescuento} onChange={setModoDescuento}/>{modoDescuento==='vinculado'&&<><Field label="Deuda vinculada">{props=><Select {...props} value={deudaVinculadaId} onChange={e=>setDeudaVinculadaId(e.target.value)}><option value="">Seleccionar deuda</option>{deudas.filter(d=>d.estado!=='cerrada').map(d=><option key={d.id} value={d.id}>{d.titulo}</option>)}</Select>}</Field><p className={styles.ayuda}>La cuota se abona al acreditar el sueldo.</p></>}{modoDescuento==='manual'&&<div className={styles.dosColumnas}><Field label="Concepto del descuento">{props=><Input {...props} placeholder="Ej: IPS, Gym, Alquiler" value={conceptoDescuento} onChange={e=>setConceptoDescuento(e.target.value)}/>}</Field><Field label="Monto del descuento">{props=><Input {...props} inputMode="numeric" placeholder="Monto descuento" value={montoDescuentoFormateado} onChange={e=>setMontoDescuentoFormateado(formatarInput(e.target.value))}/>}</Field></div>}</section>
    {tipoRegistro==='edicion'&&desformatearInput(montoFormateado)>montoAnterior&&<p className={styles.ayuda}>El aumento quedará en el historial salarial.</p>}
    <div className={`form-actions ${styles.acciones}`}><Button visual="fantasma" onClick={()=>setPasoIngreso(1)}><ArrowLeft size={16}/>Atrás</Button><Button type="submit" cargando={guardando}>Guardar ingreso</Button></div>
   </>}
  </form>
 </FormPage>;
}
