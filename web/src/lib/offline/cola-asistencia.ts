/// Cola offline del pase de lista.
///
/// Sustituye a la antigua Server Action `guardarAsistencia` (eliminada; vive en
/// el historial de git) para que el capturista pueda marcar asistencia sin señal
/// en la obra. También corrige el `select`+`insert` de aquella: ver `enviarMarca`.
///
/// ¿Por qué se abandona la Server Action para esta mutación? Una Server Action
/// exige round-trip al servidor: sin red no hay forma de encolarla ni de darle
/// respuesta al usuario. Aquí escribimos directo a Supabase desde el navegador
/// con el cliente de `@/lib/supabase/client`, que lleva la sesión y respeta RLS
/// igual que el servidor.
///
/// NOTA: al escribir desde el cliente ya NO hay `revalidatePath()`. La vista es
/// responsable de reflejar la marca de forma optimista (y para eso existe
/// `snapshot-asistencia.ts`).

import { createClient } from '@/lib/supabase/client';
import {
  STORE_COLA,
  hayIdb,
  idbActualizar,
  idbGetAll,
  idbPut,
} from './idb';

// ── Tipos públicos ────────────────────────────────────────────────────────

export interface MarcaPendiente {
  obraId: string;
  colaboradorId: string;
  fecha: number; // epoch ms, medianoche de México (ver @/lib/data/tz)
  fraccion: number; // 0 | 0.5 | 0.75 | 1
  empresaId: string;
  updatedAt: number; // sellado AL CAPTURAR (ver comentario en `encolarMarca`)
  intentos: number;
  ultimoError?: string;
}

export interface EstadoOffline {
  pendientes: number;
  enviando: boolean;
  enLinea: boolean;
  ultimoError?: string;
  /**
   * Marcas que NO se subieron porque el servidor ya tenía una corrección más
   * reciente de esa misma celda. Acumulado desde que se abrió la pantalla: la
   * vista lo usa para recargar y avisar, en vez de seguir mostrando el valor
   * que perdió.
   */
  superadas: number;
}

// ── Tipo interno persistido ───────────────────────────────────────────────

interface RegistroCola extends MarcaPendiente {
  /** Clave natural `${obraId}|${colaboradorId}|${fecha}` (keyPath del store). */
  clave: string;
  /**
   * Marca bloqueada: falló por un error permanente (RLS, dato inválido) las
   * veces suficientes como para que reintentar sea inútil. NO se borra —
   * sigue contando como pendiente y se reporta al usuario con `ultimoError`.
   */
  bloqueada?: boolean;
}

/** Intentos con error permanente antes de dejar de reintentar en bucle. */
const MAX_INTENTOS_PERMANENTE = 3;

function clave(obraId: string, colaboradorId: string, fecha: number): string {
  return `${obraId}|${colaboradorId}|${fecha}`;
}

/** Quita los campos internos (`clave`, `bloqueada`) antes de exponer la marca. */
function aMarca(r: RegistroCola): MarcaPendiente {
  return {
    obraId: r.obraId,
    colaboradorId: r.colaboradorId,
    fecha: r.fecha,
    fraccion: r.fraccion,
    empresaId: r.empresaId,
    updatedAt: r.updatedAt,
    intentos: r.intentos,
    ultimoError: r.ultimoError,
  };
}

// ── Estado observable ─────────────────────────────────────────────────────

const suscriptores = new Set<(e: EstadoOffline) => void>();

let _estado: EstadoOffline = {
  pendientes: 0,
  enviando: false,
  enLinea: typeof navigator === 'undefined' ? true : navigator.onLine,
  superadas: 0,
};

function emitir(parcial: Partial<EstadoOffline>) {
  _estado = { ..._estado, ...parcial };
  for (const cb of suscriptores) {
    try {
      cb(_estado);
    } catch {
      /* un suscriptor roto no debe tumbar a los demás */
    }
  }
}

