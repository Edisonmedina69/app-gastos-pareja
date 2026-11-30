import { ArrowDownLeft, ArrowUpRight, ArrowLeftRight, ChevronRight } from '../../../shared/ui/Iconos';
import { Button, Estado as EstadoBase } from '../../../shared/ui';
import { Monto } from '../../../shared/ui/Monto';
import { fecha } from '../lib/presentacion';
import styles from './FinanzasUI.module.css';
export function Avatar({nombre='',foto='',className=''}) {return <span aria-hidden="true" className={`${styles.avatar} ${className}`}>{foto?<img src={foto} alt="" className={styles.avatarImg}/>:(nombre||'?').slice(0,2).toUpperCase()}</span>;}
export function IdentidadPersona({nombre,perfil,className=''}) {
  const real=perfil?.nombre||nombre;
  const apodo=perfil?.apodo;
  return <span className={`${styles.identidadPersona} ${className}`}><span>{real}</span>{apodo&&<span className={styles.apodo}>{apodo}</span>}</span>;
}
export function Kpi({titulo,monto,detalle,icon:Icon,tono='neutral',children}) {return <div className={styles.metrica} data-tono={tono}><div className={styles.etiqueta}><h2>{titulo}</h2>{Icon&&<Icon size={16}/>}</div><p className={styles.valor}>{monto}</p>{detalle&&<p className={styles.detalle}>{detalle}</p>}{children}</div>;}
export function Panel({titulo,accion,children,className=''}) {return <section className={`${styles.panel} ${className}`}><header className={styles.encabezado}><h2>{titulo}</h2>{accion}</header><div className={styles.contenido}>{children}</div></section>;}
export function Barra({valor,total,tono='primary'}) {const porcentaje=Math.round(Math.min(100,valor/Math.max(total,1)*100));return <progress aria-label="Progreso" max="100" value={porcentaje} data-tono={tono} className={styles.barra}/>;}
export function Direccion({tipo}) {const Icon=tipo==='Ingreso'?ArrowDownLeft:tipo==='Reposición'?ArrowLeftRight:ArrowUpRight;return <span className={styles.direccion} data-ingreso={tipo==='Ingreso'}><Icon size={18}/></span>;}
export function MovimientoBreve({movimiento:m,onVer}) {return <div className={styles.movimiento}><Direccion tipo={m.tipo}/><div className={styles.concepto}><p>{m.concepto}</p><span>{m.persona} · {m.cajaNombre || m.caja}</span></div><div className={styles.importe}><Monto valor={m.monto} signo={m.tipo==='Ingreso'||(m.tipo==='Ajuste'&&m.entrada)?'+':'−'} moneda={m.moneda||'PYG'}/><span>{fecha(m.fecha)}</span></div>{onVer&&<Button visual="fantasma" aria-label={`Ver ${m.concepto}`} onClick={onVer}><ChevronRight size={16}/></Button>}</div>;}
export function Estado({children,tono='neutral'}) {return <EstadoBase tono={({success:'exito',warning:'alerta',destructive:'peligro',primary:'principal'})[tono]||tono}>{children}</EstadoBase>;}
