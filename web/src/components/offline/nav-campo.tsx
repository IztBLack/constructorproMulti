'use client';

import { useEffect, useState } from 'react';
import { usePathname } from 'next/navigation';
import { iniciarEnvioBitacora, suscribirBitacora } from '@/lib/offline/cola-bitacora';
import { actualizarObrasBitacora } from '@/lib/offline/snapshot-bitacora';
import { usuarioLocal } from '@/lib/offline/usuario-local';

const PESTANAS = [
  { href: '/campo', texto: 'Pase de lista' },
  { href: '/campo/bitacora', texto: 'Bitácora' },
];

/**
 * Pestañas de las pantallas que abren sin señal.
 *
 * También arranca el envío de la bitácora: la app instalada abre en el pase de
 * lista, y lo pendiente tiene que salir sin que nadie entre a la otra pestaña.
 * Por lo mismo deja desde aquí la copia de las obras: si no, la primera vez sin
 * señal la bitácora no tendría ninguna que elegir.
 *
 * Son `<a>` y no `<Link>`: sin red, la navegación de Next falla al pedir sus
 * datos; una navegación normal sí la contesta el service worker.
 */
export function NavCampo() {
  const ruta = usePathname();
  const [pendientes, setPendientes] = useState(0);

  useEffect(() => {
    // En la bitácora ya lo hace la propia pantalla.
    if (ruta !== '/campo' || !navigator.onLine) return;
    void usuarioLocal()
      .then((id) => (id ? actualizarObrasBitacora(id) : null))
      .catch(() => {});
  }, [ruta]);

  useEffect(() => {
    const parar = iniciarEnvioBitacora();
    const desuscribir = suscribirBitacora((e) => setPendientes(e.pendientes));
    return () => {
      parar();
      desuscribir();
    };
  }, []);

  return (
    <nav aria-label="Pantallas de campo" className="flex gap-1">
      {PESTANAS.map((p) => {
        const activa = ruta === p.href;
        return (
          <a
            key={p.href}
            href={p.href}
            aria-current={activa ? 'page' : undefined}
            className={`inline-flex min-h-11 items-center gap-1.5 rounded-lg px-3 text-sm outline-none transition focus-visible:ring-2 focus-visible:ring-neutral-900 ${
              activa ? 'bg-neutral-100 font-semibold text-neutral-900' : 'text-neutral-600 hover:bg-neutral-100'
            }`}
          >
            {p.texto}
            {p.href === '/campo/bitacora' && pendientes > 0 && (
              <span className="rounded-full bg-amber-100 px-1.5 text-xs font-semibold text-amber-900">
                {pendientes}
                <span className="sr-only"> por enviar</span>
              </span>
            )}
          </a>
        );
      })}
    </nav>
  );
}
