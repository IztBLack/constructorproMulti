import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../core/db/app_database.dart';
import '../core/format/format.dart';
import '../core/pdf/pdf_config.dart';
import '../core/pdf/textos_finales.dart';
import '../data/repositories_lista_material.dart';
import '../data/repositories_nota_obra.dart';
import '../domain/listas/listas_calculo.dart';
import '../domain/asistencia/fracciones.dart';
import '../domain/logic/dinero.dart';
import '../domain/logic/notas_obra_calculo.dart';
import '../domain/logic/flujo_calculator.dart';
import '../domain/logic/nomina_calculator.dart';
import '../domain/logic/presupuesto_calculator.dart';
import '../domain/logic/proyeccion_nomina.dart';
import '../domain/logic/redondeo_proyeccion.dart';
import '../domain/models/models.dart' as dom;

/// Genera los reportes PDF (equivalente a PdfGenerator.kt, con el paquete `pdf`),
/// con personalización (empresa, color, logo, marca de agua, pie).
class PdfService {
  // Paleta portada 1:1 del PDF de la web (`web/src/lib/pdf/documento-base.ts`):
  // pizarra casi-negra para texto fuerte, grises para etiquetas/bordes, y verde/
  // rojo con los MISMOS hex que la web para que ambos documentos se vean iguales.
  static const _slate = PdfColor.fromInt(0xFF0F172A); // texto fuerte
  static const _gris700 = PdfColor.fromInt(0xFF404040); // texto normal
  static const _gris500 = PdfColor.fromInt(0xFF737373); // etiquetas
  static const _gris400 = PdfColor.fromInt(0xFFA3A3A3); // apagado
  static const _gris200 = PdfColor.fromInt(0xFFE5E5E5); // bordes
  static const _gris100 = PdfColor.fromInt(0xFFF1F1F1); // borde de fila
  static const _grisFondo = PdfColor.fromInt(0xFFFAFAFA); // relleno tenue
  static const _verde = PdfColor.fromInt(0xFF16A34A);
  static const _rojo = PdfColor.fromInt(0xFFDC2626);
  // Estados de un día en la hoja de proyección: los pares claros de la app.
  static const _verdeTexto = PdfColor.fromInt(0xFF166534);
  static const _verdeFondo = PdfColor.fromInt(0xFFDCFCE7);
  static const _azulTexto = PdfColor.fromInt(0xFF1D4ED8);
  static const _rojoTexto = PdfColor.fromInt(0xFF991B1B);
  static const _rojoFondo = PdfColor.fromInt(0xFFFEE2E2);
  static const _ambarTexto = PdfColor.fromInt(0xFF92400E);
  static const _ambarFondo = PdfColor.fromInt(0xFFFEF3C7);

  static PdfColor _hex(String hex) {
    var h = hex.replaceAll('#', '').trim();
    if (h.length == 6) h = 'FF$h';
    return PdfColor.fromInt(int.tryParse(h, radix: 16) ?? 0xFF1A3A5C);
  }

  static String _u(String s, PdfConfig c) => c.mayusculas ? s.toUpperCase() : s;

  /// Los renglones de una tabla con la opción de mayúsculas aplicada: sin esto
  /// solo cambiaban los títulos y los nombres se quedaban como estaban.
  static List<List<dynamic>> _filas(
          Iterable<List<dynamic>> filas, PdfConfig c) =>
      [
        for (final f in filas)
          [for (final x in f) x is String ? _u(x, c) : x],
      ];

