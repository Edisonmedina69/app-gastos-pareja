import { esDelMes } from '../lib/historicos';
import { useState } from 'react';
import { Wallet, Plus, ArrowLeftRight, Clock3, Zap, ArrowUpRight, Eye, EyeOff } from '../../../shared/ui/Iconos';
import { useCotizacion } from '../../../shared/hooks/useCotizacion';
import { calcularSaludFinanciera } from '../../dashboard/lib/saludFinanciera';
import { Button, SegmentedControl } from '../../../shared/ui';
import { Monto } from '../../../shared/ui/Monto';
import { useMontosOcultos, alternarMontosOcultos } from '../../../shared/hooks/useMontosOcultos';
import { Estado, IdentidadPersona, MovimientoBreve } from './FinanzasUI';
import styles from './InicioOrganizacion.module.css';

const VENCIMIENTOS_EJEMPLO=[['05','DIC','Equipos de trabajo','Cuota 8 de 12 · Caja Principal',480000],['30','NOV','Internet de oficina','Débito automático · Caja Principal',220000]];
const REPOSICION_EJEMPLO={titulo:'Servidor Cloud / Hosting',detalle:'Caja de Edison · Débito realizado'};
// Las props opcionales reciben datos reales; sin ellas se conserva el ejemplo aprobado.
export default function InicioOrganizacion({cajas,movimientos,clientes,deudas,moneda,reposicion,onNuevaCaja,onReponer,onNavegar,actor='Fernando',perfiles={},onTransferir,reposicionPorCaja,porReponer,vencimientos=VENCIMIENTOS_EJEMPLO,reposicionDestacada=REPOSICION_EJEMPLO,hoy=new Date(2026,10,27),salud:saludReal}) {
 const [vistaSalud,setVistaSalud]=useState('familiar');
 const oculto=useMontosOcultos();
 const {tasa}=useCotizacion(moneda);
 const ingresos=movimientos.filter(m=>m.tipo==='Ingreso'&&!m.anulado);
 // Con datos reales la salud llega calculada (deudas, ingresos y cajas de la organización); el ejemplo la calcula acá.
 const salud=saludReal||calcularSaludFinanciera({usuarioActual:{id:actor},deudas,ingresos,gastos:movimientos.filter(m=>m.tipo==='Egreso'&&!m.anulado),gastosProgramados:[]},hoy);
 const indice=Math.round(salud[vistaSalud].indice);
 const base=c=>c.saldo*((c.moneda||'PYG')==='PYG'?1:c.tasa_base||0);
 const importe=valor=>valor==null?<span>Sin cotización</span>:tasa?<Monto valor={valor/tasa} moneda={moneda}/>:<span>Consultando…</span>;
 return <div className={styles.inicio}>
  <section className={styles.saldo}>
   <div className={styles.cabecera}><h2>Total organización</h2><div className={styles.acciones}><Button variante="secondary" tamano="sm" aria-pressed={oculto} aria-label={oculto?'Mostrar valores':'Ocultar valores'} onClick={()=>alternarMontosOcultos()}>{oculto?<Eye size={16}/>:<EyeOff size={16}/>}{oculto?'Mostrar valores':'Ocultar valores'}</Button>{onTransferir && <Button visual="fantasma" onClick={onTransferir}><ArrowLeftRight size={17}/>Transferir / Cambiar moneda</Button>}{onNuevaCaja && <Button visual="fantasma" onClick={onNuevaCaja}><Plus size={16}/>Nueva caja</Button>}</div></div>
   <div className={styles.protagonista}>{tasa?<Monto protagonista valor={cajas.reduce((s,c)=>s+base(c),0)/tasa} moneda={moneda}/>:<span>Consultando cotización…</span>}</div>
   <p className={styles.disponible}><span/> Disponible en {cajas.length} cajas</p>
   <div className={styles.cajas}>{cajas.map(c=><article key={c.id} className={styles.caja}><div className={styles.nombreCaja}><Wallet size={18}/><h3>{c.nombre}</h3>{c.principal&&<Estado tono="primary">Principal</Estado>}</div><p className={styles.importeCaja}>{importe(base(c))}</p><span className={styles.responsable}><IdentidadPersona nombre={c.responsable} perfil={perfiles[c.responsable]}/></span>{(reposicionPorCaja?reposicionPorCaja[c.id]&&reposicionPorCaja[c.id]!=='Recibido':c.id==='Edison'&&reposicion!=='Recibido')&&<button className={styles.pendiente} onClick={onReponer}><Clock3 size={13}/>{(reposicionPorCaja?reposicionPorCaja[c.id]:reposicion)==='Enviado'?'Envío por confirmar':'Reposición pendiente'}</button>}</article>)}</div>
  </section>
  <section className={styles.metricas} aria-label="Resumen financiero"><div className={styles.salud}><h2>Salud financiera</h2><div className={styles.indice}><strong>{indice}%</strong><span>{indice<=30?'Endeudamiento saludable':'Revisá tus compromisos'}</span></div><SegmentedControl etiqueta="Salud financiera" opciones={[{valor:'individual',etiqueta:'Yo'},{valor:'familiar',etiqueta:'Organización'}]} valor={vistaSalud} onChange={setVistaSalud}/>{indice>40&&<p role="alert" className={styles.advertencia}>Superás el 40% recomendado por BCP.</p>}</div>{[['Ingresos del mes',ingresos.filter(m=>esDelMes(m.fecha,hoy)).reduce((s,m)=>s+m.monto,0)],['Por cobrar',clientes.filter(c=>c.estado!=='Cobrado').reduce((s,c)=>s+c.monto,0)],['Por reponer',porReponer??(reposicion==='Recibido'?0:320000)]].map(([nombre,valor])=><div key={nombre} className={styles.metrica}><h2>{nombre}</h2><p>{importe(valor)}</p></div>)}</section>
  <div className={styles.inferiores}><section className={styles.lista}><header><h2>Próximos vencimientos</h2><Estado>{vencimientos.length} {vencimientos.length === 1 ? 'próximo' : 'próximos'}</Estado></header>{vencimientos.map(([dia,mes,nombre,detalle,monto])=><div key={nombre} className={styles.fila}><div className={styles.fecha}><strong>{dia}</strong><span>{mes}</span></div><div className={styles.concepto}><p>{nombre}</p><span>{detalle}</span></div>{importe(monto)}</div>)}{reposicionDestacada&&<div className={styles.reposicion}><Zap size={18}/><div><p>{reposicionDestacada.titulo}</p><span>{reposicionDestacada.detalle}</span></div><Button visual="fantasma" onClick={onReponer}>Ver reposición<ArrowUpRight size={15}/></Button></div>}</section><section className={styles.lista}><header><h2>Últimos movimientos</h2><Button visual="fantasma" onClick={()=>onNavegar('historial')}>Ver todos<ArrowUpRight size={15}/></Button></header>{movimientos.filter(m=>!m.anulado).slice(0,4).map(m=><MovimientoBreve key={m.id} movimiento={m}/>)}</section></div>
 </div>;
}
