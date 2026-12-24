import { readFileSync } from 'node:fs';
import { createContext, runInContext } from 'node:vm';
import { beforeEach, describe, expect, it } from 'vitest';

/// Corre el `public/sw.js` REAL con un `caches` y una red de mentira.

const ORIGEN = 'https://app.test';
type Opciones = { ignoreSearch?: boolean };

class CacheFalsa {
  entradas = new Map<string, Response>();
  constructor(private red: (url: string) => Promise<Response>) {}
  private url(r: string | { url: string }) {
    return new URL(typeof r === 'string' ? r : r.url, ORIGEN).href;
  }
  async match(r: string | { url: string }, o: Opciones = {}) {
    const limpia = (u: string) => (o.ignoreSearch ? u.split('?')[0] : u);
    // Como el navegador: gana la primera en orden de inserción.
    for (const [u, resp] of this.entradas) if (limpia(u) === limpia(this.url(r))) return resp.clone();
    return undefined;
  }
  async put(r: string | { url: string }, resp: Response) {
    this.entradas.delete(this.url(r));
    this.entradas.set(this.url(r), resp);
  }
  async add(r: string | { url: string }) {
    const resp = await this.red(this.url(r));
    if (!resp.ok) throw new TypeError('add');
    await this.put(r, resp);
  }
}

let servidor: Record<string, () => Response>;
let enLinea: boolean;
let almacenes: Map<string, CacheFalsa>;
let oyentes: Record<string, (e: unknown) => void>;

const html = (cuerpo: string) => () =>
  new Response(cuerpo, { headers: { 'content-type': 'text/html; charset=utf-8' } });
const js = () => new Response('js', { headers: { 'content-type': 'text/javascript' } });

async function red(entrada: string | { url: string }) {
  const u = new URL(typeof entrada === 'string' ? entrada : entrada.url, ORIGEN);
  if (!enLinea) throw new TypeError('Load failed');
  const r = (servidor[u.pathname + u.search] ?? (() => new Response('', { status: 404 })))();
  Object.defineProperty(r, 'type', { value: 'basic' });
  return r;
}

async function disparar(tipo: string, extra: object = {}) {
  const esperas: Promise<unknown>[] = [];
  let respuesta: Promise<Response> | undefined;
  oyentes[tipo]({
    ...extra,
    waitUntil: (p: Promise<unknown>) => esperas.push(p),
    respondWith: (p: Promise<Response>) => (respuesta = p),
  });
  const r = await respuesta;
  await Promise.all(esperas);
  return r;
}
const pedir = (ruta: string, mode = 'cors') =>
  disparar('fetch', { request: { url: ORIGEN + ruta, method: 'GET', mode } });
const navegar = (ruta: string) => pedir(ruta, 'navigate');

beforeEach(() => {
  enLinea = true;
  almacenes = new Map();
  oyentes = {};
  servidor = {
    '/campo': html('<p>v1</p><script src="/_next/static/a.js"></script>'),
    '/campo/bitacora': html('<p>bitacora</p><script src="/_next/static/c.js"></script>'),
    '/offline': html('sin conexion'),
    '/campo?_rsc=x': () => new Response('1:"$Sreact"', { headers: { 'content-type': 'text/x-component' } }),
    '/_next/static/a.js': js,
    '/_next/static/b.js': js,
    '/_next/static/c.js': js,
  };
  const caches = {
    open: async (n: string) => {
      if (!almacenes.has(n)) almacenes.set(n, new CacheFalsa(red));
      return almacenes.get(n)!;
    },
    keys: async () => [...almacenes.keys()],
    delete: async (n: string) => almacenes.delete(n),
  };
  class Peticion {
    url: string;
    constructor(u: string) {
      this.url = new URL(u, ORIGEN).href;
    }
  }
  runInContext(
    readFileSync('public/sw.js', 'utf8'),
    createContext({
      self: {
        addEventListener: (t: string, f: (e: unknown) => void) => (oyentes[t] = f),
        skipWaiting: async () => {},
        clients: { claim: async () => {} },
        location: { origin: ORIGEN },
      },
      caches, fetch: red, Request: Peticion, Response, URL, Set, Promise, Error,
    }),
  );
});

describe('service worker: /campo sin señal', () => {
  it('abre el HTML aunque haya datos RSC guardados de la misma ruta', async () => {
    await disparar('install');
    await pedir('/campo?_rsc=x');
    await navegar('/campo'); // refresca el HTML y lo deja DESPUÉS del RSC
    enLinea = false;
    expect(await (await navegar('/campo'))!.text()).toContain('v1');
    expect(await (await navegar('/campo?origen=pwa'))!.text()).toContain('v1');
    expect(await (await pedir('/campo?_rsc=x'))!.text()).toContain('$Sreact');
  });

  it('desde la primera visita deja guardados los archivos que el HTML necesita', async () => {
    await disparar('install');
    enLinea = false;
    expect((await pedir('/_next/static/a.js'))!.status).toBe(200);
  });

  it('tras un deploy no cambia el HTML si no pudo bajar sus archivos', async () => {
    await disparar('install');
    servidor['/campo'] = html('<p>v2</p><script src="/_next/static/falta.js"></script>');
    await navegar('/campo');
    enLinea = false;
    expect(await (await navegar('/campo'))!.text()).toContain('v1');

    enLinea = true;
    servidor['/campo'] = html('<p>v3</p><script src="/_next/static/b.js"></script>');
    await navegar('/campo');
    enLinea = false;
    expect(await (await navegar('/campo'))!.text()).toContain('v3');
    expect((await pedir('/_next/static/b.js'))!.status).toBe(200);
  });

  it('si no logra guardar /campo, la instalación falla y conserva la copia anterior', async () => {
    servidor['/campo'] = () => new Response('', { status: 503 });
    await expect(disparar('install')).rejects.toThrow();
  });

  it('la bitácora abre sin señal con su propio HTML, sin mezclarse con el pase de lista', async () => {
    await disparar('install');
    enLinea = false;
    expect(await (await navegar('/campo/bitacora'))!.text()).toContain('bitacora');
    expect(await (await navegar('/campo'))!.text()).toContain('v1');
    expect((await pedir('/_next/static/c.js'))!.status).toBe(200);

    enLinea = true; // abrir una no reemplaza la copia de la otra
    await navegar('/campo/bitacora');
    enLinea = false;
    expect(await (await navegar('/campo'))!.text()).toContain('v1');
  });

  it('nunca guarda páginas con datos de una empresa', async () => {
    await disparar('install');
    servidor['/admin'] = html('datos de la empresa');
    await navegar('/admin');
    enLinea = false;
    expect(await (await navegar('/admin'))!.text()).toContain('sin conexion');
  });
});
