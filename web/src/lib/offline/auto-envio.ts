/// Cuándo se intenta enviar lo capturado sin señal. Lo comparten la cola del pase
/// de lista y la de la bitácora.
///
/// Background Sync API no sirve para este caso: no existe en iOS Safari, que es
/// justo el dispositivo objetivo (tablets/iPhones en obra). El envío real se
/// dispara al cargar, al reconectar, al enfocar la pestaña y con un reintento
/// de respaldo con backoff exponencial.

const BACKOFF_BASE_MS = 5_000;
const BACKOFF_MAX_MS = 5 * 60_000;

export interface ResultadoEnvio {
  enviadas: number;
  fallidas: number;
}

/**
 * Arranca los disparadores. `ya` pide un envío inmediato: hay que usarlo al
 * capturar, en vez de enviar por fuera, porque así un fallo sí agenda el
 * reintento. Con barras pero sin internet no llega ningún evento `online`.
 */
export function iniciarAutoEnvio(
  enviar: () => Promise<ResultadoEnvio>,
  alCambiarRed: (enLinea: boolean) => void,
): { parar: () => void; ya: () => void } {
  if (typeof window === 'undefined') return { parar: () => {}, ya: () => {} };

  let vivo = true;
  let fallosSeguidos = 0;
  let timer: ReturnType<typeof setTimeout> | null = null;

  const agendar = (ms: number) => {
    if (!vivo) return;
    if (timer) clearTimeout(timer);
    timer = setTimeout(() => {
      timer = null;
      void correr();
    }, ms);
  };

  const correr = async () => {
    if (!vivo) return;
    // Si IndexedDB falla a media pasada se trata como un envío fallido: sin esto,
    // la excepción cortaba la cadena de reintentos hasta volver a abrir la app.
    const { enviadas, fallidas } = await enviar().catch(() => ({ enviadas: 0, fallidas: 1 }));
    if (!vivo) return;
    if (fallidas > 0) {
      fallosSeguidos++;
      // Backoff exponencial con techo, para no martillar la red del celular
      // ni gastar batería cuando la obra simplemente no tiene señal.
      agendar(Math.min(BACKOFF_BASE_MS * 2 ** (fallosSeguidos - 1), BACKOFF_MAX_MS));
    } else {
      fallosSeguidos = 0;
      if (enviadas > 0) agendar(BACKOFF_BASE_MS); // pudo entrar algo más mientras
    }
  };

  const ya = () => {
    fallosSeguidos = 0; // sin esperar el backoff
    agendar(0);
  };
  const alConectar = () => {
    alCambiarRed(true);
    ya();
  };
  const alDesconectar = () => alCambiarRed(false);
  const alVolverVisible = () => {
    if (document.visibilityState === 'visible') ya();
  };

  window.addEventListener('online', alConectar);
  window.addEventListener('offline', alDesconectar);
  window.addEventListener('focus', alVolverVisible);
  document.addEventListener('visibilitychange', alVolverVisible);

  alCambiarRed(navigator.onLine);
  agendar(0); // enviar al cargar

  const parar = () => {
    vivo = false;
    if (timer) clearTimeout(timer);
    window.removeEventListener('online', alConectar);
    window.removeEventListener('offline', alDesconectar);
    window.removeEventListener('focus', alVolverVisible);
    document.removeEventListener('visibilitychange', alVolverVisible);
  };
  return { parar, ya };
}
