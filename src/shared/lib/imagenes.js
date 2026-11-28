/** Reduce una foto a un cuadrado de `lado` px en JPEG (≈10–30 KB) para guardarla como data URL. */
export function reducirImagen(archivo, lado = 256) {
  return new Promise((resolve, reject) => {
    if (!archivo?.type?.startsWith('image/')) { reject(new Error('Elegí una imagen.')); return; }
    const url = URL.createObjectURL(archivo);
    const img = new Image();
    img.onload = () => {
      const recorte = Math.min(img.width, img.height);
      const lienzo = document.createElement('canvas');
      lienzo.width = lado; lienzo.height = lado;
      lienzo.getContext('2d').drawImage(img, (img.width - recorte) / 2, (img.height - recorte) / 2, recorte, recorte, 0, 0, lado, lado);
      URL.revokeObjectURL(url);
      resolve(lienzo.toDataURL('image/jpeg', 0.82));
    };
    img.onerror = () => { URL.revokeObjectURL(url); reject(new Error('No se pudo leer la imagen.')); };
    img.src = url;
  });
}