async function refrescarConteo() {
  const todas = await idbGetAll<RegistroCola>(STORE_COLA);
  // El "último error" que se muestra es el de alguna marca bloqueada, si la hay:
  // es el que exige intervención humana.
  const bloqueada = todas.find((r) => r.bloqueada && r.ultimoError);
  emitir({ pendientes: todas.length, ultimoError: bloqueada?.ultimoError });
}

/**
 * Suscripción al estado. Emite el estado actual de inmediato (de forma síncrona)
 * y luego en cada cambio. Devuelve la función para desuscribirse.
 */
export function suscribirEstado(cb: (e: EstadoOffline) => void): () => void {
  suscriptores.add(cb);
  cb(_estado);
  // Refresco asíncrono del conteo real por si es el primer suscriptor.
  void refrescarConteo();
  return () => {
    suscriptores.delete(cb);
  };
}

// ── Encolar ───────────────────────────────────────────────────────────────

/**
 * Encola —o reemplaza— la marca de esa celda. Resuelve apenas persiste en
 * IndexedDB, sin esperar a la red. **Lanza** si no se pudo persistir (modo
 * privado, cuota llena): quien llama tiene que deshacer lo que pintó, porque esa
 * marca no quedó guardada en ningún lado.
 *
 * La cola se indexa por la **clave natural** `(obraId, colaboradorId, fecha)`,
 * no por un UUID. Consecuencia buscada: re-marcar la misma celda **reemplaza**
 * la entrada pendiente en vez de apilar una segunda. La cola es idempotente por
 * diseño y no puede generar dos escrituras contradictorias para el mismo día.
 *
 * `updatedAt` viene sellado AL CAPTURAR, no al enviar. La resolución de
 * conflictos contra la app móvil es last-write-wins comparando `updated_at`
 * (ver `docs/SYNC_PROBLEMA_Y_SOLUCION.md`, "CAUSA 4"). Si selláramos al enviar,
 * una marca hecha sin señal a las 8:00 y subida a las 18:00 le ganaría a una
 * corrección hecha en el móvil a las 14:00, corrompiendo el dato. Sellar al
 * capturar preserva el orden real de los hechos.
 */
export async function encolarMarca(
  m: Omit<MarcaPendiente, 'intentos' | 'ultimoError'>,
): Promise<void> {
  if (!hayIdb()) throw new Error('Este navegador no permite guardar datos en el dispositivo.');
  const reg: RegistroCola = {
    clave: clave(m.obraId, m.colaboradorId, m.fecha),
    obraId: m.obraId,
    colaboradorId: m.colaboradorId,
    fecha: m.fecha,
    fraccion: m.fraccion,
    empresaId: m.empresaId,
    updatedAt: m.updatedAt || Date.now(),
    intentos: 0,
    // Reemplazar la celda limpia cualquier bloqueo previo: es una captura
    // nueva del usuario y merece su propia tanda de intentos.
    bloqueada: false,
  };
  await idbPut(STORE_COLA, reg);
  await refrescarConteo();
}

export async function listarPendientes(): Promise<MarcaPendiente[]> {
  const todas = await idbGetAll<RegistroCola>(STORE_COLA);
  todas.sort((a, b) => a.updatedAt - b.updatedAt);
  return todas.map(aMarca);
}

// ── Clasificación de errores ──────────────────────────────────────────────

type TipoError = 'transitorio' | 'permanente';

/**
 * Distingue un fallo de red (la marca sigue pendiente, hay que reintentar) de
 * un rechazo del servidor por RLS/permiso o dato inválido (reintentar es
 * inútil: hay que reportarlo al usuario).
 *
 * Criterio: PostgREST/Postgres devuelven `code` (SQLSTATE tipo `42501`, `23503`,
 * o `PGRST###`). Un `fetch` caído no trae `code` y sí un `TypeError: Failed to
 * fetch`. Los 5xx y el 429 son del servidor pero SÍ son transitorios.
 */
