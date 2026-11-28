import { Superficie, Estado } from './Superficie';
import styles from './Card.module.css';
export function Card(props) {return <Superficie {...props}/>;}
export function Badge({tono='neutral',...props}) {return <Estado tono={({primary:'principal',success:'exito',warning:'alerta',destructive:'peligro'})[tono]||tono} {...props}/>;}
export function Skeleton({className,...props}) {return <div className={`${styles.esqueleto} ${className||''}`} {...props}/>;}
