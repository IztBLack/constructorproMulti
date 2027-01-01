'use client';

import { Ayuda } from '@/components/guia/ayuda';
import { useSyncExternalStore } from 'react';
import Link from 'next/link';
import { usePathname, useSearchParams } from 'next/navigation';
import { useRol, useRutaVisible } from '@/components/modulos/modulos-context';
import { Menu, type OpcionMenu } from '@/components/ui';
import { puedeVerSueldos } from '@/lib/auth/sueldos';
import { puedeVerUtilidad } from '@/lib/auth/utilidad';

interface ObraTabsProps {
  obraId: string;
}

/**
 * Estado de conexión, leído con `useSyncExternalStore` (es estado externo del
 * navegador; con `useEffect` + `setState` habría un render en cascada).
 * En el servidor se asume "en línea": es lo que será en cuanto hidrate con red.
 */
function suscribirRed(alCambiar: () => void) {
  window.addEventListener('online', alCambiar);
  window.addEventListener('offline', alCambiar);
  return () => {
    window.removeEventListener('online', alCambiar);
    window.removeEventListener('offline', alCambiar);
  };
}

function tabsFor(obraId: string) {
  const base = `/admin/obras/${obraId}`;
  return [
    { href: base, label: 'Detalle', 'data-guia': 'obra-tab-detalle' },
    { href: `${base}/asistencia`, label: 'Asistencia', 'data-guia': 'obra-tab-asistencia' },
    { href: `${base}/nomina`, label: 'Nómina', 'data-guia': 'obra-tab-nomina' },
    { href: `${base}/notas`, label: 'Notas', 'data-guia': 'obra-tab-notas' },
    { href: `${base}/extras`, label: 'Extras', 'data-guia': 'obra-tab-extras' },
    { href: `${base}/avance`, label: 'Avance', 'data-guia': 'obra-tab-avance' },
    { href: `${base}/estimaciones`, label: 'Estimaciones', 'data-guia': 'obra-tab-estimaciones' },
    { href: `${base}/material`, label: 'Material', 'data-guia': 'obra-tab-material' },
    { href: `${base}/listas`, label: 'Listas', 'data-guia': 'obra-tab-listas' },
    { href: `${base}/utilidad`, label: 'Utilidad', 'data-guia': 'obra-tab-utilidad' },
    { href: `${base}/bitacora`, label: 'Bitácora', 'data-guia': 'obra-tab-bitacora' },
    { href: `${base}/programa`, label: 'Programa', 'data-guia': 'obra-tab-programa' },
    { href: `${base}/seguridad`, label: 'Seguridad', 'data-guia': 'obra-tab-seguridad' },
    { href: `${base}/importar`, label: 'Importar', 'data-guia': 'obra-tab-importar' },
  ];
}

function isActive(pathname: string, href: string, base: string): boolean {
  if (href === base) return pathname === base;
  return pathname === href || pathname.startsWith(`${href}/`);
}

/**
 * Navegación entre las subsecciones de una obra (Detalle/Asistencia/Nómina/Importar),
 * con back-link a "Obras" arriba. Reemplaza los links "← nombre" y botones sueltos
 * ad-hoc que existían en cada página. Accesible: <nav> con aria-current="page" en
 * el activo, focus visible y objetivo táctil ≥44px.
 */
