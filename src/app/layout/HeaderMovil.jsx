import { cloneElement, isValidElement, useState } from 'react';
import { LogOut, Shield, Pencil, Key } from '../../shared/ui/Iconos';
import { Link } from 'react-router-dom';
import { cerrarSesion } from '../../services/auth.service';
import { confirmarCierreGlobal } from '../../features/auth/lib/confirmarCierreGlobal';
import { IconButton } from '../../shared/ui';
import styles from './layout.module.css';
export default function HeaderMovil({datosHogar,usuarioActual,onEditarPerfil,onSalir=cerrarSesion,onCerrarGlobal=confirmarCierreGlobal,acciones,selectorEspacio}) {
 const [abierto,setAbierto]=useState(false);
 const marca=opcion=><span className={styles.organizacion}><span className={styles.marca}>{datosHogar?.foto_organizacion?<img src={datosHogar.foto_organizacion} alt="" className={styles.marcaImg}/>:'Ñ'}</span><span className={styles.nombreOrganizacion}><strong>{opcion?.label||datosHogar?.nombre_familia||'ÑandeFinanza'}</strong><small>Espacio activo</small></span></span>;
 return <header className={styles.headerMovil}>{isValidElement(selectorEspacio)?cloneElement(selectorEspacio,{renderValue:marca}):marca()}<div className={styles.headerAcciones}>{acciones}<IconButton etiqueta="Menú de perfil" aria-expanded={abierto} onClick={()=>setAbierto(!abierto)}><span className={styles.avatar}>{usuarioActual?.foto?<img src={usuarioActual.foto} alt="" className={styles.avatarImg}/>:usuarioActual?.nombre?.charAt(0)||'Ñ'}</span></IconButton>{abierto&&<div className={styles.menu}><div className={styles.identidadFila}><strong>{usuarioActual?.nombre}</strong>{usuarioActual?.apodo&&<span className={styles.apodoTag}>{usuarioActual.apodo}</span>}</div>{onEditarPerfil&&<button type="button" className={styles.editarPerfil} onClick={()=>{setAbierto(false);onEditarPerfil();}}><Pencil size={14}/>Editar perfil y fotos</button>}<Link to="/cambiar-contrasena" className={styles.editarPerfil} onClick={()=>setAbierto(false)}><Key size={14}/>Cambiar contraseña</Link><button className={styles.salir} onClick={()=>{setAbierto(false);onSalir();}}><LogOut size={16}/>Cerrar sesión</button><button className={styles.salir} onClick={()=>{setAbierto(false);onCerrarGlobal('Sesiones cerradas');}}><Shield size={15}/>Cerrar en todos los dispositivos</button></div>}</div></header>;
}
