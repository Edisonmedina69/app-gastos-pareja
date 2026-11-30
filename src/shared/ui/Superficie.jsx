import styles from './Controles.module.css';
import { cn } from '../lib/cn';
export function Superficie({as:Tag='section',variante='default',interactiva=false,className,...props}) {
 return <Tag className={cn(styles.superficie,styles[({cajaPrincipal:'principal',destacada:'destacada',sutil:'sutil',alerta:'alerta'})[variante]],interactiva && styles.interactiva,className)} {...props} />;
}
export function Estado({tono='neutral',className,...props}) {return <span className={cn(styles.estado,styles[({exito:'exito',alerta:'estadoAlerta',peligro:'estadoPeligro',principal:'estadoPrincipal'})[tono]],className)} {...props} />;}
