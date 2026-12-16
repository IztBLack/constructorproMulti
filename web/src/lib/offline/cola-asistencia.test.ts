import { beforeEach, describe, expect, it, vi } from 'vitest';

type Fila = Record<string, unknown> & { id: string; updated_at: number; fraccion: number };
type Fallo = { message: string; code?: string; status: number };

const h = vi.hoisted(() => ({
  cola: new Map<string, unknown>(),
  hayIdb: true,
  filas: [] as Record<string, unknown>[],
  fallo: null as null | { message: string; code?: string; status: number },
  rlsBloquea: false,
  alEscribir: null as null | (() => Promise<void> | void),
  empresa: 'E1',
  auth: { data: { user: { id: 'U1' } as { id: string } | null }, error: null as null | { name: string } },
}));

vi.mock('./idb', () => ({
  STORE_COLA: 'cola',
  hayIdb: () => h.hayIdb,
  idbPut: async (_: string, v: { clave: string }) => void h.cola.set(v.clave, structuredClone(v)),
  idbGetAll: async () => [...h.cola.values()].map((v) => structuredClone(v)),
  idbActualizar: async (_: string, k: string, fn: (a: unknown) => unknown) => {
    const n = fn(h.cola.get(k) ?? null);
    if (n === null) h.cola.delete(k);
    else if (n !== undefined) h.cola.set(k, n);
  },
}));

/** Lo mínimo de PostgREST que usa la cola. */
function tabla(nombre: string) {
  const filtros: ((f: Record<string, unknown>) => boolean)[] = [];
  let cambio: Record<string, unknown> | null = null;
  let nueva: Record<string, unknown> | null = null;
  const correr = async () => {
    if (nombre === 'usuarios_empresa') return { data: { empresa_id: h.empresa }, error: null, status: 200 };
    if (h.fallo) return { data: null, error: h.fallo, status: h.fallo.status };
    if (nueva) {
      h.filas.push(nueva);
      await h.alEscribir?.();
      return { data: null, error: null, status: 201 };
    }
    const hallo = h.filas.filter((f) => filtros.every((x) => x(f)));
    if (!cambio) return { data: hallo[0] ?? null, error: null, status: 200 };
    const tocadas = h.rlsBloquea ? [] : hallo;
    tocadas.forEach((f) => Object.assign(f, cambio));
    await h.alEscribir?.();
    return { data: tocadas, error: null, status: 200 };
  };
  const q = {
    select: () => q,
    limit: () => q,
    eq: (c: string, v: unknown) => (filtros.push((f) => f[c] === v), q),
    lte: (c: string, v: number) => (filtros.push((f) => (f[c] as number) <= v), q),
    update: (c: Record<string, unknown>) => ((cambio = c), q),
    insert: (f: Record<string, unknown>) => ((nueva = f), q),
    maybeSingle: () => correr(),
    then: (ok: (v: unknown) => unknown, mal: (e: unknown) => unknown) => correr().then(ok, mal),
  };
  return q;
}
vi.mock('@/lib/supabase/client', () => ({
  createClient: () => ({ auth: { getUser: async () => h.auth }, from: tabla }),
}));

let cola: typeof import('./cola-asistencia');
const marca = (fraccion: number, updatedAt: number, empresaId = 'E1') => ({
  obraId: 'O1', colaboradorId: 'C1', fecha: 100, fraccion, empresaId, updatedAt,
});
const fila = (fraccion: number, updated_at: number): Fila => ({
  id: 'F1', obra_id: 'O1', colaborador_id: 'C1', fecha: 100, fraccion, updated_at, deleted_at: null,
});
const estado = () => {
  let e!: import('./cola-asistencia').EstadoOffline;
  cola.suscribirEstado((x) => (e = x))();
  return e;
};

beforeEach(async () => {
  h.cola.clear();
  Object.assign(h, { hayIdb: true, filas: [], fallo: null, rlsBloquea: false, alEscribir: null, empresa: 'E1' });
  h.auth = { data: { user: { id: 'U1' } }, error: null };
  vi.resetModules();
  cola = await import('./cola-asistencia');
});

