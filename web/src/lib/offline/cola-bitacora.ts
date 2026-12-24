/// Bitácora de obra capturada sin señal: borrador, cola y envío.
///
/// Hermana de `cola-asistencia.ts`, con las reglas del móvil
/// (`lib/core/sync/bitacora_sync.dart`) y de la migración 0041:
///
/// - **Nada se borra hasta que el servidor lo confirma.** Cada foto se quita de
///   aquí cuando su fila ya existe allá, y la entrada cuando ya no le quedan fotos.
/// - **Primero la entrada y después sus fotos**: Storage solo acepta archivos en
///   la carpeta de una entrada que ya existe y sigue abierta.
/// - **Los ids y las rutas se fijan al capturar**, así reintentar no duplica. Y
///   nunca se confía en un INSERT fallido: antes de decidir se busca la fila por
///   id, porque pudo entrar y perderse solo la respuesta.
/// - **Cada captura sale con la cuenta que la hizo**, aunque la otra cuenta sea de
///   la misma empresa: la base firma la entrada con quien la ENVÍA, y en una
///   bitácora quién lo escribió es parte de la evidencia.
/// - `visible_cliente` no se manda (nace en false): publicar lo decide la oficina.

import {
  BUCKET_BITACORA,
  MAX_FOTOS,
  MAX_TEXTO,
  entradaAbierta,
  esClima,
  esTipoEntrada,
  mensajeErrorBitacora,
  type Clima,
  type TipoEntrada,
} from '@/lib/bitacora/bitacora';
import { createClient } from '@/lib/supabase/client';
import { iniciarAutoEnvio, type ResultadoEnvio } from './auto-envio';
import { clasificar } from './cola-asistencia';
import {
  STORE_BITACORA,
  STORE_BITACORA_FOTOS,
  hayIdb,
  idbActualizar,
  idbEnTx,
  idbGet,
  idbGetAll,
} from './idb';
import { usuarioLocal } from './usuario-local';

// ── Tipos ─────────────────────────────────────────────────────────────────

/** Lo que la persona llena. */
export interface CamposBitacora {
  obraId: string;
  obraNombre: string;
  /** Día de la entrada: epoch ms, medianoche de México. */
  fecha: number;
  tipo: TipoEntrada;
  clima: Clima;
  texto: string;
  personalPresente: number | null;
}

export interface FotoPendiente {
  /** También es el id de su fila y el nombre del archivo en Storage. */
  id: string;
  mime: 'image/jpeg' | 'image/png' | 'image/webp';
  bytes: number;
  orden: number;
}

export interface CapturaBitacora extends CamposBitacora {
  /** Id de la entrada en la base (keyPath del store). */
  clave: string;
  userId: string;
  empresaId: string;
  estado: 'borrador' | 'pendiente';
  creadaEn: number;
  /** Fotos que aún no confirma el servidor. Sus bytes viven en otro store. */
  fotos: FotoPendiente[];
  /** La entrada ya está en el servidor; solo faltan fotos. */
  entradaEnviada: boolean;
  intentos: number;
  ultimoError?: string;
  /** Agotó los intentos por algo que no se arregla solo. NO se borra. */
  bloqueada?: boolean;
  /** La entrada ya no acepta fotos (24 h, borrada o llena): ver `mandarEnEntradaNueva`. */
  cerrada?: boolean;
}

interface RegistroFoto {
  clave: string;
  /** ArrayBuffer y no Blob: Safari ha perdido Blobs guardados en IndexedDB. */
  datos: ArrayBuffer;
}

export interface EstadoBitacora {
  /** Entradas de esta cuenta sin terminar de enviar. */
  pendientes: number;
  fotos: number;
  bytes: number;
  /** Entradas que capturó otra cuenta en este dispositivo. */
  ajenas: number;
  /** Entradas enviadas completas desde que se abrió la pantalla. */
  enviadas: number;
  enviando: boolean;
  enLinea: boolean;
  ultimoError?: string;
}

