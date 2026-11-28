import { avisarError } from "../../../shared/lib/avisos";
import { useEffect, useRef, useState } from "react";
import { interpretarGastoMagico } from "../../../services/ia.service";
import { toast } from "react-hot-toast";
import { motion, AnimatePresence } from "framer-motion";
import { Camera, Loader2, Wand2, Mic } from '../../../shared/ui/Iconos';
import { Modal } from '../../../shared/ui/Modal';

export default function IngresoMagico({ isOpen, onClose, onConfirm, monedaGlobal, interpretar = interpretarGastoMagico }) {
  const dictado = useRef(null);
  const [dictando, setDictando] = useState(false);
  useEffect(() => () => dictado.current?.abort(), []);
  const [input, setInput] = useState("");
  const [cargando, setCargando] = useState(false);
  const [resultado, setResultado] = useState(null);

  function dictar() {
    const Reconocimiento = window.SpeechRecognition || window.webkitSpeechRecognition;
    if (!Reconocimiento) { toast('Podés escribir el gasto o subir una foto.'); return; }
    if (dictando) { dictado.current?.stop(); return; }
    const voz = new Reconocimiento();
    dictado.current = voz;
    voz.lang = 'es-PY';
    voz.onresult = e => setInput(e.results[0][0].transcript);
    voz.onend = () => setDictando(false);
    voz.onerror = () => { setDictando(false); toast('No pudimos escucharte. Probá escribiendo el gasto.'); };
    try { voz.start(); setDictando(true); } catch { toast('Probá escribiendo el gasto o subiendo una foto.'); }
  }

  async function procesarEntrada() {
    if (!input.trim() || cargando) return;

    setCargando(true);
    const toastId = toast.loading("La IA está analizando tu gasto...");

    try {
      // Llamamos al backend seguro
      const { data, error } = await interpretar({ input, monedaGlobal });

      if (error) {
        let msg = error.message;
        if (error.context && typeof error.context.json === 'function') {
          try {
            const body = await error.context.json();
            if (body && body.error) msg = body.error;
          } catch { /* cuerpo de error no legible */ }
        }
        throw new Error(msg);
      }

      setResultado(data);
      toast.success("¡Gasto interpretado con éxito! ", { id: toastId });
    } catch (err) {
      avisarError(err || "Error al interpretar el gasto.", { id: toastId });
    } finally {
      setCargando(false);
    }
  }

  async function manejarFoto(e) {
    const file = e.target.files[0];
    if (!file) return;

    setCargando(true);
    const toastId = toast.loading("Leyendo el ticket con IA...");

    try {
      // Convertir archivo a base64 para el backend
      const reader = new FileReader();
      const base64Promise = new Promise((resolve) => {
        reader.onload = () => resolve(reader.result.split(',')[1]);
        reader.readAsDataURL(file);
      });
      const base64Data = await base64Promise;

      // Llamamos al backend seguro enviando la imagen
      const { data, error } = await interpretar({
        foto: base64Data,
        mimeType: file.type,
        monedaGlobal
      });

      if (error) {
        let msg = error.message;
        if (error.context && typeof error.context.json === 'function') {
          try {
            const body = await error.context.json();
            if (body && body.error) msg = body.error;
          } catch { /* cuerpo de error no legible */ }
        }
        throw new Error(msg);
      }

      setResultado(data);
      toast.success("¡Ticket procesado! Revisa los datos.", { id: toastId });
    } catch (err) {
      console.error("Error procesando foto:", err);
      avisarError(err || "No pude leer el ticket. Intentá de nuevo.", { id: toastId });
    } finally {
      setCargando(false);
    }
  }

  return (
    <AnimatePresence>
      {isOpen && (
        <Modal titulo="Gasto IA" ariaLabel="Gasto IA" onClose={onClose} ancho="lg" etiquetaCerrar="Cerrar Gasto IA">
          <p className="text-sm text-muted-foreground mb-5">Dictá, escribí o subí una foto del ticket.</p>
            {!resultado ? (
              <div className="space-y-6">
                <div className="relative">
                  <textarea aria-label="Describí el gasto"
                    placeholder='Ej: "Cena en Pizza Hut 180mil" o "Carga de nafta 250k"...'
                    className="w-full h-32 bg-card/50 border border-border rounded-2xl p-4 text-foreground outline-none focus:border-primary/50 transition-all placeholder:text-muted-foreground italic text-base"
                    value={input}
                    onChange={(e) => setInput(e.target.value)}
                  />
                  <div className="absolute bottom-3 right-3 flex gap-2">
                    <button type="button" aria-label="Dictar gasto" aria-pressed={dictando} onClick={dictar} className="p-3 bg-muted/50 text-muted-foreground rounded-xl border border-border"><Mic size={20} /></button>
                    <label className="p-3 bg-muted/50 hover:bg-muted text-muted-foreground rounded-xl cursor-pointer transition-colors border border-border">
                      <Camera size={20} />
                      <input type="file" accept="image/*" capture="environment" className="hidden" onChange={manejarFoto} />
                    </label>
                    <button
                      aria-label="Interpretar gasto" onClick={procesarEntrada}
                      disabled={cargando || !input.trim()}
                      className="p-3 bg-primary text-foreground rounded-xl shadow-lg shadow-primary/20 disabled:opacity-30 transition-all active:scale-95"
                    >
                      {cargando ? <Loader2 className="animate-spin" /> : <Wand2 size={20} />}
                    </button>
                  </div>
                </div>
                <p className="text-center text-xs text-muted-foreground font-bold uppercase tracking-tighter">
                  Podés escribir o subir una foto del ticket
                </p>
              </div>
            ) : (
              <motion.div initial={{ opacity: 0, x: 20 }} animate={{ opacity: 1, x: 0 }} className="space-y-4">
                <div className="p-6 bg-primary/10 border border-primary/20 rounded-2xl space-y-4">
                  <div className="flex justify-between items-start">
                    <span className="text-xs font-black text-accent-foreground uppercase tracking-widest">Resumen Interpretado</span>
                    <button onClick={() => setResultado(null)} className="text-xs font-bold text-muted-foreground hover:text-foreground underline">Corregir</button>
                  </div>

                  <div className="grid grid-cols-2 gap-4">
                    <div>
                      <label className="text-xs text-muted-foreground font-bold uppercase">Concepto</label>
                      <div className="text-lg font-bold text-foreground truncate">{resultado.concepto}</div>
                    </div>
                    <div className="text-right">
                      <label className="text-xs text-muted-foreground font-bold uppercase">Monto</label>
                      <div className="text-2xl font-black text-accent-foreground">{resultado.monto.toLocaleString()} <span className="text-xs">{resultado.moneda}</span></div>
                    </div>
                    <div>
                      <label className="text-xs text-muted-foreground font-bold uppercase">Categoría</label>
                      <div className="text-sm font-bold text-foreground px-3 py-1 bg-muted/50 rounded-lg w-fit">{resultado.categoria}</div>
                    </div>
                  </div>
                </div>

                <button
                  onClick={() => {
                    onConfirm(resultado);
                    setResultado(null);
                    onClose();
                  }}
                  className="w-full py-4 bg-success hover:bg-success text-foreground font-black rounded-2xl shadow-xl shadow-success/20 transition-all flex items-center justify-center gap-2"
                >
                  CONFIRMAR Y GUARDAR <Check size={20} />
                </button>
              </motion.div>
            )}
        </Modal>
      )}
    </AnimatePresence>
  );
}

function Check({ size }) {
  return <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="3" strokeLinecap="round" strokeLinejoin="round"><polyline points="20 6 9 17 4 12"></polyline></svg>;
}