describe('cola de asistencia', () => {
  it('crea la fila y vacía la cola', async () => {
    await cola.encolarMarca(marca(1, 10));
    expect(await cola.flush()).toEqual({ enviadas: 1, fallidas: 0 });
    expect(h.filas).toMatchObject([{ fraccion: 1, updated_at: 10 }]);
    expect(h.cola.size).toBe(0);
  });

  it('al corregir conserva el id de la fila', async () => {
    h.filas = [fila(1, 5)];
    await cola.encolarMarca(marca(0.5, 10));
    await cola.flush();
    expect(h.filas).toMatchObject([{ id: 'F1', fraccion: 0.5, updated_at: 10 }]);
  });

  it('no pierde la corrección hecha mientras se enviaba la primera marca', async () => {
    await cola.encolarMarca(marca(1, 10));
    h.alEscribir = async () => {
      h.alEscribir = null;
      await cola.encolarMarca(marca(0.5, 11));
    };
    await cola.flush();
    expect(h.filas).toMatchObject([{ fraccion: 0.5, updated_at: 11 }]);
    expect(h.cola.size).toBe(0);
  });

  it('una marca vieja no pisa una corrección más reciente, y lo informa', async () => {
    h.filas = [fila(0.5, 20)];
    await cola.encolarMarca(marca(1, 10));
    await cola.flush();
    expect(h.filas).toMatchObject([{ fraccion: 0.5, updated_at: 20 }]);
    expect(h.cola.size).toBe(0);
    expect(estado().superadas).toBe(1);
  });

  it('si la RLS filtra el UPDATE no lo da por guardado', async () => {
    h.filas = [fila(0.5, 5)];
    h.rlsBloquea = true;
    await cola.encolarMarca(marca(1, 10));
    expect(await cola.flush()).toEqual({ enviadas: 0, fallidas: 1 });
    expect(h.cola.size).toBe(1);
  });

  it.each<[string, Fallo]>([
    ['token vencido', { message: 'JWT expired', code: 'PGRST301', status: 401 }],
    ['red caída', { message: 'TypeError: Load failed', code: '', status: 0 }],
  ])('%s nunca bloquea la marca', async (_, fallo) => {
    h.fallo = fallo;
    await cola.encolarMarca(marca(1, 10));
    for (let i = 0; i < 5; i++) await cola.flush();
    h.fallo = null;
    expect((await cola.flush()).enviadas).toBe(1);
  });

  it('«Reintentar» rescata una marca bloqueada', async () => {
    h.fallo = { message: 'sumaría 2 jornadas', code: '23514', status: 400 };
    await cola.encolarMarca(marca(1, 10));
    for (let i = 0; i < 3; i++) await cola.flush();
    h.fallo = null;
    expect((await cola.flush()).enviadas).toBe(0); // flush() a secas las salta
    expect((await cola.reintentarBloqueadas()).enviadas).toBe(1);
  });

  it('conserva las marcas de otra empresa hasta que vuelva su cuenta', async () => {
    await cola.encolarMarca(marca(1, 10, 'E2'));
    await cola.flush();
    expect(h.filas).toEqual([]);
    expect(h.cola.size).toBe(1);
    h.empresa = 'E2';
    h.auth = { data: { user: { id: 'U2' } }, error: null };
    expect((await cola.flush()).enviadas).toBe(1);
  });

  it('avisa con error si el dispositivo no puede guardar', async () => {
    h.hayIdb = false;
    await expect(cola.encolarMarca(marca(1, 10))).rejects.toThrow();
  });

  it('solo pide iniciar sesión cuando de verdad no hay sesión', async () => {
    await cola.encolarMarca(marca(1, 10));
    h.auth = { data: { user: null }, error: { name: 'AuthRetryableFetchError' } };
    await cola.flush();
    expect(estado().ultimoError).toBeUndefined();
    h.auth = { data: { user: null }, error: { name: 'AuthSessionMissingError' } };
    await cola.flush();
    expect(estado().ultimoError).toMatch(/Inicia sesión/);
    expect(h.cola.size).toBe(1);
  });
});
