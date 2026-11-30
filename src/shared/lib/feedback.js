let contexto;
export function feedbackHabilitado() { try { return localStorage.getItem('feedback-financiero') === 'activo'; } catch { return false; } }
export function configurarFeedback(activo) { try { localStorage.setItem('feedback-financiero',activo?'activo':'silencio'); } catch { /* La preferencia puede estar bloqueada. */ } }
/** Síntesis breve bajo preferencia explícita; no descarga audio ni conserva micrófono. */
export function feedbackConfirmacion() {
 if(!feedbackHabilitado() || document.hidden)return;
 try {
  navigator.vibrate?.(12);
  const Audio=window.AudioContext||window.webkitAudioContext;
  if(!Audio)return;
  contexto ||= new Audio();
  contexto.resume().catch(()=>{});
  const tono=contexto.createOscillator(),volumen=contexto.createGain(),inicio=contexto.currentTime;
  tono.type='sine';tono.frequency.setValueAtTime(720,inicio);tono.frequency.exponentialRampToValueAtTime(960,inicio+.06);
  volumen.gain.setValueAtTime(.015,inicio);volumen.gain.exponentialRampToValueAtTime(.0001,inicio+.09);
  tono.connect(volumen);volumen.connect(contexto.destination);tono.start();tono.stop(inicio+.1);
  tono.onended=()=>{tono.disconnect();volumen.disconnect();};
 } catch { /* El navegador puede bloquear audio o vibración. */ }
}
