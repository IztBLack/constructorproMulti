'use client';

import { useState } from 'react';
import { Button, Modal } from '@/components/ui';
import { setJefe } from '@/app/admin/cuadrillas/actions';
import { flush, listarPendientes } from '@/lib/offline/cola-asistencia';
import type { CuadrillaObra } from '@/lib/data/pase-lista-cliente';
import type { CuadrillaSinJefe, DiasPrevios } from '@/lib/data/cambio-cuadrilla';
import { cambiarDeCuadrillaAction, contarDiasPreviosAction } from './cuadrilla-actions';

const OPCION =
  'flex min-h-12 w-full cursor-pointer items-center rounded-lg border border-neutral-200 px-3 py-2 text-left text-sm font-medium text-neutral-900 transition hover:bg-neutral-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-neutral-900 disabled:cursor-default disabled:opacity-60';

export interface PersonaACambiar {
  id: string;
  nombre: string;
  obraId: string;
  origen: { id: string; nombre: string } | null;
}

/** Elegir la cuadrilla y, si ya tiene días esta semana, con cuál se quedan. */
export function CambiarCuadrilla({
  persona,
  cuadrillas,
  diaMs,
  onCerrar,
  onHecho,
  onFallo,
}: {
  persona: PersonaACambiar;
  cuadrillas: CuadrillaObra[];
  diaMs: number;
  onCerrar: () => void;
  onHecho: (destino: string, sinJefe: CuadrillaSinJefe[]) => void;
  /** Pudo quedar a medias: la pantalla vuelve a leer para enseñar lo que hay. */
  onFallo: () => void;
}) {
  const [destino, setDestino] = useState<CuadrillaObra | null>(null);
  const [dias, setDias] = useState(0);
  const [ocupado, setOcupado] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const { id, nombre, obraId, origen } = persona;
  const origenId = origen?.id ?? null;
  const conOrigen = origen?.nombre ?? 'sin cuadrilla';
  const opciones = cuadrillas.filter((q) => q.id !== origenId);

  async function aplicar(q: CuadrillaObra, diasPrevios: DiasPrevios) {
    const r = await cambiarDeCuadrillaAction({
      colaboradorId: id,
      obraId,
      origenId,
      destinoId: q.id,
      diaMs,
      diasPrevios,
    });
    if (r.ok) return onHecho(q.nombre, r.sinJefe);
    setError(`No se pudo cambiar a ${nombre}. ${r.error ?? 'Intenta de nuevo.'}`);
    onFallo();
  }

  async function correr(tarea: () => Promise<void>) {
    setOcupado(true);
    setError(null);
    try {
      await tarea();
    } catch {
      setError(`No se pudo cambiar a ${nombre} (¿sin conexión?). Intenta de nuevo.`);
    } finally {
      setOcupado(false);
    }
  }

  const elegir = (q: CuadrillaObra) =>
    correr(async () => {
      // Lo marcado en este teléfono tiene que estar arriba para contarlo.
      await flush();
      if ((await listarPendientes()).some((m) => m.colaboradorId === id && m.obraId === obraId)) {
        return setError(
          `${nombre} tiene marcas que aún no se envían. Espera a que suban y vuelve a intentarlo.`,
        );
      }
      const r = await contarDiasPreviosAction({ colaboradorId: id, obraId, origenId, diaMs });
      if (r.error) return setError(r.error);
      if (r.dias === 0) return aplicar(q, 'se-quedan');
      setDias(r.dias);
      setDestino(q);
    });

  return (
    <Modal
      open
      size="sm"
      // A media escritura no se cierra: no se sabría si el cambio quedó.
      onClose={() => !ocupado && onCerrar()}
      title={destino ? 'Días de esta semana' : `Cambiar a ${nombre} a:`}
    >
      <div className="space-y-2" aria-busy={ocupado}>
        {destino ? (
          <>
            <p className="text-sm text-neutral-900">
              {nombre} ya tiene {dias === 1 ? '1 día' : `${dias} días`} de esta semana con{' '}
              {conOrigen}. ¿Con qué cuadrilla se quedan?
            </p>
            <p className="pb-2 text-sm text-neutral-500">
              La jornada y el pago no cambian, solo la cuadrilla en la que aparecen.
            </p>
            <button type="button" autoFocus className={OPCION} disabled={ocupado}
              onClick={() => void correr(() => aplicar(destino, 'se-quedan'))}>
              Se quedan con {conOrigen}
            </button>
            <button type="button" className={OPCION} disabled={ocupado}
              onClick={() => void correr(() => aplicar(destino, 'pasan'))}>
              Pasan a {destino.nombre}
            </button>
            <button type="button" className={OPCION} disabled={ocupado} onClick={onCerrar}>
              Cancelar, no cambiar nada
            </button>
          </>
        ) : opciones.length === 0 ? (
          <p className="text-sm text-neutral-500">No hay otra cuadrilla en esta obra.</p>
        ) : (
          opciones.map((q) => (
            <button key={q.id} type="button" className={OPCION} disabled={ocupado}
              onClick={() => void elegir(q)}>
              {q.nombre}
            </button>
          ))
        )}
        {ocupado && <p role="status" className="text-sm text-neutral-500">Un momento…</p>}
        {error && <p role="alert" className="text-sm text-red-700">{error}</p>}
      </div>
    </Modal>
  );
}

/** Aviso de que una cuadrilla se quedó sin jefe, con la opción de nombrar a otro. */
export function AvisoSinJefe({
  cuadrilla,
  onCerrar,
  onNombrado,
}: {
  cuadrilla: CuadrillaSinJefe;
  onCerrar: () => void;
  onNombrado: (nombre: string) => void;
}) {
  const [eligiendo, setEligiendo] = useState(false);
  const [ocupado, setOcupado] = useState(false);
  const [error, setError] = useState(false);
  const hayGente = cuadrilla.miembros.length > 0;

  async function nombrar(m: { id: string; nombre: string }) {
    setOcupado(true);
    setError(false);
    try {
      const r = await setJefe(cuadrilla.id, m.id);
      if (r.ok) return onNombrado(m.nombre);
      setError(true);
    } catch {
      setError(true);
    } finally {
      setOcupado(false);
    }
  }

  return (
    <Modal
      open
      size="sm"
      onClose={() => !ocupado && onCerrar()}
      title={
        eligiendo
          ? `Jefe de ${cuadrilla.nombre}`
          : `${cuadrilla.nombre} se quedó sin jefe de cuadrilla`
      }
      footer={
        eligiendo ? undefined : (
          <div className="flex justify-end gap-2">
            <Button variant="secondary" onClick={onCerrar}>
              {hayGente ? 'Más tarde' : 'Cerrar'}
            </Button>
            {hayGente && <Button onClick={() => setEligiendo(true)}>Nombrar ahora</Button>}
          </div>
        )
      }
    >
      {eligiendo ? (
        <div className="space-y-2">
          {cuadrilla.miembros.map((m, i) => (
            <button key={m.id} type="button" autoFocus={i === 0} className={OPCION} disabled={ocupado}
              onClick={() => void nombrar(m)}>
              {m.nombre}
            </button>
          ))}
          {error && (
            <p role="alert" className="text-sm text-red-700">
              No se pudo nombrar al jefe. Intenta de nuevo.
            </p>
          )}
        </div>
      ) : (
        <p className="text-sm text-neutral-700">
          {hayGente
            ? '¿Quieres nombrar a otro de sus integrantes ahora?'
            : 'Ya no tiene integrantes. Cuando agregues a alguien podrás nombrar al jefe desde Cuadrillas.'}
        </p>
      )}
    </Modal>
  );
}
