'use client';

import { useEffect, useState } from 'react';
import AvisoBitacora from '@/components/offline/aviso-bitacora';
import { Button, Card } from '@/components/ui';
import { ETIQUETA_TIPO } from '@/lib/bitacora/bitacora';
import { escribeBitacora, type DatosBitacoraCampo } from '@/lib/data/bitacora-cliente';
import {
  leerBorrador,
  listarBitacoraPendiente,
  mandarEnEntradaNueva,
  pedirEnvio,
  reintentarBitacora,
  suscribirBitacora,
  type CapturaBitacora,
  type EstadoBitacora,
} from '@/lib/offline/cola-bitacora';
import { actualizarObrasBitacora, leerObrasBitacora } from '@/lib/offline/snapshot-bitacora';
import { usuarioLocal } from '@/lib/offline/usuario-local';
import { FormularioCampo } from './formulario-campo';

const FMT_DIA = new Intl.DateTimeFormat('es-MX', {
  timeZone: 'America/Mexico_City',
  day: 'numeric',
  month: 'long',
});

type Carga =
  | { fase: 'cargando' }
  | { fase: 'sin-sesion' }
  | { fase: 'sin-copia' }
  | { fase: 'lista'; userId: string; datos: DatosBitacoraCampo; borrador: CapturaBitacora | null };

export default function CapturaBitacoraCampo() {
  const [carga, setCarga] = useState<Carga>({ fase: 'cargando' });
  const [estado, setEstado] = useState<EstadoBitacora | null>(null);
  const [lista, setLista] = useState<CapturaBitacora[]>([]);
  // Cambia al guardar: monta un formulario limpio, con id nuevo.
  const [vez, setVez] = useState(0);

  useEffect(() => {
    let vivo = true;
    const cargar = async () => {
      const userId = await usuarioLocal();
      if (!vivo) return;
      if (!userId) return setCarga({ fase: 'sin-sesion' });
      const borrador = await leerBorrador(userId).catch(() => null);
      // Primero la copia: abre al instante y sin señal. Lo del servidor llega
      // después y no vuelve a montar el formulario que ya se esté llenando.
      const copia = await leerObrasBitacora(userId).catch(() => null);
      if (!vivo) return;
      if (copia) setCarga({ fase: 'lista', userId, datos: copia, borrador });
      try {
        if (!navigator.onLine) throw new Error('Sin señal.');
        const datos = await actualizarObrasBitacora(userId);
        if (vivo) setCarga({ fase: 'lista', userId, datos, borrador });
      } catch {
        if (vivo && !copia) setCarga((c) => (c.fase === 'lista' ? c : { fase: 'sin-copia' }));
      }
    };
    void cargar();
    window.addEventListener('online', cargar);
    return () => {
      vivo = false;
      window.removeEventListener('online', cargar);
    };
  }, []);

  useEffect(
    () =>
      suscribirBitacora((e) => {
        setEstado(e);
        void listarBitacoraPendiente().then(setLista, () => {});
      }),
    [],
  );

  return (
    <div className="space-y-4">
      {estado && <AvisoBitacora estado={estado} onReintentar={() => void reintentarBitacora().finally(pedirEnvio)} />}

      {carga.fase === 'cargando' && <p className="text-sm text-neutral-600">Cargando…</p>}

      {carga.fase === 'sin-sesion' && (
        <Card padding="md">
          <p className="font-medium text-neutral-900">Necesitas iniciar sesión</p>
          <p className="mt-1 text-sm text-neutral-600">
            La bitácora queda firmada con tu nombre. Lo que ya guardaste en este teléfono sigue aquí.
          </p>
          <a href="/login" className="mt-2 inline-flex min-h-11 items-center text-sm font-medium underline">
            Iniciar sesión
          </a>
        </Card>
      )}

      {carga.fase === 'sin-copia' && (
        <Card padding="md">
          <p className="font-medium text-neutral-900">Falta abrir esta pantalla una vez con señal</p>
          <p className="mt-1 text-sm text-neutral-600">
            Así se guardan tus obras en el teléfono y después puedes capturar sin conexión.
          </p>
        </Card>
      )}

      {carga.fase === 'lista' &&
        (!escribeBitacora(carga.datos) ? (
          <Card padding="md">
            <p className="text-sm text-neutral-700">
              {carga.datos.activo
                ? 'Tu rol no escribe en la bitácora.'
                : 'Tu empresa no tiene prendida la bitácora. La prende el administrador en Ajustes → Módulos.'}
            </p>
          </Card>
        ) : carga.datos.obras.length === 0 ? (
          <Card padding="md">
            <p className="text-sm text-neutral-700">No tienes obras activas para escribir en su bitácora.</p>
          </Card>
        ) : (
          <FormularioCampo
            key={vez}
            userId={carga.userId}
            empresaId={carga.datos.empresaId}
            obras={carga.datos.obras}
            borrador={vez === 0 ? carga.borrador : null}
            alGuardar={() => {
              setVez((v) => v + 1);
              window.scrollTo({ top: 0 });
              pedirEnvio();
            }}
          />
        ))}

      {lista.length > 0 && <Pendientes lista={lista} />}
    </div>
  );
}

function Pendientes({ lista }: { lista: CapturaBitacora[] }) {
  return (
    <section aria-labelledby="por-enviar" className="space-y-2">
      <h2 id="por-enviar" className="text-sm font-semibold text-neutral-900">
        Por enviar
      </h2>
      <ul className="space-y-2">
        {lista.map((c) => {
          const fotos = c.fotos.length === 1 ? '1 foto' : `${c.fotos.length} fotos`;
          const dia = FMT_DIA.format(new Date(c.fecha));
          return (
            <li key={c.clave} className="rounded-xl border border-neutral-200 bg-white p-3 text-sm">
              <p className="font-medium text-neutral-900">
                {c.obraNombre} · {dia}
              </p>
              <p className="mt-0.5 line-clamp-2 text-neutral-700">{c.texto}</p>
              <p className="mt-1 text-xs text-neutral-600">
                {ETIQUETA_TIPO[c.tipo]}
                {c.entradaEnviada
                  ? ` · el texto ya se envió; por subir: ${fotos}`
                  : c.fotos.length > 0 && ` · ${fotos}`}
              </p>
              {c.bloqueada && c.ultimoError && (
                <p className="mt-1 text-xs text-red-700">{c.ultimoError}.</p>
              )}
              {c.bloqueada && c.cerrada && (
                <Button
                  variant="secondary"
                  size="sm"
                  className="mt-2"
                  onClick={() => void mandarEnEntradaNueva(c.clave, dia).finally(pedirEnvio)}
                >
                  Mandar las fotos en una entrada nueva
                </Button>
              )}
            </li>
          );
        })}
      </ul>
    </section>
  );
}
