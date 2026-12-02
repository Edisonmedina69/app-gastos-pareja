import { useCallback, useEffect, useState } from 'react';
import { Button, Estado, Field, Input, Modal, Select } from '../../../shared/ui';
import { Monto } from '../../../shared/ui/Monto';
import { avisarError, avisarExito } from '../../../shared/lib/avisos';
import {
  listarOrganizacionesSuperadmin, listarMiembrosSuperadmin, cambiarPlantillaSuperadmin,
  desactivarMiembroSuperadmin, renombrarOrganizacionSuperadmin, listarCajasSuperadmin, desactivarCajaVaciaSuperadmin,
} from '../../../services/organizacion.service';
import styles from './SuperadminOrganizaciones.module.css';

const PLANTILLAS = [['admin', 'Admin'], ['miembro', 'Cargar y ver'], ['contador', 'Contador'], ['lectura', 'Solo ver']];
const exigir = async solicitud => { const r = await solicitud; if (r?.error) throw r.error; return r.data; };

/**
 * Superadmin sobre organizaciones (etapa 1i): métricas por espacio, integrantes, plantilla de permisos,
 * baja con motivo y renombrar. Todo pasa por RPC con es_superadmin(); el servidor impide dejar una
 * organización sin administrador y audita cada acción. Solo puede retirar cajas vacías; no ve sus saldos ni movimientos.
 */
