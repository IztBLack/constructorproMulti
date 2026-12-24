import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { CamposBitacora, EstadoBitacora } from './cola-bitacora';

type Fila = Record<string, unknown>;
type Fallo = { message: string; code?: string; status?: number; statusCode?: string; name?: string };

/** El teléfono (almacenes) y un servidor que aplica las reglas de 0041. */
const h = vi.hoisted(() => ({
  hayIdb: true,
  almacenes: new Map<string, Map<string, unknown>>(),
  usuario: 'U1' as string | null,
  entradas: new Map<string, Record<string, unknown>>(),
  fotos: new Map<string, Record<string, unknown>>(),
  archivos: new Map<string, number>(),
  /** Se consulta en cada operación: 'entrada' | 'archivo' | 'foto' | 'leer'. */
  falla: (() => null) as (op: string, n: number) => Record<string, unknown> | null,
  /** La operación SÍ entra, pero la respuesta se pierde. */
  pierdeRespuesta: null as string | null,
  cuenta: {} as Record<string, number>,
}));

vi.mock('./usuario-local', () => ({ usuarioLocal: async () => h.usuario }));

vi.mock('./idb', () => {
  const almacen = (s: string) => {
    if (!h.almacenes.has(s)) h.almacenes.set(s, new Map());
    return h.almacenes.get(s)!;
  };
  const leer = (s: string, k: string) => structuredClone(almacen(s).get(k) ?? null);
  return {
    STORE_COLA: 'cola',
    STORE_BITACORA: 'bitacora',
    STORE_BITACORA_FOTOS: 'fotos',
    hayIdb: () => h.hayIdb,
    idbGet: async (s: string, k: string) => leer(s, k),
    idbGetAll: async (s: string) => structuredClone([...almacen(s).values()]),
    idbActualizar: async (s: string, k: string, fn: (a: unknown) => unknown) => {
      const n = fn(leer(s, k));
      if (n === null) almacen(s).delete(k);
      else if (n !== undefined) almacen(s).set(k, structuredClone(n));
    },
    idbEnTx: async (stores: string[], fn: (t: unknown) => Promise<unknown>) => {
      const antes = stores.map((s) => [s, new Map(almacen(s))] as const);
      try {
        return await fn({
          get: async (s: string, k: string) => leer(s, k),
          put: async (s: string, v: { clave: string }) => void almacen(s).set(v.clave, structuredClone(v)),
          delete: async (s: string, k: string) => void almacen(s).delete(k),
        });
      } catch (e) {
        for (const [s, copia] of antes) h.almacenes.set(s, copia);
        throw e;
      }
    },
  };
});

const RED: Fallo = { message: 'TypeError: Load failed', code: '', status: 0 };
const RLS: Fallo = { message: 'new row violates row-level security policy', status: 400, statusCode: '403' };
const CERRADA: Fallo = { message: 'BITACORA_CERRADA: ya no acepta cambios', code: 'P0001', status: 400 };

function paso(op: string): Record<string, unknown> | null {
  h.cuenta[op] = (h.cuenta[op] ?? 0) + 1;
  return h.falla(op, h.cuenta[op]);
}
const abierta = (e: Fila | undefined) =>
  !!e && e.deleted_at === null && (e.registrada_en as number) >= Date.now() - 86_400_000;

function insertar(tabla: string, f: Fila): Fallo | null {
  if (tabla === 'bitacora_entrada') {
    if (h.entradas.has(f.id as string)) return { message: 'duplicate key', code: '23505', status: 409 };
    h.entradas.set(f.id as string, { ...f, registrada_en: Date.now(), deleted_at: null, firma: h.usuario });
    return null;
  }
  // Los triggers BEFORE INSERT corren antes de ver si la fila ya existía.
  const e = h.entradas.get(f.entrada_id as string);
  if (!abierta(e)) return CERRADA;
  if ([...h.fotos.values()].filter((x) => x.entrada_id === f.entrada_id).length >= 10) {
    return { message: 'BITACORA_MAX_FOTOS: máximo 10', code: 'P0001', status: 400 };
  }
  if (h.fotos.has(f.id as string)) return { message: 'duplicate key', code: '23505', status: 409 };
  h.fotos.set(f.id as string, f);
  return null;
}

