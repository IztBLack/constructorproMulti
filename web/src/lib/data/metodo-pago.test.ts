import { describe, expect, test } from 'vitest';
import { claveMetodo, selectorMetodo } from './metodo-pago';

const BASE = ['EFECTIVO', 'TRANSFERENCIA', 'CHEQUE', 'OTRO'];

describe('selector del método de pago', () => {
  test('lo capturado en el móvil abre en su método, no en EFECTIVO', () => {
    expect(selectorMetodo('Transferencia', BASE)).toEqual({ opciones: BASE, inicial: 'TRANSFERENCIA' });
    expect(selectorMetodo('Cheque', BASE).inicial).toBe('CHEQUE');
  });

  test('un método fuera de la lista se conserva', () => {
    expect(selectorMetodo('Tarjeta', BASE)).toEqual({ opciones: ['Tarjeta', ...BASE], inicial: 'Tarjeta' });
    expect(selectorMetodo('', BASE)).toEqual({ opciones: ['', ...BASE], inicial: '' });
  });

  test('uno nuevo empieza en EFECTIVO', () => {
    expect(selectorMetodo(undefined, BASE).inicial).toBe('EFECTIVO');
  });

  test('el filtro junta los dos modos de escribirlo', () => {
    expect(claveMetodo(' Transferencia ')).toBe(claveMetodo('TRANSFERENCIA'));
  });
});