export default function SuperadminOrganizaciones() {
  const [espacios, setEspacios] = useState(null);
  const [abierta, setAbierta] = useState(null);
  const [miembros, setMiembros] = useState([]);
  const [cajas, setCajas] = useState(null);
  const [modal, setModal] = useState(null);
  const [texto, setTexto] = useState('');
  const [ocupado, setOcupado] = useState(false);

  const cargar = useCallback(async () => {
    try { setEspacios(await exigir(listarOrganizacionesSuperadmin())); } catch (e) { avisarError(e); setEspacios([]); }
  }, []);
  const cargarMiembros = useCallback(async id => {
    try { setMiembros(await exigir(listarMiembrosSuperadmin(id))); } catch (e) { avisarError(e); setMiembros([]); }
  }, []);
  const cargarCajas = useCallback(async id => {
    try { setCajas(await exigir(listarCajasSuperadmin(id))); } catch (e) { avisarError(e); setCajas([]); }
  }, []);
  useEffect(() => { cargar(); }, [cargar]);

  const alternar = id => {
    if (abierta === id) { setAbierta(null); return; }
    setAbierta(id); setMiembros([]); setCajas(null); cargarMiembros(id);
    if (espacios.find(e => e.id === id)?.tipo === 'organizacion') cargarCajas(id);
  };
  const ejecutar = async (accion, mensaje) => {
    if (ocupado) return false;
    setOcupado(true);
    try {
      await accion(); avisarExito(mensaje);
      const esOrganizacionAbierta = espacios.find(e => e.id === abierta)?.tipo === 'organizacion';
      await Promise.all([cargar(), abierta && cargarMiembros(abierta), abierta && esOrganizacionAbierta && cargarCajas(abierta)]);
      return true;
    }
    catch (e) { avisarError(e); return false; }
    finally { setOcupado(false); }
  };

  const organizaciones = (espacios || []).filter(e => e.tipo === 'organizacion');
  if (espacios === null) return <p role="status" className={styles.vacio}>Cargando organizaciones…</p>;
  return <section className={styles.panel} aria-label="Organizaciones">
    <div className={styles.barra}>
      <p className={styles.resumen}>{organizaciones.length} organizaciones · {espacios.length - organizaciones.length} hogares sin migrar</p>
      <Button variante="secondary" onClick={cargar} disabled={ocupado}>Actualizar</Button>
    </div>
    {!organizaciones.length ? <p className={styles.vacio}>Todavía no hay organizaciones.</p> : <div className={styles.lista}>
      {organizaciones.map(o => <article key={o.id} className={styles.fila}>
        <button type="button" className={styles.abrir} aria-expanded={abierta === o.id} onClick={() => alternar(o.id)}>
          <span className={styles.nombre}>{o.nombre}</span>
          <span className={styles.metricas}>
            <span>{o.miembros_activos} integrantes</span><span>{o.admins} admin</span><span>{o.cajas} cajas</span>
            <span>{o.operaciones} movimientos</span><span>{o.ultimo_movimiento ? `Último: ${new Date(`${o.ultimo_movimiento}T12:00:00`).toLocaleDateString('es-PY')}` : 'Sin movimientos'}</span>
          </span>
        </button>
        <div className={styles.acciones}>
          <Monto valor={Number(o.saldo_base)} />
          {o.admins === 0 && <Estado tono="warning">Sin admin</Estado>}
          <Button variante="ghost" onClick={() => { setTexto(o.nombre); setModal({ tipo: 'renombrar', datos: o }); }}>Renombrar</Button>
        </div>
        {abierta === o.id && <div className={styles.detalle}>
          {!miembros.length ? <p role="status" className={styles.resumen}>Cargando integrantes…</p> : miembros.map(m => <div key={m.miembro_id} className={styles.miembro} data-inactivo={!m.activo}>
            <div className={styles.persona}><strong>{m.nombre}</strong><span>{m.email || 'Sin email'}{!m.activo && ' · Inactivo'}</span></div>
            <Select aria-label={`Plantilla de ${m.nombre}`} value={m.plantilla} disabled={!m.activo || ocupado}
              onChange={e => ejecutar(() => exigir(cambiarPlantillaSuperadmin(o.id, m.miembro_id, e.target.value)), 'Plantilla actualizada')}>
              {PLANTILLAS.map(([valor, etiqueta]) => <option key={valor} value={valor}>{etiqueta}</option>)}
            </Select>
            <div className={styles.acciones}>{m.activo && <Button variante="ghost" disabled={ocupado} onClick={() => { setTexto(''); setModal({ tipo: 'desactivar', datos: { organizacion: o, miembro: m } }); }}>Desactivar</Button>}</div>
          </div>)}
          {o.tipo === 'organizacion' && <section className={styles.cajas} aria-label={`Cajas de ${o.nombre}`}>
            <h3 className={styles.tituloCajas}>Cajas</h3>
            {cajas === null ? <p role="status" className={styles.resumen}>Cargando cajas…</p> : cajas.length === 0 ? <p className={styles.resumen}>No hay cajas.</p> : cajas.map(c => {
              const vacia = c.movimientos === 0 && c.referencias === 0;
              return <div key={c.cuenta_id} className={styles.caja} data-inactiva={!c.activa}>
                <div className={styles.persona}>
                  <strong>{c.nombre}{c.es_principal ? ' · Principal' : ''}</strong>
                  <span>{c.moneda} · Responsable: {c.responsable}</span>
                  <span>{!c.activa ? 'Inactiva' : vacia ? 'Vacía' : `${c.movimientos} movimientos · ${c.referencias} referencias`}</span>
                </div>
                <div className={styles.acciones}>
                  {c.activa && vacia && !c.es_principal && <Button variante="ghost" disabled={ocupado} onClick={() => {
                    setTexto('Caja duplicada'); setModal({ tipo: 'desactivarCaja', datos: { organizacion: o, caja: c } });
                  }}>Desactivar caja</Button>}
                  {c.activa && (!vacia || c.es_principal) && <span className={styles.resumen}>Protegida</span>}
                  {!c.activa && <Estado tono="warning">Inactiva</Estado>}
                </div>
              </div>;
            })}
          </section>}
        </div>}
      </article>)}
    </div>}
    {modal?.tipo === 'renombrar' && <Modal titulo="Renombrar organización" onClose={() => setModal(null)}><form className={styles.formulario} onSubmit={async e => {
      e.preventDefault();
      if (await ejecutar(() => exigir(renombrarOrganizacionSuperadmin(modal.datos.id, texto)), 'Organización renombrada')) setModal(null);
    }}><Field label="Nombre">{props => <Input {...props} value={texto} onChange={e => setTexto(e.target.value)} maxLength={80} required />}</Field>
      <div className={styles.acciones}><Button variante="secondary" onClick={() => setModal(null)}>Cancelar</Button><Button type="submit" cargando={ocupado}>Guardar</Button></div></form></Modal>}
    {modal?.tipo === 'desactivar' && <Modal titulo="Desactivar integrante" onClose={() => setModal(null)}><form className={styles.formulario} onSubmit={async e => {
      e.preventDefault();
      if (await ejecutar(() => exigir(desactivarMiembroSuperadmin(modal.datos.organizacion.id, modal.datos.miembro.miembro_id, texto)), 'Integrante desactivado')) setModal(null);
    }}><p className={styles.resumen}>{modal.datos.miembro.nombre} deja de acceder a {modal.datos.organizacion.nombre}. Sus registros se conservan.</p>
      <Field label="Motivo">{props => <Input {...props} value={texto} onChange={e => setTexto(e.target.value)} maxLength={200} required />}</Field>
      <div className={styles.acciones}><Button variante="secondary" onClick={() => setModal(null)}>Cancelar</Button><Button type="submit" cargando={ocupado}>Desactivar</Button></div></form></Modal>}
    {modal?.tipo === 'desactivarCaja' && <Modal titulo="Desactivar caja vacía" onClose={() => setModal(null)}><form className={styles.formulario} onSubmit={async e => {
      e.preventDefault();
      if (await ejecutar(() => exigir(desactivarCajaVaciaSuperadmin(modal.datos.organizacion.id, modal.datos.caja.cuenta_id, texto)), 'Caja desactivada')) setModal(null);
    }}><p className={styles.resumen}>{modal.datos.caja.nombre} dejará de aparecer entre las cajas activas de {modal.datos.organizacion.nombre}. No tiene movimientos ni referencias; se conserva el registro de auditoría.</p>
      <Field label="Motivo">{props => <Input {...props} value={texto} onChange={e => setTexto(e.target.value)} maxLength={200} required />}</Field>
      <div className={styles.acciones}><Button variante="secondary" onClick={() => setModal(null)}>Cancelar</Button><Button type="submit" cargando={ocupado}>Desactivar caja</Button></div></form></Modal>}
  </section>;
}
