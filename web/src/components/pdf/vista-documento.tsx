'use client';

import Link from 'next/link';
import { useMemo, useState, type ReactNode } from 'react';
import { Button, buttonClassName } from '@/components/ui';
import {
  LARGO_MARCA,
  MARCAS_SUGERIDAS,
  aplicarOpciones,
  opcionesAParams,
  opcionesDe,
  type OpcionesVista,
} from '@/lib/pdf/opciones';
import { HojaEscalada } from './hoja-escalada';

/**
 * Vista previa de un documento con sus opciones a un lado. Lo primero que se ve
 * es la hoja; cada opción la cambia al momento y el archivo que se descarga sale
 * igual (ver `lib/pdf/opciones.ts`).
 *
 * Es la de OFICINA. El portal del cliente usa `DocumentActions` a secas: ahí el
 * documento no se personaliza.
 */
export function VistaDocumento({
  html,
  volverHref,
  descargarHref,
  extra,
}: {
  html: string;
  volverHref: string;
  descargarHref: string;
  /** Enlaces propios del documento (p. ej. versión para el cliente). */
  extra?: ReactNode;
}) {
  const url = (o: OpcionesVista, mas = '') =>
    `${descargarHref}${descargarHref.includes('?') ? '&' : '?'}${opcionesAParams(o)}${mas}`;
  return (
    <VistaConOpciones
      html={html}
      extra={extra}
      volver={
        <Link href={volverHref} className={buttonClassName('secondary', 'sm')}>
          ← Volver
        </Link>
      }
      acciones={(o) => (
        <>
          {/* Abre el MISMO PDF en otra pestaña, listo para imprimir. */}
          <a
            href={url(o, '&disp=inline')}
            target="_blank"
            rel="noopener noreferrer"
            className={buttonClassName('secondary', 'sm')}
          >
            Imprimir
          </a>
          <a href={url(o)} className={buttonClassName('primary', 'sm')}>
            Descargar PDF
          </a>
        </>
      )}
    />
  );
}

