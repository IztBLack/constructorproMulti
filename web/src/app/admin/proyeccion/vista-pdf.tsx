'use client';

import { useEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { Button } from '@/components/ui';
import { BotonImprimirVista, VistaConOpciones } from '@/components/pdf/vista-documento';
import { opcionesAParams, type OpcionesVista } from '@/lib/pdf/opciones';

/** Pide al servidor la hoja de la proyección. Se le manda el ESCENARIO, no las
 *  cifras: las vuelve a calcular él. `archivo` = PDF; sin él, el HTML. */
export async function pedirDocumento(
  escenario: string,
  opciones?: OpcionesVista,
): Promise<{ respuesta: Response | null; error: string | null }> {
  const falla = 'No se pudo generar el PDF. Revisa tu conexión e inténtalo de nuevo.';
  try {
    const consulta = opciones ? `?${opcionesAParams(opciones)}` : '?formato=html';
    const respuesta = await fetch(`/admin/proyeccion/pdf${consulta}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: escenario,
    });
    if (respuesta.ok) return { respuesta, error: null };
    const j = await respuesta.json().catch(() => null);
    return { respuesta: null, error: j?.error ?? falla };
  } catch {
    return { respuesta: null, error: falla };
  }
}

/**
 * Vista previa de la proyección, encima de la pantalla.
 *
 * No es una página como las de los demás documentos porque el escenario vive en
 * memoria: navegar lo perdería.
 */
export function VistaPdfProyeccion({
  html,
  escenario,
  onCerrar,
}: {
  html: string;
  escenario: string;
  onCerrar: () => void;
}) {
  const cajaRef = useRef<HTMLDivElement>(null);
  const [bajando, setBajando] = useState(false);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    const antes = document.activeElement as HTMLElement | null;
    const overflow = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
    cajaRef.current?.focus();
    return () => {
      document.body.style.overflow = overflow;
      antes?.focus();
    };
  }, []);

  function alTeclear(e: React.KeyboardEvent) {
    if (e.key === 'Escape') return onCerrar();
    if (e.key !== 'Tab') return;
    const todos = cajaRef.current?.querySelectorAll<HTMLElement>('button:not([disabled]), input, a[href]');
    if (!todos?.length) return;
    const primero = todos[0];
    const ultimo = todos[todos.length - 1];
    const aqui = document.activeElement;
    if (e.shiftKey && (aqui === primero || aqui === cajaRef.current)) {
      e.preventDefault();
      ultimo.focus();
    } else if (!e.shiftKey && aqui === ultimo) {
      e.preventDefault();
      primero.focus();
    }
  }

  async function descargar(o: OpcionesVista) {
    setBajando(true);
    setError(null);
    const r = await pedirDocumento(escenario, o);
    if (r.respuesta) {
      const url = URL.createObjectURL(await r.respuesta.blob());
      const a = document.createElement('a');
      a.href = url;
      a.download = 'proyeccion-nomina.pdf';
      a.click();
      URL.revokeObjectURL(url);
    }
    setError(r.error);
    setBajando(false);
  }

  return createPortal(
    <div
      ref={cajaRef}
      role="dialog"
      aria-modal="true"
      aria-label="Vista previa de la proyección"
      tabIndex={-1}
      onKeyDown={alTeclear}
      className="fixed inset-0 z-50 overflow-y-auto bg-neutral-50 outline-none"
    >
      <VistaConOpciones
        html={html}
        volver={
          <Button variant="secondary" size="sm" onClick={onCerrar}>
            ← Volver
          </Button>
        }
        acciones={(o) => (
          <>
            <BotonImprimirVista />
            <Button size="sm" disabled={bajando} onClick={() => descargar(o)}>
              {bajando ? 'Generando…' : 'Descargar PDF'}
            </Button>
          </>
        )}
        extra={
          error && (
            <p role="alert" className="rounded-lg bg-red-50 px-3 py-2 text-sm text-red-800">
              {error}
            </p>
          )
        }
        nota="La marca «PROYECCIÓN» y el aviso no se pueden quitar: evitan que esta hoja se confunda con la nómina."
      />
    </div>,
    document.body,
  );
}
