import { call } from './store';
let clave = 'qa-sesion:qa-hogar';
const oyentes = new Set();
export const listarCatalogosSistema = grupo => call('listarCatalogosSistema', [grupo]);
export const obtenerClaveContextoCatalogos = () => clave;
export const escucharContextoCatalogos = fn => { oyentes.add(fn); return () => oyentes.delete(fn); };
export function cambiarContextoCatalogosQA(nuevaClave) { clave = nuevaClave; oyentes.forEach(fn => fn()); }
export const insertarCatalogoQA = fila => call('insertarCatalogoSistemaQA', [fila]);
