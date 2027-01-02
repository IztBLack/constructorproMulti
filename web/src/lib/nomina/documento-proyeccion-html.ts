/// El PDF de la proyección.
///
/// Espeja `lib/presentation/nomina/proyeccion_pdf.dart` y
/// `PdfService.proyeccionNomina` del móvil: mismas columnas, mismos totales y
/// el mismo aviso. Si cambia allá, cámbialo aquí.
///
/// La regla que NO se negocia: este documento estampa «PROYECCIÓN» en diagonal
/// **ignorando** la marca de agua que la empresa tenga configurada, y repite el
/// aviso en el cuerpo. Es el único PDF de la app que desobedece esa preferencia,
/// y es a propósito: el riesgo real del módulo es que un escenario circule como
/// si fuera la raya buena y alguien pague con él.

import { esc, envolverDocumento, type OpcionesDocumento } from '@/lib/pdf/documento-base';
import { etiquetaFraccion, formatoJornadas } from '@/lib/asistencia/fracciones';
import { ETIQUETA_AJUSTE, type ProyeccionResultado } from '@/lib/data/proyeccion-nomina';
import type { VistaRedondeada } from '@/lib/data/redondeo';

const DIAS = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

const ESTILOS = `
  /* Más tenue que en los demás documentos: cruza la tabla y tapaba las cifras.
     Quien de verdad avisa es la franja de arriba. */
  .marca-agua { color: rgba(15,23,42,0.04); }
  .aviso { background: #FEF3C7; color: #92400E; border-radius: 6px; padding: 8px 12px; margin-bottom: 14px; font-size: 11px; font-weight: 700; }
  .total { border: 1px solid #e5e5e5; border-radius: 8px; padding: 12px 14px; margin-bottom: 18px; }
  .total .grande { font-size: 24px; font-weight: 700; line-height: 1.2; margin: 0; font-variant-numeric: tabular-nums; }
  .barra { display: flex; gap: 2px; height: 7px; margin: 8px 0 6px; }
  .barra span { display: block; border-radius: 4px; min-width: 3px; }
  .firme { color: #166534; } .estimado { color: #1D4ED8; }
  .barra .firme { background: #166534; } .barra .estimado { background: #1D4ED8; }
  .partes { display: flex; justify-content: space-between; gap: 12px; font-size: 11px; font-weight: 600; font-variant-numeric: tabular-nums; }
  .menor { font-size: 10px; color: #525252; margin: 4px 0 0; }
  table.proy { font-size: 10.5px; }
  table.proy td { vertical-align: middle; }
  table.proy tr { break-inside: avoid; }
  /* Una sola vez, al final: repetido en cada hoja parecía el total de esa hoja. */
  table.proy tfoot { display: table-row-group; }
  table.proy .puesto { display: block; font-size: 9px; color: #525252; }
  table.proy tfoot td { background: #f5f5f5; border-top: 1.5px solid #0F172A; font-weight: 700; color: #0F172A; }
  .dia { display: inline-flex; align-items: center; justify-content: center; width: 20px; height: 17px; border-radius: 4px; font-size: 9.5px; font-weight: 700; border: 1px solid transparent; }
  .dia.hecho { background: #DCFCE7; color: #166534; }
  .dia.falta { background: #FEE2E2; color: #991B1B; }
  .dia.supuesto { border-color: #1D4ED8; color: #1D4ED8; }
  .dia.prestado { background: #FEF3C7; color: #92400E; }
  .leyenda { display: flex; flex-wrap: wrap; gap: 4px 16px; margin: 12px 0 0; font-size: 10px; color: #404040; }
  .leyenda span.par { display: inline-flex; align-items: center; gap: 5px; }
  .nota { font-size: 10px; color: #525252; margin: 8px 0 0; }
`;

/// Un día, con los colores de la pantalla. También se distingue en blanco y
/// negro: lo capturado va relleno, lo estimado solo con contorno y la falta con
/// su F. Espejo de `PdfService._diaProyeccion` del móvil.
function dia(origen: string, fraccion: number, prestado: boolean): string {
  if (prestado) return '<span class="dia prestado">P</span>';
  if (origen === 'REAL' && fraccion <= 0) return '<span class="dia falta">F</span>';
  if (origen === 'REAL') return `<span class="dia hecho">${etiquetaFraccion(fraccion)}</span>`;
  if (origen === 'PROYECTADA')
    return `<span class="dia supuesto">${etiquetaFraccion(fraccion)}</span>`;
  return '';
}

/// Miles abreviados, como el pie de la tabla en pantalla: en una columna de día
/// no cabe «$12,120.00».
const corto = (v: number) =>
  Math.abs(v) >= 1000 ? `${(v / 1000).toFixed(1)}k` : v.toFixed(0);

