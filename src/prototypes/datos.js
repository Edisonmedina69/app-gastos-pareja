export const personas = ['Fernando', 'Nelson', 'Cristian', 'Edison'];
export const perfilesIniciales = {
  Fernando: { nombre: 'Fernando', apodo: '@fer', foto: 'data:image/svg+xml;utf8,<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 80 80"><rect width="80" height="80" rx="40" fill="%230f6b47"/><circle cx="40" cy="30" r="14" fill="%23d8f5e5"/><path d="M16 70c4-14 14-21 24-21s20 7 24 21" fill="%23d8f5e5"/></svg>' },
  Nelson: { nombre: 'Nelson', apodo: '@nel', foto: 'data:image/svg+xml;utf8,<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 80 80"><rect width="80" height="80" rx="40" fill="%23185b4a"/><circle cx="40" cy="30" r="14" fill="%23e3f9ee"/><path d="M16 70c4-14 14-21 24-21s20 7 24 21" fill="%23e3f9ee"/></svg>' },
  Cristian: { nombre: 'Cristian', apodo: '@cris', foto: 'data:image/svg+xml;utf8,<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 80 80"><rect width="80" height="80" rx="40" fill="%23217553"/><circle cx="40" cy="30" r="14" fill="%23ebfbf2"/><path d="M16 70c4-14 14-21 24-21s20 7 24 21" fill="%23ebfbf2"/></svg>' },
  Edison: { nombre: 'Edison', apodo: '@edi', foto: 'data:image/svg+xml;utf8,<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 80 80"><rect width="80" height="80" rx="40" fill="%230b5339"/><circle cx="40" cy="30" r="14" fill="%23d0f2df"/><path d="M16 70c4-14 14-21 24-21s20 7 24 21" fill="%23d0f2df"/></svg>' }
};
export const logosEspaciosIniciales = {
  CaninDevs: 'data:image/svg+xml;utf8,<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 80 80"><rect width="80" height="80" rx="18" fill="%230f6b47"/><path d="M24 52V28h10l12 15V28h10v24H46L34 37v15z" fill="%23f2fcf6"/></svg>',
  'Familia Medina': 'data:image/svg+xml;utf8,<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 80 80"><rect width="80" height="80" rx="18" fill="%23197852"/><path d="M40 20L18 38h7v20h11V45h8v13h11V38h7z" fill="%23f2fcf6"/></svg>'
};
export const usuarios = personas.map(nombre => ({ id: nombre, nombre, ...perfilesIniciales[nombre] }));
export const cajasIniciales = [
  { id: 'Principal', nombre: 'Caja Principal', responsable: 'Fernando', principal: true, saldo: 6000000 },
  { id: 'Edison', nombre: 'Caja de Edison', responsable: 'Edison', saldo: 1200000 },
  { id: 'Nelson', nombre: 'Caja de Nelson', responsable: 'Nelson', saldo: 600000 },
];
export const movimientosIniciales = [
  ['m1', 'Mensualidad · Portal comercial', 'Fernando', 'Principal', 2400000, 'Ingreso', '2026-11-27', 'Clientes', 'Gastos Diarios'],
  ['m2', 'Servidor Cloud / Hosting', 'Edison', 'Edison', 320000, 'Egreso', '2026-11-15', 'Servicios', 'Gastos Diarios'],
  ['m3', 'Combustible', 'Edison', 'Edison', 250000, 'Egreso', '2026-11-25', 'Transporte', 'Visita Cliente CDE'],
  ['m4', 'Hospedaje', 'Edison', 'Edison', 280000, 'Egreso', '2026-11-25', 'Viajes', 'Visita Cliente CDE'],
  ['m5', 'Almuerzo cliente', 'Cristian', 'Principal', 90000, 'Egreso', '2026-11-25', 'Comidas', 'Visita Cliente CDE'],
  ['m6', 'Sueldo · Desarrollo', 'Edison', 'Edison', 4500000, 'Ingreso', '2026-11-05', 'Sueldo', 'Gastos Diarios'],
  ['m7', 'Reposición · Insumos', 'Nelson', 'Principal', 180000, 'Reposición', '2026-11-23', 'Oficina', 'Gastos Diarios'],
  ['m8', 'Reserva · Asado', 'Nelson', 'Principal', 450000, 'Egreso', '2026-11-24', 'Equipo', 'Fiesta Fin de Año'],
  ['m9', 'Soporte mensual', 'Fernando', 'Principal', 1600000, 'Ingreso', '2026-11-20', 'Clientes', 'Gastos Diarios'],
].map(([id, concepto, persona, caja, monto, tipo, fecha, categoria, evento], i) => ({ id, concepto, persona, caja, monto, tipo, fecha, categoria, evento, medio: 'transferencia', comprobante: String(84920 + i), usuario_id: persona, moneda: 'PYG', mes: 11, anio: 2026 }));
export const clientesIniciales = [
  { id: 'c1', nombre: 'Comercial del Este', concepto: 'Portal comercial · Noviembre', monto: 2400000, vencimiento: '2026-11-30', estado: 'Pendiente', iniciales: 'CE' },
  { id: 'c2', nombre: 'Estudio Norte', concepto: 'Mantenimiento web · Noviembre', monto: 850000, vencimiento: '2026-11-25', estado: 'Vencido', iniciales: 'EN' },
  { id: 'c3', nombre: 'Clínica Central', concepto: 'Sistema de turnos · Noviembre', monto: 1600000, vencimiento: '2026-11-20', estado: 'Cobrado', iniciales: 'CC' },
];
export const programadosIniciales = [
  { id: 'p1', descripcion: 'Sueldo · Desarrollo', monto: 4500000, moneda: 'PYG', dia_recurrencia: 5, solo_dias_habiles: true, ajuste_dia_habil: 'anterior', usuario_id: 'Edison', categoria: 'Sueldo', caja: 'Edison' },
  { id: 'p2', descripcion: 'Soporte recurrente', monto: 1800000, moneda: 'PYG', dia_recurrencia: 30, solo_dias_habiles: true, ajuste_dia_habil: 'anterior', usuario_id: 'Fernando', categoria: 'Servicio', caja: 'Principal' },
];
export const deudaInicial = { id: 'd1', titulo: 'Equipos de trabajo', tipo: 'fija', creador_id: 'Edison', alcance: 'individual', estado: 'activa', moneda: 'PYG', medio_pago: 'transferencia', tasa_interes: 0,
  cuotas_detalle: Array.from({ length: 12 }, (_, i) => ({ id: `q${i}`, numero_cuota: i + 1, monto_cuota: 480000, monto_abonado: i < 7 ? 480000 : 0, estado: i < 7 ? 'pagado' : 'pendiente', fecha_vencimiento: `2026-${String(i < 7 ? i + 1 : 12).padStart(2, '0')}-05` })) };
