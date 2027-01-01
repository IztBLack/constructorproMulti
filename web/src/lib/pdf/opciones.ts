/**
 * Las opciones que se eligen en la vista previa de un PDF: compacto, mayúsculas,
 * firmas y marca de agua.
 *
 * Actúan sobre el HTML YA ARMADO, no sobre los datos: el navegador las aplica al
 * instante sobre lo que se está viendo y la ruta de descarga aplica la MISMA
 * función antes de imprimir, así que el archivo no puede salir distinto de la
 * vista previa. Puro: lo usan el cliente y el servidor.
 */

export interface OpcionesVista {
  compacto: boolean;
  mayusculas: boolean;
  firmas: boolean;
  /** Vacía = sin marca. */
  marca: string;
}

export const MARCAS_SUGERIDAS = ['Borrador', 'Copia', 'Pagado'] as const;
export const LARGO_MARCA = 40;

const PARES: [string, string][] = [
  ['&', '&amp;'],
  ['<', '&lt;'],
  ['>', '&gt;'],
  ['"', '&quot;'],
  ["'", '&#39;'],
];
const escapar = (v: string) => PARES.reduce((s, [a, b]) => s.replaceAll(a, b), v);
const desescapar = (v: string) => [...PARES].reverse().reduce((s, [a, b]) => s.replaceAll(b, a), v);

const si = (v: boolean) => (v ? '1' : '0');

/** El bloque de estilos que `aplicarOpciones` sabe reemplazar. */
export function estilosOpciones(o: Omit<OpcionesVista, 'marca'>): string {
  const css = [
    o.compacto
      ? '@page { margin: 10mm 12mm; } @media screen { .doc { padding: 8px 10px; } }'
      : '',
    o.mayusculas ? '.doc { text-transform: uppercase; }' : '',
    o.firmas ? '' : '.firmas { display: none; }',
  ].join(' ');
  return `<style data-opciones="${si(o.compacto)}${si(o.mayusculas)}${si(o.firmas)}">${css}</style>`;
}

export function bloqueMarca(marca: string, fija = false): string {
  const div = marca
    ? `<div class="marca-agua" aria-hidden="true">${escapar(marca)}</div>`
    : '';
  // La marca fija va sin los delimitadores: nada la puede quitar.
  return fija ? div : `<!--marca-->${div}<!--/marca-->`;
}

const ESTILOS = /<style data-opciones="([01])([01])([01])">[^<]*<\/style>/;
const MARCA = /<!--marca-->(?:<div class="marca-agua" aria-hidden="true">([^<]*)<\/div>)?<!--\/marca-->/;

/** Con qué opciones viene un documento, y cuáles tiene sentido ofrecer. */
export function opcionesDe(html: string): {
  opciones: OpcionesVista;
  tieneFirmas: boolean;
  marcaEditable: boolean;
  titulo: string;
} {
  const e = ESTILOS.exec(html);
  const m = MARCA.exec(html);
  return {
    opciones: {
      compacto: e?.[1] === '1',
      mayusculas: e?.[2] === '1',
      firmas: e?.[3] !== '0',
      marca: desescapar(m?.[1] ?? ''),
    },
    tieneFirmas: html.includes('<div class="firmas'),
    marcaEditable: m !== null,
    titulo: desescapar(/<title>([^<]*)<\/title>/.exec(html)?.[1] ?? 'Documento'),
  };
}

export function aplicarOpciones(html: string, o: OpcionesVista): string {
  // Reemplazo con función: un `$&` escrito en la marca no debe interpretarse.
  return html
    .replace(ESTILOS, () => estilosOpciones(o))
    .replace(MARCA, () => bloqueMarca(o.marca.trim().slice(0, LARGO_MARCA)));
}

/** Las opciones como parámetros de la ruta de descarga. */
export function opcionesAParams(o: OpcionesVista): URLSearchParams {
  return new URLSearchParams({
    pdf: `${si(o.compacto)}${si(o.mayusculas)}${si(o.firmas)}`,
    marca: o.marca.trim().slice(0, LARGO_MARCA),
  });
}

/** El documento con las opciones de la URL. Sin ellas (enlace directo) sale con
 *  las que tenga configuradas la empresa. */
export function conOpcionesDeUrl(html: string, params: URLSearchParams): string {
  const p = /^([01])([01])([01])$/.exec(params.get('pdf') ?? '');
  if (!p) return html;
  return aplicarOpciones(html, {
    compacto: p[1] === '1',
    mayusculas: p[2] === '1',
    firmas: p[3] === '1',
    marca: params.get('marca') ?? '',
  });
}
