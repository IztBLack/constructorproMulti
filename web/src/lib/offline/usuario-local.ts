import { combineChunks, stringFromBase64URL } from '@supabase/ssr';

const PREFIJO_BASE64 = 'base64-';

function leerCookie(nombre: string): string | null {
  const par = document.cookie.split('; ').find((c) => c.startsWith(`${nombre}=`));
  return par ? decodeURIComponent(par.slice(nombre.length + 1)) : null;
}

/**
 * Id del usuario con sesión guardada en este navegador, **aunque el token esté
 * vencido**. `null` si no hay sesión guardada. No sale a la red.
 *
 * Existe porque `getSession()` no sirve sin señal: el token dura una hora y, si
 * ya venció, intenta refrescarlo, falla y devuelve `null` (tras reintentar hasta
 * 30 s). Es el caso normal en obra —abrir la app en la mañana, sin señal, horas
 * después del último uso— y dejaba la pantalla vacía con la copia guardada ahí.
 *
 * SOLO sirve para decidir qué copia LOCAL enseñar. No prueba identidad: para
 * leer o escribir en el servidor manda el token y la RLS. Al cerrar sesión, o
 * cuando el servidor rechaza el refresco, la cookie se borra y esto da `null`.
 */
export async function usuarioLocal(): Promise<string | null> {
  if (typeof document === 'undefined') return null;
  try {
    // Misma clave que arma supabase-js por defecto: `sb-<ref>-auth-token`.
    const ref = new URL(process.env.NEXT_PUBLIC_SUPABASE_URL!).hostname.split('.')[0];
    const crudo = await combineChunks(`sb-${ref}-auth-token`, leerCookie);
    if (!crudo) return null;
    const json = crudo.startsWith(PREFIJO_BASE64)
      ? stringFromBase64URL(crudo.slice(PREFIJO_BASE64.length))
      : crudo;
    const id = (JSON.parse(json) as { user?: { id?: unknown } } | null)?.user?.id;
    return typeof id === 'string' ? id : null;
  } catch {
    return null;
  }
}
