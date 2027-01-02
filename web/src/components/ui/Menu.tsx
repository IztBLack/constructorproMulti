'use client';

import Link from 'next/link';
import { useEffect, useId, useLayoutEffect, useRef, useState, type ReactNode } from 'react';
import { buttonClassName, type ButtonVariant } from './Button';

export interface OpcionMenu {
  titulo: string;
  detalle?: string;
  onSelect?: () => void;
  href?: string;
  disabled?: boolean;
  /** Marca la opción elegida de un grupo. */
  activa?: boolean;
  /** Rótulo del grupo que empieza en esta opción. */
  grupo?: string;
}

interface MenuProps {
  etiqueta: ReactNode;
  opciones: OpcionMenu[];
  /** Nombre para el lector de pantalla cuando la etiqueta es un ícono. */
  ariaLabel?: string;
  variant?: ButtonVariant;
  disabled?: boolean;
}

/**
 * Botón que despliega una lista de acciones, cada una con su explicación.
 *
 * Teclado: flechas, Inicio y Fin recorren; Esc cierra y regresa el foco al
 * botón. Si no cabe a la derecha se recorre para no salirse de la pantalla.
 */
export function Menu({ etiqueta, opciones, ariaLabel, variant = 'secondary', disabled }: MenuProps) {
  const [abierto, setAbierto] = useState(false);
  const id = useId();
  const cajaRef = useRef<HTMLDivElement>(null);
  const botonRef = useRef<HTMLButtonElement>(null);
  const listaRef = useRef<HTMLDivElement>(null);

  const elementos = () =>
    Array.from(
      listaRef.current?.querySelectorAll<HTMLElement>('[role^="menuitem"]:not([aria-disabled="true"])') ?? [],
    );

  useLayoutEffect(() => {
    const lista = listaRef.current;
    if (!abierto || !lista) return;
    const r = lista.getBoundingClientRect();
    const sobra = r.right - (document.documentElement.clientWidth - 12);
    if (sobra > 0) lista.style.transform = `translateX(${-Math.min(sobra, r.left - 12)}px)`;
    elementos()[0]?.focus({ preventScroll: true });
  }, [abierto]);

  useEffect(() => {
    if (!abierto) return;
    const alTocar = (e: PointerEvent) => {
      if (!cajaRef.current?.contains(e.target as Node)) setAbierto(false);
    };
    document.addEventListener('pointerdown', alTocar);
    return () => document.removeEventListener('pointerdown', alTocar);
  }, [abierto]);

  function alTeclear(e: React.KeyboardEvent) {
    if (!abierto) return;
    if (e.key === 'Escape') {
      e.stopPropagation();
      setAbierto(false);
      botonRef.current?.focus();
      return;
    }
    if (e.key === 'Tab') {
      setAbierto(false);
      return;
    }
    const todos = elementos();
    const i = todos.indexOf(document.activeElement as HTMLElement);
    const destino = { ArrowDown: i + 1, ArrowUp: i - 1, Home: 0, End: -1 }[e.key];
    if (destino === undefined) return;
    e.preventDefault();
    todos.at(destino % todos.length)?.focus();
  }

  const claseItem =
    'flex min-h-11 w-full items-center gap-3 rounded-lg px-3 py-2 text-left outline-none hover:bg-neutral-100 focus-visible:bg-neutral-100 focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-neutral-900';

  return (
    <div ref={cajaRef} className="relative" onKeyDown={alTeclear}>
      <button
        ref={botonRef}
        type="button"
        disabled={disabled}
        aria-haspopup="menu"
        aria-expanded={abierto}
        aria-controls={abierto ? id : undefined}
        aria-label={ariaLabel}
        onClick={() => setAbierto((v) => !v)}
        className={buttonClassName(variant, 'sm')}
      >
        {etiqueta}
      </button>
      {abierto && (
        <div
          ref={listaRef}
          id={id}
          role="menu"
          aria-label={ariaLabel ?? (typeof etiqueta === 'string' ? etiqueta : undefined)}
          className="absolute left-0 top-full z-30 mt-1 max-h-[70vh] w-72 max-w-[calc(100vw-1.5rem)] overflow-y-auto rounded-xl border border-neutral-200 bg-white p-1.5 shadow-lg"
        >
          {opciones.map((o) => {
            const contenido = (
              <>
                <span className="min-w-0 flex-1">
                  <span className={`block text-sm font-medium ${o.disabled ? 'text-neutral-500' : 'text-neutral-900'}`}>
                    {o.titulo}
                  </span>
                  {o.detalle && <span className="block text-xs text-neutral-500">{o.detalle}</span>}
                </span>
                {o.activa && (
                  <span aria-hidden="true" className="text-neutral-900">
                    ✓
                  </span>
                )}
              </>
            );
            return (
              <div key={o.titulo} role="none">
                {o.grupo && (
                  <p role="presentation" className="px-3 pb-1 pt-2 text-xs font-semibold text-neutral-500">
                    {o.grupo}
                  </p>
                )}
                {o.href && !o.disabled ? (
                  <Link role="menuitem" tabIndex={-1} href={o.href} className={claseItem} onClick={() => setAbierto(false)}>
                    {contenido}
                  </Link>
                ) : (
                  <button
                    type="button"
                    role={o.activa === undefined ? 'menuitem' : 'menuitemradio'}
                    aria-checked={o.activa}
                    aria-disabled={o.disabled || undefined}
                    tabIndex={-1}
                    className={`${claseItem} ${o.disabled ? 'cursor-not-allowed' : 'cursor-pointer'}`}
                    onClick={() => {
                      if (o.disabled) return;
                      setAbierto(false);
                      // El foco vuelve al botón ANTES de actuar: si la acción
                      // abre una ventana, al cerrarla el foco regresa aquí.
                      botonRef.current?.focus();
                      o.onSelect?.();
                    }}
                  >
                    {contenido}
                  </button>
                )}
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}
