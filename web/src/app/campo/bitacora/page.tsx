import type { Metadata } from 'next';
import CapturaBitacoraCampo from './captura-bitacora';

export const metadata: Metadata = { title: 'Bitácora de campo' };

/**
 * Bitácora de obra para capturar sin señal.
 *
 * **Estática a propósito**, igual que `/campo`: el service worker guarda este
 * HTML, así que no puede llevar datos de ninguna empresa. Todo lo pinta el
 * cliente. Una consulta de servidor aquí rompería las dos cosas.
 */
export default function BitacoraCampoPage() {
  return <CapturaBitacoraCampo />;
}
