import { beforeEach, describe, expect, it } from 'vitest';
import { cambiarDeCuadrilla, contarDiasPrevios, type ParametrosCambio } from './cambio-cuadrilla';
import type { SupabaseServer } from './asignar-obra';
import { medianocheMx } from './tz';

/// Mismos casos que `test/data/cambio_cuadrilla_test.dart` del móvil.

type Fila = Record<string, unknown>;
let bd: Record<string, Fila[]>;
let falla: { tabla: string; op: string } | null;

/** Lo mínimo de PostgREST que usa el módulo. Los filtros sobre la relación
 *  embebida (`cuadrillas.activa`) se resuelven contra la fila anidada. */
function tabla(nombre: string) {
  const filtros: ((f: Fila) => boolean)[] = [];
  let op = 'select';
  let cambio: Fila = {};
  const valor = (f: Fila, c: string) =>
    c.split('.').reduce<unknown>((o, k) => (o as Fila | null)?.[k], f) ?? null;
  const correr = () => {
    if (falla?.tabla === nombre && falla.op === op) return { data: null, error: { message: 'red' } };
    if (op === 'insert') {
      bd[nombre].push({ ...cambio });
      return { data: null, error: null };
    }
    const hallo = bd[nombre].filter((f) => filtros.every((x) => x(f)));
    if (op === 'update') hallo.forEach((f) => Object.assign(f, cambio));
    return { data: hallo.map((f) => ({ ...f })), error: null };
  };
  const q = {
    select: () => q,
    limit: () => q,
    eq: (c: string, v: unknown) => (filtros.push((f) => valor(f, c) === v), q),
    is: (c: string, v: unknown) => (filtros.push((f) => valor(f, c) === v), q),
    in: (c: string, v: unknown[]) => (filtros.push((f) => v.includes(valor(f, c))), q),
    gte: (c: string, v: number) => (filtros.push((f) => (f[c] as number) >= v), q),
    lt: (c: string, v: number) => (filtros.push((f) => (f[c] as number) < v), q),
    update: (c: Fila) => ((op = 'update'), (cambio = c), q),
    insert: (c: Fila) => ((op = 'insert'), (cambio = c), q),
    maybeSingle: async () => {
      const r = correr();
      return { ...r, data: r.data?.[0] ?? null };
    },
    then: (ok: (v: unknown) => unknown, mal: (e: unknown) => unknown) =>
      Promise.resolve().then(correr).then(ok, mal),
  };
  return q;
}
const supabase = { from: tabla } as unknown as SupabaseServer;

// Diciembre de 2026: el lunes es 21.
const dia = (d: number) => medianocheMx(2026, 11, d);
const asistencia = (id: string, d: number, cuadrilla: string | null, extra: Fila = {}): Fila => ({
  id,
  colaborador_id: 'juan',
  obra_id: 'o1',
  fecha: dia(d),
  fraccion: 0.5,
  cuadrilla_id: cuadrilla,
  updated_at: 111,
  ...extra,
});
const miembro = (cuadrilla: string, colaborador: string, extra: Fila = {}): Fila => ({
  cuadrilla_id: cuadrilla,
  colaborador_id: colaborador,
  fecha_ingreso: 1,
  colaboradores: { id: colaborador, nombre: colaborador, activo: true, deleted_at: null },
  ...extra,
});
const p: ParametrosCambio = {
  colaboradorId: 'juan',
  obraId: 'o1',
  origenId: 'A',
  destinoId: 'B',
  diaMs: dia(23),
  diasPrevios: 'se-quedan',
};
const cambiar = (extra: Partial<ParametrosCambio> = {}) =>
  cambiarDeCuadrilla(supabase, 'E1', { ...p, ...extra });
const etiquetas = () => Object.fromEntries(bd.asistencias.map((a) => [a.id, a.cuadrilla_id]));
const vigentesDe = (c: string) =>
  bd.cuadrilla_miembro
    .filter((m) => m.colaborador_id === c && (m.fecha_salida ?? null) === null)
    .map((m) => m.cuadrilla_id);

beforeEach(() => {
  falla = null;
  bd = {
    asistencias: [
      asistencia('domPasado', 20, 'A'),
      asistencia('lun', 21, 'A'),
      asistencia('mar', 22, null),
      asistencia('mie', 23, 'A'),
      asistencia('jue', 24, 'A'),
      asistencia('otraObra', 21, 'A', { obra_id: 'o2' }),
      asistencia('borrada', 21, 'A', { deleted_at: 5 }),
    ],
    cuadrillas: [
      { id: 'A', nombre: 'Alfa', jefe_colaborador_id: 'pedro' },
      { id: 'B', nombre: 'Beta', jefe_colaborador_id: null },
      { id: 'C', nombre: 'Ceta', jefe_colaborador_id: null },
    ],
    cuadrilla_miembro: [miembro('A', 'juan'), miembro('A', 'pedro'), miembro('A', 'ana')],
    asignacion_cuadrilla_obra: [
      { id: 'x', cuadrilla_id: 'B', obra_id: 'o1', cuadrillas: { id: 'B', activa: true } },
    ],
  };
});

