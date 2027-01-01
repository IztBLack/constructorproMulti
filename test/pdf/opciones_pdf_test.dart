import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:constructorpro/core/pdf/pdf_config.dart';
import 'package:constructorpro/core/theme/app_theme.dart';
import 'package:constructorpro/domain/logic/nomina_calculator.dart';
import 'package:constructorpro/domain/models/models.dart';
import 'package:constructorpro/pdf/pdf_service.dart';
import 'package:constructorpro/presentation/pdf_opciones.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Las opciones de la vista previa cambian de verdad el documento.
void main() {
  Future<String> nomina(PdfConfig config) async {
    final bytes = await PdfService.nomina(
      obraNombre: 'Casa Demo',
      rango: '28/12/2026 - 03/01/2027',
      config: config,
      summary: const NominaCalculator().calcular(
        colaboradores: const [
          Colaborador(
              id: 'c1', nombre: 'Enrique', puestoId: 'p1', tipoPago: TipoPago.dia),
        ],
        asistencias: const [
          Asistencia(colaboradorId: 'c1', obraId: 'o1', fecha: 0, fraccion: 1),
        ],
        destajos: const [],
        puestos: const [
          Puesto(id: 'p1', nombre: 'Maestro', salarioDiaDefault: 500),
        ],
      ),
    );
    return _flujosDescomprimidos(bytes);
  }

  test('«Mostrar firmas» quita los renglones de firma', () async {
    const base = PdfConfig(firmaIzquierda: 'Residente', firmaDerecha: 'Contador');
    expect(await nomina(base), contains('Residente'));
    final sin = await nomina(base.copyWith(mostrarFirmas: false));
    expect(sin, isNot(contains('Residente')));
    expect(sin, isNot(contains('Contador')));
  });

  test('«Todo en mayúsculas» también cambia los nombres', () async {
    expect(await nomina(const PdfConfig()), contains('Enrique'));
    final con = await nomina(const PdfConfig(mayusculas: true));
    expect(con, contains('ENRIQUE'));
    expect(con, isNot(contains('Enrique')));
  });

  testWidgets('el panel solo enseña lo que el documento acepta', (t) async {
    final config = ValueNotifier(const PdfConfig());
    addTearDown(config.dispose);
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SingleChildScrollView(
          child: PanelOpcionesPdf(
            config: config,
            onCambio: (c) => config.value = c,
            opciones: opcionesSinFirmas,
          ),
        ),
      ),
    ));
    expect(find.text('Mostrar firmas'), findsNothing);
    await t.tap(find.text('Compacto'));
    await t.pump();
    await t.tap(find.text('Borrador'));
    await t.pumpAndSettle();
    expect(config.value.modoCompacto, isTrue);
    expect(config.value.watermark, 'BORRADOR');
    await t.tap(find.text('Ninguna'));
    expect(config.value.watermark, isEmpty);
  });
}

/// Descomprime todos los flujos Flate del PDF y los concatena.
String _flujosDescomprimidos(Uint8List bytes) {
  final salida = StringBuffer();
  for (var i = 0; i < bytes.length - 6; i++) {
    if (String.fromCharCodes(bytes.sublist(i, i + 6)) != 'stream') continue;
    var inicio = i + 6;
    while (inicio < bytes.length &&
        (bytes[inicio] == 13 || bytes[inicio] == 10)) {
      inicio++;
    }
    final fin = _indiceDe(bytes, 'endstream', inicio);
    if (fin < 0) continue;
    try {
      salida.writeln(latin1.decode(
          const ZLibDecoder().decodeBytes(bytes.sublist(inicio, fin)),
          allowInvalid: true));
    } catch (_) {
      // No todos los flujos están comprimidos (fuentes, metadatos).
    }
  }
  return salida.toString();
}

int _indiceDe(List<int> bytes, String patron, int desde) {
  final p = patron.codeUnits;
  for (var i = desde; i < bytes.length - p.length; i++) {
    var coincide = true;
    for (var j = 0; j < p.length; j++) {
      if (bytes[i + j] != p[j]) {
        coincide = false;
        break;
      }
    }
    if (coincide) return i;
  }
  return -1;
}
