import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import { iniciarAutoEnvio } from './auto-envio';

beforeEach(() => {
  vi.useFakeTimers();
  const oyentes = { addEventListener: () => {}, removeEventListener: () => {} };
  vi.stubGlobal('window', oyentes);
  vi.stubGlobal('document', { ...oyentes, visibilityState: 'visible' });
  vi.stubGlobal('navigator', { onLine: true });
});
afterEach(() => {
  vi.useRealTimers();
  vi.unstubAllGlobals();
});

it('con barras pero sin internet reintenta solo lo recién capturado', async () => {
  let cola = 0;
  let hayInternet = false;
  const enviar = vi.fn(async () => {
    const r = hayInternet ? { enviadas: cola, fallidas: 0 } : { enviadas: 0, fallidas: cola };
    if (hayInternet) cola = 0;
    return r;
  });
  const { ya, parar } = iniciarAutoEnvio(enviar, () => {});
  await vi.advanceTimersByTimeAsync(60_000);
  expect(enviar).toHaveBeenCalledTimes(1); // nada pendiente: no insiste

  cola = 1;
  ya();
  await vi.advanceTimersByTimeAsync(0);
  hayInternet = true; // vuelve sin que el teléfono avise
  await vi.advanceTimersByTimeAsync(5_000);
  expect(cola).toBe(0);

  parar();
  cola = 1;
  ya();
  await vi.advanceTimersByTimeAsync(60_000);
  expect(cola).toBe(1);
});