export function construirProyeccionDocumentoHtml(p: {
  empresa: string | null;
  rangoSemana: string;
  obraNombre: string | null;
  resultado: ProyeccionResultado;
  /// El mismo resultado visto a través del redondeo. El papel imprime lo que
  /// enseña la pantalla: un PDF que redondea distinto son dos cifras para la
  /// misma semana, y la que se lleva la gente es la del papel.
  vista: VistaRedondeada;
  nombreObra: Record<string, string>;
  pdf: OpcionesDocumento;
  moneda: (v: number) => string;
}): string {
  const { resultado: r, vista, moneda } = p;

  const filas = r.renglones
    .map((ren) => {
      const dias = ren.esDestajista
        ? `<td class="c" colspan="7">A destajo</td>`
        : ren.celdas
            .map(
              (c) =>
                `<td class="c">${dia(c.origen, c.fraccion, c.prestado)}</td>`,
            )
            .join('');
      return `<tr>
        <td><span class="fuerte">${esc(ren.colaborador.nombre)}</span>${
          ren.esDestajista ? '' : `<span class="puesto">${esc(ren.puestoNombre)}</span>`
        }</td>
        <td class="r">${ren.esDestajista ? '' : moneda(vista.salarioDia(ren).mostrado)}</td>
        ${dias}
        <td class="r">${ren.esDestajista ? '' : formatoJornadas(ren.diasTotales)}</td>
        <td class="r">${ren.ajustes !== 0 ? moneda(ren.ajustes) : ''}</td>
        <td class="r fuerte">${moneda(vista.raya(ren).mostrado)}</td>
      </tr>`;
    })
    .join('\n');

  // Los ajustes de cuadrilla que NO se repartieron son parte del total: sin
  // ellos la suma de los renglones no daría el gran total y el documento se
  // vería mal cuadrado.
  const filasCuadrilla = r.lineasCuadrilla
    .filter((l) => !l.repartido)
    .map(
      (l) => `<tr>
        <td colspan="11">${esc(ETIQUETA_AJUSTE[l.ajuste.tipo])} · cuadrilla${
          l.ajuste.nota ? ` — ${esc(l.ajuste.nota)}` : ''
        }</td>
        <td class="r fuerte">${moneda(l.montoConSigno)}</td>
      </tr>`,
    )
    .join('\n');

  const firme = vista.totalCapturado.mostrado;
  const estimado = vista.totalProyectado.mostrado;
  const tramo = (clase: string, monto: number) =>
    monto > 0 ? `<span class="${clase}" style="flex:${monto}"></span>` : '';
  const hayPrestados = r.renglones.some((ren) => ren.celdas.some((c) => c.prestado));

  const cuerpo = `
  <header class="doc-header">
    <div>
      <p class="kicker">Proyección de nómina</p>
      <p class="emisor">${esc(p.empresa ?? '')}</p>
    </div>
    <div class="meta">
      <p class="etiqueta">Semana</p>
      <p class="fecha">${esc(p.rangoSemana)}</p>
      <p class="etiqueta sep">Obra</p>
      <p class="fecha">${esc(p.obraNombre ?? 'Todas las obras')}</p>
    </div>
  </header>

  <div class="aviso">Estimación. No es la nómina pagada ni un comprobante.</div>

  <div class="total avoid">
    <p class="etiqueta">Raya proyectada</p>
    <p class="grande">${moneda(vista.total.mostrado)}</p>
    <div class="barra">${tramo('firme', firme)}${tramo('estimado', estimado)}</div>
    <div class="partes">
      <span class="firme">${moneda(firme)} ya capturado</span>
      <span class="estimado">${moneda(estimado)} estimado</span>
    </div>
    <p class="menor">${r.personas} ${r.personas === 1 ? 'persona' : 'personas'} · ${formatoJornadas(
      r.diasHombre,
    )} ${r.diasHombre === 1 ? 'día' : 'días'}</p>
  </div>

  <table class="proy">
    <thead>
      <tr>
        <th>Colaborador</th>
        <th class="r">$/día</th>
        ${DIAS.map((d) => `<th class="c">${d}</th>`).join('')}
        <th class="r">Días</th>
        <th class="r">Ajustes</th>
        <th class="r">Subtotal</th>
      </tr>
    </thead>
    <tbody>
      ${filas}
      ${filasCuadrilla}
    </tbody>
    <tfoot>
      <tr>
        <td colspan="2">Total por día</td>
        ${r.totalPorDia
          .map(
            (m, i) =>
              `<td class="c">${r.personasPorDia[i] === 0 ? '' : corto(vista.costoDia(i).mostrado)}</td>`,
          )
          .join('')}
        <td class="r">${formatoJornadas(r.diasHombre)}</td>
        <td class="r">${r.totalAjustes !== 0 ? moneda(r.totalAjustes) : ''}</td>
        <td class="r">${moneda(vista.total.mostrado)}</td>
      </tr>
    </tfoot>
  </table>

  <p class="leyenda">
    <span class="par"><span class="dia hecho">1</span> capturado</span>
    <span class="par"><span class="dia supuesto">1</span> estimado</span>
    <span class="par"><span class="dia falta">F</span> faltó</span>
    ${
      hayPrestados
        ? '<span class="par"><span class="dia prestado">P</span> prestado a otra obra (no suma aquí)</span>'
        : ''
    }
  </p>
  ${
    // Con redondeo, el papel DICE con qué regla. Un documento que enseña cifras
    // ajustadas sin declararlo invita a que alguien las sume por su cuenta y no
    // le cuadren.
    vista.activo
      ? `<p class="nota">${esc(vista.leyenda)}${
          vista.totalCuadra
            ? ''
            : ' El total se redondea por encima de rayas ya redondeadas, así que no es exactamente su suma.'
        }</p>`
      : ''
  }`;

  return envolverDocumento({
    titulo: 'Proyección de nómina',
    pdf: p.pdf,
    // Pisa la marca configurada. Ver el encabezado del archivo.
    marcaFija: 'PROYECCIÓN',
    cuerpo,
    estilos: ESTILOS,
  });
}
