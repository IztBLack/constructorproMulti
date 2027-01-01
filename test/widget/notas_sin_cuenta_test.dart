import 'package:constructorpro/core/db/app_database.dart';
import 'package:constructorpro/core/settings/settings_provider.dart';
import 'package:constructorpro/core/sync/cloud_providers.dart';
import 'package:constructorpro/core/theme/app_theme.dart';
import 'package:constructorpro/data/providers.dart';
import 'package:constructorpro/data/repositories_nota_obra.dart';
import 'package:constructorpro/domain/logic/notas_obra_calculo.dart';
import 'package:constructorpro/presentation/notas/nota_obra_detail_screen.dart';
import 'package:constructorpro/presentation/notas/notas_obra_screen.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Una nota escrita sin cuenta se guarda en el teléfono y, al vincular la
/// empresa, queda lista para subir. Antes se pedía la sesión al final y lo
/// escrito se perdía.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting('es_MX');
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    SharedPreferences.setMockInitialValues({});
    // Sin sesión y contra un puerto muerto: nada sale de la máquina.
    await Supabase.initialize(
        url: 'http://127.0.0.1:9',
        publishableKey: 'x',
        debug: false,
        authOptions: const FlutterAuthClientOptions(
            localStorage: EmptyLocalStorage(), detectSessionInUri: false));
  });

  /// El esqueleto de carga se anima sin fin y la base contesta en tiempo real:
  /// `pumpAndSettle` no sirve, se avanza a pasos.
  Future<void> esperar(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('crear una nota sin cuenta la guarda y abre su captura',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await t.runAsync(() => db.into(db.obras).insert(ObrasCompanion.insert(
        id: 'obra-1', nombre: 'Casa Norte', fechaInicio: 0)));

    await t.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
        currentUserProvider.overrideWithValue(null),
        empresaIdProvider.overrideWithValue(null),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const NotasObraScreen(obraId: 'obra-1', obraNombre: 'Casa Norte'),
      ),
    ));
    await esperar(t);
    await t.tap(find.text('Nueva nota'));
    await esperar(t);
    await t.enterText(
        find.widgetWithText(TextFormField, 'Título (opcional)'), 'Barda');
    await t.tap(find.text('Crear y capturar'));
    await esperar(t);

    expect(find.byType(NotaObraDetailScreen), findsOneWidget);
    final notas = await t.runAsync(() => db.select(db.notaObra).get());
    expect(notas!.single.titulo, 'Barda');
    expect(notas.single.empresaId, '');

    await t.pumpWidget(const SizedBox());
    await t.pump(Duration.zero);
    await t.runAsync(() => db.close());
  });

  test('al vincular la empresa, nota y renglones quedan por subir', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final repo = NotaObraRepository(db);
    final id = await repo.crear(obraId: 'obra-1', empresaId: '', orden: 1);
    await repo.agregarRenglon(
        notaId: id,
        empresaId: '',
        tipo: TipoRenglon.values.first,
        etiqueta: 'Trato',
        monto: 1500,
        orden: 1);

    await db.sellarEmpresaId('emp-1');

    final nota = await db.select(db.notaObra).getSingle();
    final renglon = await db.select(db.notaObraRenglon).getSingle();
    expect((nota.empresaId, nota.syncStatus), ('emp-1', 'pending'));
    expect((renglon.empresaId, renglon.syncStatus), ('emp-1', 'pending'));
    await db.close();
  });
}