describe('cambiar de cuadrilla', () => {
  it('cuenta los días previos de la semana, con los que no tienen etiqueta', async () => {
    expect(await contarDiasPrevios(supabase, p)).toBe(2);
    expect(await contarDiasPrevios(supabase, { ...p, diaMs: dia(21) })).toBe(0);
    bd.asistencias[1].cuadrilla_id = 'C';
    expect(await contarDiasPrevios(supabase, p)).toBe(1);
  });

  it('se quedan: solo el día del pase pasa a la nueva', async () => {
    await cambiar();
    expect(etiquetas()).toEqual({
      domPasado: 'A', lun: 'A', mar: 'A', mie: 'B', jue: 'A', otraObra: 'A', borrada: 'A',
    });
    expect(vigentesDe('juan')).toEqual(['B']);
  });

  it('pasan: los previos también, sin tocar jornada ni sello de captura', async () => {
    await cambiar({ diasPrevios: 'pasan' });
    expect(etiquetas()).toEqual({
      domPasado: 'A', lun: 'B', mar: 'B', mie: 'B', jue: 'A', otraObra: 'A', borrada: 'A',
    });
    expect(bd.asistencias.every((a) => a.fraccion === 0.5 && a.updated_at === 111)).toBe(true);
  });

  it('sale de TODAS las que tuviera vigentes y revive una membresía vieja', async () => {
    bd.cuadrilla_miembro.push(miembro('C', 'juan'), miembro('B', 'juan', { fecha_salida: 9, orden: 4 }));
    await cambiar();
    expect(vigentesDe('juan')).toEqual(['B']);
    const enB = bd.cuadrilla_miembro.filter((m) => m.cuadrilla_id === 'B');
    expect(enB).toHaveLength(1);
    expect(enB[0].orden).toBe(4);
  });

  it('si era jefe, la deja sin jefe y ofrece a quienes quedan', async () => {
    bd.cuadrillas[0].jefe_colaborador_id = 'juan';
    bd.cuadrilla_miembro.push(
      miembro('A', 'baja', {
        colaboradores: { id: 'baja', nombre: 'baja', activo: false, deleted_at: null },
      }),
    );
    expect(await cambiar()).toEqual([
      {
        id: 'A',
        nombre: 'Alfa',
        jefe_colaborador_id: null,
        updated_at: expect.any(Number),
        miembros: [
          { id: 'ana', nombre: 'ana' },
          { id: 'pedro', nombre: 'pedro' },
        ],
      },
    ]);
    expect(bd.cuadrillas[0].jefe_colaborador_id).toBeNull();
  });

  it('no toca al jefe si es otra persona', async () => {
    expect(await cambiar()).toEqual([]);
    expect(bd.cuadrillas[0].jefe_colaborador_id).toBe('pedro');
  });

  it('rechaza una cuadrilla que no trabaja en la obra, sin escribir nada', async () => {
    const antes = structuredClone(bd);
    await expect(cambiar({ destinoId: 'C' })).rejects.toThrow('ya no trabaja');
    bd.asignacion_cuadrilla_obra[0].cuadrillas = { id: 'B', activa: false };
    antes.asignacion_cuadrilla_obra = bd.asignacion_cuadrilla_obra;
    await expect(cambiar()).rejects.toThrow('ya no trabaja');
    await expect(cambiar({ destinoId: 'A' })).rejects.toThrow('Ya está');
    expect(bd).toEqual(antes);
  });

  it('cortado a la mitad nunca queda sin cuadrilla, y repetir lo termina', async () => {
    bd.cuadrillas[0].jefe_colaborador_id = 'juan';
    for (const corte of [
      { tabla: 'cuadrilla_miembro', op: 'insert' },
      { tabla: 'cuadrillas', op: 'update' },
    ]) {
      falla = corte;
      await expect(cambiar()).rejects.toThrow('red');
      expect(vigentesDe('juan')).toContain('A');
    }
    falla = null;
    expect(await cambiar()).toHaveLength(1);
    expect(vigentesDe('juan')).toEqual(['B']);
  });
});