function clasificar(e: unknown): { tipo: TipoError; mensaje: string } {
  const err = e as { message?: string; code?: string; status?: number; name?: string } | null;
  const mensaje = err?.message?.trim() || 'Error desconocido al guardar la asistencia.';
  const code = err?.code ? String(err.code) : '';
  const status = typeof err?.status === 'number' ? err.status : undefined;

  // Sin red: el navegador ya nos lo dice.
  if (typeof navigator !== 'undefined' && navigator.onLine === false) {
    return { tipo: 'transitorio', mensaje };
  }
  // Sesión vencida que aún no termina de refrescarse: lo normal al reconectar
  // después de horas sin señal. Contarla como permanente bloqueaba marcas buenas
  // a los pocos segundos de recuperar la red.
  if (status === 401 || /^PGRST30[1-3]$/.test(code)) return { tipo: 'transitorio', mensaje };
  // postgrest-js no lanza cuando `fetch` falla: devuelve status 0.
  if (status === 0) return { tipo: 'transitorio', mensaje };
  // Fallo de transporte: `fetch` lanza TypeError, sin código de Postgres.
  if (
    !code &&
    (err?.name === 'TypeError' ||
      err?.name === 'AbortError' ||
      /failed to fetch|networkerror|network request failed|load failed|timeout|timed out/i.test(
        mensaje,
      ))
  ) {
    return { tipo: 'transitorio', mensaje };
  }
  // Servidor caído o rate limit: reintentar tiene sentido.
  if (status !== undefined && (status >= 500 || status === 429)) {
    return { tipo: 'transitorio', mensaje };
  }
  if (/^(5\d\d|429)$/.test(code)) return { tipo: 'transitorio', mensaje };
  // Postgres puede caerse a media escritura; estos SQLSTATE son reintentables.
  // 08### conexión, 40001 serialización, 40P01 deadlock, 57014 cancelado.
  if (/^08|^40001$|^40P01$|^57014$/.test(code)) return { tipo: 'transitorio', mensaje };

  // Todo lo demás (42501 RLS, 23503 FK, 23514 check, 22P02 dato inválido,
  // …) es permanente para esta marca.
  return { tipo: 'permanente', mensaje };
}

// ── Empresa de la sesión activa ───────────────────────────────────────────

let _empresaCache: { userId: string; empresaId: string } | null = null;

/**
 * Empresa del usuario autenticado AHORA MISMO en este navegador, o por qué no se
 * pudo saber. En ambos casos el flush se pospone y nunca descarta, pero el aviso
 * cambia: a quien solo le falló la red no hay que mandarlo a iniciar sesión.
 */
async function empresaDeLaSesion(): Promise<{ empresaId: string } | { motivo: 'sin-sesion' | 'red' }> {
  const supabase = createClient();
  const { data, error: errAuth } = await supabase.auth.getUser();
  const user = data?.user;
  if (!user) {
    _empresaCache = null;
    return { motivo: errAuth?.name === 'AuthRetryableFetchError' ? 'red' : 'sin-sesion' };
  }
  if (_empresaCache?.userId === user.id) return { empresaId: _empresaCache.empresaId };

  const { data: mem, error } = await supabase
    .from('usuarios_empresa')
    .select('empresa_id')
    .eq('user_id', user.id)
    .limit(1)
    .maybeSingle();
  if (error) return { motivo: 'red' };
  if (!mem) return { motivo: 'sin-sesion' };

  const empresaId = mem.empresa_id as string;
  _empresaCache = { userId: user.id, empresaId };
  return { empresaId };
}

// ── Envío de una marca ────────────────────────────────────────────────────

/** Error de PostgREST con su `status`, que `clasificar` necesita y el error no trae. */
function conStatus(error: { message: string; code?: string }, status: number) {
  return { message: error.message, code: error.code, status };
}

