import 'package:constructorpro/core/db/app_database.dart';
import 'package:constructorpro/core/settings/settings_provider.dart';
import 'package:constructorpro/core/sync/cloud_providers.dart';
import 'package:constructorpro/core/theme/app_theme.dart';
import 'package:constructorpro/data/providers.dart';
import 'package:constructorpro/presentation/configuraciones/borrar_datos_screen.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

/// «Borrar datos del teléfono» avisa también de lo que el sync apartó.
void main() {
  late AppDatabase db;
  // Se abre aquí y no dentro de `testWidgets`: sembrar la base lee un asset, y
  // con el reloj falso de la prueba esa lectura no termina nunca.
  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    await db.customSelect('SELECT 1').get();
  });

  Future<void> montar(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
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
      ],
      child: MaterialApp(
          theme: AppTheme.light, home: const BorrarDatosScreen()),
    ));
    await t.pumpAndSettle();
  }

  Future<void> cerrar(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(Duration.zero);
    await t.runAsync(() => db.close());
  }

  testWidgets('cuenta una salida de caja que nunca pudo subir', (t) async {
    await db.into(db.movimientos).insert(MovimientosCompanion.insert(
        id: 'm1',
        obraId: 'o1',
        fecha: 0,
        tipo: 'SALIDA',
        categoria: 'NOMINA',
        concepto: 'Nómina',
        monto: 100,
        metodoPago: 'Efectivo',
        syncStatus: const Value('skipped')));
    await montar(t);
    expect(find.textContaining('tienes 1 cambio(s) que todavía no suben'),
        findsOneWidget);
    await cerrar(t);
  });

  testWidgets('con todo en la nube no hay advertencia', (t) async {
    await montar(t);
    expect(find.textContaining('Ojo'), findsNothing);
    await cerrar(t);
  });
}
