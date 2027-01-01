import { describe, expect, test } from 'vitest';
import { aCentavos, desglosar, importePartida, preciosParaObjetivo, sumaPartidas } from './dinero';

const p = (cantidad: number, precio_unitario: number) => ({ cantidad, precio_unitario });

describe('importes de partida', () => {
  test('cada partida se redondea y el subtotal suma lo que se ve', () => {
    expect(importePartida(p(12.5, 18.75))).toBe(234.38);
    // 234.375 + 234.375 = 468.75, pero en pantalla se lee 234.38 + 234.38.
    expect(sumaPartidas([p(12.5, 18.75), p(12.5, 18.75)])).toBe(468.76);
  });

  test('medio centavo se aleja del cero también en negativos', () => {
    expect(aCentavos(-234.375)).toBe(-234.38);
  });
});

test('descuento, IVA y total cuadran entre sí al centavo', () => {
  const d = desglosar(46421.26, 7.5, 16);
  expect(d.base).toBe(aCentavos(46421.26 - d.descuentoMonto));
  expect(d.total).toBe(aCentavos(d.base + d.ivaMonto));
});

describe('precios para un total final', () => {
  const partidas = [p(12.5, 18.75), p(37, 412.33), p(3, 1999.99), p(180, 28.5)];
  const total = (precios: number[], desc: number, iva: number) =>
    desglosar(
      sumaPartidas(partidas.map((x, i) => p(x.cantidad, precios[i]))),
      desc,
      iva,
    ).total;

  test('sin IVA ni descuento llega exacto', () => {
    for (let objetivo = 20000; objetivo < 20400; objetivo += 1.37) {
      const meta = aCentavos(objetivo);
      expect(total(preciosParaObjetivo(partidas, meta, 0, 0), 0, 0)).toBe(meta);
    }
  });

  test('con IVA queda a lo mucho a un centavo', () => {
    for (let objetivo = 20000; objetivo < 20400; objetivo += 1.37) {
      const meta = aCentavos(objetivo);
      const t = total(preciosParaObjetivo(partidas, meta, 5, 16), 5, 16);
      expect(Math.abs(aCentavos(t - meta))).toBeLessThanOrEqual(0.01);
    }
  });

  test('las partidas sin precio se quedan sin precio', () => {
    expect(preciosParaObjetivo([p(4, 0), p(1, 100)], 250, 0, 0)).toEqual([0, 250]);
  });
});
