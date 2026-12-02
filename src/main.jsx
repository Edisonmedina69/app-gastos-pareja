// Primero: captura el enlace de recuperación antes de que Supabase limpie la URL.
import './features/auth/lib/enlaceInicial';
import { aplicarTema } from './shared/lib/tema';
import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import './index.css'
import App from './app/App.jsx'
import { BrowserRouter } from 'react-router-dom'

aplicarTema({},false);
createRoot(document.getElementById('root')).render(
  <StrictMode>
    <BrowserRouter><App /></BrowserRouter>
  </StrictMode>,
)