/** Intentos con error permanente antes de dejar de insistir solos. */
const MAX_INTENTOS_PERMANENTE = 3;
/** Límite del bucket y CHECK de `bitacora_foto` (0041). */
const MAX_BYTES_FOTO = 10 * 1024 * 1024;
/** Con señal débil una subida puede quedarse colgada; vencido el plazo se reintenta. */
const ESPERA_DATOS_MS = 30_000;
const ESPERA_ARCHIVO_MS = 2 * 60_000;

const AMBOS = [STORE_BITACORA, STORE_BITACORA_FOTOS];

// ── Estado observable ─────────────────────────────────────────────────────

const suscriptores = new Set<(e: EstadoBitacora) => void>();

let _estado: EstadoBitacora = {
  pendientes: 0,
  fotos: 0,
  bytes: 0,
  ajenas: 0,
  enviadas: 0,
  enviando: false,
  enLinea: typeof navigator === 'undefined' ? true : navigator.onLine,
};

function emitir(parcial: Partial<EstadoBitacora>) {
  _estado = { ..._estado, ...parcial };
  for (const cb of suscriptores) {
    try {
      cb(_estado);
    } catch {
      /* un suscriptor roto no debe tumbar a los demás */
    }
  }
}

async function todasPendientes(): Promise<CapturaBitacora[]> {
  return (await idbGetAll<CapturaBitacora>(STORE_BITACORA))
    .filter((c) => c.estado === 'pendiente')
    .sort((a, b) => a.creadaEn - b.creadaEn);
}

async function refrescar() {
  const userId = await usuarioLocal();
  const todas = await todasPendientes();
  const mias = todas.filter((c) => c.userId === userId);
  const fotos = mias.flatMap((c) => c.fotos);
  emitir({
    pendientes: mias.length,
    fotos: fotos.length,
    bytes: fotos.reduce((a, f) => a + f.bytes, 0),
    ajenas: todas.length - mias.length,
    ultimoError: mias.find((c) => c.bloqueada)?.ultimoError,
  });
}

/** Emite el estado actual de inmediato y luego en cada cambio. */
export function suscribirBitacora(cb: (e: EstadoBitacora) => void): () => void {
  suscriptores.add(cb);
  cb(_estado);
  void refrescar().catch(() => {});
  return () => {
    suscriptores.delete(cb);
  };
}

/** Entradas sin enviar de la cuenta con sesión. Las de otra cuenta solo se cuentan. */
export async function listarBitacoraPendiente(): Promise<CapturaBitacora[]> {
  const userId = await usuarioLocal();
  return (await todasPendientes()).filter((c) => c.userId === userId);
}

// ── Borrador ──────────────────────────────────────────────────────────────

/// El borrador se guarda mientras se escribe, fotos incluidas. No es comodidad:
/// al abrir la cámara, iOS puede cerrar la app web para liberar memoria, y al
/// volver la pantalla empieza de cero.

function exigirIdb() {
  if (!hayIdb()) throw new Error('Este navegador no permite guardar datos en el dispositivo.');
}

/** El borrador de esta cuenta, o `null`. Hay a lo más uno. */
export async function leerBorrador(userId: string): Promise<CapturaBitacora | null> {
  const todas = await idbGetAll<CapturaBitacora>(STORE_BITACORA);
  return todas.find((c) => c.estado === 'borrador' && c.userId === userId) ?? null;
}

/**
 * Crea o actualiza el borrador. Solo toca los campos que se escriben: las fotos
 * van por `agregarFoto`. **Lanza** si el dispositivo no pudo guardar.
 */
export async function guardarBorrador(
  id: string,
  dueno: { userId: string; empresaId: string },
  campos: CamposBitacora,
): Promise<void> {
  exigirIdb();
  await idbActualizar<CapturaBitacora>(STORE_BITACORA, id, (actual) => {
    // Un guardado automático que llega tarde no regresa a borrador lo ya guardado.
    if (actual && actual.estado !== 'borrador') return undefined;
    return {
      clave: id,
      ...dueno,
      estado: 'borrador',
      creadaEn: Date.now(),
      fotos: [],
      entradaEnviada: false,
      intentos: 0,
      ...actual,
      ...campos,
    };
  });
}