/**
 * Sube una marca. Devuelve `'superada'` si el servidor ya tenía una versión más
 * reciente de esa celda: ahí gana la del servidor y no se escribe nada.
 *
 * Dos reglas que no se pueden relajar:
 *
 * 1. **El `id` de una fila existente nunca cambia.** La app móvil hace pull por
 *    `server_updated_at` e `INSERT OR REPLACE` por PK: con otro `id` le quedarían
 *    DOS filas locales de la misma (colaborador, obra, fecha) y su push
 *    reventaría `uq_asist` — el error de producción del 2026-07-09. Por eso es
 *    UPDATE o INSERT, y no un upsert: `ON CONFLICT DO UPDATE` reescribe todas las
 *    columnas enviadas, incluida la PK, si otro dispositivo creó la fila entre
 *    la consulta y la escritura.
 * 2. **Last-write-wins de verdad.** Sellar `updated_at` al capturar no basta si
 *    el servidor lo acepta a ciegas: una marca de las 8:00 subida a las 18:00
 *    pisaba la corrección de las 14:00. La condición va DENTRO del UPDATE, así
 *    que no hay ventana entre comparar y escribir.
 */
async function enviarMarca(reg: RegistroCola): Promise<'enviada' | 'superada'> {
  const supabase = createClient();

  const buscar = async () => {
    const { data, error, status } = await supabase
      .from('asistencias')
      .select('id, updated_at')
      .eq('obra_id', reg.obraId)
      .eq('colaborador_id', reg.colaboradorId)
      .eq('fecha', reg.fecha)
      .maybeSingle();
    if (error) throw conStatus(error, status);
    return data as { id: string; updated_at: number | null } | null;
  };

  let existente = await buscar();

  if (!existente) {
    const { error, status } = await supabase.from('asistencias').insert({
      id: crypto.randomUUID(),
      empresa_id: reg.empresaId,
      colaborador_id: reg.colaboradorId,
      obra_id: reg.obraId,
      fecha: reg.fecha,
      fraccion: reg.fraccion,
      created_at: reg.updatedAt,
      updated_at: reg.updatedAt, // sello de CAPTURA, no de envío
    });
    if (!error) return 'enviada';
    // 23505: otro dispositivo creó la celda justo ahora. Se resuelve como UPDATE.
    if (error.code !== '23505') throw conStatus(error, status);
    existente = await buscar();
    if (!existente) throw conStatus(error, status);
  }

  // `deleted_at: null` reactiva una fila borrada en suave antes de esta captura.
  // `cuadrilla_id` y `created_at` no se envían: así el UPDATE los deja intactos.
  const { data: escritas, error, status } = await supabase
    .from('asistencias')
    .update({ fraccion: reg.fraccion, deleted_at: null, updated_at: reg.updatedAt })
    .eq('id', existente.id)
    .lte('updated_at', reg.updatedAt)
    .select('id');
  if (error) throw conStatus(error, status);
  if (escritas && escritas.length > 0) return 'enviada';

  // Cero filas: o el servidor tiene algo más nuevo, o la RLS no dejó escribir
  // (un UPDATE filtrado por RLS no da error). Lo segundo hay que reportarlo.
  const ahora = await buscar();
  if (ahora && Number(ahora.updated_at ?? 0) > reg.updatedAt) return 'superada';
  throw { message: 'No tienes permiso para guardar asistencia en esta obra.', code: '42501' };
}

// ── Flush ─────────────────────────────────────────────────────────────────

/**
 * Serialización del flush: sólo puede correr una pasada a la vez. Si llega otra
 * llamada mientras hay una en vuelo se marca `_rerun` y, al terminar, se
 * encadena una pasada más. Así ninguna marca encolada durante el envío se queda
 * esperando al siguiente disparador (que en iOS puede tardar minutos).
 */
let _enVuelo: Promise<{ enviadas: number; fallidas: number }> | null = null;
let _rerun = false;

