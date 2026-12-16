/**
 * Service worker de ConstructorPro — shell offline mínimo.
 *
 * ============================================================
 * REGLA DE SEGURIDAD (multi-tenant): NUNCA cachear respuestas
 * autenticadas.
 * ============================================================
 * Esta app es multi-tenant: cada usuario pertenece a una empresa distinta y
 * varios usuarios pueden compartir el mismo dispositivo/navegador. Guardar en
 * `Cache Storage` el cuerpo de una respuesta de `/admin`, `/cliente`, `/auth`,
 * un payload RSC, una Server Action o cualquier llamada a Supabase permitiría
 * servirle a un usuario los datos de la empresa de otro. Es una fuga de datos
 * entre empresas.
 *
 * Por eso este SW solo cachea recursos públicos e inmutables:
 *   - `/_next/static/*` (assets con hash en el nombre)
 *   - `/icons/*` y el favicon
 *   - las páginas `/offline` y `/campo` (estáticas, sin datos de nadie)
 *
 * Las demás navegaciones van *siempre* a la red primero y su respuesta NUNCA se
 * guarda; si la red falla se sirve `/offline` desde el precache.
 */

const CACHE = 'constructorpro-v4';
const OFFLINE_URL = '/offline';

/** Pantalla de captura de campo. Se precachea porque es la única que tiene que
 *  poder abrirse **sin señal y con la app cerrada**: su HTML es estático y no
 *  contiene datos de ninguna empresa (ver `src/app/campo/page.tsx`), así que
 *  guardarla no rompe el aislamiento multi-tenant. */
const CAMPO_URL = '/campo';

/** Íconos precacheados en `install`. Si alguno falta no se rompe nada. */
const PRECACHE_URLS = [
  '/icons/icon-192.png',
  '/icons/icon-512.png',
  '/icons/icon-maskable-192.png',
  '/icons/icon-maskable-512.png',
  '/icons/apple-touch-icon.png',
];

/**
 * Prefijos de rutas cuyo cuerpo jamás debe tocar el caché.
 * Es una lista de denegación explícita además de la de permitidos: si alguien
 * agrega una regla nueva más abajo, esta sigue siendo la última barrera.
 */
const RUTAS_PROHIBIDAS = ['/admin', '/cliente', '/auth', '/api', '/login', '/onboarding'];

function esRutaAutenticada(url) {
  return RUTAS_PROHIBIDAS.some(
    (prefijo) => url.pathname === prefijo || url.pathname.startsWith(prefijo + '/'),
  );
}

/** ¿Es un recurso público, inmutable y seguro de cachear? */
function esEstaticoCacheable(url) {
  if (esRutaAutenticada(url)) return false;
  return (
    url.pathname.startsWith('/_next/static/') ||
    url.pathname.startsWith('/icons/') ||
    url.pathname === '/favicon.ico'
  );
}

/**
 * Guarda una página **junto con los archivos que necesita para funcionar**.
 *
 * Guardar solo el HTML deja una pantalla que se ve pero no responde: los chunks
 * de `/_next/static` se quedaban fuera en la primera visita (se piden antes de
 * que el SW controle la página) y tras cada deploy (el HTML nuevo apunta a
 * archivos que nadie ha bajado). Por eso los archivos van primero y el HTML al
 * final: si algo falla a medias, la copia anterior sigue completa y sirviendo.
 */
