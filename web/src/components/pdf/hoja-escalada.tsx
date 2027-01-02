'use client';

import { useCallback, useEffect, useRef, useState } from 'react';

/** Ancho con el que se dibuja la hoja: el `max-width` de `.doc`. */
const ANCHO_HOJA = 780;

/**
 * La hoja tal como sale en papel, encogida para caber en la pantalla.
 *
 * `PreviewFrame` deja que el documento se acomode al ancho disponible; en un
 * teléfono eso partía las tablas y obligaba a recorrerlas de lado. Aquí siempre
 * se dibuja a tamaño de hoja y solo cambia la escala.
 */
export function HojaEscalada({ html }: { html: string }) {
  const cajaRef = useRef<HTMLDivElement>(null);
  const marcoRef = useRef<HTMLIFrameElement>(null);
  const [ancho, setAncho] = useState(ANCHO_HOJA);
  const [alto, setAlto] = useState(1000);

  useEffect(() => {
    const caja = cajaRef.current;
    if (!caja) return;
    const vigia = new ResizeObserver(() => setAncho(caja.clientWidth));
    vigia.observe(caja);
    return () => vigia.disconnect();
  }, []);

  const medir = useCallback(() => {
    const hoja = marcoRef.current?.contentDocument?.querySelector('.doc');
    if (hoja) setAlto(Math.ceil(hoja.getBoundingClientRect().height));
  }, []);

  const escala = Math.min(ancho / ANCHO_HOJA, 1);
  // Nunca más chica que una carta: una hoja corta se ve como hoja, no como tira.
  const altoHoja = Math.max(alto, (ANCHO_HOJA * 11) / 8.5);

  return (
    <div
      ref={cajaRef}
      className="overflow-hidden rounded-xl border border-neutral-200 bg-siempre-claro shadow-sm"
      style={{ height: altoHoja * escala + 2 }}
    >
      <iframe
        ref={marcoRef}
        data-documento
        srcDoc={html}
        title="Vista previa del documento"
        onLoad={medir}
        className="block origin-top-left border-0"
        style={{
          width: Math.max(ancho, ANCHO_HOJA),
          height: altoHoja,
          transform: escala < 1 ? `scale(${escala})` : undefined,
        }}
      />
    </div>
  );
}