/** Intenta enviar todo lo pendiente. Seguro de llamar en paralelo. */
export function flush(): Promise<{ enviadas: number; fallidas: number }> {
  if (_enVuelo) {
    _rerun = true;
    return _enVuelo;
  }
  _enVuelo = (async () => {
    let total = { enviadas: 0, fallidas: 0 };
    try {
      let pasadas = 0;
      do {
        _rerun = false;
        const r = await flushUnaPasada();
        total = { enviadas: total.enviadas + r.enviadas, fallidas: total.fallidas + r.fallidas };
        // Si la pasada falló sin enviar nada, no tiene caso repetir en bucle:
        // el auto-flush con backoff se encargará más tarde. (Una pasada con
        // cero enviadas y cero fallidas es simplemente la cola vacía, y ahí sí
        // conviene repetir por si entró una marca nueva durante el envío.)
        if (r.enviadas === 0 && r.fallidas > 0) break;
      } while (_rerun && ++pasadas < 5);
    } finally {
      _enVuelo = null;
      _rerun = false;
    }
    return total;
  })();
  return _enVuelo;
}

async function flushUnaPasada(): Promise<{ enviadas: number; fallidas: number }> {
  if (!hayIdb()) return { enviadas: 0, fallidas: 0 };

  const todas = await idbGetAll<RegistroCola>(STORE_COLA);
  if (todas.length === 0) {
    emitir({ pendientes: 0, ultimoError: undefined });
    return { enviadas: 0, fallidas: 0 };
  }

  if (typeof navigator !== 'undefined' && navigator.onLine === false) {
    emitir({ enLinea: false, pendientes: todas.length });
    return { enviadas: 0, fallidas: todas.length };
  }

  emitir({ enviando: true, pendientes: todas.length });
  try {
    const sesion = await empresaDeLaSesion();
    if ('motivo' in sesion) {
      // Sin sesión no se puede escribir (RLS) ni verificar el tenant. NO se
      // descarta nada: se espera a que vuelva la red o a que el usuario entre.
      if (sesion.motivo === 'sin-sesion') {
        emitir({ ultimoError: 'Tu sesión se cerró. Inicia sesión para enviar la asistencia' });
      }
      return { enviadas: 0, fallidas: todas.length };
    }
    const empresaSesion = sesion.empresaId;

    // GUARDA MULTI-TENANT: otro usuario pudo iniciar sesión en este mismo
    // dispositivo (tablet compartida de obra). Subir marcas encoladas por el
    // usuario anterior bajo la sesión del actual las escribiría en la empresa
    // equivocada, o las rechazaría RLS. No se envían, pero tampoco se borran: son
    // jornadas que nadie más tiene y salen solas cuando vuelva a entrar su dueño.
    const ajenas = todas.filter((r) => r.empresaId !== empresaSesion).length;

    const propias = todas
      .filter((r) => r.empresaId === empresaSesion)
      // Las bloqueadas ya agotaron sus intentos por un error permanente: no se
      // reintentan en bucle, pero tampoco se borran (siguen visibles al usuario).
      .filter((r) => !r.bloqueada)
      // Orden cronológico de captura: reproduce el orden real de los hechos.
      .sort((a, b) => a.updatedAt - b.updatedAt);

    let enviadas = 0;
    let fallidas = 0;
    let superadas = 0;
    let ultimoError: string | undefined;

    for (const reg of propias) {
      // ¿Sigue siendo la MISMA captura? Mientras se enviaba, la persona pudo
      // corregir la celda, y la corrección comparte clave con ésta. Borrar o
      // reescribir a ciegas la perdería: la pantalla mostraría ½ y el servidor 1.
      const esLaMisma = (r: RegistroCola | null): r is RegistroCola =>
        r !== null && r.updatedAt === reg.updatedAt && r.fraccion === reg.fraccion;
      try {
        if ((await enviarMarca(reg)) === 'superada') superadas++;
        let corregida = false;
        await idbActualizar<RegistroCola>(STORE_COLA, reg.clave, (r) => {
          if (esLaMisma(r)) return null;
          corregida = r !== null;
          return undefined;
        });
        if (corregida) _rerun = true; // la corrección sale en la pasada siguiente
        enviadas++;
      } catch (e) {
        const { tipo, mensaje } = clasificar(e);
        fallidas++;
        ultimoError = mensaje;
        const intentos = reg.intentos + 1;
        const bloqueada = tipo === 'permanente' && intentos >= MAX_INTENTOS_PERMANENTE;
        await idbActualizar<RegistroCola>(STORE_COLA, reg.clave, (r) =>
          esLaMisma(r) ? { ...r, intentos, ultimoError: mensaje, bloqueada } : undefined,
        );
        if (tipo === 'transitorio') {
          // Se cayó la red a media pasada: no tiene caso seguir golpeando el
          // servidor con las demás marcas. Se corta y se reintenta con backoff.
          fallidas += propias.length - propias.indexOf(reg) - 1;
          break;
        }
      }
    }

    await refrescarConteo();
    if (ultimoError) emitir({ ultimoError });
    else if (ajenas > 0) {
      emitir({
        ultimoError: `${ajenas} marca(s) se capturaron con la cuenta de otra empresa. Entra con esa cuenta para enviarlas`,
      });
    }
    if (superadas > 0) emitir({ superadas: _estado.superadas + superadas });
    return { enviadas, fallidas };
  } finally {
    emitir({ enviando: false });
  }
}

