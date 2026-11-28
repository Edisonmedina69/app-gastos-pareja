import { useEffect, useState } from 'react';
import { Command } from 'cmdk';
import { Modal } from './Modal';
import { Button } from './Button';
import { Plus, Search, Wallet, Users } from './Iconos';
import { configurarFeedback, feedbackHabilitado } from '../lib/feedback';
import styles from './EntradaRapida.module.css';
import { aplicarTema } from '../lib/tema';
export function EntradaRapida({onGasto,onIngreso,onEvento,onNavegar}) {
 const [abierto,setAbierto]=useState(false),[sonido,setSonido]=useState(feedbackHabilitado),[teclado,setTeclado]=useState(false);
 useEffect(()=>{const tecla=e=>{if((e.metaKey||e.ctrlKey)&&e.key.toLowerCase()==='k'){e.preventDefault();setTeclado(true);setAbierto(v=>!v);}};window.addEventListener('keydown',tecla);return()=>window.removeEventListener('keydown',tecla);},[]);
 const ejecutar=fn=>{setAbierto(false);setTimeout(fn,0);};
 return <><Button visual="fantasma" aria-label="Entrada rápida" onClick={()=>{setTeclado(false);setAbierto(true);}}><span className={styles.atajo}><Search size={17}/><kbd>Ctrl K</kbd></span></Button>{abierto&&<Modal titulo="Entrada rápida" sinAnimacion={teclado} onClose={()=>setAbierto(false)}><Command className={styles.comando} label="Buscar acción"><Command.Input placeholder="¿Qué querés registrar?"/><Command.List><Command.Empty>Sin acciones para esa búsqueda.</Command.Empty><Command.Item onSelect={()=>ejecutar(onGasto)}><Plus size={18}/>Gasto rápido</Command.Item><Command.Item onSelect={()=>ejecutar(onIngreso)}><Wallet size={18}/>Registrar ingreso</Command.Item><Command.Item onSelect={()=>ejecutar(onEvento)}><Plus size={18}/>Nuevo evento</Command.Item><Command.Item onSelect={()=>ejecutar(()=>onNavegar('equipo'))}><Users size={18}/>Equipo</Command.Item><Command.Item onSelect={()=>{const siguiente=!sonido;configurarFeedback(siguiente);setSonido(siguiente);}}>{sonido?'Desactivar':'Activar'} sonido y vibración</Command.Item><Command.Group heading="Apariencia"><Command.Item onSelect={()=>aplicarTema({hue:155})}>Tema esmeralda</Command.Item><Command.Item onSelect={()=>aplicarTema({hue:25})}>Tema terracota</Command.Item><Command.Item onSelect={()=>aplicarTema({hue:240})}>Tema tinta</Command.Item><Command.Item onSelect={()=>aplicarTema({densidad:.85})}>Espacio compacto</Command.Item><Command.Item onSelect={()=>aplicarTema({densidad:1})}>Espacio normal</Command.Item><Command.Item onSelect={()=>aplicarTema({radio:.5})}>Esquinas discretas</Command.Item><Command.Item onSelect={()=>aplicarTema({radio:1})}>Esquinas suaves</Command.Item></Command.Group></Command.List></Command></Modal>}</>;
}
