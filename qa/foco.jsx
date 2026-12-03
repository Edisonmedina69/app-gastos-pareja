import { createRoot } from 'react-dom/client';
import { BrowserRouter } from 'react-router-dom';
import '../src/index.css';
import App from '../src/app/App';
// QA verifica la invalidación real del contexto, con el SDK sustituido sin red.
// eslint-disable-next-line no-restricted-imports
import { obtenerClaveContextoCliente, capturarContextoEspacio } from '../src/services/supabaseClient';
window.qa.clave = obtenerClaveContextoCliente;
window.qa.capturar = capturarContextoEspacio;
createRoot(document.getElementById('root')).render(<BrowserRouter><App /></BrowserRouter>);
