import { partesTz, medianocheMx, siguienteMedianocheMx, sumarDiasCalendario } from './tz';
import type { SupabaseServer } from './asignar-obra';

/// Cambiar a alguien de cuadrilla DENTRO de su obra. Espejo de
/// `lib/domain/logic/cambio_cuadrilla_service.dart` del móvil.
///
/// Nunca borra asistencia ni toca la nómina: `asistencias.cuadrilla_id` es solo
/// la etiqueta de con qué cuadrilla trabajó ese día.

export type DiasPrevios = 'se-quedan' | 'pasan';

export interface CuadrillaSinJefe {
  id: string;
  nombre: string;
  /** Quienes quedan, para ofrecer nombrar a otro. */
  miembros: { id: string; nombre: string }[];
}

export interface ParametrosCambio {
  colaboradorId: string;
  obraId: string;
  origenId: string | null;
  destinoId: string;
  /** Medianoche de México del día del pase en pantalla. */
  diaMs: number;
  diasPrevios: DiasPrevios;
}

function lunesDe(diaMs: number): number {
  const p = partesTz(diaMs);
  const l = sumarDiasCalendario(p.year, p.month, p.day, 1 - p.weekday);
  return medianocheMx(l.y, l.m0, l.d);
}

/** Convierte un error de PostgREST en excepción. */
function orLanzar<T>(r: { data: T | null; error: { message: string } | null }): T {
  if (r.error) throw new Error(r.error.message);
  return r.data as T;
}

interface FilaDia {
  id: string;
  fecha: number;
  cuadrilla_id: string | null;
}

/**
 * Los días de la semana hasta el del pase, separados en previos y el del pase.
 *
 * Lo capturado en la web no lleva etiqueta (`cola-asistencia.ts` no la envía),
 * así que un día SIN etiqueta cuenta como de la cuadrilla en la que está hoy.
 */
async function diasDeLaSemana(
  supabase: SupabaseServer,
  p: Pick<ParametrosCambio, 'colaboradorId' | 'obraId' | 'origenId' | 'diaMs'>,
): Promise<{ previos: FilaDia[]; delPase: FilaDia[] }> {
  const filas = orLanzar<FilaDia[]>(
    await supabase
      .from('asistencias')
      .select('id, fecha, cuadrilla_id')
      .eq('colaborador_id', p.colaboradorId)
      .eq('obra_id', p.obraId)
      .is('deleted_at', null)
      .gte('fecha', lunesDe(p.diaMs))
      .lt('fecha', siguienteMedianocheMx(p.diaMs)),
  );
  return {
    previos: filas.filter(
      (f) => f.fecha < p.diaMs && (f.cuadrilla_id === null || f.cuadrilla_id === p.origenId),
    ),
    delPase: filas.filter((f) => f.fecha >= p.diaMs),
  };
}

export async function contarDiasPrevios(
  supabase: SupabaseServer,
  p: Pick<ParametrosCambio, 'colaboradorId' | 'obraId' | 'origenId' | 'diaMs'>,
): Promise<number> {
  return (await diasDeLaSemana(supabase, p)).previos.length;
}

/**
 * Solo cambia la etiqueta y deja `updated_at` como estaba, a propósito: ese sello
 * es el de la CAPTURA de la jornada. Subirlo haría que una marca hecha antes sin
 * señal en otro teléfono llegara «vieja» y se descartara. El móvil se entera
 * igual, porque su pull va por `server_updated_at`.
 */
async function etiquetar(supabase: SupabaseServer, filas: FilaDia[], cuadrillaId: string) {
  const ids = filas.filter((f) => f.cuadrilla_id !== cuadrillaId).map((f) => f.id);
  if (ids.length === 0) return;
  orLanzar(await supabase.from('asistencias').update({ cuadrilla_id: cuadrillaId }).in('id', ids));
}

/**
 * Hace el cambio. Lanza si algo falla.
 *
 * No hay transacción (Supabase-js no la expone), así que el orden está elegido
 * para que un corte a la mitad nunca deje a la persona sin cuadrilla: etiquetas,
 * alta en la nueva, y al final salir de la anterior. Repetir la acción (el modal
 * se queda abierto con el error) termina lo que faltó.
 */
