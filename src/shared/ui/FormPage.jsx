import { useEffect, useRef } from 'react';
import { ArrowLeft } from './Iconos';
import styles from './FormPage.module.css';
export function FormPage({children,onClose,ariaLabel='Registro',resumen}) {
 const heading=useRef(null);
 useEffect(()=>{heading.current?.focus();window.scrollTo(0,0);},[]);
 return <section className={`form-page ${styles.pagina}`} aria-label={ariaLabel}><header className={styles.encabezado}><button type="button" aria-label="Volver" onClick={onClose} className={styles.volver}><ArrowLeft size={20}/></button><h1 ref={heading} tabIndex={-1} className={styles.titulo}>{ariaLabel}</h1></header><div className={styles.disposicion}><div className={`form-page-fields ${styles.campos}`}>{children}</div><aside aria-label="Resumen del registro" className={styles.resumen}><h2>Resumen</h2>{resumen||<p>Revisá los datos antes de guardar.</p>}<p>Los cambios se guardan al confirmar.</p></aside></div></section>;
}
