import { useRef, useState } from 'react';
import { Button, IconButton, Modal } from '../shared/ui';
import { Toaster } from 'react-hot-toast';
import '../index.css';

/** Fixture aislada para verificar concurrencia y recuperación sin operaciones de red. */
export default function Controles() {
  const resolver = useRef(null);
  const [llamadas, setLlamadas] = useState(0);
  const [dialogos, setDialogos] = useState(0);
  function esperar() {
    setLlamadas(n => n + 1);
    return new Promise((resolve, reject) => { resolver.current = { resolve, reject }; });
  }
  return <main className="min-h-dvh bg-background text-foreground p-6 space-y-4">
    <Toaster />
    <output data-llamadas>{llamadas}</output>
    <Button data-async onClick={esperar}>Guardar</Button>
    <IconButton data-icon etiqueta="Guardar con icono" onClick={esperar}>+</IconButton>
    <Button data-resolver onClick={() => resolver.current?.resolve()}>Resolver</Button>
    <Button data-rechazar onClick={() => resolver.current?.reject(new Error('SQL detalle privado'))}>Rechazar</Button>
    <Button data-abrir onClick={() => setDialogos(1)}>Abrir</Button>
    {dialogos >= 1 && <Modal titulo="Primero" onClose={() => setDialogos(0)}><Button data-anidar onClick={() => setDialogos(2)}>Otro diálogo</Button></Modal>}
    {dialogos === 2 && <Modal titulo="Segundo" onClose={() => setDialogos(1)}><Button data-cerrar-hijo onClick={() => setDialogos(1)}>Listo</Button></Modal>}
  </main>;
}
