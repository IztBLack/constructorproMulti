import { createChunks, stringToBase64URL } from '@supabase/ssr';
import { afterEach, beforeEach, expect, it, vi } from 'vitest';
import { usuarioLocal } from './usuario-local';

const sesion = (relleno = '') =>
  'base64-' + stringToBase64URL(JSON.stringify({ expires_at: 1, relleno, user: { id: 'U1', nombre: 'Ñandú' } }));
const conCookie = (cookie: string) => vi.stubGlobal('document', { cookie });

beforeEach(() => vi.stubEnv('NEXT_PUBLIC_SUPABASE_URL', 'https://abc.supabase.co'));
afterEach(() => {
  vi.unstubAllGlobals();
  vi.unstubAllEnvs();
});

it('reconoce al usuario aunque el token esté vencido', async () => {
  conCookie(`tema=oscuro; sb-abc-auth-token=${sesion()}`);
  expect(await usuarioLocal()).toBe('U1');
});

it('une la sesión partida en varias cookies, como la guarda @supabase/ssr', async () => {
  const partes = createChunks('sb-abc-auth-token', sesion('x'.repeat(6000)));
  expect(partes.length).toBeGreaterThan(1);
  conCookie(partes.map((p) => `${p.name}=${p.value}`).join('; '));
  expect(await usuarioLocal()).toBe('U1');
});

it('sin sesión, o con una ilegible, devuelve null', async () => {
  conCookie('tema=oscuro');
  expect(await usuarioLocal()).toBeNull();
  conCookie('sb-abc-auth-token=base64-%%%');
  expect(await usuarioLocal()).toBeNull();
});
