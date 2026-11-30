import NumberFlow from '@number-flow/react';
import { useReducedMotion } from 'framer-motion';
import { useMontosOcultos } from '../hooks/useMontosOcultos';
import styles from './Monto.module.css';

export function Monto({valor,moneda='PYG',protagonista=false,signo=''}) {
 const reducido=useReducedMotion();
 const oculto=useMontosOcultos();
 const numero=Number(valor)||0;
 const prefijo=moneda==='PYG'?'Gs.':moneda;
 const formato={maximumFractionDigits:moneda==='PYG'?0:2,minimumFractionDigits:moneda==='PYG'?0:2};
 return <span className={`${styles.monto} ${protagonista?styles.protagonista:''}`} data-oculto={oculto?'true':undefined}><span aria-hidden="true" className={styles.moneda}>{signo}{prefijo}</span>{oculto?<span aria-hidden="true" className={styles.mascara}>*****</span>:<NumberFlow aria-hidden="true" className={styles.numero} value={numero} locales="es-PY" format={formato} animated={!reducido} />}<span className={styles.lector}>{oculto?`${signo}${prefijo} *****`:`${signo}${prefijo} ${new Intl.NumberFormat('es-PY',formato).format(numero)}`}</span></span>;
}