vi.mock('@/lib/supabase/client', () => ({
  createClient: () => ({
    auth: {
      getUser: async () =>
        h.usuario
          ? { data: { user: { id: h.usuario } }, error: null }
          : { data: { user: null }, error: { name: 'AuthSessionMissingError' } },
    },
    from: (tabla: string) => ({
      insert: async (f: Fila) => {
        const op = tabla === 'bitacora_entrada' ? 'entrada' : 'foto';
        const error = paso(op) ?? insertar(tabla, f);
        if (!error && h.pierdeRespuesta === op) {
          h.pierdeRespuesta = null;
          return { error: RED, status: 0 };
        }
        return { error, status: (error?.status as number) ?? 201 };
      },
      select: () => ({
        eq: (_: string, id: string) => ({
          maybeSingle: async () => {
            const error = paso('leer');
            if (error) return { data: null, error, status: error.status };
            const t = tabla === 'bitacora_entrada' ? h.entradas : h.fotos;
            return { data: t.get(id) ?? null, error: null, status: 200 };
          },
        }),
      }),
    }),
    storage: {
      from: () => ({
        upload: async (path: string, b: Blob) => {
          const error = paso('archivo');
          if (error) return { error };
          // La policy del bucket: carpeta de una entrada que existe y está abierta.
          if (!abierta(h.entradas.get(path.split('/')[2]))) return { error: RLS };
          if (h.archivos.has(path)) {
            return { error: { message: 'The resource already exists', status: 400, statusCode: '409' } };
          }
          h.archivos.set(path, b.size);
          if (h.pierdeRespuesta === 'archivo') {
            h.pierdeRespuesta = null;
            return { error: { name: 'StorageUnknownError', message: 'Load failed' } };
          }
          return { error: null };
        },
      }),
    },
  }),
}));

let cola: typeof import('./cola-bitacora');
const campos = (mas: Partial<CamposBitacora> = {}): CamposBitacora => ({
  obraId: 'O1', obraNombre: 'Casa Roble', fecha: 1000, tipo: 'AVANCE', clima: '',
  texto: 'Se coló la losa', personalPresente: 6, ...mas,
});
const DUENO = { userId: 'U1', empresaId: 'E1' };

async function capturar(id: string, fotos: number, dueno = DUENO) {
  await cola.guardarBorrador(id, dueno, campos());
  for (let i = 0; i < fotos; i++) {
    await cola.agregarFoto(id, { datos: new ArrayBuffer(100 + i), mime: 'image/jpeg' });
  }
  await cola.encolarBorrador(id);
}
const estado = () => {
  let e!: EstadoBitacora;
  cola.suscribirBitacora((x) => (e = x))();
  return e;
};
const local = (store: 'bitacora' | 'fotos') => h.almacenes.get(store)?.size ?? 0;

beforeEach(async () => {
  Object.assign(h, {
    hayIdb: true, usuario: 'U1', falla: () => null, pierdeRespuesta: null, cuenta: {},
    almacenes: new Map(), entradas: new Map(), fotos: new Map(), archivos: new Map(),
  });
  vi.stubGlobal('navigator', { onLine: true });
  vi.resetModules();
  cola = await import('./cola-bitacora');
});

describe('bitácora sin señal: captura', () => {
  it('el borrador conserva texto y fotos, y no se envía hasta guardarlo', async () => {
    await cola.guardarBorrador('A', DUENO, campos({ texto: 'a medias' }));
    await cola.agregarFoto('A', { datos: new ArrayBuffer(50), mime: 'image/jpeg' });
    await cola.guardarBorrador('A', DUENO, campos({ texto: 'a medias, sigo' }));
    await cola.enviarBitacora();
    expect(h.entradas.size).toBe(0);
    const b = await cola.leerBorrador('U1');
    expect(b).toMatchObject({ texto: 'a medias, sigo', fotos: [{ bytes: 50, orden: 0 }] });
    expect(await cola.leerBorrador('U2')).toBeNull();
  });

  it('sin señal queda guardada, con su cuenta de fotos y peso', async () => {
    vi.stubGlobal('navigator', { onLine: false });
    await capturar('A', 2);
    await cola.enviarBitacora();
    expect(h.cuenta).toEqual({});
    expect(estado()).toMatchObject({ pendientes: 1, fotos: 2, bytes: 201, enLinea: false });
  });

  it('no encola lo que la base rechazaría, ni más de 10 fotos', async () => {
    await cola.guardarBorrador('A', DUENO, campos({ texto: '  ' }));
    await expect(cola.encolarBorrador('A')).rejects.toThrow('Escribe qué pasó');
    for (let i = 0; i < 10; i++) {
      await cola.agregarFoto('A', { datos: new ArrayBuffer(1), mime: 'image/jpeg' });
    }
    await expect(cola.agregarFoto('A', { datos: new ArrayBuffer(1), mime: 'image/jpeg' })).rejects.toThrow('10');
    expect(local('fotos')).toBe(10);
  });

  it('un guardado automático tardío no deshace una entrada ya guardada', async () => {
    await capturar('A', 0);
    await cola.guardarBorrador('A', DUENO, campos({ texto: 'viejo' }));
    expect((await cola.listarBitacoraPendiente())[0].texto).toBe('Se coló la losa');
  });

  it('avisa con error si el dispositivo no puede guardar', async () => {
    h.hayIdb = false;
    await expect(cola.guardarBorrador('A', DUENO, campos())).rejects.toThrow();
  });
});

