import { expect, test } from 'vitest';
import { formatoJornadas } from './fracciones';

test('las jornadas pierden los ceros decimales, nunca los de las decenas', () => {
  expect([3, 5.5, 5.75, 10, 120, 0].map(formatoJornadas)).toEqual(['3', '5.5', '5.75', '10', '120', '0']);
});