export async function cambiarDeCuadrilla(
  supabase: SupabaseServer,
  empresaId: string,
  p: ParametrosCambio,
): Promise<CuadrillaSinJefe[]> {
  if (p.origenId === p.destinoId) throw new Error('Ya está en esa cuadrilla.');

  // La lista en pantalla pudo quedarse vieja: se revalida que la cuadrilla siga
  // trabajando en esta obra.
  const destino = orLanzar<unknown>(
    await supabase
      .from('asignacion_cuadrilla_obra')
      .select('id, cuadrillas!inner(id)')
      .eq('cuadrilla_id', p.destinoId)
      .eq('obra_id', p.obraId)
      .is('fecha_fin', null)
      .is('deleted_at', null)
      .eq('cuadrillas.activa', true)
      .is('cuadrillas.deleted_at', null)
      .limit(1)
      .maybeSingle(),
  );
  if (!destino) throw new Error('Esa cuadrilla ya no trabaja en esta obra.');

  const { previos, delPase } = await diasDeLaSemana(supabase, p);
  await etiquetar(supabase, delPase, p.destinoId);
  if (p.diasPrevios === 'pasan') {
    await etiquetar(supabase, previos, p.destinoId);
  } else if (p.origenId) {
    // Los que no traían etiqueta se quedan con la anterior de forma explícita.
    await etiquetar(supabase, previos, p.origenId);
  }

  // TODAS las vigentes y no solo la de origen: hay datos viejos con la misma
  // persona en dos cuadrillas, y al cambiar debe quedar en una.
  const vigentes = orLanzar<{ cuadrilla_id: string }[]>(
    await supabase
      .from('cuadrilla_miembro')
      .select('cuadrilla_id')
      .eq('colaborador_id', p.colaboradorId)
      .is('fecha_salida', null)
      .is('deleted_at', null),
  ).map((m) => m.cuadrilla_id);

  const now = Date.now();
  if (!vigentes.includes(p.destinoId)) {
    // La PK es (cuadrilla, colaborador): si ya estuvo ahí, se revive su fila.
    const alta = { fecha_ingreso: now, fecha_salida: null, deleted_at: null, updated_at: now };
    const revividas = orLanzar<unknown[]>(
      await supabase
        .from('cuadrilla_miembro')
        .update(alta)
        .eq('cuadrilla_id', p.destinoId)
        .eq('colaborador_id', p.colaboradorId)
        .select('cuadrilla_id'),
    );
    if (revividas.length === 0) {
      orLanzar(
        await supabase.from('cuadrilla_miembro').insert({
          ...alta,
          empresa_id: empresaId,
          cuadrilla_id: p.destinoId,
          colaborador_id: p.colaboradorId,
          created_at: now,
        }),
      );
    }
  }

  const anteriores = vigentes.filter((id) => id !== p.destinoId);
  if (anteriores.length === 0) return [];

  // El jefe se limpia ANTES de cerrar la membresía: si se cortara al revés, al
  // repetir ya no aparecería como vigente y la cuadrilla se quedaría con un jefe
  // que no es suyo.
  const sinJefe = orLanzar<{ id: string; nombre: string }[]>(
    await supabase
      .from('cuadrillas')
      .update({ jefe_colaborador_id: null, updated_at: now })
      .in('id', anteriores)
      .eq('jefe_colaborador_id', p.colaboradorId)
      .select('id, nombre'),
  );
  orLanzar(
    await supabase
      .from('cuadrilla_miembro')
      .update({ fecha_salida: now, updated_at: now })
      .eq('colaborador_id', p.colaboradorId)
      .in('cuadrilla_id', anteriores)
      .is('fecha_salida', null),
  );
  if (sinJefe.length === 0) return [];

  // El cambio ya quedó: si esta lectura falla se avisa sin candidatos, no se
  // reporta el cambio como fallido.
  const { data } = await supabase
    .from('cuadrilla_miembro')
    .select('cuadrilla_id, colaboradores(id, nombre, activo, deleted_at)')
    .in('cuadrilla_id', sinJefe.map((q) => q.id))
    .is('fecha_salida', null)
    .is('deleted_at', null);
  const miembros = (data ?? []) as unknown as {
    cuadrilla_id: string;
    colaboradores: {
      id: string;
      nombre: string;
      activo: boolean;
      deleted_at: number | null;
    } | null;
  }[];
  return sinJefe.map((q) => ({
    ...q,
    miembros: miembros
      .filter((m) => m.cuadrilla_id === q.id)
      .flatMap(({ colaboradores: c }) =>
        c?.activo && c.deleted_at === null ? [{ id: c.id, nombre: c.nombre }] : [],
      )
      .sort((a, b) => a.nombre.localeCompare(b.nombre, 'es')),
  }));
}