/** Guarda una foto YA comprimida en el borrador. Devuelve sus fotos. */
export async function agregarFoto(
  id: string,
  foto: { datos: ArrayBuffer; mime: FotoPendiente['mime'] },
): Promise<FotoPendiente[]> {
  exigirIdb();
  const bytes = foto.datos.byteLength;
  if (bytes < 1 || bytes > MAX_BYTES_FOTO) throw new Error('La foto está vacía o pesa más de 10 MB.');
  return idbEnTx(AMBOS, async (t) => {
    const c = await t.get<CapturaBitacora>(STORE_BITACORA, id);
    if (c?.estado !== 'borrador') throw new Error('Esa entrada ya se guardó.');
    if (c.fotos.length >= MAX_FOTOS) throw new Error(`Una entrada lleva máximo ${MAX_FOTOS} fotos.`);
    const nueva: FotoPendiente = {
      id: crypto.randomUUID(),
      mime: foto.mime,
      bytes,
      orden: Math.max(-1, ...c.fotos.map((f) => f.orden)) + 1,
    };
    const fotos = [...c.fotos, nueva];
    await t.put<RegistroFoto>(STORE_BITACORA_FOTOS, { clave: nueva.id, datos: foto.datos });
    await t.put<CapturaBitacora>(STORE_BITACORA, { ...c, fotos });
    return fotos;
  });
}

/** Quita una foto del borrador (lo decide la persona, antes de guardar). */
export async function quitarFotoDelBorrador(id: string, fotoId: string): Promise<FotoPendiente[]> {
  return idbEnTx(AMBOS, async (t) => {
    const c = await t.get<CapturaBitacora>(STORE_BITACORA, id);
    if (c?.estado !== 'borrador') throw new Error('Esa entrada ya se guardó.');
    const fotos = c.fotos.filter((f) => f.id !== fotoId);
    await t.delete(STORE_BITACORA_FOTOS, fotoId);
    await t.put<CapturaBitacora>(STORE_BITACORA, { ...c, fotos });
    return fotos;
  });
}

export async function leerFoto(foto: FotoPendiente): Promise<Blob | null> {
  const r = await idbGet<RegistroFoto>(STORE_BITACORA_FOTOS, foto.id);
  return r ? new Blob([r.datos], { type: foto.mime }) : null;
}

/** Lo mismo que exige la base: así no se encola algo que va a rechazar siempre. */
export function validarCaptura(c: CamposBitacora): string | null {
  if (!c.obraId) return 'Elige la obra.';
  if (!Number.isFinite(c.fecha) || c.fecha <= 0) return 'Elige el día.';
  if (!esTipoEntrada(c.tipo)) return 'Elige el tipo de entrada.';
  if (!esClima(c.clima)) return 'Clima inválido.';
  if (!c.texto.trim()) return 'Escribe qué pasó.';
  if (c.texto.trim().length > MAX_TEXTO) return `El texto pasa de ${MAX_TEXTO} letras.`;
  const n = c.personalPresente;
  if (n !== null && (!Number.isInteger(n) || n < 0 || n > 10_000)) {
    return 'El número de personas no es válido.';
  }
  return null;
}

/**
 * El borrador pasa a la cola de envío. Resuelve cuando ya quedó en el
 * dispositivo, sin esperar a la red. **Lanza** si no es válido o no se guardó.
 */
export async function encolarBorrador(id: string): Promise<void> {
  exigirIdb();
  let problema: string | null = 'No se encontró la entrada.';
  await idbActualizar<CapturaBitacora>(STORE_BITACORA, id, (c) => {
    if (!c) return undefined;
    if (c.estado === 'pendiente') {
      problema = null; // doble toque
      return undefined;
    }
    problema = validarCaptura(c);
    if (problema) return undefined;
    return { ...c, texto: c.texto.trim(), estado: 'pendiente', creadaEn: Date.now() };
  });
  if (problema) throw new Error(problema);
  await refrescar();
}

