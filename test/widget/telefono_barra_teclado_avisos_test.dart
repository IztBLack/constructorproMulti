import 'dart:async';
import 'dart:io';

import 'package:constructorpro/core/db/app_database.dart';
import 'package:constructorpro/core/pdf/textos_finales.dart';
import 'package:constructorpro/core/settings/settings_provider.dart';
import 'package:constructorpro/core/sync/cloud_providers.dart';
import 'package:constructorpro/core/sync/rol_provider.dart';
import 'package:constructorpro/core/theme/app_theme.dart';
import 'package:constructorpro/data/providers.dart';
import 'package:constructorpro/presentation/common/app_snackbar.dart';
import 'package:constructorpro/presentation/common/hoja_formulario.dart';
import 'package:constructorpro/presentation/cotizaciones/cotizacion_detail_screen.dart';
import 'package:constructorpro/presentation/nomina/agregar_masivo_sheet.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fallos que encontraron los probadores en un teléfono con botones de Android:
/// la barra del sistema y el teclado tapaban controles, y los avisos con
/// «Deshacer» no se quitaban.
const _alto = 800.0;
const _barra = 48.0;
const _teclado = 320.0;

void _telefono(WidgetTester t) {
  t.view.physicalSize = const Size(411, _alto);
  t.view.devicePixelRatio = 1;
  t.view.padding = const FakeViewPadding(bottom: _barra);
  t.view.viewPadding = const FakeViewPadding(bottom: _barra);
  addTearDown(t.view.reset);
}

void _abrirTeclado(WidgetTester t) {
  t.view.padding = FakeViewPadding.zero;
  t.view.viewInsets = const FakeViewPadding(bottom: _teclado);
}

Widget _conBoton(void Function(BuildContext) alTocar) => MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (ctx) => TextButton(
              onPressed: () => alTocar(ctx), child: const Text('abrir')),
        ),
      ),
    );

class _SinTextos extends TextosPdfNotifier {
  @override
  Map<TipoDocumento, String> build() => const {};
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting('es_MX');
    // La letra de prueba es más ancha que la del teléfono: se usa la verdadera.
    final carpeta = '${Platform.environment['FLUTTER_ROOT']}'
        '/bin/cache/artifacts/material_fonts';
    final roboto = FontLoader('Roboto');
    for (final peso in ['Regular', 'Medium', 'Bold']) {
      final bytes = File('$carpeta/Roboto-$peso.ttf').readAsBytesSync();
      roboto.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await roboto.load();
  });

  testWidgets('el formulario deja «Cancelar» arriba de la barra', (t) async {
    _telefono(t);
    await t.pumpWidget(_conBoton((ctx) => mostrarHojaFormulario(
          ctx,
          builder: (_) => HojaFormulario(
            titulo: 'Prueba',
            campos: const [TextField()],
            textoGuardar: 'Guardar',
            onGuardar: () => true,
          ),
        )));
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    final cancelar = find.widgetWithText(TextButton, 'Cancelar');
    expect(t.getBottomLeft(cancelar).dy, lessThanOrEqualTo(_alto - _barra));
  });

  testWidgets('el aviso con «Deshacer» se quita solo', (t) async {
    await t.pumpWidget(_conBoton(
        (ctx) => showAppSnack(ctx, 'Partida eliminada', onUndo: () {})));
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    expect(find.text('Deshacer'), findsOneWidget);
    await t.pump(const Duration(seconds: 9));
    await t.pumpAndSettle();
    expect(find.text('Deshacer'), findsNothing);
  });

  group('con base de datos', () {
    late AppDatabase db;
    late ProviderContainer c;

    Future<void> preparar() async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      db = AppDatabase.forTesting(NativeDatabase.memory());
      c = ProviderContainer(overrides: [
        databaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
        rolUsuarioProvider.overrideWith((ref) async => 'admin'),
        currentUserProvider.overrideWithValue(null),
        textosPdfProvider.overrideWith(_SinTextos.new),
        // La base no alcanza a responder con el reloj simulado.
        seccionesProvider
            .overrideWith((ref, id) => Stream.value(const <Seccion>[])),
      ]);
    }

    Future<void> cerrar(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      c.dispose();
      // Sin `await`: el cierre avanza con el reloj simulado.
      unawaited(db.close());
      await t.pump(const Duration(seconds: 1));
    }

    testWidgets('el teclado no tapa el campo ni «Agregar»', (t) async {
      _telefono(t);
      await preparar();
      await t.pumpWidget(UncontrolledProviderScope(
          container: c, child: _conBoton(mostrarAgregarMasivo)));
      await t.tap(find.text('abrir'));
      await t.pumpAndSettle();
      await t.tap(find.text('Plazas nuevas'));
      await t.pumpAndSettle();
      await t.tap(find.text('Agregar un puesto'));
      await t.pumpAndSettle();

      final campo = find.byType(TextFormField).last;
      await t.showKeyboard(campo);
      _abrirTeclado(t);
      await t.pumpAndSettle();

      expect(t.takeException(), isNull);
      const limite = _alto - _teclado;
      expect(t.getBottomLeft(campo).dy, lessThanOrEqualTo(limite));
      expect(t.getBottomLeft(find.widgetWithText(FilledButton, 'Agregar')).dy,
          lessThanOrEqualTo(limite));
      await cerrar(t);
    });

    testWidgets('«Sección» no tapa los totales ni Android el TOTAL',
        (t) async {
      _telefono(t);
      await preparar();
      // Directa y no desde la base: esperarla con el reloj simulado se cuelga.
      final cot = Cotizacion(
          empresaId: '',
          createdAt: 0,
          updatedAt: 0,
          syncStatus: 'synced',
          orden: 0,
          id: 'c1',
          cliente: 'Cliente',
          nombreProyecto: 'Casa',
          ubicacion: '',
          fecha: 0,
          estado: 'BORRADOR',
          ivaEnabled: true,
          ivaPorcentaje: 16,
          descuento: 0,
          notas: '');
      await t.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
            theme: AppTheme.light,
            home: CotizacionDetailScreen(cotizacion: cot)),
      ));
      // Tiempo fijo: el ícono de sincronización gira sin parar.
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(t.takeException(), isNull);

      final boton = find.byWidgetPredicate(
          (w) => w is FloatingActionButton && w.heroTag == 'fabSeccion');
      expect(t.getBottomLeft(boton).dy,
          lessThanOrEqualTo(t.getTopLeft(find.text('Subtotal')).dy));
      expect(t.getBottomLeft(find.text('TOTAL')).dy,
          lessThanOrEqualTo(_alto - _barra));
      await cerrar(t);
    });
  });
}
