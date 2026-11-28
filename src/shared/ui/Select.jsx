import styles from './Select.module.css';
import { Children, forwardRef, isValidElement, useEffect, useId, useRef, useState } from 'react';
import { Check, ChevronDown, Search } from './Iconos';
import { cn } from '../lib/cn';

function textoOpcion(nodo) {
  if(nodo==null || typeof nodo==='boolean')return '';
  if(Array.isArray(nodo))return nodo.map(textoOpcion).join('');
  if(isValidElement(nodo)) {
    if(nodo.props.valor!==undefined)return `${nodo.props.moneda==='PYG'||!nodo.props.moneda?'Gs.':nodo.props.moneda} ${Number(nodo.props.valor||0).toLocaleString('es-PY')}`;
    return textoOpcion(nodo.props.children);
  }
  return String(nodo);
}
function leerOpciones(children) {
  return Children.toArray(children).flatMap(child => !isValidElement(child) ? [] : child.type === 'option' ? [{ value: String(child.props.value ?? textoOpcion(child.props.children)), label: textoOpcion(child.props.children), disabled: child.props.disabled }] : leerOpciones(child.props.children));
}
/** Combobox de selección única. El control oculto conserva FormData y validación nativa. */
export const Select = forwardRef(function Select({ children, opciones, value, defaultValue, onChange, searchable = false, className, name, id, disabled, required, renderValue, ...props }, ref) {
  const items = opciones?.map(o => ({ ...o, value: String(o.value ?? o.valor), label: o.label ?? o.etiqueta })) || leerOpciones(children);
  const [interno, setInterno] = useState(defaultValue ?? items[0]?.value ?? '');
  const actual = String(value ?? interno);
  const [arriba, setArriba] = useState(false);
  const [teclado, setTeclado] = useState(false);
  const [abierto, setAbierto] = useState(false);
  const [busqueda, setBusqueda] = useState('');
  const [activo, setActivo] = useState(0);
  const contenedor = useRef(null);
  const nativo = useRef(null);
  const flotante=useRef(null);
  const lista = useId();
  const filtrados = items.filter(o => String(o.label).toLocaleLowerCase().includes(busqueda.toLocaleLowerCase()));
  const seleccionado = items.find(o => o.value === actual);
  function cerrar() { setAbierto(false); setBusqueda(''); }
  function elegir(opcion) {
    if (!opcion || opcion.disabled) return;
    setInterno(opcion.value);
    onChange?.({ target: { value: opcion.value, name }, currentTarget: { value: opcion.value, name } });
    cerrar(); contenedor.current?.focus();
  }
  useEffect(() => {
    if (!abierto) return;
    const fuera = e => { if (!contenedor.current?.contains(e.target)) cerrar(); };
    document.addEventListener('pointerdown', fuera);
    return () => document.removeEventListener('pointerdown', fuera);
  }, [abierto]);
  useEffect(() => { if (abierto) contenedor.current?.querySelector('[data-active="true"]')?.scrollIntoView({ block: 'nearest' }); }, [activo, abierto]);
  const abrir = () => { if (!disabled) { const rect=contenedor.current?.getBoundingClientRect(); setArriba(rect && innerHeight-rect.bottom<280 && rect.top>280); setActivo(Math.max(0, items.findIndex(o => o.value === actual))); setAbierto(true); } };
  useEffect(()=>{
    if(!abierto || !flotante.current)return;
    const menu=flotante.current;
    const posicionar=()=>{const r=contenedor.current.getBoundingClientRect();menu.style.setProperty('--select-x',`${Math.min(r.left,innerWidth-r.width-8)}px`);menu.style.setProperty('--select-width',`${r.width}px`);menu.style.setProperty('--select-y',`${arriba?Math.max(8,r.top-menu.offsetHeight-6):r.bottom+6}px`);};
    if(menu.showPopover)menu.showPopover();posicionar();
    const cambio=e=>{if(e.newState==='closed')cerrar();};
    menu.addEventListener('toggle',cambio);window.addEventListener('resize',posicionar);window.addEventListener('scroll',posicionar,true);
    return()=>{menu.removeEventListener('toggle',cambio);window.removeEventListener('resize',posicionar);window.removeEventListener('scroll',posicionar,true);};
  },[abierto,arriba]);
  return <div className={styles.root}>
    <div {...props} id={id} ref={node => { contenedor.current = node; if (typeof ref === 'function') ref(node); else if (ref) ref.current = node; }} role="combobox" tabIndex={disabled ? -1 : 0} aria-expanded={abierto} aria-controls={lista} aria-haspopup="listbox" aria-disabled={disabled || undefined} aria-required={required || undefined} aria-activedescendant={abierto && filtrados.length ? `${lista}-${activo}` : undefined}
      className={cn(styles.trigger,className)}
      onClick={e => { if (e.target.closest('[role="listbox"], [data-select-search]')) return; e.preventDefault(); setTeclado(false); if (abierto) cerrar(); else abrir(); }}
      onKeyDown={e => {
        if (e.key === 'Escape' && abierto) { e.preventDefault(); e.stopPropagation(); cerrar(); contenedor.current?.focus(); }
        setTeclado(true);
        if (['ArrowDown','ArrowUp','Home','End'].includes(e.key)) {
          e.preventDefault(); if (!abierto) { abrir(); return; } if(!filtrados.length)return;
          const paso = e.key === 'ArrowUp' ? -1 : 1;
          let siguiente = e.key === 'Home' ? 0 : e.key === 'End' ? filtrados.length - 1 : (activo + paso + filtrados.length) % filtrados.length;
          for (let n = 0; n < filtrados.length && filtrados[siguiente]?.disabled; n++) siguiente = (siguiente + paso + filtrados.length) % filtrados.length;
          setActivo(siguiente);
        }
        if ((e.key === 'Enter' || e.key === ' ') && e.target === contenedor.current) { e.preventDefault(); if (abierto) elegir(filtrados[activo]); else abrir(); }
        if (e.key === 'Tab') cerrar();
        if (!searchable && e.key.length === 1 && e.key !== ' ') { const index = items.findIndex(o => !o.disabled && String(o.label).toLowerCase().startsWith(e.key.toLowerCase())); if (index >= 0) { if (!abierto) abrir(); setActivo(index); } }
      }}>
      <span className={styles.valor}>{renderValue ? renderValue(seleccionado) : seleccionado?.label || 'Seleccionar'}</span><ChevronDown size={16} className={styles.flecha} />
      <select onClick={e => {e.preventDefault();e.stopPropagation();}} ref={nativo} aria-hidden="true" tabIndex={-1} className={styles.nativo} name={name} required={required} disabled={disabled} value={actual} onInvalid={e => { e.preventDefault(); contenedor.current?.focus(); abrir(); }} onChange={e => elegir(items.find(o => o.value === e.target.value))}>{items.map((o,i) => <option key={`${o.value}-${i}`} value={o.value} disabled={o.disabled}>{o.label}</option>)}</select>
      {abierto && <div ref={flotante} popover="auto" data-keyboard={teclado || undefined} data-arriba={arriba || undefined} className={styles.popover} onClick={e => e.stopPropagation()}>
        {searchable && <div className={styles.busqueda}><Search size={16} className={styles.flecha} /><input data-select-search aria-label="Buscar opciones" autoFocus value={busqueda} onChange={e => {setBusqueda(e.target.value);setActivo(0);}}  placeholder="Buscar…" onKeyDown={e => {if (e.key === 'Enter') { e.preventDefault(); elegir(filtrados[activo]); }}} /></div>}
        <div role="listbox" id={lista} className={styles.lista} aria-label={props['aria-label'] || 'Opciones'}>{filtrados.map((op,i) => <div key={op.value} role="option" id={`${lista}-${i}`} aria-selected={actual === op.value} aria-disabled={op.disabled || undefined} data-active={activo === i} onPointerMove={() => setActivo(i)} onClick={() => elegir(op)} className={styles.opcion}><span>{op.label}</span>{actual === op.value && <Check size={16} className={styles.flecha} />}</div>)}{!filtrados.length && <p className={styles.vacio}>Sin resultados</p>}</div>
      </div>}
    </div>
  </div>;
});
