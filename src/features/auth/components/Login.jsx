import { formatearErrorAmigable } from "../../../shared/lib/erroresAmigables";
import { opcionesToaster } from "../../../shared/lib/avisos";
import { useRef, useState } from "react";
import { enviarRecuperacionContrasena, iniciarSesion } from "../../../services/auth.service";
import { mensajeErrorAcceso, normalizarUsuario, tieneCorreoReal } from "../lib/contrasena";
import { toast } from "react-hot-toast";
import { motion, useReducedMotion } from "framer-motion";
import { Lock, ArrowRight, ArrowLeft, Mail, Eye, EyeOff, AlertTriangle, CheckCircle } from '../../../shared/ui/Iconos';
import { Button, Input, Label } from "../../../shared/ui";
import styles from "./Login.module.css";

const MENSAJE_CREDENCIALES = "Credenciales inválidas. Revisá tu usuario y contraseña.";

export default function Login() {
  const [usuario, setUsuario] = useState("");
  const [password, setPassword] = useState("");
  const [cargando, setCargando] = useState(false);
  const [verPassword, setVerPassword] = useState(false);
  const [error, setError] = useState("");
  const campoPassword = useRef(null);
  const reducirMovimiento = useReducedMotion();
  // "?recuperar=1" llega desde un enlace vencido: abre directamente el pedido de un enlace nuevo.
  const [modo, setModo] = useState(() => new URLSearchParams(window.location.search).has("recuperar") ? "recuperar" : "entrar");
  const [enviando, setEnviando] = useState(false);

  function cambiarModo(nuevo) {
    setModo(nuevo);
    setError("");
    setPassword("");
  }

  async function pedirEnlace(e) {
    e.preventDefault();
    if (!usuario.trim() || enviando) return;
    const email = normalizarUsuario(usuario);
    if (!tieneCorreoReal(email)) {
      setError("Tu usuario no tiene un correo para recibir el enlace. Pedile al administrador que te restablezca la contraseña.");
      return;
    }
    setEnviando(true);
    setError("");
    try {
      const { error: errorAuth } = await enviarRecuperacionContrasena(email, `${window.location.origin}/restablecer-contrasena`);
      if (errorAuth) throw errorAuth;
      // Misma respuesta exista o no la cuenta: no se revela quién está registrado.
      setModo("enviado");
    } catch (err) {
      setError(mensajeErrorAcceso(err, "No pudimos enviar el correo. Intentá de nuevo en unos minutos."));
    } finally {
      setEnviando(false);
    }
  }

  async function handleAuth(e) {
    e.preventDefault();
    if (!usuario.trim() || !password.trim() || cargando) return;

    setCargando(true);
    setError("");
    const toastId = toast.loading("Verificando acceso...");

    try {
      const emailNormalizado = normalizarUsuario(usuario);

      const { error: errorAuth } = await iniciarSesion(emailNormalizado, password);
      if (errorAuth) {
        // Supabase responde 400 ante credenciales inválidas; el resto (red, límite) usa el mensaje amigable.
        const mensaje = /invalid login credentials/i.test(errorAuth.message || "") || errorAuth.status === 400
          ? MENSAJE_CREDENCIALES
          : formatearErrorAmigable(errorAuth);
        throw Object.assign(new Error(mensaje), { mostrar: true });
      }
      toast.success("¡Bienvenido de vuelta! ", { id: toastId });
    } catch (err) {
      const mensaje = err?.mostrar ? err.message : formatearErrorAmigable(err);
      setError(mensaje);
      toast.error(mensaje, { ...opcionesToaster, id: toastId, duration: 2800 });
      // El foco vuelve a la contraseña con el texto seleccionado para reintentar rápido.
      requestAnimationFrame(() => { campoPassword.current?.focus(); campoPassword.current?.select(); });
    } finally {
      setCargando(false);
    }
  }

  const entrada = reducirMovimiento
    ? {}
    : { initial: { opacity: 0, y: 12 }, animate: { opacity: 1, y: 0 }, transition: { duration: 0.6, ease: [0.16, 1, 0.3, 1] } };

  return (
    <main className={styles.pagina}>
      <div className={styles.composicion}>
        <header className={styles.marca}>
          <span className={styles.sello} aria-hidden="true">Ñ</span>
          <div>
            <h1 className={styles.nombre}>ÑandeFinanza</h1>
            <p className={styles.origen}>
              <span className={styles.bandera} aria-hidden="true"><i /><i /><i /></span>
              Sistema 100% Paraguayo
            </p>
            <p className={styles.firma}>Hecho con  y mucho Tereré </p>
          </div>
        </header>

        <motion.section {...entrada} className={styles.panel} aria-labelledby="login-titulo">
          <h2 id="login-titulo" className={styles.titulo}>{modo === "entrar" ? "Iniciar Sesión" : modo === "recuperar" ? "Recuperar contraseña" : "Revisá tu correo"}</h2>

          {modo === "enviado" && <div className={styles.formulario}>
            <p role="status" className={styles.aviso}><CheckCircle size={16} aria-hidden="true" />Si hay una cuenta con ese correo, te enviamos un enlace para elegir una contraseña nueva. Vence en una hora; revisá también la carpeta de spam.</p>
            <button type="button" className={styles.enlace} onClick={() => cambiarModo("entrar")}><ArrowLeft size={14} aria-hidden="true" /> Volver a iniciar sesión</button>
          </div>}

          {modo === "recuperar" && <form onSubmit={pedirEnlace} className={styles.formulario}>
            <p className={styles.texto}>Escribí tu correo y te enviamos un enlace para elegir una contraseña nueva.</p>
            <div className={styles.campo}>
              <Label htmlFor="recuperar-usuario">Usuario o correo</Label>
              <div className={styles.entrada}>
                <Mail aria-hidden="true" className={styles.icono} size={20} />
                <Input id="recuperar-usuario" name="email" type="text" inputMode="email" autoComplete="email" autoCapitalize="none" autoCorrect="off" spellCheck={false}
                  enterKeyHint="send" placeholder="tu@email.com" value={usuario} onChange={(e) => { setUsuario(e.target.value); setError(""); }}
                  aria-invalid={error ? true : undefined} aria-describedby={error ? "login-error" : undefined} required autoFocus />
              </div>
            </div>
            <p id="login-error" role="alert" className={styles.error} hidden={!error}>{error && <><AlertTriangle size={16} aria-hidden="true" />{error}</>}</p>
            <Button type="submit" tamano="lg" cargando={enviando} className={styles.enviar}>Enviarme el enlace <ArrowRight size={18} aria-hidden="true" /></Button>
            <button type="button" className={styles.enlace} onClick={() => cambiarModo("entrar")}><ArrowLeft size={14} aria-hidden="true" /> Volver a iniciar sesión</button>
          </form>}


          {modo === "entrar" && <form onSubmit={handleAuth} className={styles.formulario}>
            <div className={styles.campo}>
              <Label htmlFor="login-usuario">Usuario o Correo</Label>
              <div className={styles.entrada}>
                <Mail aria-hidden="true" className={styles.icono} size={20} />
                <Input
                  id="login-usuario" name="username" type="text" autoComplete="username" autoCapitalize="none" autoCorrect="off"
                  spellCheck={false} enterKeyHint="next" placeholder="Ej: edison o tu@email.com" value={usuario}
                  onChange={(e) => { setUsuario(e.target.value); setError(""); }}
                  aria-invalid={error ? true : undefined} aria-describedby={error ? "login-error" : undefined} required
                />
              </div>
            </div>

            <div className={styles.campo}>
              <Label htmlFor="login-password">Contraseña</Label>
              <div className={styles.entrada}>
                <Lock aria-hidden="true" className={styles.icono} size={20} />
                <Input
                  ref={campoPassword} id="login-password" name="password" type={verPassword ? "text" : "password"}
                  autoComplete="current-password" autoCapitalize="none" autoCorrect="off" spellCheck={false} enterKeyHint="go"
                  placeholder="••••••••" value={password}
                  onChange={(e) => { setPassword(e.target.value); setError(""); }}
                  aria-invalid={error ? true : undefined} aria-describedby={error ? "login-error" : undefined}
                  className={styles.conRevelar} required
                />
                <button
                  type="button" className={styles.revelar} onClick={() => setVerPassword(v => !v)}
                  aria-controls="login-password" aria-pressed={verPassword}
                  aria-label={verPassword ? "Ocultar contraseña" : "Mostrar contraseña"}
                  title={verPassword ? "Ocultar contraseña" : "Mostrar contraseña"}
                >
                  {verPassword ? <EyeOff size={20} aria-hidden="true" /> : <Eye size={20} aria-hidden="true" />}
                </button>
              </div>
            </div>

            <p id="login-error" role="alert" className={styles.error} hidden={!error}>
              {error && <><AlertTriangle size={16} aria-hidden="true" />{error}</>}
            </p>

            <Button type="submit" tamano="lg" cargando={cargando} className={styles.enviar}>
              ENTRAR <ArrowRight size={18} aria-hidden="true" />
            </Button>
            <button type="button" className={styles.enlace} onClick={() => cambiarModo("recuperar")}>¿Olvidaste tu contraseña?</button>
          </form>}
        </motion.section>
      </div>
    </main>
  );
}
