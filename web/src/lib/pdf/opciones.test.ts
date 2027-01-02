import { describe, expect, test } from 'vitest';
import { envolverDocumento } from './documento-base';
import { aplicarOpciones, conOpcionesDeUrl, opcionesAParams, opcionesDe } from './opciones';

const doc = (pdf = {}, marcaFija?: string) =>
  envolverDocumento({
    titulo: 'Nómina & caja',
    pdf: { colorHex: '#111111', firmaIzquierda: 'Elaboró', ...pdf },
    cuerpo: '<p>Hola</p>',
    marcaFija,
  });

describe('opciones de la vista previa', () => {
  test('arranca con lo que la empresa configuró', () => {
    const r = opcionesDe(doc({ modoCompacto: true, watermark: 'Copia "1"' }));
    expect(r.opciones).toEqual({ compacto: true, mayusculas: false, firmas: true, marca: 'Copia "1"' });
    expect(r.tieneFirmas).toBe(true);
    expect(r.marcaEditable).toBe(true);
    expect(r.titulo).toBe('Nómina & caja');
  });

  test('sin firmas configuradas no se ofrece la opción', () => {
    expect(opcionesDe(doc({ firmaIzquierda: '' })).tieneFirmas).toBe(false);
  });

  test('cada opción cambia el documento, y se puede deshacer', () => {
    const original = doc();
    const o = { compacto: true, mayusculas: true, firmas: false, marca: 'Borrador' };
    const con = aplicarOpciones(original, o);
    expect(con).toContain('10mm 12mm');
    expect(con).toContain('.doc { text-transform: uppercase; }');
    expect(con).toContain('.firmas { display: none; }');
    expect(con).toContain('>Borrador</div>');
    expect(opcionesDe(con).opciones).toEqual(o);
    expect(aplicarOpciones(con, opcionesDe(original).opciones)).toBe(original);
  });

  test('la descarga sale igual que la vista previa', () => {
    const o = { compacto: false, mayusculas: true, firmas: false, marca: 'Año 2027 & más' };
    expect(conOpcionesDeUrl(doc(), opcionesAParams(o))).toBe(aplicarOpciones(doc(), o));
    expect(conOpcionesDeUrl(doc(), new URLSearchParams('inicio=5'))).toBe(doc());
  });

  test('el texto de la marca no puede meter HTML ni patrones', () => {
    const o = { compacto: false, mayusculas: false, firmas: true, marca: '<b>$&$1</b>' };
    const con = aplicarOpciones(doc(), o);
    expect(con).toContain('&lt;b&gt;$&amp;$1&lt;/b&gt;');
    expect(con).not.toContain('<b>');
  });

  test('una marca fija no se puede quitar ni cambiar', () => {
    const html = doc({ watermark: 'Copia' }, 'PROYECCIÓN');
    expect(opcionesDe(html).marcaEditable).toBe(false);
    const con = aplicarOpciones(html, { compacto: false, mayusculas: false, firmas: true, marca: '' });
    expect(con).toContain('>PROYECCIÓN</div>');
    expect(con).not.toContain('>Copia</div>');
  });
});
