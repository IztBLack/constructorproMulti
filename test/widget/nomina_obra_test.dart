import 'dart:async';

import 'package:constructorpro/core/db/app_database.dart';
import 'package:constructorpro/core/format/format.dart';
import 'package:constructorpro/core/modulos/modulos.dart';
import 'package:constructorpro/core/modulos/modulos_provider.dart';
import 'package:constructorpro/core/settings/settings_provider.dart';
import 'package:constructorpro/core/sync/cloud_providers.dart';
import 'package:constructorpro/core/sync/rol_provider.dart';
import 'package:constructorpro/core/theme/app_theme.dart';
import 'package:constructorpro/data/providers.dart';
import 'package:constructorpro/data/repositories.dart';
import 'package:constructorpro/core/pdf/textos_finales.dart';
import 'package:constructorpro/presentation/common/fila_semana.dart';
import 'package:constructorpro/presentation/obras/obra_detail_screen.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Modulos extends ModulosNotifier {
  @override
  ModulosActivos build() => ModulosActivos.porDefecto;
}

class _SinTextos extends TextosPdfNotifier {
  @override
  Map<TipoDocumento, String> build() => const {};
}

/// La pestaña Nómina paga el sueldo PERSONAL de cada quien. Ana gana 500 al
/// día y su puesto 300; trabajó dos días esta semana.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_MX');
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  const o1 = '00000000-0000-4000-8000-000000000001';
  const ana = '00000000-0000-4000-8000-000000000002';
  const boton = 'Registrar nómina en caja';
  const obra = Obra(
    empresaId: 'emp-1',
    createdAt: 0,
    updatedAt: 0,
    syncStatus: 'synced',
    orden: 0,
    id: o1,
    nombre: 'Casa Norte',
    cliente: '',
    ubicacion: '',
    fechaInicio: 0,
    activa: true,
  );

  late AppDatabase db;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await db.into(db.obras).insert(
        ObrasCompanion.insert(id: o1, nombre: 'Casa Norte', fechaInicio: 0));
    await db.into(db.puestos).insert(PuestosCompanion.insert(
        id: 'p1', nombre: 'Peón', salarioDiaDefault: const Value(300)));
    await db.into(db.colaboradores).insert(ColaboradoresCompanion.insert(
        id: ana, nombre: 'Ana', puestoId: 'p1', tipoPago: 'DIA'));
    await db.into(db.colaboradorSueldo).insert(
        ColaboradorSueldoCompanion.insert(
            colaboradorId: ana, salarioPersonalizado: const Value(500)));
    await db.into(db.obraColaborador).insert(ObraColaboradorCompanion.insert(
        obraId: o1, colaboradorId: ana, fechaIngreso: 0));
    final lunes = Semana.inicioSemana(DateTime.now());
    for (var i = 0; i < 2; i++) {
      await db.into(db.asistencias).insert(AsistenciasCompanion.insert(
          id: 'a$i',
          colaboradorId: ana,
          obraId: o1,
          fecha: lunes + i * 86400000,
          fraccion: 1));
    }
  });

  void prueba(String nombre, Future<void> Function(WidgetTester t) cuerpo) {
    testWidgets(nombre, (t) async {
      await cuerpo(t);
      await t.pumpWidget(const SizedBox());
      await t.pump(Duration.zero);
      await t.runAsync(() => db.close());
    });
  }

  Widget montar(
          {List<Override> extra = const [],
          String rol = 'admin',
          PestanaObra pestana = PestanaObra.nomina}) =>
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          databaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
          currentUserProvider.overrideWithValue(null),
          empresaIdProvider.overrideWithValue('emp-1'),
          rolUsuarioProvider.overrideWith((ref) async => rol),
          modulosProvider.overrideWith(_Modulos.new),
          ...extra,
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: ObraDetailScreen(obra: obra, pestanaInicial: pestana),
        ),
      );

  prueba('usa el sueldo personal y registra ese total una sola vez', (t) async {
    await t.pumpWidget(montar());
    await t.pumpAndSettle();
    expect(find.text('\$1,000.00'), findsWidgets);
    expect(find.text('\$600.00'), findsNothing);

    await t.tap(find.text(boton));
    await t.pumpAndSettle();
    await t.tap(find.text('Registrar'));
    await t.pumpAndSettle();
    await t.tap(find.text(boton));
    await t.pumpAndSettle();
    expect(find.text('Registrar'), findsNothing,
        reason: 'la segunda vez ni pregunta: ya está registrada');

    final movs = (await t.runAsync(() => db.select(db.movimientos).get()))!;
    expect(movs.map((m) => m.monto), [1000]);
    expect(movs.single.nominaId, isNot(startsWith('nom_')));
  });

  prueba('quien se quitó de la obra a media semana sigue en la raya',
      (t) async {
    await t.runAsync(() => ColaboradorRepository(db).desvincular(o1, ana));
    await t.pumpWidget(montar());
    await t.pumpAndSettle();
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('\$1,000.00'), findsWidgets);
  });

  prueba('el resumen semanal abre sin pasar por Nómina, con quien ya salió',
      (t) async {
    await t.runAsync(() => ColaboradorRepository(db).desvincular(o1, ana));
    await t.pumpWidget(montar(pestana: PestanaObra.asistencia));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Resumen semanal'));
    // `.first` sobre Drift no termina con el reloj falso: necesita el real.
    for (var i = 0; i < 10; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('2.00 días'), findsOneWidget);
  });

  prueba('mientras los sueldos cargan no hay total ni botón', (t) async {
    final nunca = StreamController<Map<String, ColaboradorSueldoRow>>();
    addTearDown(nunca.close);
    await t.pumpWidget(montar(extra: [
      sueldosPorColaboradorProvider.overrideWith((ref) => nunca.stream),
    ]));
    // El círculo de carga no termina: `pumpAndSettle` esperaría para siempre.
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    expect(find.text(boton), findsNothing);
    expect(find.textContaining('\$'), findsNothing);
  });

  prueba('si los sueldos fallan lo dice, sin total ni botón', (t) async {
    await t.pumpWidget(montar(extra: [
      sueldosPorColaboradorProvider
          .overrideWith((ref) => Stream.error(StateError('sin sueldos'))),
    ]));
    await t.pumpAndSettle();
    expect(find.textContaining('No se pudo mostrar esto'), findsOneWidget);
    expect(find.text(boton), findsNothing);
    expect(find.textContaining('\$'), findsNothing);
  });

  prueba('quien no puede ver sueldos no ve la nómina', (t) async {
    await t.pumpWidget(montar(rol: 'colaborador'));
    await t.pumpAndSettle();
    expect(find.text('No tienes acceso a la nómina.'), findsOneWidget);
    expect(find.textContaining('\$'), findsNothing);
  });

  for (final (ancho, enLista) in [(360.0, true), (1000.0, false)]) {
    prueba('la semana de asistencia a $ancho dp es ${enLista ? 'lista' : 'tabla'}',
        (t) async {
      t.view.physicalSize = Size(ancho, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(montar(pestana: PestanaObra.asistencia));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      await t.tap(find.text('Semana'));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(t.takeException(), isNull);
      expect(find.byType(FilaSemana), enLista ? findsOneWidget : findsNothing);
      expect(find.byType(DataTable), enLista ? findsNothing : findsOneWidget);
      if (!enLista) return;

      expect(find.text('2 días'), findsOneWidget);
      await t.tap(find.text('Ana'));
      await t.pump();
      final lunes = find.bySemanticsLabel(RegExp(r'^lunes \d+: Completo'));
      expect(lunes, findsOneWidget);
      // Tocar un día abre el mismo diálogo que la celda de la tabla.
      await t.tap(lunes);
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Tres cuartos'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  for (final cuantas in [0, 1, 2]) {
    prueba('«Salida» abre y guarda con $cuantas cotizaciones en la obra',
        (t) async {
      await t.runAsync(() async {
        for (var i = 0; i < cuantas; i++) {
          await db.into(db.cotizaciones).insert(CotizacionesCompanion.insert(
              id: 'c$i', nombreProyecto: 'Casa $i', cliente: '', fecha: 0,
              obraId: const Value(o1)));
          await db.into(db.secciones).insert(SeccionesCompanion.insert(
              id: 's$i', cotizacionId: 'c$i', nombre: 'Muros'));
          await db.into(db.partidas).insert(PartidasCompanion.insert(
              id: 'p$i', seccionId: 's$i', descripcion: 'Muro de block',
              unidad: const Value('M2'), cantidad: 10, precioUnitario: 250));
        }
      });
      await t.pumpWidget(montar(
          pestana: PestanaObra.caja,
          extra: [textosPdfProvider.overrideWith(_SinTextos.new)]));
      await t.pumpAndSettle();
      await t.tap(find.text('Salida'));
      for (var i = 0; i < 15; i++) {
        await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(t.takeException(), isNull);
      expect(find.text('Nueva salida'), findsOneWidget);
      expect(find.text('Ligar a partida (opcional)'),
          cuantas == 0 ? findsNothing : findsOneWidget);

      await t.enterText(
          find.widgetWithText(TextFormField, 'Concepto o categoría'), 'Cemento');
      await t.enterText(find.widgetWithText(TextFormField, 'Monto'), '350');
      await t.ensureVisible(find.text('Guardar salida'));
      await t.pumpAndSettle();
      await t.tap(find.text('Guardar salida'));
      await t.pumpAndSettle();
      final movs = (await t.runAsync(() => db.select(db.movimientos).get()))!;
      expect(movs.map((m) => (m.tipo, m.monto)), [('SALIDA', 350.0)]);
    });
  }
}
