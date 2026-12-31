import 'dart:async';
import 'dart:io';

import 'package:constructorpro/core/db/app_database.dart';
import 'package:constructorpro/core/settings/settings_provider.dart';
import 'package:constructorpro/core/sync/rol_provider.dart';
import 'package:constructorpro/core/theme/app_theme.dart';
import 'package:constructorpro/data/providers.dart';
import 'package:constructorpro/domain/logic/proyeccion_nomina.dart';
import 'package:constructorpro/presentation/nomina/proyeccion_controller.dart';
import 'package:constructorpro/presentation/nomina/proyeccion_screen.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// En un teléfono, los nombres y el título de la proyección se leen completos,
/// también con la letra del sistema al doble.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting('es_MX');
    // La letra de prueba de Flutter es mucho más ancha que la del teléfono:
    // con ella todo «se corta». Se mide con la verdadera.
    final carpeta = '${Platform.environment['FLUTTER_ROOT']}'
        '/bin/cache/artifacts/material_fonts';
    final roboto = FontLoader('Roboto');
    for (final peso in ['Regular', 'Medium', 'Bold']) {
      final bytes = File('$carpeta/Roboto-$peso.ttf').readAsBytesSync();
      roboto.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await roboto.load();
  });

  for (final escala in [1.0, 2.0]) {
    testWidgets('nada se corta en teléfono con letra x$escala', (t) async {
      t.view.physicalSize = const Size(411, 914);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = escala;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final c = ProviderContainer(overrides: [
        databaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
        rolUsuarioProvider.overrideWith((ref) async => 'admin'),
      ]);
      c.read(sesionProyeccionProvider.notifier).nuevaVacia();
      c.read(proyeccionEstadoProvider.notifier).agregarPlazas(
            puestoId: '',
            puestoNombre: '',
            apodo: 'Fierrero',
            cuantas: 3,
            sueldo: const SueldoProyectado(
                periodo: PeriodoPago.semanal, monto: 4200, diasSemana: 6),
          );

      await t.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
            theme: AppTheme.light, home: const ProyeccionScreen()),
      ));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);

      for (final texto in ['Proyección de nómina', 'Fierrero 1', 'Fierrero 2']) {
        final parrafo = t.renderObject<RenderParagraph>(find.text(texto));
        expect(parrafo.didExceedMaxLines, isFalse, reason: '«$texto» se corta');
        expect(parrafo.size.width,
            greaterThanOrEqualTo(parrafo.getMaxIntrinsicWidth(double.infinity) - 1),
            reason: '«$texto» no cabe');
      }

      await t.pumpWidget(const SizedBox());
      c.dispose();
      // Sin `await`: el cierre avanza con el reloj simulado, y esperarlo aquí
      // dejaría la prueba colgada.
      unawaited(db.close());
      await t.pump(const Duration(seconds: 1));
    });
  }
}
