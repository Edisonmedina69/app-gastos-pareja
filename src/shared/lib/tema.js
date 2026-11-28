const defecto={hue:155,radio:.75,densidad:1};
export function aplicarTema(cambio={},guardar=true) {
 const raiz=document.documentElement;
 let anterior={...defecto};
 try { anterior={...anterior,...JSON.parse(localStorage.getItem('apariencia-finanzas')||'{}')}; } catch { /* Preferencia local no disponible. */ }
 const valores={...anterior,...cambio};
 const hue=Number(valores.hue),radio=Number(valores.radio),densidad=Number(valores.densidad);
 const seguro={hue:Number.isFinite(hue)&&hue>=0&&hue<=360?hue:defecto.hue,radio:[0,.5,.75,1].includes(radio)?radio:defecto.radio,densidad:[.85,1,1.15].includes(densidad)?densidad:defecto.densidad};
 raiz.style.setProperty('--brand-hue',String(seguro.hue));raiz.style.setProperty('--radius-base',`${seguro.radio}rem`);raiz.style.setProperty('--density',String(seguro.densidad));
 if(guardar)try{localStorage.setItem('apariencia-finanzas',JSON.stringify(seguro));}catch{/* La sesión puede no permitir persistencia. */}
}
