import styles from "./organizacion.module.css";
import { ShieldCheck, UserPlus, Wallet, Check, Link2, Trash2, Pencil } from '../../../shared/ui/Iconos';
import { Button, Select } from '../../../shared/ui';
import { Avatar, Estado, IdentidadPersona, Panel } from './FinanzasUI';
export default function EquipoOrganizacion({
  roles,
  cajas,
  actor,
  perfiles = {},
  onRol,
  onInvitar,
  onEditarPerfil,
  onEliminar,
  invitaciones,
  onRevocarInvitacion,
  nombreOrganizacion,
  onRenombrar,
  onSalir
}) {
  return <div className={styles.pagina}>
    <div className={styles.metricas}><Panel titulo="Integrantes"><p className={styles.importeGrande}>{Object.keys(roles).length}<span className={styles.secundario}>activos</span></p></Panel><Panel titulo="Administración"><p className={styles.acciones}><ShieldCheck size={20} className={styles.positivo} />{Object.values(roles).filter(r => r === 'Admin').length} con acceso completo</p></Panel><Panel titulo="Invitaciones"><p className={styles.acciones}><Link2 size={20} className={styles.silenciado} />Por enlace o código</p></Panel></div>
    <section className={styles.lista}><div className={styles.encabezado}><div><h2 className={styles.titulo}>Tu equipo</h2><p className={styles.meta}>Permisos directos, apodos y fotos en la misma fila.</p></div><div className={styles.acciones}>{onEditarPerfil && <Button variante="secondary" onClick={onEditarPerfil}><Pencil size={15} />Mi perfil y organización</Button>}{onInvitar && <Button onClick={onInvitar}><UserPlus size={16} />Invitar integrante</Button>}</div></div><ul className={styles.lista}>{Object.entries(roles).map(([nombre, rol]) => <li key={nombre} className={styles.fila}><Avatar nombre={perfiles[nombre]?.nombre || nombre} foto={perfiles[nombre]?.foto} className={styles.avatarGrande} /><div className={styles.concepto}><p className={styles.titulo}><IdentidadPersona nombre={nombre} perfil={perfiles[nombre]} /></p><p className={styles.nombre}><Wallet size={12} />{cajas.find(c => c.responsable === nombre)?.nombre || 'Sin caja asignada'}</p></div><Estado tono="success"><Check size={12} />Activo</Estado><Select className={styles.permiso} aria-label={`Permiso de ${nombre}`} value={rol} disabled={!onRol} onChange={e => onRol?.(nombre, e.target.value)}><option>Admin</option><option>Cargar y ver</option><option>Solo ver</option></Select>{onEliminar && nombre !== actor && rol !== 'Admin' && <Button variante="ghost" tamano="sm" aria-label={`Eliminar integrante ${nombre}`} onClick={() => onEliminar(nombre)}><Trash2 size={15} />Quitar</Button>}</li>)}</ul></section>
    <div className={styles.permisosAyuda}><ShieldCheck size={18} className={styles.icono} /><p className={styles.texto}>Admin administra. Cargar y ver registra movimientos. Solo ver consulta.</p></div>
    {/* Etapa 1j: invitaciones vigentes (solo admin), nombre de la organización y salida. */}
    {invitaciones && <section className={styles.lista} aria-label="Invitaciones vigentes"><div className={styles.encabezado}><div><h2 className={styles.titulo}>Invitaciones vigentes</h2><p className={styles.meta}>Enlaces que todavía permiten unirse.</p></div></div>
      {!invitaciones.length ? <p className={styles.meta}>No hay invitaciones vigentes.</p> : invitaciones.map(i => <div key={i.id} className={styles.barra}><div><p className={styles.nombre}>{i.rol}</p><p className={styles.meta}>{i.usos} de {i.maxUsos} usos · Vence {new Date(`${i.vence}T12:00:00`).toLocaleDateString('es-PY')}</p></div><Button variante="ghost" onClick={() => onRevocarInvitacion?.(i)}>Revocar</Button></div>)}
    </section>}
    {(onRenombrar || onSalir) && <section className={styles.lista} aria-label="Organización"><div className={styles.encabezado}><div><h2 className={styles.titulo}>{nombreOrganizacion || 'Organización'}</h2><p className={styles.meta}>Tus registros quedan en la organización aunque salgas.</p></div><div className={styles.acciones}>{onRenombrar && <Button variante="secondary" onClick={onRenombrar}><Pencil size={15} />Renombrar</Button>}{onSalir && <Button variante="ghost" onClick={onSalir}>Salir de la organización</Button>}</div></div></section>}
  </div>;
}
