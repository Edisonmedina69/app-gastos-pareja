// Fixture local: los servicios quedan bloqueados/sustituidos por qa/vite.config.js.
import { useState } from 'react';
import { createRoot } from 'react-dom/client';
import { MemoryRouter } from 'react-router-dom';
import { Toaster } from 'react-hot-toast';
import '../src/index.css';
import Formularios from '../src/prototypes/FormulariosPrototipo';
import ModalPagarFijo from '../src/features/deudas/components/modales/ModalPagarFijo';
import ModalAbono from '../src/features/deudas/components/modales/ModalAbono';
import ModalDebitoFijo from '../src/features/deudas/components/modales/ModalDebitoFijo';
import { aplicarTema } from '../src/shared/lib/tema';
import { alternarMontosOcultos } from '../src/shared/hooks/useMontosOcultos';

aplicarTema({}, false);
alternarMontosOcultos(false);
const cajas = [{ id: 'caja', nombre: 'Caja Principal', responsable: 'Ana', principal: true, moneda: 'PYG', saldo: 2000000 }];
const cliente = { id: 'cliente', nombre: 'Cliente histórico', concepto: 'Mantenimiento de septiembre', monto: 120000, moneda: 'PYG', vencimiento: '2026-09-30', frecuencia: 'mensual', tipoPlan: 'mensual', planId: 'plan', planActivo: true };
const fijo = { id: 'fijo', concepto: 'Internet de oficina', titulo: 'Internet de oficina', monto: 120000, moneda: 'PYG', vencimiento: '2026-09-05', medio_pago: 'efectivo', caja_debito_id: 'caja' };
const cuota = { cuota: { id: 'cuota', numero_cuota: 1, monto_cuota: 120000, monto_abonado: 0, fecha_vencimiento: '2026-09-05' }, maestra: { id: 'prestamo', titulo: 'Equipo de trabajo', tipo: 'fija', moneda: 'PYG', medio_pago: 'efectivo' } };
export default function Fixture() {
  const tipo = new URLSearchParams(location.search).get('tipo') || 'cobro';
  const [resultado, setResultado] = useState(null);
  const guardar = async valores => { setResultado(valores); window.__historicoGuardado = valores; return true; };
  const comunes = { onClose: () => {}, onGuardado: () => {}, usuarioActual: { id: 'ana', nombre: 'Ana' }, datosHogar: { espacio_id: 'qa', rol: 'admin' }, cajas };
  return <MemoryRouter><main className="prototipo" style={{ padding: '24px', maxWidth: '1100px', margin: 'auto' }}>
    {resultado && <output aria-label="Resultado">{JSON.stringify(resultado)}</output>}
    {tipo === 'fijo' ? <ModalPagarFijo {...comunes} gastoFijoAPagar={fijo} alGuardar={guardar} />
      : tipo === 'cuota' ? <ModalAbono {...comunes} pagoSeleccionado={cuota} monedaGlobal="PYG" alGuardar={guardar} />
        : tipo === 'debito' ? <ModalDebitoFijo {...comunes} deuda={fijo} onConfirmar={guardar} />
          : <Formularios {...comunes} tipo={tipo} datos={tipo === 'cobro' ? cliente : undefined} actor="Ana" clientes={[cliente]} personas={['Ana']} previsiones={[{ id: 'prev', concepto: 'Servicios', monto: 500000, consumido: 0 }]} onGuardar={(nombre, datos) => guardar({ tipo: nombre, ...Object.fromEntries(datos.entries()) })} />}
  </main><Toaster /></MemoryRouter>;
}
createRoot(document.getElementById('root')).render(<Fixture />);