export const eventosIniciales = [
  { id: 'viaje', nombre: 'Viaje visita a cliente CDE', tipo: 'Viaje', fecha: '2026-11-25', involucrados: ['Edison', 'Cristian'], gastos: [
    { id: 'e1', concepto: 'Combustible', persona: 'Edison', monto: 250000, medio: 'transferencia', estado: 'Pendiente de OK' },
    { id: 'e2', concepto: 'Hospedaje', persona: 'Edison', monto: 280000, medio: 'transferencia', estado: 'Pendiente de OK' },
    { id: 'e3', concepto: 'Almuerzo cliente', persona: 'Cristian', monto: 90000, medio: 'transferencia', estado: 'Pendiente de OK' },
  ] },
  { id: 'fiesta', nombre: 'Asado / Fiesta Fin de Año', tipo: 'Fiesta / Reunión', fecha: '2026-12-18', involucrados: ['Nelson', 'Cristian'], gastos: [{ id: 'e4', concepto: 'Reserva del quincho', persona: 'Nelson', monto: 450000, medio: 'transferencia', estado: 'Pendiente de OK' }] },
];

// Pagos históricos vinculados: forman parte del saldo inicial de las cajas.
movimientosIniciales.push(...Array.from({length:7},(_,i)=>({
 id:`pago-equipo-${i}`,concepto:'Pago Deuda: Equipos de trabajo',persona:'Edison',usuario_id:'Edison',caja:'Edison',monto:480000,moneda:'PYG',tipo:'Egreso',fecha:`2026-${String(i+1).padStart(2,'0')}-05`,categoria:'Deudas',evento:'Gastos Diarios',medio:'transferencia',comprobante:`EQ-0${i+1}`,deudaId:'d1',cuotaId:`q${i}`,aporteDeuda:480000
})));