// ── Envío de una captura ──────────────────────────────────────────────────

type ErrorServidor = { message: string; code?: string; status?: number; name?: string };

/** La entrada ya no admite fotos: insistir no sirve, pero hay salida. */
class EntradaCerrada extends Error {}

function conPlazo<T>(tarea: PromiseLike<T>, ms: number): Promise<T> {
  let reloj: ReturnType<typeof setTimeout>;
  const limite = new Promise<never>((_, no) => {
    reloj = setTimeout(
      () => no({ name: 'AbortError', message: 'La señal está muy débil (timeout).' }),
      ms,
    );
  });
  return Promise.race([Promise.resolve(tarea), limite]).finally(() => clearTimeout(reloj));
}

type Tabla = 'bitacora_entrada' | 'bitacora_foto';

/** Lee una fila por id. Lanza si no se pudo preguntar; `null` si no está o no se ve. */
async function leerFila(tabla: Tabla, id: string, columnas: string) {
  const { data, error, status } = await conPlazo(
    createClient().from(tabla).select(columnas).eq('id', id).maybeSingle(),
    ESPERA_DATOS_MS,
  );
  if (error) throw { message: error.message, code: error.code, status };
  return data as unknown as Record<string, unknown> | null;
}

/** Inserta, o comprueba que un intento anterior ya había insertado esa fila. */
async function insertarUnaVez(tabla: Tabla, fila: Record<string, unknown> & { id: string }) {
  const { error, status } = await conPlazo(createClient().from(tabla).insert(fila), ESPERA_DATOS_MS);
  if (!error) return;
  if (await leerFila(tabla, fila.id, 'id')) return;
  if (/BITACORA_(CERRADA|MAX_FOTOS)/.test(error.message)) throw new EntradaCerrada();
  throw { message: error.message, code: error.code, status } satisfies ErrorServidor;
}

async function enviarEntrada(c: CapturaBitacora): Promise<void> {
  await insertarUnaVez('bitacora_entrada', {
    id: c.clave,
    empresa_id: c.empresaId,
    obra_id: c.obraId,
    fecha: c.fecha,
    tipo: c.tipo,
    texto: c.texto,
    clima: c.clima,
    personal_presente: c.personalPresente,
    personal_nombres: [],
    created_at: c.creadaEn,
    updated_at: c.creadaEn,
  });
  await idbActualizar<CapturaBitacora>(STORE_BITACORA, c.clave, (r) =>
    r ? { ...r, entradaEnviada: true, intentos: 0, ultimoError: undefined } : undefined,
  );
}

const EXTENSION = { 'image/jpeg': 'jpg', 'image/png': 'png', 'image/webp': 'webp' } as const;

async function enviarFoto(c: CapturaBitacora, f: FotoPendiente): Promise<void> {
  const archivo = await leerFoto(f);
  if (!archivo) {
    // Solo si el sistema perdió el archivo, o si otra pestaña acaba de enviarla.
    if (await leerFila('bitacora_foto', f.id, 'id')) return;
    throw { message: 'El dispositivo perdió el archivo de una foto.', code: 'FOTO_PERDIDA' };
  }

  const path = `${c.empresaId}/${c.obraId}/${c.clave}/${f.id}.${EXTENSION[f.mime]}`;
  const { error } = await conPlazo(
    createClient().storage.from(BUCKET_BITACORA).upload(path, archivo, { contentType: f.mime, upsert: false }),
    ESPERA_ARCHIVO_MS,
  );
  if (error) {
    // `statusCode` trae el código real: el HTTP suele ser 400 para todo.
    const { message, status, statusCode } = error as ErrorServidor & { statusCode?: string };
    const yaExiste = statusCode === '409' || /already exists|duplicate/i.test(message);
    const denegado = statusCode === '403' || /row-level security/i.test(message);
    if (/jwt/i.test(message)) throw { message, status: 401 };
    if (!yaExiste) {
      if (!denegado) throw { message, status, name: error.name };
      // Storage niega igual por permiso que por entrada cerrada: se pregunta.
      if (await leerFila('bitacora_foto', f.id, 'id')) return;
      const e = await leerFila('bitacora_entrada', c.clave, 'registrada_en, deleted_at');
      if (e && (e.deleted_at !== null || !entradaAbierta(Number(e.registrada_en)))) {
        throw new EntradaCerrada();
      }
      throw { message, code: '42501' };
    }
  }

  await insertarUnaVez('bitacora_foto', {
    id: f.id,
    empresa_id: c.empresaId,
    entrada_id: c.clave,
    path,
    mime: f.mime,
    bytes: f.bytes,
    orden: f.orden,
    created_at: c.creadaEn,
    updated_at: c.creadaEn,
  });
}

