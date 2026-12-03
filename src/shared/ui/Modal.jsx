import { useEffect, useId, useRef, useSyncExternalStore } from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import { Drawer } from 'vaul';
import { X } from './Iconos';
import { useBloquearScroll } from '../hooks/useBloquearScroll';
import { cn } from '../lib/cn';
import styles from './Modal.module.css';
const media=()=>typeof window!=='undefined'&&window.matchMedia('(max-width:639px)').matches;
const escuchar=fn=>{const m=window.matchMedia('(max-width:639px)');m.addEventListener('change',fn);return()=>m.removeEventListener('change',fn);};
export function Modal({titulo,ariaLabel,onClose,children,ancho='md',className,cerrarConFondo=true,etiquetaCerrar='Cerrar',sinAnimacion=false}) {
 const id=useId(),panel=useRef(null);
 const movil=useSyncExternalStore(escuchar,media,()=>false);
 const preferencia=useReducedMotion();
 const reducido=preferencia||sinAnimacion;
 useBloquearScroll(true);
 useEffect(()=>{
  const previo=document.activeElement;
  const controles=()=>[...panel.current?.querySelectorAll('a[href],button:not(:disabled),input:not(:disabled):not([type=hidden]),textarea:not(:disabled),[tabindex="0"]')||[]].filter(el=>el.getClientRects().length&&el.getAttribute('aria-hidden')!=='true');
  (controles().find(el=>!el.hasAttribute('data-cerrar'))||panel.current)?.focus({preventScroll:true});
  const teclado=e=>{
   const dialogos=document.querySelectorAll('[role="dialog"]');if(dialogos[dialogos.length-1]!==panel.current)return;
   if(e.defaultPrevented)return;
   if(e.key==='Escape')onClose?.();
   if(e.key==='Tab'){const items=controles(),primero=items[0],ultimo=items.at(-1);if(!primero){e.preventDefault();panel.current.focus();}else if(e.shiftKey&&(document.activeElement===primero||document.activeElement===panel.current)){e.preventDefault();ultimo.focus();}else if(!e.shiftKey&&document.activeElement===ultimo){e.preventDefault();primero.focus();}}
  };
  document.addEventListener('keydown',teclado);
  return()=>{document.removeEventListener('keydown',teclado);previo?.focus?.({preventScroll:true});};
  // El foco se adquiere al montar; escribir no debe volver a enfocarlo.
  // eslint-disable-next-line react-hooks/exhaustive-deps
 },[]);
 const cerrar=onClose&&<button type="button" data-cerrar onClick={onClose} aria-label={etiquetaCerrar} className={styles.cerrar}><X size={20}/></button>;
 if(movil)return <Drawer.Root open onOpenChange={abierto=>{if(!abierto)onClose?.();}} dismissible={cerrarConFondo} shouldScaleBackground={false} handleOnly fixed><Drawer.Portal><Drawer.Overlay className={styles.fondo}/><Drawer.Content onEscapeKeyDown={e=>{const abierto=panel.current?.querySelector('[role="combobox"][aria-expanded="true"]');if(abierto){e.preventDefault();abierto.querySelector('[popover]')?.hidePopover?.();}}} ref={panel} aria-describedby={undefined} aria-label={!titulo?ariaLabel:undefined} className={cn(styles.hoja,className)}><Drawer.Handle className={styles.agarre}/>{cerrar}<Drawer.Title className={styles.titulo}>{titulo||ariaLabel||'Registro'}</Drawer.Title><div className={styles.cuerpo} data-vaul-no-drag>{children}</div></Drawer.Content></Drawer.Portal></Drawer.Root>;
 return <div className={styles.capa}><motion.div aria-hidden="true" className={styles.fondo} initial={{opacity:0}} animate={{opacity:1}} onClick={cerrarConFondo?onClose:undefined}/><motion.div ref={panel} role="dialog" aria-modal="true" aria-labelledby={titulo?id:undefined} aria-label={!titulo?ariaLabel:undefined} tabIndex={-1} data-ancho={ancho} className={cn(styles.panel,className)} initial={reducido?false:{opacity:0,transform:'translateY(8px)'}} animate={{opacity:1,transform:'translateY(0)'}} transition={{type:'spring',damping:30,stiffness:360}}>{cerrar}{titulo&&<h2 id={id} className={styles.titulo}>{titulo}</h2>}<div className={styles.cuerpo}>{children}</div></motion.div></div>;
}
