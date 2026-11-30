import { aplicarTema } from '../shared/lib/tema';
import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { MemoryRouter } from 'react-router-dom';
import Prototipos from './Prototipos';

const rutaInicial = ({ Deudas: '/deudas', Ingresos: '/ingresos' })[window.location.hash.slice(1)] || '/';
aplicarTema({},false);
createRoot(document.getElementById('root')).render(<StrictMode><MemoryRouter initialEntries={[rutaInicial]}><Prototipos /></MemoryRouter></StrictMode>);