// ── Auto-flush ────────────────────────────────────────────────────────────

/// Background Sync API no sirve para este caso: no existe en iOS Safari, que es
/// justo el dispositivo objetivo (tablets/iPhones en obra). El flush real se
/// dispara al cargar, al reconectar, al enfocar la pestaña y con un reintento
/// de respaldo con backoff exponencial.

const BACKOFF_BASE_MS = 5_000;
const BACKOFF_MAX_MS = 5 * 60_000;

/**
 * Arranca los disparadores automáticos. Devuelve la función de limpieza.
 * Idempotente: llamarla dos veces no duplica listeners.
 */
export function iniciarAutoFlush(): () => void {
  if (typeof window === 'undefined') return () => {};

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
    const { enviadas, fallidas } = await flush().catch(() => ({ enviadas: 0, fallidas: 1 }));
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

  const alConectar = () => {
    emitir({ enLinea: true });
    fallosSeguidos = 0; // volvió la red: reintentar ya, sin esperar el backoff
    agendar(0);
  };
  const alDesconectar = () => emitir({ enLinea: false });
  const alVolverVisible = () => {
    if (document.visibilityState === 'visible') {
      fallosSeguidos = 0;
      agendar(0);
    }
  };

  window.addEventListener('online', alConectar);
  window.addEventListener('offline', alDesconectar);
  window.addEventListener('focus', alVolverVisible);
  document.addEventListener('visibilitychange', alVolverVisible);

  emitir({ enLinea: navigator.onLine });
  void refrescarConteo();
  agendar(0); // flush al cargar

  return () => {
    vivo = false;
    if (timer) clearTimeout(timer);
    window.removeEventListener('online', alConectar);
    window.removeEventListener('offline', alDesconectar);
    window.removeEventListener('focus', alVolverVisible);
    document.removeEventListener('visibilitychange', alVolverVisible);
  };
}

/**
 * Desbloquea las marcas detenidas por un error permanente y fuerza un nuevo
 * intento. Es lo que hace el botón "Reintentar": `flush()` a secas las salta.
 */
export async function reintentarBloqueadas(): Promise<{ enviadas: number; fallidas: number }> {
  const todas = await idbGetAll<RegistroCola>(STORE_COLA);
  for (const r of todas) {
    if (!r.bloqueada) continue;
    await idbActualizar<RegistroCola>(STORE_COLA, r.clave, (actual) =>
      actual?.bloqueada ? { ...actual, bloqueada: false, intentos: 0 } : undefined,
    );
  }
  await refrescarConteo();
  return flush();
}
