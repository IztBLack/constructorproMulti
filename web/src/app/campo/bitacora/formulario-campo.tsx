'use client';

import { useEffect, useRef, useState, useSyncExternalStore } from 'react';
import { pesoEnMb } from '@/components/offline/aviso-bitacora';
import { Button, Card, Field, Input, Select, Textarea } from '@/components/ui';
import {
  CLIMAS,
  ETIQUETA_CLIMA,
  ETIQUETA_TIPO,
  MAX_FOTOS,
  MAX_TEXTO,
  TIPOS_ENTRADA,
  type Clima,
  type TipoEntrada,
} from '@/lib/bitacora/bitacora';
import { fechaInputAMs, hoyMxMs, msAFechaInput } from '@/lib/data/tz';
import { comprimirFoto } from '@/lib/imagen/comprimir';
import {
  agregarFoto,
  encolarBorrador,
  guardarBorrador,
  leerFoto,
  quitarFotoDelBorrador,
  validarCaptura,
  type CamposBitacora,
  type CapturaBitacora,
  type FotoPendiente,
} from '@/lib/offline/cola-bitacora';

/** iOS acerca la pantalla al tocar un campo con letra menor a 16 px. */
const SIN_ZOOM = 'min-h-11 text-base!';

function alVolverALaApp(cb: () => void) {
  document.addEventListener('visibilitychange', cb);
  return () => document.removeEventListener('visibilitychange', cb);
}

function mensajeAlGuardar(e: unknown): string {
  if ((e as { name?: string } | null)?.name === 'QuotaExceededError') {
    return 'El teléfono ya no tiene espacio. Libera espacio o busca señal para enviar lo pendiente.';
  }
  return e instanceof Error && e.message ? e.message : 'Este teléfono no dejó guardar.';
}

function camposIniciales(
  borrador: CapturaBitacora | null,
  obras: { id: string; nombre: string }[],
): CamposBitacora {
  if (borrador) {
    const { obraId, obraNombre, fecha, tipo, clima, texto, personalPresente } = borrador;
    return { obraId, obraNombre, fecha, tipo, clima, texto, personalPresente };
  }
  const unica = obras.length === 1 ? obras[0] : null;
  return {
    obraId: unica?.id ?? '',
    obraNombre: unica?.nombre ?? '',
    fecha: hoyMxMs(),
    tipo: 'AVANCE',
    clima: '',
    texto: '',
    personalPresente: null,
  };
}

