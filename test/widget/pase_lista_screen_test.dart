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
import 'package:constructorpro/data/repositories_cuadrilla.dart';
import 'package:constructorpro/data/repositories_obra.dart';
import 'package:constructorpro/presentation/asistencia/pase_lista_screen.dart';
import 'package:constructorpro/presentation/common/sync_status_action.dart';
import 'package:drift/drift.dart' show Value, Variable, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

/// Módulos fijos, como si el dueño los hubiera elegido en la web.
class _ModulosFijos extends ModulosNotifier {
  @override
  ModulosActivos build() => ModulosActivos(
        normalizarModulos(const ['equipo', 'cuadrillas']),
        FuenteModulos.servidor,
      );
}

/// El pase de lista con la base EN MEMORIA y sin nube. Lo que se comprueba es
/// lo que vive quien pasa lista en la obra: el vocabulario de los botones, que
/// "marcar a todos" se pueda deshacer y que cada fila diga si ya se guardó.
void main() {
  setUpAll(() async {
    await initializeDateFormatting('es_MX');
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  late AppDatabase db;
  late SharedPreferences prefs;
  late String ana;
  late String beto;
  final hoy = Semana.inicioDia(DateTime.now());

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await db.customSelect('SELECT 1').get();

    // Una obra con una cuadrilla de dos: Ana ya trae ½ de hoy, Beto nada.
    await db.into(db.obras).insert(ObrasCompanion.insert(
        id: 'obra-1', nombre: 'Casa Norte', fechaInicio: 0));
    final colabs = ColaboradorRepository(db);
    ana = await colabs.crearPorNombre(
        nombre: 'Ana', obraId: 'obra-1', empresaId: 'emp-1');
    beto = await colabs.crearPorNombre(
        nombre: 'Beto', obraId: 'obra-1', empresaId: 'emp-1');
    final cuadrillas = CuadrillaRepository(db);
    await cuadrillas.upsert(
        CuadrillasCompanion.insert(id: 'q1', nombre: 'Albañiles'));
    await cuadrillas.agregarMiembro(cuadrillaId: 'q1', colaboradorId: ana);
    await cuadrillas.agregarMiembro(cuadrillaId: 'q1', colaboradorId: beto);
    await AsistenciaRepository(db).setFraccion(
      obraId: 'obra-1',
      colaboradorId: ana,
      fecha: hoy,
      fraccion: 0.5,
      cuadrillaId: const Value('q1'),
    );
  });

  /// `testWidgets` que al final desmonta la pantalla y cierra la base (Drift
  /// cierra sus consultas vivas con un temporizador de cero).
  void prueba(String nombre, Future<void> Function(WidgetTester t) cuerpo) {
    testWidgets(nombre, (t) async {
      await cuerpo(t);
      await t.pumpWidget(const SizedBox());
      await t.pump(Duration.zero);
      await t.runAsync(() => db.close());
    });
  }

  final usuario = User(
    id: 'u-1',
    appMetadata: const {},
    userMetadata: const {},
    aud: 'authenticated',
    createdAt: '2026-01-01T00:00:00Z',
  );

  /// [conSesion] = hay cuenta y empresa, así que lo guardado SÍ subirá.
  Widget montar({bool conSesion = false, String rol = 'admin'}) => ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
          currentUserProvider.overrideWithValue(conSesion ? usuario : null),
          empresaIdProvider.overrideWithValue('emp-1'),
          rolUsuarioProvider.overrideWith((ref) async => rol),
          modulosProvider.overrideWith(_ModulosFijos.new),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const PaseListaScreen(),
        ),
      );

  Future<Map<String, double>> fracciones(WidgetTester t) async {
    final filas = await t.runAsync(() => (db.select(db.asistencias)
          ..where((a) => a.deletedAt.isNull()))
        .get());
    return {for (final a in filas!) a.colaboradorId: a.fraccion};
  }

  prueba('los botones usan el catálogo de la web y TalkBack lee el nombre',
      (t) async {
    await t.pumpWidget(montar());
    await t.pumpAndSettle();

    // Símbolo y nombre a la vista, en cada fila: nada de "F" ni de "✓".
    for (final s in ['·', '½', '¾', '1']) {
      expect(find.text(s), findsNWidgets(2));
    }
    expect(find.text('F'), findsNothing);
    expect(find.text('✓'), findsNothing);
    expect(find.bySemanticsLabel('Falta'), findsNWidgets(2));
    expect(find.bySemanticsLabel('Tres cuartos'), findsNWidgets(2));
    expect(find.bySemanticsLabel('Pase de lista de Ana'), findsOneWidget);
  });

  prueba('quien no tiene cuadrilla va bajo su propio título', (t) async {
    final carla = await t.runAsync(() => ColaboradorRepository(db)
        .crearPorNombre(nombre: 'Carla', obraId: 'obra-1', empresaId: 'emp-1'));
    await t.pumpWidget(montar());
    await t.pumpAndSettle();

    final titulo = find.text('Sin cuadrilla');
    expect(titulo, findsOneWidget);
    expect(t.getTopLeft(titulo).dy, greaterThan(t.getTopLeft(find.text('Beto')).dy));
    expect(t.getTopLeft(titulo).dy, lessThan(t.getTopLeft(find.text('Carla')).dy));

    await t.ensureVisible(find.text('Todos completo').last);
    await t.tap(find.text('Todos completo').last);
    await t.pumpAndSettle();
    expect(await fracciones(t), {ana: 0.5, carla: 1.0});
  });

  prueba('"marcar a todos completo" avisa a quién sobrescribió y se deshace',
      (t) async {
    await t.pumpWidget(montar());
    await t.pumpAndSettle();

    expect(find.text('Todos ✓'), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp('^Marcar a todos completo')),
      findsOneWidget,
    );

    await t.tap(find.text('Todos completo'));
    await t.pumpAndSettle();

    expect(await fracciones(t), {ana: 1.0, beto: 1.0});
    expect(find.textContaining('Día completo a 2 persona(s).'), findsOneWidget);
    expect(find.textContaining('1 tenía ½ o ¾ y se sobrescribió.'),
        findsOneWidget);

    await t.tap(find.text('Deshacer'));
    await t.pumpAndSettle();

    // Cada quien como estaba: Ana con su ½ y Beto sin marcar (no en falta).
    expect(await fracciones(t), {ana: 0.5});
    expect(find.text('2 trabajador(es) · 1 sin marcar'), findsOneWidget);
  });

  prueba('sin marcar no se ve como falta, y la falta sí se guarda', (t) async {
    await t.pumpWidget(montar());
    await t.pumpAndSettle();

    Set<double> prendidos(int fila) => t
        .widget<SegmentedButton<double>>(
            find.byType(SegmentedButton<double>).at(fila))
        .selected;
    expect(prendidos(0), {0.5});
    expect(prendidos(1), isEmpty);
    expect(find.text('2 trabajador(es) · 1 sin marcar'), findsOneWidget);
    expect(find.bySemanticsLabel('Pase de lista de Beto, sin marcar'),
        findsOneWidget);

    await t.tap(find.bySemanticsLabel('Falta').last);
    await t.pumpAndSettle();

    expect(prendidos(1), {0.0});
    expect(await fracciones(t), {ana: 0.5, beto: 0.0});
    expect(find.text('2 trabajador(es) · todos marcados'), findsOneWidget);
  });

  group('"Cambiar de cuadrilla" solo a quien el servidor deja escribir', () {
    for (final (rol, ve) in const [
      ('admin', true),
      ('supervisor', true),
      ('residente', false),
      ('colaborador', false),
      ('contador', false),
    ]) {
      prueba('$rol ${ve ? 'la ve' : 'no la ve'}', (t) async {
        await t.pumpWidget(montar(conSesion: true, rol: rol));
        await t.pumpAndSettle();

        await t.tap(find.byTooltip('Acciones').first);
        await t.pumpAndSettle();

        expect(find.text('Mover a otra obra'), findsOneWidget);
        expect(
          find.text('Cambiar de cuadrilla'),
          ve ? findsOneWidget : findsNothing,
        );
        await t.tapAt(Offset.zero);
        await t.pumpAndSettle();
      });
    }
  });

  prueba('si el permiso se pierde con el menú abierto, la acción no hace nada',
      (t) async {
    var rol = 'admin';
    await t.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
        currentUserProvider.overrideWithValue(usuario),
        empresaIdProvider.overrideWithValue('emp-1'),
        rolUsuarioProvider.overrideWith((ref) async => rol),
        modulosProvider.overrideWith(_ModulosFijos.new),
      ],
      child: MaterialApp(theme: AppTheme.light, home: const PaseListaScreen()),
    ));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Acciones').first);
    await t.pumpAndSettle();

    rol = 'colaborador';
    ProviderScope.containerOf(t.element(find.byType(PaseListaScreen)))
        .invalidate(rolUsuarioProvider);
    await t.pumpAndSettle();
    await t.tap(find.text('Cambiar de cuadrilla'));
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)));
    await t.pumpAndSettle();

    expect(find.textContaining('Cambiar a Ana a:'), findsNothing);
    expect(find.text('No hay otra cuadrilla en esta obra.'), findsNothing);
  });

  for (final (rol, pregunta) in const [('admin', true), ('residente', false)]) {
    prueba('al mover de obra, $rol ${pregunta ? 'puede' : 'no puede'} elegir '
        'cuadrilla en destino', (t) async {
      await t.runAsync(() async {
        await db.into(db.obras).insert(ObrasCompanion.insert(
            id: 'obra-2', nombre: 'Casa Sur', fechaInicio: 0));
        final cuadrillas = CuadrillaRepository(db);
        await cuadrillas.upsert(
            CuadrillasCompanion.insert(id: 'q2', nombre: 'Fierreros'));
        await cuadrillas.asignarAObra(cuadrillaId: 'q2', obraId: 'obra-2');
      });
      await t.pumpWidget(montar(conSesion: true, rol: rol));
      await t.pumpAndSettle();

      await t.tap(find.byTooltip('Acciones').first);
      await t.pumpAndSettle();
      await t.tap(find.text('Mover a otra obra'));
      await t.pumpAndSettle();
      await t.tap(find.text('Casa Sur').last);
      await t.pumpAndSettle();
      // La consulta de cuadrillas del destino necesita tiempo real.
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)));
      await t.pumpAndSettle();

      expect(find.textContaining('a una cuadrilla de esta obra'),
          pregunta ? findsOneWidget : findsNothing);
      if (pregunta) {
        await t.tap(find.text('No, solo mover'));
        await t.pumpAndSettle();
      }
      // Con o sin pregunta, el movimiento sí ocurre.
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)));
      await t.pumpAndSettle();
      final filas = await t.runAsync(() => db.select(db.asistencias).get());
      expect({for (final a in filas!) if (a.colaboradorId == ana) a.obraId: a.fraccion},
          {'obra-1': 0.0, 'obra-2': 0.5});
    });
  }

  group('la fila dice si ya se guardó (U3)', () {
    /// Como si el sync ya hubiera subido la asistencia de [colaboradorId].
    Future<void> subir(WidgetTester t, String colaboradorId) async {
      await t.runAsync(() => db.customUpdate(
            "UPDATE asistencias SET sync_status = 'synced' "
            'WHERE colaborador_id = ?',
            variables: [Variable(colaboradorId)],
            updates: {db.asistencias},
          ));
      await t.pumpAndSettle();
    }

    prueba('lo pendiente dice "Guardado en el teléfono · se sube después" '
        'y, al subir, "Subido"', (t) async {
      await t.pumpWidget(montar(conSesion: true));
      await t.pumpAndSettle();

      // El indicador de sync está en la barra, como en las demás pantallas.
      expect(find.byType(SyncStatusAction), findsOneWidget);
      // Ana trae su ½ sin subir; Beto todavía no tiene registro.
      const pendiente = 'Guardado en el teléfono · se sube después';
      expect(find.text(pendiente), findsOneWidget);

      await t.tap(find.bySemanticsLabel('Tres cuartos').last);
      await t.pumpAndSettle();
      expect(find.text(pendiente), findsNWidgets(2));

      // Lo que ya estaba subido y no se tocó no dice nada (sería ruido);
      // lo que se marcó en esta visita confirma que ya llegó.
      await subir(t, ana);
      await subir(t, beto);
      expect(find.text(pendiente), findsNothing);
      expect(find.text('Subido'), findsOneWidget);
    });

    prueba('sin cuenta no promete que se sube', (t) async {
      await t.pumpWidget(montar());
      await t.pumpAndSettle();

      expect(find.text('Guardado en el teléfono'), findsOneWidget);
      expect(find.textContaining('se sube después'), findsNothing);
    });
  });
}