async function guardarPagina(cache, clave, respuesta) {
  const tipo = respuesta.headers.get('content-type') || '';
  if (respuesta.status !== 200 || respuesta.redirected || !tipo.startsWith('text/html')) {
    throw new Error('Respuesta no guardable para ' + clave);
  }
  const html = await respuesta.clone().text();
  const archivos = new Set(html.match(/\/_next\/static\/[^"'\\\s<>)]+/g) || []);
  await Promise.all(
    [...archivos].map(async (archivo) => {
      const url = archivo.replaceAll('&amp;', '&');
      if (!(await cache.match(url))) await cache.add(url);
    }),
  );
  await cache.put(clave, respuesta);
}

async function precachearPagina(cache, url) {
  await guardarPagina(cache, url, await fetch(new Request(url, { cache: 'reload' })));
}

self.addEventListener('install', (event) => {
  event.waitUntil(
    (async () => {
      const cache = await caches.open(CACHE);
      // `/campo` es obligatoria: si no se pudo guardar completa (señal débil), la
      // instalación falla a propósito. Así sigue activo el SW anterior con SU
      // copia, en vez de borrarla en `activate` y dejar al equipo sin pantalla;
      // el navegador lo reintenta en la siguiente visita.
      await precachearPagina(cache, CAMPO_URL);
      await precachearPagina(cache, OFFLINE_URL).catch(() => undefined);
      await Promise.all(
        PRECACHE_URLS.map((url) =>
          cache.add(new Request(url, { cache: 'reload' })).catch(() => undefined),
        ),
      );
      // Activamos de inmediato: el SW no cachea nada sensible, así que no hay
      // riesgo de que una versión nueva sirva datos viejos de otro usuario.
      await self.skipWaiting();
    })(),
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    (async () => {
      const nombres = await caches.keys();
      await Promise.all(
        nombres
          .filter((nombre) => nombre.startsWith('constructorpro-') && nombre !== CACHE)
          .map((nombre) => caches.delete(nombre)),
      );
      await self.clients.claim();
    })(),
  );
});

/** Cache-first para estáticos con hash: si está en caché no se vuelve a pedir. */
async function cacheFirst(event) {
  const { request } = event;
  const cache = await caches.open(CACHE);
  const enCache = await cache.match(request);
  if (enCache) return enCache;

  const respuesta = await fetch(request);
  // Solo guardamos respuestas completas y correctas (nada de 206 ni opacas).
  if (respuesta && respuesta.status === 200 && respuesta.type === 'basic') {
    // `waitUntil`: sin él, iOS puede dormir el SW antes de terminar de escribir.
    event.waitUntil(cache.put(request, respuesta.clone()).catch(() => undefined));
  }
  return respuesta;
}

/** ¿La petición es de la pantalla de campo (HTML o payload RSC)? */
function esCampo(url) {
  return url.pathname === CAMPO_URL || url.pathname.startsWith(CAMPO_URL + '/');
}

/**
 * `/campo` con "cache-first + actualización en segundo plano".
 *
 * Es la única ruta que recibe este trato, y solo puede recibirlo porque su HTML
 * es estático y **no contiene datos de ninguna empresa**.
 *
 * Por qué cache-first y no network-first como el resto: al abrir la app sin
 * señal, depender de que `fetch` falle "bien" es frágil. Peor aún, el router de
 * Next pide además el payload RSC de la ruta; si ese pedido falla, hace una
 * navegación dura de rescate y la pantalla termina en `/offline` — que es
 * exactamente el síntoma observado ("se actualiza sola y muestra sin conexión").
 * Sirviendo ambos —HTML y RSC— desde el caché, esa cadena no se dispara.
 *
 * `ignoreVary` es imprescindible: Next responde con `Vary: RSC, Next-Router-...`,
 * y sin ignorarlo `cache.match` no acierta aunque el recurso esté guardado.
 *
 * `ignoreSearch` NO se usa, y no hay que volver a ponerlo: `/campo?_rsc=…` (datos
 * internos de Next) también coincidiría con la búsqueda del HTML, y sin señal la
 * pantalla mostraba ese texto crudo en vez del pase de lista. No hace falta: las
 * navegaciones ya se guardan y se buscan bajo la clave fija `/campo`, traigan la
 * query que traigan.
 */
async function campoDesdeCache(event) {
  const { request } = event;
  const cache = await caches.open(CACHE);
  const esNavegacion = request.mode === 'navigate';

  // Las navegaciones se guardan bajo una clave fija: el HTML de /campo es el
  // mismo para cualquier usuario y cualquier query.
  const clave = esNavegacion ? CAMPO_URL : request;
  const enCache = await cache.match(clave, { ignoreVary: true });

  const desdeRed = fetch(request).catch(() => null);
  // Se guarda por detrás, sin hacer esperar a la pantalla: la próxima apertura
  // trae la versión nueva. El clon se saca antes de entregar la respuesta.
  const guardado = desdeRed.then((respuesta) => {
    if (!respuesta || respuesta.status !== 200 || respuesta.type !== 'basic') return undefined;
    const copia = respuesta.clone();
    return esNavegacion ? guardarPagina(cache, clave, copia) : cache.put(clave, copia);
  });
  event.waitUntil(guardado.catch(() => undefined));

  if (enCache) return enCache;

  const respuesta = await desdeRed;
  if (respuesta) return respuesta;

  // A un pedido de datos no se le contesta con la página `/offline`: con el
  // error, Next navega a `/campo`, que sí tiene copia.
  if (!esNavegacion) return Response.error();

  const offline = await cache.match(OFFLINE_URL, { ignoreVary: true });
  return (
    offline ??
    new Response('<!doctype html><meta charset="utf-8"><p>Sin conexión.</p>', {
      status: 503,
      headers: { 'Content-Type': 'text/html; charset=utf-8' },
    })
  );
}

/**
 * Network-first para el resto de navegaciones. La respuesta NO se guarda nunca:
 * puede ser una página de `/admin` con datos de una empresa concreta.
 */
async function navegacionConFallback(request) {
  try {
    return await fetch(request);
  } catch {
    const cache = await caches.open(CACHE);
    const offline = await cache.match(OFFLINE_URL, { ignoreVary: true });
    if (offline) return offline;
    return new Response(
      '<!doctype html><meta charset="utf-8"><title>Sin conexión</title><p>Sin conexión.</p>',
      { status: 503, headers: { 'Content-Type': 'text/html; charset=utf-8' } },
    );
  }
}

self.addEventListener('fetch', (event) => {
  const { request } = event;

  // Solo GET del mismo origen. Todo lo demás (POST de Server Actions, Supabase,
  // terceros) pasa de largo sin que el SW lo toque.
  if (request.method !== 'GET') return;

  let url;
  try {
    url = new URL(request.url);
  } catch {
    return;
  }
  if (url.origin !== self.location.origin) return;

  // `/campo` primero: cubre tanto su HTML como el payload RSC que pide el
  // router de Next, que es el que rompía el arranque sin señal.
  if (esCampo(url)) {
    event.respondWith(campoDesdeCache(event));
    return;
  }

  if (request.mode === 'navigate') {
    event.respondWith(navegacionConFallback(request));
    return;
  }

  if (esEstaticoCacheable(url)) {
    event.respondWith(cacheFirst(event));
    return;
  }

  // Resto (payloads RSC, prefetch, rutas autenticadas, cualquier otra cosa):
  // sin intervención del SW → van directo a la red y no se cachean.
});
