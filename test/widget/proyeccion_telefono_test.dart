import 'dart:async';
import 'dart:io';

import 'package:constructorpro/core/db/app_database.dart';
import 'package:constructorpro/core/settings/settings_provider.dart';
import 'package:constructorpro/core/sync/rol_provider.dart';
import 'package:constructorpro/core/theme/app_theme.dart';
import 'package:constructorpro/data/providers.dart';
import 'package:constructorpro/domain/logic/proyeccion_nomina.dart';
import 'package:constructorpro/presentation/common/fila_semana.dart';
import 'package:constructorpro/presentation/nomina/proyeccion_controller.dart';
import 'package:constructorpro/presentation/nomina/proyeccion_screen.dart';
import 'package:constructorpro/presentation/nomina/proyeccion_tabla.dart';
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

  late ProviderContainer c;
  late AppDatabase db;

  Future<void> abrir(WidgetTester t,
      {Size tamano = const Size(411, 914), double escala = 1}) async {
    t.view.physicalSize = tamano;
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = escala;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearAllTestValues);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    db = AppDatabase.forTesting(NativeDatabase.memory());
    // Abierta con el reloj de verdad: con el simulado, a partir de la segunda
    // prueba del archivo la base no termina de abrir y nada se guarda.
    await t.runAsync(() => db.customSelect('select 1').get());
    c = ProviderContainer(overrides: [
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
      child:
          MaterialApp(theme: AppTheme.light, home: const ProyeccionScreen()),
    ));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  Future<void> cerrar(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    c.dispose();
    // Sin `await`: el cierre avanza con el reloj simulado, y esperarlo aquí
    // dejaría la prueba colgada.
    unawaited(db.close());
    await t.pump(const Duration(seconds: 1));
  }

  for (final escala in [1.0, 2.0]) {
    testWidgets('nada se corta en teléfono con letra x$escala', (t) async {
      await abrir(t, escala: escala);
      for (final texto in ['Proyección de nómina', 'Fierrero 1']) {
        final parrafo = t.renderObject<RenderParagraph>(find.text(texto));
        expect(parrafo.didExceedMaxLines, isFalse, reason: '«$texto» se corta');
        expect(parrafo.size.width,
            greaterThanOrEqualTo(parrafo.getMaxIntrinsicWidth(double.infinity) - 1),
            reason: '«$texto» no cabe');
      }
      await cerrar(t);
    });
  }

  testWidgets('en teléfono es una lista y los siete días caben en la pantalla',
      (t) async {
    await abrir(t, tamano: const Size(360, 740));
    expect(find.byType(TablaCongelada), findsNothing);
    expect(find.byType(FilaSemana), findsWidgets);
    final fila = find.byKey(ValueKey(
        'fila-${c.read(proyeccionEstadoProvider).participantes.first}'));
    for (final letra in ['L', 'J', 'V', 'S', 'D']) {
      final dia = find.descendant(of: fila, matching: find.text(letra));
      expect(t.getTopRight(dia).dx, lessThanOrEqualTo(360));
    }
    expect(find.descendant(of: fila, matching: find.text(r'$4,200.00')),
        findsOneWidget);
    await cerrar(t);
  });

  testWidgets('el lector de pantalla lee a cada persona por separado',
      (t) async {
    await abrir(t);
    expect(find.bySemanticsLabel(RegExp(r'^Fierrero \d, plaza sin contratar')),
        findsNWidgets(3));
    await cerrar(t);
  });

  testWidgets('en tableta se queda la tabla', (t) async {
    await abrir(t, tamano: const Size(1000, 800));
    expect(find.byType(TablaCongelada), findsOneWidget);
    expect(find.byType(FilaSemana), findsNothing);
    await cerrar(t);
  });

  for (final escala in [1.0, 2.0]) {
    testWidgets('tocar un día cambia el total (letra x$escala)', (t) async {
      // El teléfono chico de Refugio: antes no dejaba ver a nadie.
      await abrir(t, tamano: const Size(360, 640), escala: escala);
      expect(find.text(r'$12,600.00'), findsWidgets);

      await t.scrollUntilVisible(find.text('Fierrero 1'), 120,
          scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
      await t.tap(find.text('Fierrero 1'));
      await t.pumpAndSettle();
      // Por widget y no por etiqueta: lo que queda bajo el borde no está en el
      // árbol de accesibilidad hasta desplazarlo.
      final lunes = find
          .byWidgetPredicate((w) =>
              w is Semantics &&
              (w.properties.label ?? '').startsWith(RegExp(r'lunes \d+: se ')))
          .first;
      await t.ensureVisible(lunes);
      await t.pumpAndSettle();
      expect(t.getSize(lunes).height, greaterThanOrEqualTo(48));
      await t.tap(lunes);
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      // El total sigue fijo arriba y dice cuánto cambió.
      expect(find.text(r'$11,900.00'), findsWidgets);
      expect(find.text(r'−$700.00'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 3));
      await cerrar(t);
    });
  }

  testWidgets('avisa lo que no se ha guardado y lo guarda desde la pantalla',
      (t) async {
    await abrir(t);
    expect(find.text('Sin guardar'), findsOneWidget);

    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(find.text('Guardar la proyección'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Guardar').last);
    for (var i = 0;
        i < 50 && !c.read(sesionProyeccionProvider).tieneArchivo;
        i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await t.pump(const Duration(milliseconds: 200));
    }

    await t.pumpAndSettle();
    expect(c.read(sesionProyeccionProvider).tieneArchivo, isTrue);
    expect(find.text('Sin guardar'), findsNothing);
    // Sin nada pendiente, el botón descansa.
    final boton = t.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Guardar').first);
    expect(boton.onPressed, isNull);
    await t.pump(const Duration(seconds: 5));
    await cerrar(t);
  });

  testWidgets('«Un día para todos» reemplaza al toque del encabezado',
      (t) async {
    await abrir(t);
    await t.tap(find.text('Llenar días'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Un día para todos…'));
    await t.tap(find.text('Un día para todos…'));
    await t.pumpAndSettle();
    await t.tap(find.text('Marcar el domingo'));
    await t.pumpAndSettle(const Duration(seconds: 1));
    final estado = c.read(proyeccionEstadoProvider);
    expect(estado.participantes.every((id) => estado.tieneDia(id, 6)), isTrue);
    await t.pump(const Duration(seconds: 3));
    await cerrar(t);
  });
}
