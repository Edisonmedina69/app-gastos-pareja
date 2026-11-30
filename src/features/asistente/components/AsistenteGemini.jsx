import { useState, useRef, useEffect } from "react";
import { consultarAsistente } from "../../../services/ia.service";
import { toast } from "react-hot-toast";
import { motion, AnimatePresence } from "framer-motion";
import { Bot, Send, Sparkles, Zap, AlertTriangle, HeartPulse } from '../../../shared/ui/Iconos';

export default function AsistenteGemini({ usuarioActual, gastos, ingresos, monedaGlobal, saludFinanciera, compromisos, enModal = false }) {
  const [mensajes, setMensajes] = useState([
    { role: "asistente", text: `¡Haku la polenta, ${usuarioActual?.nombre || "kapé"}!  Soy tu asistente. ¿Cómo viene la mano hoy?` }
  ]);
  const [input, setInput] = useState("");
  const [cargando, setCargando] = useState(false);
  const scrollRef = useRef(null);

  useEffect(() => { if (scrollRef.current) scrollRef.current.scrollTop = scrollRef.current.scrollHeight; }, [mensajes]);

  async function enviarMensaje() {
    if (!input.trim() || cargando) return;
    const msg = input; setInput("");
    setMensajes(prev => [...prev, { role: "usuario", text: msg }]);
    setCargando(true);

    try {
      // HU-09: Inyectar métricas de Salud Financiera en el contexto
      const contexto = {
        ingresos: ingresos || [],
        gastos: gastos || [],
        moneda: monedaGlobal || 'PYG',
        // Organización: préstamos y tarjetas con su cuota pendiente y atrasos.
        ...(compromisos ? { compromisos } : {}),
        salud: {
          indice_endeudamiento: saludFinanciera.indice,
          carga_mensual: saludFinanciera.carga,
          ingresos_mensuales: saludFinanciera.ingresos,
          estado: saludFinanciera.indice > 40 ? 'Crítico' : (saludFinanciera.indice > 30 ? 'Precaución' : 'Saludable')
        }
      };

      const { data, error } = await consultarAsistente(msg, contexto);

      if (error) throw error;
      setMensajes(prev => [...prev, { role: "asistente", text: data.respuesta }]);
    } catch {
      toast.error("Hendy la conexión...");
      setMensajes(prev => [...prev, { role: "asistente", text: "Haupei, me dio un calambre en el procesador. Intentá de nuevo." }]);
    } finally { setCargando(false); }
  }

  return (
    <div className={`flex flex-col ${enModal ? "h-[70vh]" : "h-[calc(100vh-180px)]"} max-w-2xl mx-auto`}>
      <div className="glass-card mb-4 p-4 border-l-4 border-l-primary flex items-center justify-between">
        <div className="flex items-center gap-3">
          <div className="w-10 h-10 bg-primary/15 rounded-xl flex items-center justify-center text-primary"><Bot size={24} /></div>
          <div>
            <h2 className="text-sm font-bold text-foreground leading-none">ÑandeAsistente</h2>
            <div className="flex items-center gap-1 mt-1"><span className="w-1.5 h-1.5 bg-success rounded-full"></span><span className="text-xs text-muted-foreground font-bold uppercase">En línea</span></div>
          </div>
        </div>
        {/* Widget Salud en Chat */}
        <div className="text-right">
          <div className={`text-xs font-black ${saludFinanciera.indice > 40 ? 'text-destructive' : 'text-success'}`}>{saludFinanciera.indice.toFixed(0)}% Endeudado</div>
          <div className="text-xs text-muted-foreground uppercase font-bold">Salud Financiera</div>
        </div>
      </div>

      <div ref={scrollRef} className="flex-1 overflow-y-auto space-y-4 mb-4 pr-2 custom-scrollbar">
        {mensajes.map((m, i) => (
          <motion.div key={i} initial={{ opacity: 0, x: m.role === 'usuario' ? 10 : -10 }} animate={{ opacity: 1, x: 0 }} className={`flex ${m.role === 'usuario' ? 'justify-end' : 'justify-start'}`}>
            <div className={`max-w-[85%] p-4 rounded-2xl text-sm leading-relaxed ${m.role === 'usuario' ? 'bg-primary text-primary-foreground rounded-tr-none' : 'bg-muted text-foreground border border-border rounded-tl-none'}`}>
              {m.text}
            </div>
          </motion.div>
        ))}
        {cargando && <div className="flex justify-start"><div role="status" aria-label="El asistente está escribiendo" className="bg-muted p-4 rounded-2xl animate-pulse text-primary"><Zap size={18} className="animate-bounce" /></div></div>}
      </div>

      <div className="relative">
        <input type="text" aria-label="Mensaje para el asistente" value={input} onChange={(e) => setInput(e.target.value)} onKeyDown={(e) => e.key === 'Enter' && enviarMensaje()} placeholder="Preguntame lo que quieras, kape..." className="w-full bg-card border border-border rounded-2xl py-4 pl-5 pr-14 text-foreground outline-none focus:border-primary focus-visible:ring-2 focus-visible:ring-ring transition-all placeholder:text-muted-foreground text-base" />
        <button type="button" aria-label="Enviar mensaje" onClick={enviarMensaje} disabled={cargando || !input.trim()} className="absolute right-2 top-2 w-10 h-10 bg-primary text-primary-foreground rounded-xl flex items-center justify-center hover:bg-primary/90 active:scale-95 focus-visible:ring-2 focus-visible:ring-ring disabled:opacity-50 transition-all"><Send size={18} /></button>
      </div>
    </div>
  );
}