describe('bitácora sin señal: envío', () => {
  it('sube la entrada con sus fotos y vacía el teléfono', async () => {
    await capturar('A', 3);
    expect(await cola.enviarBitacora()).toEqual({ enviadas: 1, fallidas: 0 });
    expect(h.entradas.get('A')).toMatchObject({ empresa_id: 'E1', obra_id: 'O1', fecha: 1000, personal_presente: 6 });
    expect(h.entradas.get('A')).not.toHaveProperty('visible_cliente');
    expect([...h.fotos.values()].map((f) => f.orden)).toEqual([0, 1, 2]);
    for (const f of h.fotos.values()) expect(h.archivos.has(f.path as string)).toBe(true);
    expect([local('bitacora'), local('fotos')]).toEqual([0, 0]);
    expect(estado().enviadas).toBe(1);
  });

  it('si la señal se va a media subida conserva lo que falta y después lo completa', async () => {
    await capturar('A', 3);
    h.falla = (op, n) => (op === 'archivo' && n >= 2 ? { name: 'StorageUnknownError', message: 'Failed to fetch' } : null);
    expect((await cola.enviarBitacora()).fallidas).toBe(1);
    expect([h.fotos.size, local('bitacora'), local('fotos')]).toEqual([1, 1, 2]);
    h.falla = () => null;
    await cola.enviarBitacora();
    expect([h.entradas.size, h.fotos.size, h.archivos.size]).toEqual([1, 3, 3]);
    expect(local('fotos')).toBe(0);
  });

  it.each(['entrada', 'archivo', 'foto'])(
    'si se pierde la respuesta de %s, reintentar no duplica',
    async (op) => {
      await capturar('A', 10); // con 10, el máximo salta antes que el duplicado
      h.pierdeRespuesta = op;
      await cola.enviarBitacora();
      await cola.enviarBitacora();
      expect([h.entradas.size, h.fotos.size, h.archivos.size]).toEqual([1, 10, 10]);
      expect([local('bitacora'), local('fotos')]).toEqual([0, 0]);
    },
  );

  it('la falta de señal nunca bloquea la captura', async () => {
    await capturar('A', 1);
    h.falla = () => RED;
    for (let i = 0; i < 6; i++) await cola.enviarBitacora();
    h.falla = () => null;
    expect((await cola.enviarBitacora()).enviadas).toBe(1);
  });

  it('un rechazo definitivo deja de insistir, no borra nada y «Reintentar» lo rescata', async () => {
    await capturar('A', 1);
    h.falla = (op) => (op === 'entrada' ? { message: 'row-level security', code: '42501', status: 403 } : null);
    for (let i = 0; i < 4; i++) await cola.enviarBitacora();
    expect(h.cuenta.entrada).toBe(3);
    expect([local('bitacora'), local('fotos')]).toEqual([1, 1]);
    expect(estado().ultimoError).toMatch(/permiso/);
    h.falla = () => null;
    expect((await cola.reintentarBitacora()).enviadas).toBe(1);
  });

  it('una foto rechazada no detiene a las demás', async () => {
    await capturar('A', 3);
    h.falla = (op, n) => (op === 'archivo' && n === 1 ? { message: 'mime type not supported', status: 400, statusCode: '415' } : null);
    await cola.enviarBitacora();
    expect([h.fotos.size, local('fotos')]).toEqual([2, 1]);
  });

  it('no envía lo de otra cuenta, aunque sea de la misma empresa, ni lo borra', async () => {
    await capturar('A', 1, { userId: 'U2', empresaId: 'E1' });
    await cola.enviarBitacora();
    expect(h.entradas.size).toBe(0);
    expect(await cola.listarBitacoraPendiente()).toEqual([]);
    expect(estado()).toMatchObject({ pendientes: 0, ajenas: 1 });
    h.usuario = 'U2';
    expect((await cola.enviarBitacora()).enviadas).toBe(1);
    expect(h.entradas.get('A')!.firma).toBe('U2');
  });

  it('sin sesión espera y pide entrar, sin borrar', async () => {
    await capturar('A', 1);
    h.usuario = null;
    await cola.enviarBitacora();
    expect(estado().ultimoError).toMatch(/Inicia sesión/);
    expect(local('fotos')).toBe(1);
  });

  it('si la entrada se cerró con fotos pendientes, salen en una entrada nueva', async () => {
    await capturar('A', 2);
    h.falla = (op, n) => (op === 'archivo' && n === 2 ? { name: 'StorageUnknownError', message: 'Load failed' } : null);
    await cola.enviarBitacora();
    h.entradas.get('A')!.registrada_en = Date.now() - 25 * 3_600_000;
    h.falla = () => null;
    await cola.enviarBitacora();
    const [c] = await cola.listarBitacoraPendiente();
    expect(c).toMatchObject({ cerrada: true, bloqueada: true, fotos: [{ orden: 1 }] });

    await cola.mandarEnEntradaNueva('A', '15 de diciembre');
    expect([h.entradas.size, h.fotos.size, local('bitacora'), local('fotos')]).toEqual([2, 2, 0, 0]);
    const nueva = [...h.entradas.values()].find((e) => e.id !== 'A')!;
    expect(nueva.texto).toBe('Fotos que faltaban de la entrada del 15 de diciembre: Se coló la losa');
  });

  it('lo guardado mientras se enviaba sale en la misma tanda', async () => {
    await capturar('A', 0);
    const envio = cola.enviarBitacora();
    await capturar('B', 0);
    void cola.enviarBitacora();
    await envio;
    expect([...h.entradas.keys()].sort()).toEqual(['A', 'B']);
  });
});