  // ---------------- Encabezado / tema / pie ----------------
  /// Encabezado estilo web (`.doc-header`): a la izquierda el "kicker" (tipo de
  /// documento, en el color de acento), el nombre de la empresa grande y su
  /// contacto; a la derecha el subtítulo (obra/cliente/rango). Cierra con una
  /// línea gruesa pizarra, no una banda de color — es el look de la web.
  static pw.Widget _header(
      String titulo, String subtitulo, PdfConfig cfg, PdfColor color) {
    final logo = cfg.logoBytes;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 12),
          decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: _slate, width: 2)),
          ),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Bloque emisor: kicker (acento) + empresa + contacto (o logo).
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(_u(titulo, cfg).toUpperCase(),
                        style: pw.TextStyle(
                            color: color,
                            fontSize: 9,
                            fontWeight: pw.FontWeight.bold,
                            letterSpacing: 1.2)),
                    pw.SizedBox(height: 3),
                    if (logo != null)
                      pw.Container(
                          height: 38, child: pw.Image(pw.MemoryImage(logo)))
                    else
                      pw.Text(_u(cfg.empresaNombre, cfg),
                          style: pw.TextStyle(
                              color: _slate,
                              fontSize: 18,
                              fontWeight: pw.FontWeight.bold)),
                    if (cfg.empresaContacto.isNotEmpty)
                      pw.Padding(
                        padding: const pw.EdgeInsets.only(top: 2),
                        child: pw.Text(cfg.empresaContacto,
                            style: const pw.TextStyle(
                                fontSize: 9, color: _gris500)),
                      ),
                  ],
                ),
              ),
              // Subtítulo a la derecha (obra / cliente / semana).
              if (subtitulo.isNotEmpty)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 16),
                  child: pw.Text(_u(subtitulo, cfg),
                      textAlign: pw.TextAlign.right,
                      style: const pw.TextStyle(fontSize: 10, color: _gris700)),
                ),
            ],
          ),
        ),
        pw.SizedBox(height: 16),
      ],
    );
  }

  /// Título de sección estilo web (`.seccion-titulo`): barra de acento a la
  /// izquierda + texto en mayúsculas. Disponible para los documentos que quieran
  /// separar bloques con el mismo lenguaje visual de la web.
  static pw.Widget _sectionTitle(String texto, PdfColor color) => pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 6),
        padding: const pw.EdgeInsets.only(left: 8),
        decoration: pw.BoxDecoration(
          border: pw.Border(left: pw.BorderSide(color: color, width: 3)),
        ),
        child: pw.Text(texto.toUpperCase(),
            style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                color: _slate,
                letterSpacing: 0.5)),
      );

  static pw.PageTheme _pageTheme(PdfConfig cfg) => pw.PageTheme(
        pageFormat: PdfPageFormat.letter,
        // Márgenes ~16mm/18mm como el `@page` de la web (en puntos: 1mm≈2.835pt).
        margin: cfg.modoCompacto
            ? const pw.EdgeInsets.all(28)
            : const pw.EdgeInsets.symmetric(horizontal: 51, vertical: 45),
        buildBackground: cfg.watermark.isEmpty
            ? null
            : (ctx) => pw.FullPage(
                  ignoreMargins: true,
                  child: pw.Center(
                    child: pw.Transform.rotate(
                      angle: 0.7,
                      child: pw.Opacity(
                        opacity: 0.10,
                        child: pw.Text(cfg.watermark,
                            style: pw.TextStyle(
                                fontSize: 90, fontWeight: pw.FontWeight.bold)),
                      ),
                    ),
                  ),
                ),
      );

  /// Tema de página para la PROYECCIÓN de nómina.
  ///
  /// La marca de agua se impone aquí y NO sale de [PdfConfig.watermark]: este
  /// documento no es la raya, y si alguien vacía la marca de agua en ajustes, un
  /// escenario acabaría circulando como si fuera la nómina buena. Es el único
  /// documento del proyecto que no respeta esa preferencia, y es a propósito.
  ///
  /// Va MUY tenue: cruza la tabla y antes tapaba las cifras. Quien de verdad
  /// avisa es la franja del cuerpo, que tampoco se puede quitar.
  static pw.PageTheme _pageThemeProyeccion(PdfConfig cfg) {
    return pw.PageTheme(
      pageFormat: PdfPageFormat.letter,
      margin: cfg.modoCompacto
          ? const pw.EdgeInsets.all(28)
          : const pw.EdgeInsets.symmetric(horizontal: 51, vertical: 45),
      buildBackground: (ctx) => pw.FullPage(
        ignoreMargins: true,
        child: pw.Center(
          child: pw.Transform.rotate(
            // ~35° hacia arriba: la diagonal clásica de un sello de borrador.
            angle: 0.61,
            child: pw.Opacity(
              opacity: 0.05,
              child: pw.Text(
                'PROYECCIÓN',
                style: pw.TextStyle(
                  fontSize: 78,
                  fontWeight: pw.FontWeight.bold,
                  color: _slate,
                  letterSpacing: 3,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Un día de la proyección, con los colores de la pantalla. También se
  /// distinguen en blanco y negro: lo capturado va relleno, lo estimado solo
  /// con contorno y la falta con su F.
  static pw.Widget _diaProyeccion(CeldaDia celda) {
    final real = celda.origen == OrigenCelda.real;
    final estimado = celda.origen == OrigenCelda.proyectada;
    if (!celda.prestado && !real && !estimado) return pw.SizedBox(height: 14);
    final falta = real && celda.fraccion <= 0;
    final (texto, tinta, fondo) = celda.prestado
        ? ('P', _ambarTexto, _ambarFondo)
        : falta
            ? ('F', _rojoTexto, _rojoFondo)
            : (
                simboloFraccion(celda.fraccion),
                real ? _verdeTexto : _azulTexto,
                real ? _verdeFondo : null,
              );
    return _cuadroDia(texto, tinta, fondo);
  }

  static pw.Widget _cuadroDia(String texto, PdfColor tinta, PdfColor? fondo) =>
      pw.Container(
        width: 18,
        height: 14,
        alignment: pw.Alignment.center,
        decoration: pw.BoxDecoration(
          color: fondo,
          borderRadius: pw.BorderRadius.circular(3),
          border: fondo == null ? pw.Border.all(color: tinta, width: 0.8) : null,
        ),
        child: pw.Text(texto,
            style: pw.TextStyle(
                fontSize: 7.5, color: tinta, fontWeight: pw.FontWeight.bold)),
      );

  /// El total con lo que ya es seguro y lo que es estimación, como arriba en la
  /// pantalla.
  static pw.Widget _resumenProyeccion(
      ProyeccionResultado r, ProyeccionRedondeada vista) {
    final firme = r.totalCapturado > 0 ? r.totalCapturado : 0.0;
    final estimado = r.totalProyectado > 0 ? r.totalProyectado : 0.0;
    final suma = firme + estimado;
    final partes = suma == 0 ? 0 : (firme / suma * 1000).round();
    pw.Widget cifra(double monto, String que, PdfColor color) => pw.Text(
        '${Fmt.money(monto)} $que',
        style: pw.TextStyle(
            fontSize: 9, color: color, fontWeight: pw.FontWeight.bold));
    return pw.Container(
      width: double.infinity,
      margin: const pw.EdgeInsets.only(bottom: 14),
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _gris200),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('Total proyectado',
              style: const pw.TextStyle(fontSize: 9, color: _gris700)),
          pw.Text(Fmt.money(vista.total.mostrado),
              style: pw.TextStyle(
                  fontSize: 20, fontWeight: pw.FontWeight.bold, color: _slate)),
          if (vista.total.redondeado)
            pw.Text('Sin redondear: ${Fmt.money(vista.total.exacto)}',
                style: const pw.TextStyle(fontSize: 8, color: _gris500)),
          pw.SizedBox(height: 7),
          if (suma > 0) ...[
            pw.Row(children: [
              if (partes > 0)
                pw.Expanded(
                    flex: partes,
                    child: pw.Container(height: 5, color: _verdeTexto)),
              if (partes > 0 && partes < 1000) pw.SizedBox(width: 2),
              if (partes < 1000)
                pw.Expanded(
                    flex: 1000 - partes,
                    child: pw.Container(height: 5, color: _azulTexto)),
            ]),
            pw.SizedBox(height: 5),
          ],
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              cifra(r.totalCapturado, 'ya capturado', _verdeTexto),
              cifra(r.totalProyectado, 'estimado', _azulTexto),
            ],
          ),
          pw.SizedBox(height: 3),
          pw.Text(
              '${r.personas} ${r.personas == 1 ? 'persona' : 'personas'} · '
              '${_sinDecimalesInutiles(r.diasHombre)} '
              '${r.diasHombre == 1 ? 'día' : 'días'}',
              style: const pw.TextStyle(fontSize: 8, color: _gris700)),
        ],
      ),
    );
  }

  static pw.Widget Function(pw.Context) _footer(PdfConfig cfg) =>
      (ctx) => cfg.pieDePagina.isEmpty
          ? pw.SizedBox()
          : pw.Container(
              alignment: pw.Alignment.center,
              margin: const pw.EdgeInsets.only(top: 10),
              padding: const pw.EdgeInsets.only(top: 8),
              decoration: const pw.BoxDecoration(
                border: pw.Border(top: pw.BorderSide(color: _gris200)),
              ),
              child: pw.Text(cfg.pieDePagina,
                  style: const pw.TextStyle(fontSize: 9, color: _gris400)),
            );

  /// Párrafo final de condiciones, arriba de las firmas y del pie de página.
  ///
  /// Hasta ahora el móvil no lo imprimía y la web sí: el MISMO presupuesto
  /// salía con condiciones o sin ellas según desde dónde se mandara. Se resuelve
  /// con `textos_finales.dart`, que es el puerto del módulo de la web.
  static pw.Widget _textoFinal(String texto) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 22),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Container(height: 1, color: PdfColors.grey300),
            pw.SizedBox(height: 8),
            pw.Text(
              texto,
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
            ),
          ],
        ),
      );

  static pw.Widget _firmas(PdfConfig cfg) {
    if (!cfg.mostrarFirmas) return pw.SizedBox();
    final firma = cfg.firmaBytes;
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 40),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
        children: [
          pw.Column(children: [
            if (firma != null) pw.Container(height: 40, child: pw.Image(pw.MemoryImage(firma))),
            pw.Container(width: 180, height: 1, color: PdfColors.black),
            pw.SizedBox(height: 4),
            pw.Text(_u(cfg.firmaIzquierda, cfg), style: const pw.TextStyle(fontSize: 10)),
          ]),
          pw.Column(children: [
            pw.SizedBox(height: firma != null ? 40 : 0),
            pw.Container(width: 180, height: 1, color: PdfColors.black),
            pw.SizedBox(height: 4),
            pw.Text(_u(cfg.firmaDerecha, cfg), style: const pw.TextStyle(fontSize: 10)),
          ]),
        ],
      ),
    );
  }

  /// Subtotal al pie de la tabla de una seccion. Alineado a la derecha y mas
  /// discreto que `_totalLinea`, que es para los totales del documento.
  static pw.Widget _subtotalSeccion(double value) => pw.Container(
        alignment: pw.Alignment.centerRight,
        padding: const pw.EdgeInsets.only(top: 4, right: 6),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.end,
          children: [
            pw.Text('SUBTOTAL DE LA SECCION  ',
                style: pw.TextStyle(
                    fontSize: 7,
                    fontWeight: pw.FontWeight.bold,
                    color: _gris500)),
            pw.Text(Fmt.money(value),
                style: pw.TextStyle(
                    fontSize: 9, fontWeight: pw.FontWeight.bold, color: _slate)),
          ],
        ),
      );

  /// Renglón de totales alineado a la derecha, estilo web (`.tot-fila` /
  /// `.tot-total`). Las líneas normales van en gris con separador tenue; la línea
  /// [bold] es el gran total, con borde superior pizarra y texto grande.
  static pw.Widget _totalLinea(String label, double value,
      {bool bold = false, PdfColor? color}) {
    final fila = pw.Container(
      width: 300,
      padding: const pw.EdgeInsets.symmetric(vertical: 6),
      decoration: pw.BoxDecoration(
        border: bold
            ? const pw.Border(top: pw.BorderSide(color: _slate, width: 2))
            : const pw.Border(bottom: pw.BorderSide(color: _gris100)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label,
              style: pw.TextStyle(
                  fontSize: bold ? 13 : 11,
                  fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                  color: bold ? _slate : _gris500)),
          pw.Text(Fmt.money(value),
              style: pw.TextStyle(
                  fontSize: bold ? 13 : 11,
                  fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                  color: color ?? _slate)),
        ],
      ),
    );
    // El bloque de totales se alinea a la derecha, como en la web.
    return pw.Align(alignment: pw.Alignment.centerRight, child: fila);
  }

  // ---------------- Nómina ----------------
  static Future<Uint8List> nomina({
    required String obraNombre,
    required String rango,
    required NominaSummary summary,
    PdfConfig config = const PdfConfig(),
  }) async {
    final color = _hex(config.colorHex);
    final doc = pw.Document();
    doc.addPage(pw.MultiPage(
      pageTheme: _pageTheme(config),
      footer: _footer(config),
      build: (context) => [
        _header('Reporte de nómina semanal', 'Obra: $obraNombre\nSemana: $rango', config, color),
        pw.TableHelper.fromTextArray(
          border: null,
          headerDecoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: _gris200))),
          headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold, fontSize: 8, color: _gris500),
          cellStyle: pw.TextStyle(fontSize: 9, color: _gris700),
          oddRowDecoration: const pw.BoxDecoration(color: _grisFondo),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          cellAlignments: {4: pw.Alignment.centerRight},
          headers: ['Trabajador', 'Puesto', 'Tipo', 'Detalle', 'Total'],
          data: _filas(summary.items.map((it) {
            final esDia = it.colaborador.tipoPago == dom.TipoPago.dia;
            return [
              it.colaborador.nombre,
              it.puestoNombre,
              esDia ? 'Por día' : 'Destajo',
              esDia
                  ? '${it.totalDias.toStringAsFixed(2)} días × ${Fmt.money(it.salarioBaseCalculado)}'
                  : Fmt.money(it.totalDestajos),
              Fmt.money(it.totalPagar),
            ];
          }).toList(), config),
        ),
        pw.SizedBox(height: 10),
        _totalLinea('Subtotal por día', summary.totalDia),
        _totalLinea('Subtotal destajo', summary.totalDestajo),
        _totalLinea('TOTAL NÓMINA', summary.totalNomina, bold: true, color: _verde),
        _firmas(config),
      ],
    ));
    return doc.save();
  }

  // ---------------- Proyección de nómina ----------------
  /// La raya ESPERADA de una semana. No es un comprobante de pago.
  ///
  /// Va sin bloque de firmas a propósito: una hoja con líneas para firmar invita
  /// a usarse como recibo, y esto todavía no ocurre.
  static Future<Uint8List> proyeccionNomina({
    required String alcance,
    required String rango,
    required ProyeccionResultado resultado,
    Map<String, String> nombreCuadrilla = const {},
    PdfConfig config = const PdfConfig(),

    /// Cómo se enseñan las cifras. El PDF imprime lo MISMO que la pantalla: si
    /// el papel dijera el exacto y la pantalla el redondeado, uno de los dos
    /// estaría mintiendo. La leyenda al pie dice con qué regla se redondeó.
    ProyeccionRedondeada? redondeada,

    /// Nombre de la proyección guardada, si viene de una. Va en el encabezado
    /// para que dos impresiones de la misma semana se distingan.
    String nombre = '',
  }) async {
    final vista = redondeada ?? ProyeccionRedondeada.exacta(resultado);
    final color = _hex(config.colorHex);
    final doc = pw.Document();

    const dias = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

    doc.addPage(pw.MultiPage(
      pageTheme: _pageThemeProyeccion(config),
      footer: _footer(config),
      build: (context) => [
        // El título dice QUÉ proyección es. Con memoria de escenarios ya no
        // basta «Proyección de nómina»: puede haber diez guardadas de la misma
        // semana y dos impresiones tienen que distinguirse.
        _header(nombre.isEmpty ? 'Proyección de nómina' : nombre,
            '$alcance\nSemana: $rango', config, color),

        // El aviso va en el cuerpo y no solo en la marca de agua: si alguien
        // imprime la hoja en blanco y negro y la marca se pierde, el renglón
        // sigue diciendo qué es esto.
        pw.Container(
          width: double.infinity,
          margin: const pw.EdgeInsets.only(bottom: 12),
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: pw.BoxDecoration(
            color: _ambarFondo,
            borderRadius: pw.BorderRadius.circular(4),
          ),
          child: pw.Text(
            'Documento de planeación: cifras ESTIMADAS sobre la asistencia que '
            'se espera. No es la nómina pagada ni un comprobante.',
            style: pw.TextStyle(
                fontSize: 8.5,
                color: _ambarTexto,
                fontWeight: pw.FontWeight.bold),
          ),
        ),
        _resumenProyeccion(resultado, vista),

        pw.TableHelper.fromTextArray(
          border: null,
          headerDecoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: _gris200))),
          headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold, fontSize: 7.5, color: _gris500),
          cellStyle: pw.TextStyle(fontSize: 8, color: _gris700),
          oddRowDecoration: const pw.BoxDecoration(color: _grisFondo),
          cellPadding:
              const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3.5),
          cellAlignments: {
            0: pw.Alignment.centerLeft,
            1: pw.Alignment.centerLeft,
            for (var i = 2; i < 9; i++) i: pw.Alignment.center,
            9: pw.Alignment.centerRight,
            10: pw.Alignment.centerRight,
            11: pw.Alignment.centerRight,
          },
          headers: [
            'Trabajador',
            '\$/día',
            ...dias,
            'Días',
            'Ajustes',
            'Total',
          ],
          data: _filas(resultado.renglones.map((r) {
            // La daga marca a las plazas: un renglón que cuenta dinero de
            // alguien que todavía no existe tiene que distinguirse en el papel,
            // no solo en la pantalla.
            final plaza = esPlaza(r.colaborador.id);
            return [
              plaza ? '${r.colaborador.nombre} +' : r.colaborador.nombre,
              // Los caracteres se limitan a Latin-1 a propósito: la Helvetica
              // base del PDF no tiene Unicode y una raya larga (U+2013/2014)
              // sale como un hueco en blanco, no como un guion.
              r.esDestajista ? '-' : Fmt.money(vista.salarioDia(r).mostrado),
              for (final celda in r.celdas)
                if (r.esDestajista) '' else _diaProyeccion(celda),
              r.esDestajista
                  ? 'destajo'
                  : _sinDecimalesInutiles(r.diasTotales),
              r.ajustes == 0 ? '' : Fmt.money(r.ajustes),
              Fmt.money(vista.raya(r).mostrado),
            ];
          }).toList(), config),
        ),

        // Ajustes de cuadrilla que no se repartieron: son parte del total y sin
        // ellos la suma de los renglones no daría el gran total.
        if (resultado.lineasCuadrilla.any((l) => !l.repartido)) ...[
          pw.SizedBox(height: 10),
          _sectionTitle('Ajustes por cuadrilla', color),
          for (final linea in resultado.lineasCuadrilla.where((l) => !l.repartido))
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 2),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                      '${linea.ajuste.tipo.label} · '
                      '${nombreCuadrilla[linea.cuadrillaId] ?? 'Cuadrilla'}'
                      '${linea.ajuste.nota.isEmpty ? '' : ': ${linea.ajuste.nota}'}',
                      style: const pw.TextStyle(fontSize: 9, color: _gris700)),
                  pw.Text(Fmt.money(linea.montoConSigno),
                      style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                          color: linea.montoConSigno < 0 ? _rojo : _verde)),
                ],
              ),
            ),
        ],

        pw.SizedBox(height: 6),
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 4),
          child: pw.Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: pw.WrapCrossAlignment.center,
            children: [
              for (final (cuadro, que) in [
                (_cuadroDia('1', _verdeTexto, _verdeFondo), 'capturado'),
                (_cuadroDia('1', _azulTexto, null), 'estimado'),
                (_cuadroDia('F', _rojoTexto, _rojoFondo), 'falta capturada'),
                if (resultado.renglones
                    .any((r) => r.celdas.any((c) => c.prestado)))
                  (_cuadroDia('P', _ambarTexto, _ambarFondo),
                      'prestado a otra obra'),
              ])
                pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
                  cuadro,
                  pw.SizedBox(width: 4),
                  pw.Text(que,
                      style: const pw.TextStyle(fontSize: 7.5, color: _gris700)),
                ]),
              if (_hayPlazas(resultado))
                pw.Text('+ = plaza sin contratar',
                    style: const pw.TextStyle(fontSize: 7.5, color: _gris700)),
            ],
          ),
        ),
        if (vista.activo)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 2),
            child: pw.Text(vista.leyenda,
                style: const pw.TextStyle(fontSize: 7.5, color: _gris400)),
          ),

        pw.SizedBox(height: 10),
        _totalLinea('Pago por día', resultado.totalDia),
        if (resultado.totalDestajo != 0)
          _totalLinea('Destajo', resultado.totalDestajo),
        if (resultado.totalAjustes != 0)
          _totalLinea('Ajustes', resultado.totalAjustes,
              color: resultado.totalAjustes < 0 ? _rojo : _verde),
        // Lo que NO es gente contratada se declara antes del total, no en una
        // nota al pie: es la resta que alguien va a querer hacer al leerlo.
        if (_hayPlazas(resultado))
          _totalLinea('De plazas sin contratar', _totalPlazas(resultado, vista),
              color: _gris500),
        _totalLinea('TOTAL PROYECTADO', vista.total.mostrado,
            bold: true, color: color),
      ],
    ));
    return doc.save();
  }

  static bool _hayPlazas(ProyeccionResultado r) =>
      r.renglones.any((x) => esPlaza(x.colaborador.id));

  static double _totalPlazas(
          ProyeccionResultado r, ProyeccionRedondeada vista) =>
      r.renglones
          .where((x) => esPlaza(x.colaborador.id))
          .fold<double>(0, (a, x) => a + vista.raya(x).mostrado);

  static String _sinDecimalesInutiles(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  // ---------------- Presupuesto ----------------
  static Future<Uint8List> presupuesto({
    required Cotizacion cot,
    required List<Seccion> secciones,
    required List<Partida> partidas,
    required PresupuestoTotales totales,
    required bool iva,
    Map<String, double> aportadoPorPartida = const {},
    PdfConfig config = const PdfConfig(),
    /// Texto general de la empresa por tipo (`empresa_config.pdf_textos`).
    /// Lo comparten web y móvil; vacío = se imprime el integrado.
    Map<TipoDocumento, String> textosEmpresa = const {},
  }) async {
    final color = _hex(config.colorHex);
    final doc = pw.Document();
    doc.addPage(pw.MultiPage(
      pageTheme: _pageTheme(config),
      footer: _footer(config),
      build: (context) {
        final widgets = <pw.Widget>[
          // Proyecto y cliente son opcionales: el renglon vacio no se imprime.
          _header(
              'Presupuesto',
              [
                if (cot.nombreProyecto.trim().isNotEmpty)
                  'Proyecto: ${cot.nombreProyecto}',
                if (cot.cliente.trim().isNotEmpty) 'Cliente: ${cot.cliente}',
              ].join('\n'),
              config,
              color),
        ];
        final tieneAvance = aportadoPorPartida.isNotEmpty;
        for (final s in secciones) {
          final pts = partidas.where((p) => p.seccionId == s.id).toList();
          if (pts.isEmpty) continue;
          widgets.add(pw.Padding(
            padding: const pw.EdgeInsets.only(top: 8, bottom: 4),
            child: _sectionTitle(s.nombre, color),
          ));
          widgets.add(pw.TableHelper.fromTextArray(
            border: null,
            headerDecoration: const pw.BoxDecoration(
                border: pw.Border(bottom: pw.BorderSide(color: _gris200))),
            headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold, fontSize: 8, color: _gris500),
            cellStyle: pw.TextStyle(fontSize: 8, color: _gris700),
            oddRowDecoration: const pw.BoxDecoration(color: _grisFondo),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            cellAlignments: {
              3: pw.Alignment.centerRight, 4: pw.Alignment.centerRight,
              5: pw.Alignment.centerRight, 6: pw.Alignment.centerRight, 7: pw.Alignment.centerRight,
            },
            headers: [
              'Clave', 'Descripción', 'Unidad', 'Cant.', 'P.U.', 'Importe',
              if (tieneAvance) 'Aportado', if (tieneAvance) '%',
            ],
            data: _filas(pts.map((p) {
              final importe = importePartida(p.cantidad, p.precioUnitario);
              final aportado = aportadoPorPartida[p.id] ?? 0;
              final pct = importe > 0 ? aportado / importe * 100 : 0;
              // Partida sin precio: celdas en blanco, igual que la web. Un
              // "$0.00" ahi se leeria como "va gratis", y estas partidas son
              // justo las que el cliente suministra.
              final sinPrecio = p.precioUnitario == 0;
              return [
                p.clave, p.descripcion, p.unidad, p.cantidad.toString(),
                sinPrecio ? '' : Fmt.money(p.precioUnitario),
                sinPrecio ? '' : Fmt.money(importe),
                if (tieneAvance) Fmt.money(aportado),
                if (tieneAvance) '${pct.toStringAsFixed(0)}%',
              ];
            }).toList(), config),
          ));
          // Subtotal de la seccion, igual que en la web. Si no suma nada -una
          // relacion de materiales sin precios- no se imprime: un "$0.00" ahi
          // se leeria como "sale gratis".
          final subtotalSeccion = pts.fold<double>(
              0, (acc, p) => acc + importePartida(p.cantidad, p.precioUnitario));
          if (subtotalSeccion > 0) {
            widgets.add(_subtotalSeccion(subtotalSeccion));
          }
        }
        widgets.add(pw.SizedBox(height: 10));
        widgets.add(_totalLinea('Subtotal', totales.subtotal));
        if (totales.descuento > 0) widgets.add(_totalLinea('Descuento', -totales.descuento));
        if (iva) widgets.add(_totalLinea('IVA', totales.iva));
        widgets.add(_totalLinea('TOTAL', totales.total, bold: true, color: color));
        widgets.add(_textoFinal(resolverTextoFinal(
          tipo: TipoDocumento.cotizacion,
          documento: cot.textoFinal,
          textosEmpresa: textosEmpresa,
          ctx: ContextoTextoFinal(
            nombreEmpresa: config.empresaNombre,
            ivaEnabled: iva,
            ivaPct: cot.ivaPorcentaje,
          ),
        )));
        widgets.add(_firmas(config));
        return widgets;
      },
    ));
    return doc.save();
  }


  // ---------------- Nota de obra (trato con un socio) ----------------

  /// La cuenta de un trato de palabra, para mandarla por WhatsApp a alguien que
  /// no tiene acceso al sistema.
  ///
  /// Imita a propósito la tabla de dos columnas que el dueño hacía en Word —que
  /// es lo que sus socios ya saben leer— pero con el encabezado y los totales
  /// del resto de los documentos. Gemelo de `documento-nota-html.ts`.
  static Future<Uint8List> notaObra({
    required NotaConRenglones nota,
    required String obraNombre,
    PdfConfig config = const PdfConfig(),
    Map<TipoDocumento, String> textosEmpresa = const {},
  }) async {
    final color = _hex(config.colorHex);
    final t = nota.totales;
    final n = nota.nota;
    final liquidada = estadoNotaDeCadena(n.estado) == EstadoNota.liquidada;
    final doc = pw.Document();

    doc.addPage(pw.MultiPage(
      pageTheme: _pageTheme(config),
      footer: _footer(config),
      build: (context) {
        final widgets = <pw.Widget>[
          _header(
            'Nota de trabajos',
            [
              // El apartado «Para» (0034): con nombre se imprime siempre; sin
              // él, o sale con una raya para llenarlo a mano o no sale. El
              // asterisco de «por completar» es SOLO de pantalla y aquí no
              // aparece nunca: un documento que se manda por WhatsApp no puede
              // llevar una marca interna de la app.
              //
              // La raya va con guiones bajos y NO con una raya larga (U+2014,
              // que es la que usa la web): la Helvetica base de este PDF no
              // tiene Unicode y la dibujaría como un hueco en blanco —el mismo
              // tropiezo que ya documenta la proyección de nómina—, así que el
              // apartado saldría sin dónde escribir, que es justo para lo que
              // existe.
              if (n.destinatario.trim().isNotEmpty)
                'Para: ${n.destinatario}'
              else if (n.mostrarPara)
                'Para: ____________________',
              'Obra: $obraNombre',
              if (n.titulo.isNotEmpty) 'Referencia: ${n.titulo}',
              'Fecha: ${Fmt.date(n.fecha)}',
            ].join('\n'),
            config,
            color,
          ),
          pw.SizedBox(height: 12),
        ];

        if (nota.renglones.isEmpty) {
          widgets.add(pw.Text('Esta nota todavía no tiene renglones.',
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)));
        } else {
          widgets.add(pw.TableHelper.fromTextArray(
            headers: const ['Concepto', 'Detalle', 'Importe'],
            headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
            cellAlignments: {2: pw.Alignment.centerRight},
            columnWidths: {
              0: const pw.FlexColumnWidth(3),
              1: const pw.FlexColumnWidth(4),
              2: const pw.FlexColumnWidth(2),
            },
            data: _filas(nota.renglones.map((r) {
              final tipo = tipoRenglonDeCadena(r.tipo);
              final calc = RenglonCalc(
                tipo: tipo,
                monto: r.monto,
                montoBase: r.montoBase,
                porcentaje: r.porcentaje,
                mostrarPorcentaje: r.mostrarPorcentaje,
              );
              final detalle = <String>[
                if (r.fecha != null) Fmt.date(r.fecha!),
                if (r.texto.isNotEmpty) r.texto,
                // Mismo criterio que en la pantalla de captura, y por el mismo
                // módulo: lo que el dueño ve al capturar es lo que el socio ve
                // impreso. En las DEDUCCION el desglose es opcional.
                if (muestraDesglose(calc))
                  '${Fmt.money(r.montoBase!)}'
                      '${r.porcentaje != null ? ' - ${r.porcentaje!.toStringAsFixed(0)}%' : ''}'
                      ' = ${Fmt.money(montoEfectivo(calc))}',
              ];
              final negativo =
                  tipo == TipoRenglon.deduccion || tipo == TipoRenglon.pago;
              return [
                _u(r.etiqueta, config),
                detalle.join(' · '),
                // Un apunte no lleva importe: es texto de la nota, no dinero.
                tipo == TipoRenglon.texto
                    ? ''
                    : '${negativo ? '-' : ''}${Fmt.money(montoEfectivo(calc))}',
              ];
            }).toList(), config),
          ));
        }

        widgets.add(pw.SizedBox(height: 10));
        widgets.add(_totalLinea('Suma de conceptos', t.subtotal));
        if (t.deducciones > 0) {
          widgets.add(_totalLinea('Deducciones', -t.deducciones));
        }
        // Si el total se fijó a mano se imprime también el calculado: el socio
        // tiene derecho a ver de dónde sale el número, y en una cuenta de
        // palabra esa diferencia es justo lo que hay que explicar de frente.
        if (t.totalFijado) {
          widgets.add(_totalLinea('Suma de los renglones', t.totalCalculado));
        }
        widgets.add(_totalLinea('Total acordado', t.total, bold: true));
        widgets.add(_totalLinea('Pagado', -t.pagado));
        if (t.saldoFijado) {
          widgets.add(_totalLinea('Diferencia aritmética', t.saldoCalculado));
        }
        widgets.add(_totalLinea('SALDO', t.saldo, bold: true, color: color));

        if (liquidada) {
          widgets.add(pw.Padding(
            padding: const pw.EdgeInsets.only(top: 14),
            child: pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.green700, width: 1.5),
                borderRadius: pw.BorderRadius.circular(4),
              ),
              child: pw.Text('LIQUIDADO',
                  style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.green700)),
            ),
          ));
        }

        if (n.notas.isNotEmpty) {
          widgets.add(pw.SizedBox(height: 14));
          widgets.add(pw.Text(_u(n.notas, config),
              style: const pw.TextStyle(fontSize: 9)));
        }

        widgets.add(_textoFinal(resolverTextoFinal(
          tipo: TipoDocumento.nota,
          documento: n.textoFinal,
          textosEmpresa: textosEmpresa,
          ctx: ContextoTextoFinal(
            nombreEmpresa: config.empresaNombre,
            destinatario: n.destinatario,
          ),
        )));

        return widgets;
      },
    ));

    return doc.save();
  }

  // ---------------- Lista de material ----------------
  /// Casilla del checklist. La Helvetica base no tiene el glifo ☐/☑, así que
  /// se dibuja: vacía para palomear a mano, rellena si ya se palomeó en la app.
  static pw.Widget _casilla(bool marcada) => pw.Container(
        width: 11,
        height: 11,
        decoration: pw.BoxDecoration(
          color: marcada ? _slate : null,
          border: pw.Border.all(color: _slate, width: 1),
          borderRadius: pw.BorderRadius.circular(2),
        ),
      );

  static pw.Widget _celdaLista(String t,
          {bool bold = false,
          pw.Alignment align = pw.Alignment.centerLeft,
          PdfColor color = _gris700,
          double size = 10}) =>
      pw.Container(
        alignment: align,
        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        child: pw.Text(t,
            style: pw.TextStyle(
                fontSize: size,
                color: color,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
      );

  /// Como [_totalLinea], pero con texto («15 pzas · 92.90 m») en vez de dinero.
  static pw.Widget _totalTexto(String label, String valor, {bool bold = false}) =>
      pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Container(
          width: 300,
          padding: const pw.EdgeInsets.symmetric(vertical: 6),
          decoration: pw.BoxDecoration(
            border: bold
                ? const pw.Border(top: pw.BorderSide(color: _slate, width: 2))
                : const pw.Border(bottom: pw.BorderSide(color: _gris100)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(label,
                  style: pw.TextStyle(
                      fontSize: bold ? 13 : 11,
                      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                      color: bold ? _slate : _gris500)),
              pw.Text(valor,
                  style: pw.TextStyle(
                      fontSize: bold ? 13 : 11,
                      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                      color: _slate)),
            ],
          ),
        ),
      );

  static String _resumenTotales(TotalesLista t) => [
        if (t.piezas > 0) '${numeroCorto(t.piezas)} pzas',
        if (t.metros > 0) '${metros2(t.metros)} m',
        if (t.estribos > 0) '${t.estribos} estribos',
      ].join(' · ');

  static String _notaRenglon(ListaMaterialRenglonRow r, PdfConfig config) {
    final esPieza = tipoRenglonListaDeCadena(r.tipo) == TipoRenglonLista.pieza;
    final estribos = estribosPorPieza(r.largo, r.separacionCm);
    return [
      if (!esPieza)
        [r.unidad, r.descripcion].where((x) => x.isNotEmpty).join(' '),
      if (r.separacionCm != null)
        'Estribo @${numeroCorto(r.separacionCm!)} cm'
            '${estribos != null ? ' (~$estribos por pieza)' : ''}',
      if (r.nota.isNotEmpty) _u(r.nota, config),
      // Lo que el plano no dio no se supone: se dice.
      if (esPieza && r.largo == null) 'Falta el largo',
    ].where((x) => x.isNotEmpty).map((x) => _u(x, config)).join(' · ');
  }

  /// La lista de material con su checklist, para imprimir y palomear en obra
  /// (docs/PLAN_LISTAS_MATERIAL.md §8). Es el prototipo que el dueño revisó:
  /// una tabla por sección con casilla, cantidad, largo, nota y metros
  /// lineales; totales; renglones para observaciones y firmas.
  ///
  /// [conMarcas] imprime rellenas las casillas ya palomeadas en la app; sin
  /// ella sale toda en blanco, para palomear a mano.
  static Future<Uint8List> listaMaterial({
    required ListaConRenglones lista,
    required String obraNombre,
    bool conMarcas = true,
    PdfConfig config = const PdfConfig(),
  }) async {
    final color = _hex(config.colorHex);
    final l = lista.lista;
    final secciones = lista.secciones;
    final doc = pw.Document();

    pw.Widget encabezado(String s, pw.Alignment align) =>
        _celdaLista(s, bold: true, size: 8, color: _gris500, align: align);

    pw.Widget tabla(List<ListaMaterialRenglonRow> renglones) {
      const borde = pw.BorderSide(color: _gris100);
      final t = totalesDe(renglones.map(ListaConRenglones.calc));
      return pw.Table(
        columnWidths: const {
          0: pw.FixedColumnWidth(30),
          1: pw.FixedColumnWidth(50),
          2: pw.FixedColumnWidth(70),
          3: pw.FlexColumnWidth(4),
          4: pw.FixedColumnWidth(80),
        },
        border: const pw.TableBorder(horizontalInside: borde, bottom: borde),
        children: [
          pw.TableRow(
            decoration: const pw.BoxDecoration(color: _grisFondo),
            children: [
              encabezado('OK', pw.Alignment.center),
              encabezado('CANT.', pw.Alignment.centerRight),
              encabezado('LARGO (m)', pw.Alignment.centerRight),
              encabezado('NOTA', pw.Alignment.centerLeft),
              encabezado('METROS LIN.', pw.Alignment.centerRight),
            ],
          ),
          for (final r in renglones)
            pw.TableRow(
              verticalAlignment: pw.TableCellVerticalAlignment.middle,
              children: [
                pw.Center(child: _casilla(conMarcas && r.marcado)),
                _celdaLista(numeroCorto(r.cantidad),
                    bold: true, color: _slate, align: pw.Alignment.centerRight),
                _celdaLista(r.largo != null ? metros2(r.largo!) : '-',
                    align: pw.Alignment.centerRight),
                _celdaLista(_notaRenglon(r, config)),
                _celdaLista(
                    switch (metrosLineales(ListaConRenglones.calc(r))) {
                      final m? => metros2(m),
                      null => '',
                    },
                    align: pw.Alignment.centerRight),
              ],
            ),
          pw.TableRow(
            children: [
              pw.SizedBox(),
              _celdaLista(numeroCorto(t.piezas),
                  bold: true, color: _slate, align: pw.Alignment.centerRight),
              _celdaLista('piezas', size: 8, color: _gris500),
              pw.SizedBox(),
              _celdaLista(t.metros > 0 ? '${metros2(t.metros)} m' : '',
                  bold: true, color: _slate, align: pw.Alignment.centerRight),
            ],
          ),
        ],
      );
    }

    String nombreDe(String s) => s.isEmpty ? 'Sin sección' : s;

    doc.addPage(pw.MultiPage(
      pageTheme: _pageTheme(config),
      footer: _footer(config),
      build: (context) => [
        _header(
          'Lista de material',
          [
            // Raya con guiones bajos, no U+2014: la Helvetica base no la tiene
            // (el mismo tropiezo que documenta la nota de obra).
            'Obra: ${obraNombre.trim().isEmpty ? '____________________' : obraNombre}',
            if (l.titulo.isNotEmpty) l.titulo,
            if (l.plano.isNotEmpty) 'Plano: ${l.plano}',
            'Fecha: ${Fmt.date(l.fecha)}',
            'Medidas en metros',
          ].join('\n'),
          config,
          color,
        ),
        if (lista.renglones.isEmpty)
          pw.Text('Esta lista todavía no tiene renglones.',
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
        for (final (nombre, renglones) in secciones) ...[
          _sectionTitle(nombreDe(nombre), color),
          tabla(renglones),
          pw.SizedBox(height: 18),
        ],
        if (secciones.length > 1)
          for (final (nombre, renglones) in secciones)
            _totalTexto(nombreDe(nombre),
                _resumenTotales(totalesDe(renglones.map(ListaConRenglones.calc)))),
        if (lista.renglones.isNotEmpty)
          _totalTexto('TOTAL', _resumenTotales(lista.totales), bold: true),
        if (l.notas.isNotEmpty) ...[
          pw.SizedBox(height: 14),
          pw.Text(_u(l.notas, config), style: const pw.TextStyle(fontSize: 9)),
        ],
        pw.SizedBox(height: 16),
        _sectionTitle('Observaciones', color),
        for (var i = 0; i < 3; i++)
          pw.Container(
            height: 22,
            decoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: _gris200)),
            ),
          ),
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 30),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
            children: [
              for (final t in ['Elaboró', 'Revisó / recibió'])
                pw.Column(children: [
                  pw.Container(width: 180, height: 1, color: PdfColors.black),
                  pw.SizedBox(height: 4),
                  pw.Text(t, style: const pw.TextStyle(fontSize: 10)),
                ]),
            ],
          ),
        ),
      ],
    ));

    return doc.save();
  }

  // ---------------- Flujo de caja ----------------
  static Future<Uint8List> flujoCaja({
    required String obraNombre,
    required List<Movimiento> movimientos,
    required ResumenCaja resumen,
    PdfConfig config = const PdfConfig(),
  }) async {
    final color = _hex(config.colorHex);
    final doc = pw.Document();
    doc.addPage(pw.MultiPage(
      pageTheme: _pageTheme(config),
      footer: _footer(config),
      build: (context) => [
        _header('Reporte de flujo de caja', 'Obra: $obraNombre', config, color),
        pw.TableHelper.fromTextArray(
          border: null,
          headerDecoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: _gris200))),
          headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold, fontSize: 8, color: _gris500),
          cellStyle: pw.TextStyle(fontSize: 9, color: _gris700),
          oddRowDecoration: const pw.BoxDecoration(color: _grisFondo),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          cellAlignments: {5: pw.Alignment.centerRight},
          headers: ['Fecha', 'Tipo', 'Categoría', 'Concepto', 'Método', 'Monto'],
          data: _filas(movimientos
              .map((m) => [
                    Fmt.date(m.fecha), m.tipo, m.categoria.replaceAll('_', ' '),
                    m.concepto, m.metodoPago,
                    '${m.tipo == 'ENTRADA' ? '+' : '-'}${Fmt.money(m.monto)}',
                  ])
              .toList(), config),
        ),
        pw.SizedBox(height: 10),
        _totalLinea('Total entradas', resumen.totalEntradas, color: _verde),
        _totalLinea('Total salidas', resumen.totalSalidas, color: _rojo),
        _totalLinea('SALDO DISPONIBLE', resumen.saldo,
            bold: true, color: resumen.saldo >= 0 ? _verde : _rojo),
      ],
    ));
    return doc.save();
  }

  // ---------------- Estado de cuenta del CLIENTE ----------------
  //
  // Documento que la oficina manda AL CLIENTE. A diferencia de `flujoCaja`,
  // NUNCA muestra salidas/gastos/nómina: solo el total del contrato, los pagos
  // recibidos (ENTRADAS) y el saldo por cobrar. Espeja el estado de cuenta del
  // cliente de la web (`documento-estado-cuenta-html.ts`).
  //
  // POR QUÉ ES UN MÉTODO DEDICADO (no un flag "ocultar salidas" sobre
  // `flujoCaja`): este método NUNCA recibe la lista completa de movimientos. Su
  // firma solo admite totales escalares (ya calculados) y una lista de renglones
  // de pago que ni siquiera tiene campo `tipo`. Así, por construcción, es
  // imposible que un cambio futuro filtre un gasto al cliente: no hay ningún dato
  // de salida que este método pueda pintar aunque quisiera. El caller es quien
  // filtra `tipo == 'ENTRADA'` antes de armar la lista.
  static Future<Uint8List> estadoCuentaCliente({
    required String obraNombre,
    required String cliente,
    required double costoTotal,
    required double recibido,
    required double pendiente,
    // Solo ENTRADAS, ya filtradas por el caller. El record no tiene `tipo`
    // adrede: todo lo que llegue aquí SE PINTA como pago recibido.
    required List<({int fecha, String concepto, double monto})> pagos,
    PdfConfig config = const PdfConfig(),

    /// El párrafo propio de ESTA obra (`obras.texto_final`). Cuelga de la obra
    /// y no de un documento porque el estado de cuenta se emite por obra.
    String? textoFinalObra,

    /// Texto general de la empresa por tipo (`empresa_config.pdf_textos`).
    Map<TipoDocumento, String> textosEmpresa = const {},
  }) async {
    final color = _hex(config.colorHex);
    final doc = pw.Document();
    doc.addPage(pw.MultiPage(
      pageTheme: _pageTheme(config),
      footer: _footer(config),
      build: (context) => [
        _header('Estado de cuenta del cliente',
            'Obra: $obraNombre\nCliente: $cliente', config, color),
        pw.SizedBox(height: 4),
        pw.Text('Total del contrato: ${Fmt.money(costoTotal)}',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
        pw.SizedBox(height: 10),
        pw.Text('Pagos recibidos',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
        pw.SizedBox(height: 4),
        pw.TableHelper.fromTextArray(
          border: null,
          headerDecoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: _gris200))),
          headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold, fontSize: 8, color: _gris500),
          cellStyle: pw.TextStyle(fontSize: 9, color: _gris700),
          oddRowDecoration: const pw.BoxDecoration(color: _grisFondo),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          cellAlignments: {2: pw.Alignment.centerRight},
          headers: ['Fecha', 'Concepto', 'Monto'],
          data: _filas(pagos.isEmpty
              ? [
                  ['—', 'Aún no hay pagos registrados.', '']
                ]
              : pagos
                  .map((p) => [
                        Fmt.date(p.fecha),
                        p.concepto,
                        // Siempre positivo: son entradas. Sin signo «−» porque
                        // aquí no existen salidas.
                        Fmt.money(p.monto),
                      ])
                  .toList(), config),
        ),
        pw.SizedBox(height: 10),
        _totalLinea('Total del contrato', costoTotal),
        _totalLinea('Pagos recibidos', recibido, color: _verde),
        _totalLinea('SALDO POR COBRAR', pendiente,
            bold: true, color: pendiente > 0 ? _rojo : _verde),
        // Debajo de los totales, igual que la web pone `.vigencia` después de
        // `.totales`: es el MISMO documento para el MISMO cliente, y hasta
        // dónde cae el párrafo en la hoja forma parte de que lo sea.
        _textoFinal(resolverTextoFinal(
          tipo: TipoDocumento.estadoCuenta,
          documento: textoFinalObra,
          textosEmpresa: textosEmpresa,
          ctx: ContextoTextoFinal(nombreEmpresa: config.empresaNombre),
        )),
      ],
    ));
    return doc.save();
  }

  // ---------------- Reporte GLOBAL de nómina ----------------
  static Future<Uint8List> nominaGlobal({
    required List<({String obra, NominaSummary summary})> datos,
    required String rango,
    PdfConfig config = const PdfConfig(),
  }) async {
    final color = _hex(config.colorHex);
    final doc = pw.Document();
    var granTotal = 0.0;
    for (final d in datos) {
      granTotal += d.summary.totalNomina;
    }
    doc.addPage(pw.MultiPage(
      pageTheme: _pageTheme(config),
      footer: _footer(config),
      build: (context) {
        final w = <pw.Widget>[
          _header('Concentrado global de nómina', 'Semana: $rango', config, color),
        ];
        for (final d in datos) {
          if (d.summary.items.isEmpty) continue;
          w.add(pw.Container(
            width: double.infinity,
            color: color,
            padding: const pw.EdgeInsets.all(6),
            margin: const pw.EdgeInsets.only(top: 8),
            child: pw.Text('OBRA: ${d.obra.toUpperCase()}',
                style: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 10)),
          ));
          w.add(pw.TableHelper.fromTextArray(
            border: null,
            headerDecoration: const pw.BoxDecoration(
                border: pw.Border(bottom: pw.BorderSide(color: _gris200))),
            headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold, fontSize: 8, color: _gris500),
            cellStyle: pw.TextStyle(fontSize: 8, color: _gris700),
            oddRowDecoration: const pw.BoxDecoration(color: _grisFondo),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            cellAlignments: {3: pw.Alignment.centerRight},
            headers: ['Trabajador', 'Puesto', 'Tipo', 'Total'],
            data: _filas(d.summary.items
                .map((it) => [
                      it.colaborador.nombre,
                      it.puestoNombre,
                      it.colaborador.tipoPago == dom.TipoPago.dia ? 'Día' : 'Destajo',
                      Fmt.money(it.totalPagar),
                    ])
                .toList(), config),
          ));
          w.add(_totalLinea('Subtotal ${d.obra}', d.summary.totalNomina));
        }
        w.add(pw.SizedBox(height: 10));
        w.add(_totalLinea('GRAN TOTAL NÓMINA', granTotal, bold: true, color: _verde));
        return w;
      },
    ));
    return doc.save();
  }

  // ---------------- Reporte GLOBAL de presupuestos ----------------
  static Future<Uint8List> presupuestosGlobal({
    required List<({String proyecto, String cliente, PresupuestoTotales totales})> datos,
    PdfConfig config = const PdfConfig(),
  }) async {
    final color = _hex(config.colorHex);
    final granTotal = datos.fold<double>(0, (a, d) => a + d.totales.total);
    final doc = pw.Document();
    doc.addPage(pw.MultiPage(
      pageTheme: _pageTheme(config),
      footer: _footer(config),
      build: (context) => [
        _header('Concentrado global de presupuestos', 'Todas las cotizaciones', config, color),
        pw.TableHelper.fromTextArray(
          border: null,
          headerDecoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: _gris200))),
          headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold, fontSize: 8, color: _gris500),
          cellStyle: pw.TextStyle(fontSize: 8, color: _gris700),
          oddRowDecoration: const pw.BoxDecoration(color: _grisFondo),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          cellAlignments: {2: pw.Alignment.centerRight, 3: pw.Alignment.centerRight, 4: pw.Alignment.centerRight},
          headers: ['Proyecto', 'Cliente', 'Subtotal', 'IVA', 'Total'],
          data: _filas(datos
              .map((d) => [
                    d.proyecto, d.cliente,
                    Fmt.money(d.totales.subtotal),
                    Fmt.money(d.totales.iva),
                    Fmt.money(d.totales.total),
                  ])
              .toList(), config),
        ),
        pw.SizedBox(height: 10),
        _totalLinea('GRAN TOTAL', granTotal, bold: true, color: color),
      ],
    ));
    return doc.save();
  }

  // ---------------- Reporte GLOBAL de asistencias ----------------
  static Future<Uint8List> asistenciasGlobal({
    required List<({String obra, List<({String trabajador, double dias})> filas})> datos,
    required String rango,
    PdfConfig config = const PdfConfig(),
  }) async {
    final color = _hex(config.colorHex);
    final doc = pw.Document();
    doc.addPage(pw.MultiPage(
      pageTheme: _pageTheme(config),
      footer: _footer(config),
      build: (context) {
        final w = <pw.Widget>[
          _header('Concentrado global de asistencias', 'Semana: $rango', config, color),
        ];
        for (final d in datos) {
          if (d.filas.isEmpty) continue;
          w.add(pw.Container(
            width: double.infinity,
            color: color,
            padding: const pw.EdgeInsets.all(6),
            margin: const pw.EdgeInsets.only(top: 8),
            child: pw.Text('OBRA: ${d.obra.toUpperCase()}',
                style: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 10)),
          ));
          w.add(pw.TableHelper.fromTextArray(
            border: null,
            headerDecoration: const pw.BoxDecoration(
                border: pw.Border(bottom: pw.BorderSide(color: _gris200))),
            headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold, fontSize: 8, color: _gris500),
            cellStyle: pw.TextStyle(fontSize: 8, color: _gris700),
            oddRowDecoration: const pw.BoxDecoration(color: _grisFondo),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            cellAlignments: {1: pw.Alignment.centerRight},
            headers: ['Trabajador', 'Días trabajados'],
            data: _filas(d.filas.map((f) => [f.trabajador, f.dias.toStringAsFixed(2)]).toList(), config),
          ));
        }
        return w;
      },
    ));
    return doc.save();
  }

  // ---------------- Reporte GLOBAL de flujo de caja ----------------
  static Future<Uint8List> flujoCajaGlobal({
    required List<({String obra, ResumenCaja resumen})> porObra,
    required ResumenCaja global,
    PdfConfig config = const PdfConfig(),
  }) async {
    final color = _hex(config.colorHex);
    final doc = pw.Document();
    doc.addPage(pw.MultiPage(
      pageTheme: _pageTheme(config),
      footer: _footer(config),
      build: (context) => [
        _header('Concentrado global de flujo de caja', 'Todas las obras', config, color),
        pw.TableHelper.fromTextArray(
          border: null,
          headerDecoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(color: _gris200))),
          headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold, fontSize: 8, color: _gris500),
          cellStyle: pw.TextStyle(fontSize: 9, color: _gris700),
          oddRowDecoration: const pw.BoxDecoration(color: _grisFondo),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          cellAlignments: {1: pw.Alignment.centerRight, 2: pw.Alignment.centerRight, 3: pw.Alignment.centerRight},
          headers: ['Obra', 'Ingresos', 'Egresos', 'Saldo'],
          data: _filas(porObra
              .map((r) => [
                    r.obra,
                    Fmt.money(r.resumen.totalEntradas),
                    Fmt.money(r.resumen.totalSalidas),
                    Fmt.money(r.resumen.saldo),
                  ])
              .toList(), config),
        ),
        pw.SizedBox(height: 10),
        _totalLinea('Total ingresos', global.totalEntradas, color: _verde),
        _totalLinea('Total egresos', global.totalSalidas, color: _rojo),
        _totalLinea('SALDO GLOBAL', global.saldo,
            bold: true, color: global.saldo >= 0 ? _verde : _rojo),
      ],
    ));
    return doc.save();
  }
}
