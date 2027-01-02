import { readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';

/**
 * Guardia de contraste de la web, gemela de `test/theme/` en el móvil. Lee los
 * tokens de `globals.css` y las clases de los componentes, y revisa los dos
 * temas. Nace de tres fallas reales del modo oscuro: tonos usados sin token (no
 * se invertían: verde oscuro sobre verde oscuro), `dark:bg-neutral-900` sobre
 * una paleta que YA se invierte (campos blancos con letra blanca) y textos
 * atenuados por debajo de WCAG AA en claro.
 */
const SRC = join(__dirname, '..');
const css = readFileSync(join(__dirname, 'globals.css'), 'utf8').replace(/\/\*[\s\S]*?\*\//g, '');

function bloque(selector: string): Record<string, string> {
  const cuerpo = css.split(`\n${selector} {`)[1].split('\n}')[0];
  return Object.fromEntries([...cuerpo.matchAll(/(--[\w-]+):\s*(#[0-9a-f]{6})/gi)].map((m) => [m[1], m[2]]));
}
const claro = bloque(':root');
const temas = { claro, oscuro: { ...claro, ...bloque('.dark') } };
const token = Object.fromEntries(
  [...css.matchAll(/--color-([\w-]+):\s*var\((--[\w-]+)\)/g)].map((m) => [m[1], m[2]]),
);

const archivos = (readdirSync(SRC, { recursive: true }) as string[])
  .filter((f) => f.endsWith('.tsx') && !f.includes('.test.'))
  .map((f) => ({ f: f.replaceAll('\\', '/'), s: readFileSync(join(SRC, f), 'utf8') }));

function luminancia(hex: string): number {
  const [r, g, b] = [1, 3, 5].map((i) => {
    const v = parseInt(hex.slice(i, i + 2), 16) / 255;
    return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4;
  });
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}
function contraste(a: string, b: string): number {
  const [x, y] = [luminancia(a), luminancia(b)].sort((p, q) => q - p);
  return (x + 0.05) / (y + 0.05);
}

const FAMILIAS =
  'neutral|red|green|amber|blue|purple|sky|emerald|orange|indigo|yellow|violet|teal|rose|slate|gray|zinc';

describe('colores de la web', () => {
  it('todo tono usado tiene token (si no, no responde al tema)', () => {
    const rx = new RegExp(`(?:bg|text|border|ring|divide|from|to)-((?:${FAMILIAS})-\\d+)`, 'g');
    const sueltos = archivos.flatMap(({ f, s }) =>
      [...s.matchAll(rx)].filter((m) => !(m[1] in token)).map((m) => `${f}: ${m[0]}`),
    );
    expect(sueltos).toEqual([]);
  });

  it('nadie usa `dark:` con la paleta: ya se invierte sola y se invertiría dos veces', () => {
    const rx = new RegExp(`dark:[\\w-]*-(?:(?:${FAMILIAS})-\\d+|white|black)`, 'g');
    const dobles = archivos.flatMap(({ f, s }) => [...s.matchAll(rx)].map((m) => `${f}: ${m[0]}`));
    expect(dobles).toEqual([]);
  });

  for (const [tema, t] of Object.entries(temas)) {
    it(`fondo y texto en la misma clase pasan AA (${tema})`, () => {
      const clase = /(["'`])((?:(?!\1)[\s\S])*?)\1/g;
      const tono = new RegExp(`(?<![\\w:/-])(bg|text)-((?:${FAMILIAS})-\\d+|white)(?![\\w/-])`, 'g');
      const malos = new Set<string>();
      for (const { f, s } of archivos) {
        for (const [, , c] of s.matchAll(clase)) {
          const usos = [...c.matchAll(tono)];
          const fondos = usos.filter((m) => m[1] === 'bg');
          const textos = usos.filter((m) => m[1] === 'text');
          if (fondos.length !== 1 || textos.length !== 1) continue;
          const r = contraste(t[token[textos[0][2]]], t[token[fondos[0][2]]]);
          if (r < 4.5) malos.add(`${f}: ${textos[0][0]} sobre ${fondos[0][0]} ${r.toFixed(2)}:1`);
        }
      }
      expect([...malos]).toEqual([]);
    });

    it(`los textos atenuados pasan AA sobre página, tarjeta y zona tenue (${tema})`, () => {
      for (const texto of ['--n-400', '--n-500', '--n-600', '--rojo-600', '--verde-600', '--ambar-600']) {
        for (const fondo of ['--n-50', '--blanco']) {
          expect(contraste(t[texto], t[fondo]), `${texto} sobre ${fondo}`).toBeGreaterThanOrEqual(4.5);
        }
      }
      expect(contraste(t['--n-500'], t['--n-100'])).toBeGreaterThanOrEqual(4.5);
      expect(t['--n-100']).not.toBe(t['--blanco']);
    });
  }
});