/** El cuerpo de la vista previa, sin decidir de dónde baja el archivo. */
export function VistaConOpciones({
  html,
  volver,
  acciones,
  extra,
  nota,
}: {
  html: string;
  volver: ReactNode;
  acciones: (o: OpcionesVista) => ReactNode;
  extra?: ReactNode;
  nota?: string;
}) {
  const de = useMemo(() => opcionesDe(html), [html]);
  const [o, setO] = useState(de.opciones);
  const [otra, setOtra] = useState(
    () => o.marca !== '' && !(MARCAS_SUGERIDAS as readonly string[]).includes(o.marca),
  );
  const [abiertas, setAbiertas] = useState(false);
  const visto = useMemo(() => aplicarOpciones(html, o), [html, o]);

  const interruptor = (clave: 'compacto' | 'mayusculas' | 'firmas', titulo: string, detalle: string) => (
    <label className="flex min-h-11 cursor-pointer items-center gap-3 py-1.5">
      <span className="min-w-0 flex-1">
        <span className="block text-sm font-medium text-neutral-900">{titulo}</span>
        <span className="block text-xs text-neutral-500">{detalle}</span>
      </span>
      <input
        type="checkbox"
        role="switch"
        checked={o[clave]}
        onChange={(e) => setO({ ...o, [clave]: e.target.checked })}
        className="peer sr-only"
      />
      <span
        aria-hidden="true"
        className="relative h-6 w-10 shrink-0 rounded-full border border-neutral-500 bg-neutral-100 transition after:absolute after:left-1 after:top-1 after:h-3.5 after:w-3.5 after:rounded-full after:bg-neutral-500 after:transition peer-checked:border-neutral-900 peer-checked:bg-neutral-900 peer-checked:after:translate-x-4 peer-checked:after:bg-white peer-focus-visible:ring-2 peer-focus-visible:ring-neutral-900 peer-focus-visible:ring-offset-2 motion-reduce:transition-none"
      />
    </label>
  );

  const marca = (titulo: string, activa: boolean, alElegir: () => void) => (
    <button
      key={titulo}
      type="button"
      aria-pressed={activa}
      onClick={alElegir}
      className={`min-h-11 cursor-pointer rounded-full border px-3.5 text-sm outline-none focus-visible:ring-2 focus-visible:ring-neutral-900 focus-visible:ring-offset-2 ${
        activa
          ? 'border-neutral-900 bg-neutral-900 font-medium text-white'
          : 'border-neutral-300 bg-white text-neutral-700 hover:bg-neutral-100'
      }`}
    >
      {titulo}
    </button>
  );

  return (
    <div className="mx-auto w-full max-w-[1120px] space-y-4 px-4 py-4 sm:py-6">
      <div className="flex flex-wrap items-center gap-2">
        {volver}
        <h1 className="order-first min-w-0 basis-full truncate sm:order-none sm:flex-1 sm:basis-40 text-base font-semibold text-neutral-900">
          {de.titulo}
        </h1>
        {acciones(o)}
      </div>
      {extra}

      <div className="grid items-start gap-4 lg:grid-cols-[minmax(0,1fr)_300px]">
        {/* En pantalla angosta el panel va arriba y plegado: la hoja es lo
            primero que se quiere ver. */}
        <section
          aria-label="Opciones del documento"
          className="rounded-xl border border-neutral-200 bg-white p-4 lg:sticky lg:top-4 lg:order-2"
        >
          <h2 className="hidden text-sm font-semibold text-neutral-900 lg:block">Opciones</h2>
          <button
            type="button"
            aria-expanded={abiertas}
            onClick={() => setAbiertas((v) => !v)}
            className="flex min-h-11 w-full cursor-pointer items-center justify-between rounded-lg text-sm font-semibold text-neutral-900 outline-none focus-visible:ring-2 focus-visible:ring-neutral-900 lg:hidden"
          >
            Opciones
            <span aria-hidden="true">{abiertas ? '−' : '+'}</span>
          </button>

          <div className={`${abiertas ? '' : 'hidden'} space-y-1 pt-2 lg:block`}>
            {interruptor('compacto', 'Compacto', 'Márgenes más chicos: cabe más en cada hoja')}
            {interruptor('mayusculas', 'Todo en mayúsculas', 'También los nombres y los conceptos')}
            {de.tieneFirmas &&
              interruptor('firmas', 'Mostrar firmas', 'Los renglones para firmar, al final')}

            {de.marcaEditable && (
              <fieldset className="pt-2">
                <legend className="text-sm font-medium text-neutral-900">Marca de agua</legend>
                <div className="mt-2 flex flex-wrap gap-2">
                  {marca('Ninguna', !otra && o.marca === '', () => {
                    setOtra(false);
                    setO({ ...o, marca: '' });
                  })}
                  {MARCAS_SUGERIDAS.map((m) =>
                    marca(m, !otra && o.marca === m, () => {
                      setOtra(false);
                      setO({ ...o, marca: m });
                    }),
                  )}
                  {marca('Otra…', otra, () => setOtra(true))}
                </div>
                {otra && (
                  <input
                    autoFocus
                    aria-label="Texto de la marca de agua"
                    placeholder="Escribe el texto"
                    maxLength={LARGO_MARCA}
                    value={o.marca}
                    onChange={(e) => setO({ ...o, marca: e.target.value })}
                    className="mt-3 min-h-11 w-full rounded-lg border border-neutral-300 bg-white px-3 text-sm text-neutral-900 outline-none placeholder:text-neutral-500 focus-visible:ring-2 focus-visible:ring-neutral-900"
                  />
                )}
              </fieldset>
            )}

            <p className="pt-3 text-xs text-neutral-500">
              {nota ?? 'Solo cambian este documento. Lo que sale siempre se elige en Ajustes.'}
            </p>
          </div>
        </section>

        <div className="min-w-0 lg:order-1">
          <HojaEscalada html={visto} />
        </div>
      </div>
    </div>
  );
}

/** Botón que la proyección usa para imprimir la hoja que está a la vista. */
export function BotonImprimirVista() {
  return (
    <Button
      variant="secondary"
      size="sm"
      onClick={() => {
        const hoja = document.querySelector<HTMLIFrameElement>('iframe[data-documento]');
        hoja?.contentWindow?.print();
      }}
    >
      Imprimir
    </Button>
  );
}
