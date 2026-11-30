import { useState } from 'react';
import { Home, CreditCard, PlusCircle, History, Bot, Shield, Bell, Check, X } from '../../shared/ui/Iconos';
import { transicionar } from '../../shared/lib/transiciones';
import { Button } from '../../shared/ui';
import styles from './layout.module.css';
export default function Navegacion({activeTab,setActiveTab,esSuperadmin,notificaciones=[],markAsRead,responderSolicitud,secciones,ocultarAvisos=false}) {
 const [abierto,setAbierto]=useState(false);
 const tabs=secciones?[...secciones]:[{id:'inicio',icon:Home,label:'Inicio'},{id:'cuentas',icon:CreditCard,label:'Deudas'},{id:'ingresos',icon:PlusCircle,label:'Ingresos'},{id:'historial',icon:History,label:'Movimientos'},{id:'asistente',icon:Bot,label:'IA'}];
 if(esSuperadmin&&!secciones)tabs.push({id:'admin',icon:Shield,label:'Admin'});
 const noLeidas=notificaciones.filter(n=>!n.leida).length;
 return <nav aria-label="Pantallas móvil" className={styles.navegacion}>{tabs.map(tab=><button key={tab.id} aria-label={tab.label} aria-current={activeTab===tab.id?'page':undefined} onClick={e=>{transicionar(()=>setActiveTab(tab.id),{inmediato:e.detail===0});setAbierto(false);}} className={styles.tab}><tab.icon size={20}/><span>{tab.labelMovil||tab.label}</span></button>)}{!ocultarAvisos&&<button aria-label={noLeidas?`Notificaciones (${noLeidas} sin leer)`:'Notificaciones'} aria-expanded={abierto} className={styles.tab} onClick={()=>{setAbierto(!abierto);markAsRead?.();}}><Bell size={20}/><span>Avisos</span></button>}{abierto&&<section aria-label="Notificaciones" className={styles.notificaciones}>{notificaciones.map(n=><div key={n.id}><p>{n.mensaje||n.titulo}</p>{n.tipo==='solicitud'&&<><Button onClick={()=>responderSolicitud?.(n,true)}><Check size={16}/>Aceptar</Button><Button visual="fantasma" onClick={()=>responderSolicitud?.(n,false)}><X size={16}/>Rechazar</Button></>}</div>)}</section>}</nav>;
}