/** La foto ya está en el servidor: fuera de aquí, con su renglón, de un solo golpe. */
async function olvidarFoto(capturaId: string, fotoId: string) {
  await idbEnTx(AMBOS, async (t) => {
    const c = await t.get<CapturaBitacora>(STORE_BITACORA, capturaId);
    if (c) {
      await t.put<CapturaBitacora>(STORE_BITACORA, { ...c, fotos: c.fotos.filter((f) => f.id !== fotoId) });
    }
    await t.delete(STORE_BITACORA_FOTOS, fotoId);
  });
}

async function enviarCaptura(c: CapturaBitacora): Promise<void> {
  if (!c.entradaEnviada) await enviarEntrada(c);

  let pendiente: unknown = null;
  for (const f of [...c.fotos].sort((a, b) => a.orden - b.orden)) {
    try {
      await enviarFoto(c, f);
    } catch (e) {
      // Una foto mala no detiene a las demás; sin red o con la entrada cerrada
      // no tiene caso seguir.
      if (e instanceof EntradaCerrada || clasificar(e).tipo === 'transitorio') throw e;
      pendiente ??= e;
      continue;
    }
    await olvidarFoto(c.clave, f.id);
    await refrescar();
  }
  if (pendiente) throw pendiente;

  // Solo si de verdad ya no le queda nada por enviar.
  await idbActualizar<CapturaBitacora>(STORE_BITACORA, c.clave, (r) =>
    r && r.fotos.length === 0 ? null : undefined,
  );
}

// ── Pasada de envío ───────────────────────────────────────────────────────

let _enVuelo: Promise<ResultadoEnvio> | null = null;
let _otra = false;

/** Intenta enviar todo lo pendiente. Seguro de llamar en paralelo. */
export function enviarBitacora(): Promise<ResultadoEnvio> {
  if (_enVuelo) {
    _otra = true; // lo que entró durante el envío sale en la pasada siguiente
    return _enVuelo;
  }
  _enVuelo = (async () => {
    const total = { enviadas: 0, fallidas: 0 };
    try {
      do {
        _otra = false;
        const r = await unaPasada();
        total.enviadas += r.enviadas;
        total.fallidas = r.fallidas;
      } while (_otra && total.fallidas === 0);
    } finally {
      _enVuelo = null;
    }
    return total;
  })();
  return _enVuelo;
}

