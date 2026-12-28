import 'package:constructorpro/core/db/app_database.dart';
import 'package:constructorpro/core/modulos/modulos.dart';
import 'package:constructorpro/core/modulos/modulos_provider.dart';
import 'package:constructorpro/core/settings/settings_provider.dart';
import 'package:constructorpro/core/sync/cloud_providers.dart';
import 'package:constructorpro/core/sync/cuenta_local.dart';
import 'package:constructorpro/core/sync/rol_provider.dart';
import 'package:constructorpro/core/theme/app_theme.dart';
import 'package:constructorpro/data/providers.dart';
import 'package:constructorpro/presentation/obras/obras_screen.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

class _Modulos extends ModulosNotifier {
  @override
  ModulosActivos build() => ModulosActivos.porDefecto;
}

class _Orden extends OrdenModoNotifier {
  @override
  Map<String, String> build() => const {};
}

/// El residente edita y archiva sus obras, pero no las elimina: la nube le
/// rechazaba la obra y le aceptaba borrar todo lo que tenía dentro.
void main() {
  setUpAll(() => initializeDateFormatting('es_MX'));

  late AppDatabase db;
  late SharedPreferences prefs;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await db.into(db.obras).insert(
        ObrasCompanion.insert(id: 'o1', nombre: 'Casa Norte', fechaInicio: 0));
  });

  Future<void> abrirMenu(WidgetTester t, String rol) async {
    await t.pumpWidget(ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
        currentUserProvider.overrideWithValue(const User(
            id: 'u1',
            appMetadata: {},
            userMetadata: {},
            aud: '',
            createdAt: '')),
        empresaIdProvider.overrideWithValue('emp-1'),
        rolUsuarioProvider.overrideWith((ref) async => rol),
        modulosProvider.overrideWith(_Modulos.new),
        ordenModoProvider.overrideWith(_Orden.new),
      ],
      child: MaterialApp(theme: AppTheme.light, home: const ObrasScreen()),
    ));
    await t.pumpAndSettle();
    await t.tap(find.descendant(
        of: find.ancestor(
            of: find.text('Casa Norte'), matching: find.byType(ListTile)),
        matching: find.byType(PopupMenuButton<String>)));
    await t.pumpAndSettle();
  }

  /// Sesión cerrada conservando los datos: lo que se borre sube al volver.
  bool puedeSinSesion() {
    final c = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      currentUserProvider.overrideWithValue(null),
      rolUsuarioProvider.overrideWithValue(const AsyncData<String?>(null)),
    ]);
    addTearDown(c.dispose);
    return c.read(puedeEliminarObraProvider);
  }

  test('sin sesión manda el último rol de la cuenta dueña de los datos',
      () async {
    addTearDown(() => db.close());
    expect(puedeSinSesion(), isTrue, reason: 'instalación sin cuenta');
    await prefs.setString(CuentaLocal.kDueno, 'emp-1');
    expect(puedeSinSesion(), isFalse, reason: 'con dueño y rol desconocido');
    await prefs.setString('rol_usuario', 'residente');
    expect(puedeSinSesion(), isFalse, reason: 'residente');
    await prefs.setString('rol_usuario', 'admin');
    expect(puedeSinSesion(), isTrue, reason: 'admin');
  });

  void prueba(String nombre, Future<void> Function(WidgetTester t) cuerpo) {
    testWidgets(nombre, (t) async {
      await cuerpo(t);
      await t.pumpWidget(const SizedBox());
      await t.pump(Duration.zero);
      await t.runAsync(() => db.close());
    });
  }

  prueba('el residente ve Editar y Archivar, no Eliminar', (t) async {
    await abrirMenu(t, 'residente');
    expect(find.text('Editar'), findsOneWidget);
    expect(find.text('Archivar'), findsOneWidget);
    expect(find.text('Eliminar'), findsNothing);
  });

  for (final rol in ['admin', 'supervisor']) {
    prueba('$rol sigue viendo Eliminar', (t) async {
      await abrirMenu(t, rol);
      expect(find.text('Eliminar'), findsOneWidget);
    });
  }
}
