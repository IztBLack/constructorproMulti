'use client';

import { Button } from '@/components/ui';
import type { EstadoBitacora } from '@/lib/offline/cola-bitacora';
import { useInstalada } from './barra-offline';

const n = (cuantas: number, una: string, varias: string) => `${cuantas} ${cuantas === 1 ? una : varias}`;

export function pesoEnMb(bytes: number): string {
  return `${(bytes / 1_048_576).toFixed(1)} MB`;
}

/** Con esto guardado, iOS puede empezar a quedarse sin espacio para la app. */
const MUCHO_BYTES = 40 * 1_048_576;

/**
 * Qué falta por enviar. Quien captura tiene que poder distinguir «ya llegó a la
 * oficina» de «sigue solo en este teléfono».
 */
export default function AvisoBitacora({
  estado,
  onReintentar,
}: {
  estado: EstadoBitacora;
  onReintentar: () => void;
}) {
  const instalada = useInstalada();
  const { pendientes, fotos, bytes, ajenas, enviadas, enviando, enLinea, ultimoError } = estado;

  const detalle =
    n(pendientes, 'entrada', 'entradas') +
    (fotos > 0 ? ` con ${n(fotos, 'foto', 'fotos')} (${pesoEnMb(bytes)})` : '');

  let texto: string | null = null;
  if (pendientes > 0) {
    if (!enLinea) texto = `Sin señal · ${detalle} en este teléfono. Se envía solo al volver la señal.`;
    else if (enviando) texto = `Enviando ${detalle}…`;
    else if (ultimoError) texto = `No se pudo enviar todo: falta ${detalle}`;
    else texto = `Por enviar: ${detalle}`;
  } else if (!enLinea) {
    texto = 'Sin señal · lo que guardes se queda en este teléfono y se envía solo después.';
  } else if (enviadas > 0) {
    texto = `${n(enviadas, 'entrada enviada', 'entradas enviadas')} a la bitácora de la obra.`;
  }

  const tono =
    pendientes > 0 && ultimoError
      ? 'border-red-200 bg-red-50 text-red-800'
      : !enLinea
        ? 'border-amber-200 bg-amber-50 text-amber-900'
        : pendientes === 0
          ? 'border-green-200 bg-green-50 text-green-800'
          : 'border-neutral-200 bg-neutral-50 text-neutral-700';

  return (
    <div className="space-y-2" aria-live="polite">
      {texto && (
        <div className={`rounded-lg border px-3 py-2 text-sm ${tono}`}>
          <div className="flex flex-wrap items-center justify-between gap-2">
            <span className="min-w-0 flex-1">{texto}</span>
            {pendientes > 0 && enLinea && !enviando && (
              <Button variant="secondary" size="sm" onClick={onReintentar}>
                Reintentar
              </Button>
            )}
          </div>
          {pendientes > 0 && ultimoError && (
            <p className="mt-1 text-xs">{ultimoError}. No se borró nada de este teléfono.</p>
          )}
          {pendientes > 0 && !instalada && (
            <p className="mt-1 text-xs">
              Estás en el navegador, no en la app instalada. Esto vive solo en este navegador: no lo
              cierres hasta que se envíe.
            </p>
          )}
          {bytes > MUCHO_BYTES && (
            <p className="mt-1 text-xs">
              Ya es mucho para guardar en el teléfono. Busca señal pronto para enviarlo.
            </p>
          )}
        </div>
      )}
      {ajenas > 0 && (
        <p className="rounded-lg border border-amber-200 bg-amber-50 px-3 py-2 text-sm text-amber-900">
          {n(ajenas, 'entrada capturada', 'entradas capturadas')} con otra cuenta en este teléfono. Se
          envía al entrar con esa cuenta.
        </p>
      )}
    </div>
  );
}