/** Una entrada nueva, o el borrador que se quedó a medias. */
export function FormularioCampo({
  userId,
  empresaId,
  obras,
  borrador,
  alGuardar,
}: {
  userId: string;
  empresaId: string;
  obras: { id: string; nombre: string }[];
  borrador: CapturaBitacora | null;
  alGuardar: () => void;
}) {
  const [id] = useState(() => borrador?.clave ?? crypto.randomUUID());
  // Se fija al abrir: si cambia la sesión, lo escrito sigue siendo de quien lo escribió.
  const [dueno] = useState({ userId, empresaId });
  // iOS deja la app viva días enteros: el tope del calendario se lee al volver.
  const hoy = useSyncExternalStore(alVolverALaApp, hoyMxMs, () => 0);
  const [campos, setCampos] = useState(() => camposIniciales(borrador, obras));
  const [fotos, setFotos] = useState<FotoPendiente[]>(borrador?.fotos ?? []);
  const [error, setError] = useState<string | null>(null);
  const [ocupado, setOcupado] = useState<string | null>(null);
  const inputFotos = useRef<HTMLInputElement>(null);

  function cambiar(parcial: Partial<CamposBitacora>) {
    const nuevos = { ...campos, ...parcial };
    setCampos(nuevos);
    setError(null);
    // En cada cambio y sin espera: es una escritura chica, y iOS puede cerrar la
    // app en cualquier momento.
    guardarBorrador(id, dueno, nuevos).catch((e) => setError(mensajeAlGuardar(e)));
  }

  async function elegirFotos(e: React.ChangeEvent<HTMLInputElement>) {
    const archivos = Array.from(e.target.files ?? []);
    if (inputFotos.current) inputFotos.current.value = '';
    if (archivos.length === 0) return;
    setError(null);
    const problemas: string[] = [];
    const caben = archivos.slice(0, MAX_FOTOS - fotos.length);
    if (caben.length < archivos.length) {
      problemas.push(`Se tomaron solo ${caben.length}: el máximo es ${MAX_FOTOS} por entrada.`);
    }
    try {
      setOcupado('Guardando fotos…');
      await guardarBorrador(id, dueno, campos);
      // Una por una: abrir varias fotos de 12 MP a la vez agota la memoria de un
      // iPhone y Safari recarga la página.
      for (const [i, archivo] of caben.entries()) {
        setOcupado(`Guardando foto ${i + 1} de ${caben.length}…`);
        const lista = await comprimirFoto(archivo);
        if (!lista) {
          problemas.push(`${archivo.name} no es una foto que se pueda guardar.`);
          continue;
        }
        setFotos(await agregarFoto(id, { datos: await lista.blob.arrayBuffer(), mime: lista.tipo }));
      }
    } catch (err) {
      problemas.push(mensajeAlGuardar(err));
    }
    if (problemas.length > 0) setError(problemas.join(' '));
    setOcupado(null);
  }

  async function guardar(e: React.FormEvent) {
    e.preventDefault();
    const problema = validarCaptura(campos);
    if (problema) return setError(problema);
    setOcupado('Guardando…');
    try {
      await guardarBorrador(id, dueno, campos);
      await encolarBorrador(id);
      alGuardar();
    } catch (err) {
      setError(mensajeAlGuardar(err));
      setOcupado(null);
    }
  }

  return (
    <Card padding="md">
      <form onSubmit={guardar} className="space-y-4" aria-busy={ocupado !== null}>
        <Field label="Obra">
          <Select
            className={SIN_ZOOM}
            value={campos.obraId}
            onChange={(e) =>
              cambiar({
                obraId: e.target.value,
                obraNombre: obras.find((o) => o.id === e.target.value)?.nombre ?? '',
              })
            }
          >
            <option value="">Elige la obra</option>
            {/* La obra del borrador pudo desactivarse: se sigue viendo cuál era. */}
            {campos.obraId && !obras.some((o) => o.id === campos.obraId) && (
              <option value={campos.obraId}>{campos.obraNombre}</option>
            )}
            {obras.map((o) => (
              <option key={o.id} value={o.id}>
                {o.nombre}
              </option>
            ))}
          </Select>
        </Field>

        <div className="grid gap-4 sm:grid-cols-2">
          <Field label="Día">
            <Input
              type="date"
              className={SIN_ZOOM}
              value={msAFechaInput(campos.fecha)}
              max={hoy ? msAFechaInput(hoy) : undefined}
              onChange={(e) => e.target.value && cambiar({ fecha: fechaInputAMs(e.target.value) })}
              required
            />
          </Field>
          <Field label="Tipo">
            <Select
              className={SIN_ZOOM}
              value={campos.tipo}
              onChange={(e) => cambiar({ tipo: e.target.value as TipoEntrada })}
            >
              {TIPOS_ENTRADA.map((t) => (
                <option key={t} value={t}>
                  {ETIQUETA_TIPO[t]}
                </option>
              ))}
            </Select>
          </Field>
          <Field label="Clima">
            <Select
              className={SIN_ZOOM}
              value={campos.clima}
              onChange={(e) => cambiar({ clima: e.target.value as Clima })}
            >
              {CLIMAS.map((c) => (
                <option key={c || 'nada'} value={c}>
                  {ETIQUETA_CLIMA[c]}
                </option>
              ))}
            </Select>
          </Field>
          <Field label="Cuántas personas había">
            <Input
              type="number"
              inputMode="numeric"
              min={0}
              max={10000}
              step={1}
              className={SIN_ZOOM}
              value={campos.personalPresente ?? ''}
              onChange={(e) =>
                cambiar({ personalPresente: e.target.value === '' ? null : Number(e.target.value) })
              }
            />
          </Field>
        </div>

        <Field label="¿Qué pasó?" hint={`${campos.texto.length} de ${MAX_TEXTO} letras`}>
          <Textarea
            className="text-base!"
            rows={5}
            maxLength={MAX_TEXTO}
            value={campos.texto}
            onChange={(e) => cambiar({ texto: e.target.value })}
            placeholder="Ej.: Se coló la losa del eje 3. Llegaron 8 m³ de concreto, faltó 1."
          />
        </Field>

        <div className="space-y-2">
          <div className="flex flex-wrap items-center gap-2">
            <Button
              type="button"
              variant="secondary"
              onClick={() => inputFotos.current?.click()}
              disabled={ocupado !== null || fotos.length >= MAX_FOTOS}
            >
              Agregar fotos
            </Button>
            <span className="text-xs text-neutral-600">
              {fotos.length} de {MAX_FOTOS}
              {fotos.length > 0 && ` · ${pesoEnMb(fotos.reduce((a, f) => a + f.bytes, 0))}`}
            </span>
            <input
              ref={inputFotos}
              type="file"
              accept="image/*"
              multiple
              onChange={elegirFotos}
              className="hidden"
              aria-label="Elegir fotos"
            />
          </div>
          {fotos.length > 0 && (
            <ul className="grid grid-cols-3 gap-2 sm:grid-cols-5">
              {fotos.map((f, i) => (
                <li key={f.id} className="space-y-1">
                  <Miniatura foto={f} texto={`Foto ${i + 1}`} />
                  <Button
                    type="button"
                    variant="ghost"
                    size="sm"
                    className="w-full"
                    disabled={ocupado !== null}
                    aria-label={`Quitar la foto ${i + 1}`}
                    onClick={() =>
                      void quitarFotoDelBorrador(id, f.id).then(setFotos, (err) =>
                        setError(mensajeAlGuardar(err)),
                      )
                    }
                  >
                    Quitar
                  </Button>
                </li>
              ))}
            </ul>
          )}
        </div>

        <div aria-live="polite" className="space-y-1">
          {ocupado && <p className="text-sm text-neutral-700">{ocupado}</p>}
          {error && (
            <p role="alert" className="text-sm text-red-700">
              {error}
            </p>
          )}
        </div>

        <Button type="submit" disabled={ocupado !== null} className="w-full sm:w-auto">
          Guardar entrada
        </Button>
        <p className="text-xs text-neutral-600">
          Ya enviada se puede corregir desde el panel durante 24 horas. Ahí también se decide si el
          cliente la ve.
        </p>
      </form>
    </Card>
  );
}

function Miniatura({ foto, texto }: { foto: FotoPendiente; texto: string }) {
  const [url, setUrl] = useState<string | null>(null);
  useEffect(() => {
    let creada: string | null = null;
    let vivo = true;
    void leerFoto(foto).then(
      (blob) => {
        if (!blob || !vivo) return;
        creada = URL.createObjectURL(blob);
        setUrl(creada);
      },
      () => {},
    );
    return () => {
      vivo = false;
      if (creada) URL.revokeObjectURL(creada);
    };
  }, [foto]);

  if (!url) return <div className="aspect-square rounded-lg bg-neutral-100" />;
  // eslint-disable-next-line @next/next/no-img-element -- es una foto local, no hay nada que optimizar
  return <img src={url} alt={texto} className="aspect-square w-full rounded-lg object-cover" />;
}