async function unaPasada(): Promise<ResultadoEnvio> {
  if (!hayIdb()) return { enviadas: 0, fallidas: 0 };
  const todas = await todasPendientes();
  await refrescar();
  if (todas.length === 0) return { enviadas: 0, fallidas: 0 };
  if (navigator.onLine === false) {
    emitir({ enLinea: false });
    return { enviadas: 0, fallidas: todas.length };
  }

  emitir({ enviando: true });
  try {
    const sesion = await conPlazo(createClient().auth.getUser(), ESPERA_DATOS_MS).catch(() => null);
    const userId = sesion?.data.user?.id;
    if (!userId) {
      // A quien solo le falló la red no hay que mandarlo a iniciar sesión.
      if (sesion && sesion.error?.name !== 'AuthRetryableFetchError') {
        emitir({ ultimoError: 'Tu sesión se cerró. Inicia sesión para enviar la bitácora' });
      }
      return { enviadas: 0, fallidas: todas.length };
    }

    const porEnviar = todas.filter((c) => c.userId === userId && !c.bloqueada);
    let enviadas = 0;
    let fallidas = 0;
    let ultimoError: string | undefined;
    for (const c of porEnviar) {
      try {
        await enviarCaptura(c);
        enviadas++;
        emitir({ enviadas: _estado.enviadas + 1 });
      } catch (e) {
        fallidas++;
        const cerrada = e instanceof EntradaCerrada;
        const { tipo, mensaje } = cerrada
          ? { tipo: 'permanente', mensaje: `La entrada ya no acepta más fotos: se cerró, se borró o ya tiene ${MAX_FOTOS}` }
          : clasificar(e);
        const texto = mensajeErrorBitacora(mensaje);
        await idbActualizar<CapturaBitacora>(STORE_BITACORA, c.clave, (r) => {
          if (!r) return undefined;
          // Lo transitorio no acerca al bloqueo: es solo falta de señal.
          const intentos = r.intentos + (tipo === 'permanente' ? 1 : 0);
          const bloqueada = cerrada || intentos >= MAX_INTENTOS_PERMANENTE;
          return { ...r, intentos, ultimoError: texto, bloqueada, cerrada };
        });
        if (tipo === 'transitorio') break; // sin red no tiene caso seguir con las demás
        ultimoError = texto;
      }
    }
    await refrescar();
    if (ultimoError) emitir({ ultimoError });
    return { enviadas, fallidas };
  } finally {
    emitir({ enviando: false });
  }
}

/** Arranca los disparadores automáticos (ver `auto-envio.ts`). */
export function iniciarEnvioBitacora(): () => void {
  const { parar, ya } = iniciarAutoEnvio(enviarBitacora, (enLinea) => emitir({ enLinea }));
  _pedir = ya;
  return () => {
    parar();
    if (_pedir === ya) _pedir = null;
  };
}

let _pedir: (() => void) | null = null;

/** Envía cuanto antes y, si falla, deja agendado el reintento. */
export function pedirEnvio(): void {
  _pedir?.();
}

// ── Salidas para lo atorado ───────────────────────────────────────────────

/** Botón «Reintentar»: desbloquea lo detenido y vuelve a intentar. */
export async function reintentarBitacora(): Promise<ResultadoEnvio> {
  for (const c of await todasPendientes()) {
    if (!c.bloqueada) continue;
    await idbActualizar<CapturaBitacora>(STORE_BITACORA, c.clave, (r) =>
      r ? { ...r, bloqueada: false, intentos: 0 } : undefined,
    );
  }
  return enviarBitacora();
}

/**
 * La entrada subió pero se cerró antes de recibir todas sus fotos (la señal se
 * fue a medias y volvió pasadas 24 h). Las fotos que faltan salen en una entrada
 * nueva que dice de cuál son; si no, se quedarían aquí para siempre.
 */
export async function mandarEnEntradaNueva(id: string, diaEnTexto: string): Promise<void> {
  await idbEnTx([STORE_BITACORA], async (t) => {
    const c = await t.get<CapturaBitacora>(STORE_BITACORA, id);
    if (!c?.cerrada || c.fotos.length === 0) return;
    await t.put<CapturaBitacora>(STORE_BITACORA, {
      ...c,
      clave: crypto.randomUUID(),
      texto: `Fotos que faltaban de la entrada del ${diaEnTexto}: ${c.texto}`.slice(0, MAX_TEXTO),
      creadaEn: Date.now(),
      entradaEnviada: false,
      intentos: 0,
      ultimoError: undefined,
      bloqueada: false,
      cerrada: false,
    });
    await t.delete(STORE_BITACORA, id);
  });
  await enviarBitacora();
}