export default function ObraTabs({ obraId }: ObraTabsProps) {
  const pathname = usePathname();
  const base = `/admin/obras/${obraId}`;
  // Las pestañas de un módulo apagado no se ofrecen (Asistencia y Nómina son de
  // `equipo`, Notas de `notas`, Bitácora de `bitacora`, Programa de `programa`,
  // Seguridad de `seguridad`, Avance y Estimaciones de `estimaciones`, Importar de
  // `caja`). Detalle es del núcleo.
  const visible = useRutaVisible();
  // "Utilidad" además es solo de admin y contador (D1). La página lo vuelve a
  // comprobar en el servidor; esto solo evita ofrecer una pestaña vacía.
  const rol = useRol();
  const verUtilidad = puedeVerUtilidad(rol);
  const tabs = tabsFor(obraId).filter(
    (t) => visible(t.href) && (verUtilidad || !t.href.endsWith('/utilidad')),
  );

  // Los PDF de la obra, a la mano desde cualquier pestaña: antes cada uno vivía
  // en la suya y había que saber en cuál. La nómina respeta la semana que se
  // está viendo en Asistencia o Nómina.
  const inicio = useSearchParams().get('inicio');
  const pdfs: OpcionMenu[] = [];
  if (puedeVerSueldos(rol) && visible(`${base}/nomina/pdf`)) {
    pdfs.push({
      titulo: 'Nómina de la semana',
      detalle: inicio ? 'La semana que estás viendo' : 'La semana actual',
      href: `${base}/nomina/pdf${inicio ? `?inicio=${encodeURIComponent(inicio)}` : ''}`,
    });
  }
  if (visible(`${base}/pdf`)) {
    pdfs.push(
      { titulo: 'Flujo de caja', detalle: 'Interno: entradas y salidas', href: `${base}/pdf` },
      {
        titulo: 'Estado de cuenta',
        detalle: 'Para el cliente: solo sus pagos',
        href: `${base}/estado-cuenta-cliente`,
      },
    );
  }

  const enLinea = useSyncExternalStore(
    suscribirRed,
    () => navigator.onLine,
    () => true,
  );

  // Sin conexión se desactiva TODA la navegación, no solo las otras pestañas:
  // estas páginas se renderizan en el servidor, así que incluso volver a la
  // pestaña actual sale a la red y termina en /offline, perdiendo la pantalla
  // de captura. Mientras no haya señal, quedarse donde uno está es lo correcto.
  const claseBase =
    'inline-flex min-h-11 items-center rounded-t-lg border-b-2 px-4 text-sm font-medium transition focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-neutral-900 focus-visible:ring-offset-2';

  return (
    <div className="space-y-2">
      <div className="flex items-center justify-between gap-3">
      {enLinea ? (
        <Link
          href="/admin/obras"
          className="inline-flex items-center text-sm text-neutral-500 transition hover:text-neutral-900 hover:underline"
        >
          ← Obras
        </Link>
      ) : (
        <span className="inline-flex items-center text-sm text-neutral-500">← Obras</span>
      )}
        {pdfs.length > 0 && (
          <Menu etiqueta="Crear un PDF" opciones={pdfs} disabled={!enLinea} />
        )}
      </div>

      <nav aria-label="Navegación de obra" data-guia="obra-pestanas" className="flex flex-wrap gap-1 border-b border-neutral-200">
        {tabs.map((tab) => {
          const active = isActive(pathname, tab.href, base);

          if (!enLinea) {
            return (
              <span
                key={tab.href}
                aria-current={active ? 'page' : undefined}
                aria-disabled="true"
                title="Sin conexión: la navegación no está disponible"
                className={`${claseBase} cursor-not-allowed ${
                  active
                    ? 'border-neutral-900 text-neutral-900'
                    : 'border-transparent text-neutral-300'
                }`}
              >
                {tab.label}
              </span>
            );
          }

          return (
            <Link
              key={tab.href}
              href={tab.href}
              data-guia={tab['data-guia']}
              aria-current={active ? 'page' : undefined}
              className={`${claseBase} cursor-pointer ${
                active
                  ? 'border-neutral-900 text-neutral-900'
                  : 'border-transparent text-neutral-500 hover:border-neutral-300 hover:text-neutral-900'
              }`}
            >
              {tab.label}
            </Link>
          );
        })}
        <Ayuda clave="obra.pestanas" className="self-center" />
      </nav>

      {!enLinea && (
        <p className="text-xs text-amber-700">
          Sin conexión · la navegación se reactiva al volver la señal. Puedes seguir
          capturando aquí, o ir al{' '}
          {/* <a> y no <Link>: sin red, la navegación de cliente de Next falla al
              pedir el payload RSC. Una navegación dura sí la puede atender el
              service worker desde el precache. */}
          <a href="/campo" className="font-medium underline">
            pase de lista de campo
          </a>
          , que funciona sin conexión y cubre todas las obras.
        </p>
      )}
    </div>
  );
}
