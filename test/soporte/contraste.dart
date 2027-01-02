import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mide el contraste de TODO lo que hay pintado en una pantalla, no de los
/// pares que alguien se acordó de escribir en una lista: por cada texto e ícono
/// compara su color contra el fondo que de verdad quedó detrás (se lee del
/// dibujo, así que cuenta cualquier capa, tarjeta o fila seleccionada).

double _canal(double v) =>
    v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
double luminancia(Color c) =>
    0.2126 * _canal(c.r) + 0.7152 * _canal(c.g) + 0.0722 * _canal(c.b);
double contraste(Color a, Color b) {
  final x = luminancia(a), y = luminancia(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

class Medida {
  Medida(this.texto, this.icono, this.color, this.fondo, this.razon, this.lugar);
  final String texto;
  final bool icono;
  final Color color, fondo;
  final double razon;
  final Rect lugar;

  /// 4.5:1 texto, 3:1 íconos (WCAG 1.4.3 y 1.4.11).
  double get minimo => icono ? 3.0 : 4.5;
  bool get pasa => razon >= minimo - 0.005;

  static String _hex(Color c) =>
      '#${c.toARGB32().toRadixString(16).substring(2)}';
  @override
  String toString() => '${razon.toStringAsFixed(2)}:1 '
      '${icono ? 'ícono' : 'texto'} «$texto» ${_hex(color)} sobre '
      '${_hex(fondo)} en ${lugar.left.round()},${lugar.top.round()}';
}

/// [marco] es la llave de un [RepaintBoundary] que envuelve a toda la app.
Future<({List<Medida> medidas, Uint8List png})> medirPantalla(
    WidgetTester t, GlobalKey marco) async {
  final caja =
      marco.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  late ByteData px;
  late Uint8List png;
  late int ancho, alto;
  await t.runAsync(() async {
    final img = await caja.toImage();
    ancho = img.width;
    alto = img.height;
    px = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    png = (await img.toByteData(format: ui.ImageByteFormat.png))!
        .buffer
        .asUint8List();
    img.dispose();
  });

  Color? fondoDe(Rect r) {
    final cuenta = <int, int>{};
    final x0 = math.max(0, r.left.floor() - 2),
        x1 = math.min(ancho, r.right.ceil() + 2);
    final y0 = math.max(0, r.top.floor()), y1 = math.min(alto, r.bottom.ceil());
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        final v = px.getUint32((y * ancho + x) * 4);
        cuenta[v] = (cuenta[v] ?? 0) + 1;
      }
    }
    if (cuenta.isEmpty) return null;
    final v = cuenta.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    return Color.fromARGB(255, v >> 24 & 255, v >> 16 & 255, v >> 8 & 255);
  }

  final medidas = <Medida>[];
  void visitar(RenderObject o, double opacidad, Rect recorte) {
    if (o is RenderOffstage && o.offstage) return;
    // Hay una hoja o un diálogo encima: lo ya recorrido quedó detrás de su velo.
    if (o is RenderBlockSemantics && o.blocking) medidas.clear();
    // Un botón flotante (o cualquier superficie opaca) tapa lo que ya se pintó
    // debajo: ese texto no se ve y su «fondo» sería el botón.
    final superficie = switch (o) {
      RenderPhysicalShape(:final color) => color,
      RenderPhysicalModel(:final color) => color,
      _ => null,
    };
    if (superficie != null && superficie.a == 1 && opacidad == 1) {
      final tapa = MatrixUtils.transformRect(
          o.getTransformTo(caja), Offset.zero & (o as RenderBox).size);
      medidas.removeWhere((m) => m.lugar.overlaps(tapa));
    }
    if (o is RenderOpacity) opacidad *= o.opacity;
    if (o is RenderAnimatedOpacity) opacidad *= o.opacity.value;
    if (opacidad < 0.02) return;
    // Lo que una lista ya desplazó queda debajo de la barra de al lado.
    if (o is RenderAbstractViewport && o is RenderBox && (o as RenderBox).hasSize) {
      recorte = recorte.intersect(MatrixUtils.transformRect(
          o.getTransformTo(caja), Offset.zero & (o as RenderBox).size));
    }
    if (o is RenderParagraph && o.hasSize && o.attached) {
      o.text.visitChildren((s) {
        if (s is! TextSpan || (s.text ?? '').trim().isEmpty) return true;
        final color = s.style?.color ?? o.text.style?.color;
        if (color == null) return true;
        final r = MatrixUtils.transformRect(
            o.getTransformTo(caja), Offset.zero & o.size);
        // Solo lo que se ve entero: a medio scroll el fondo sería otro.
        if (r.width < 2 ||
            r.left < recorte.left - 0.5 ||
            r.top < recorte.top - 0.5 ||
            r.right > recorte.right + 0.5 ||
            r.bottom > recorte.bottom + 0.5) {
          return true;
        }
        final fondo = fondoDe(r);
        if (fondo == null) return true;
        final icono = (s.style?.fontFamily ?? o.text.style?.fontFamily ?? '')
            .contains('MaterialIcons');
        final visto = Color.alphaBlend(
            color.withValues(alpha: color.a * opacidad), fondo);
        medidas.add(Medida(
            icono
                ? 'U+${s.text!.runes.first.toRadixString(16)}'
                : s.text!.replaceAll('\n', ' ').trim(),
            icono, visto, fondo, contraste(visto, fondo), r));
        return true;
      });
    }
    o.visitChildrenForSemantics((h) => visitar(h, opacidad, recorte));
  }

  visitar(caja, 1,
      Rect.fromLTWH(0, 0, ancho.toDouble(), alto.toDouble()));
  return (medidas: medidas, png: png);
}
