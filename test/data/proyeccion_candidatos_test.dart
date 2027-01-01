import 'dart:async';

import 'package:constructorpro/core/db/app_database.dart';
import 'package:constructorpro/core/settings/settings_provider.dart';
import 'package:constructorpro/core/sync/rol_provider.dart';
import 'package:constructorpro/data/providers.dart';
import 'package:constructorpro/presentation/nomina/proyeccion_controller.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('quien está dado de baja no sale para agregarse a la proyección',
      () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    for (final (id, activo) in [('ana', true), ('beto', false)]) {
      await db.into(db.colaboradores).insert(ColaboradoresCompanion.insert(
          id: id,
          nombre: id,
          puestoId: '',
          tipoPago: 'DIA',
          activo: Value(activo)));
    }
    final c = ProviderContainer(overrides: [
      databaseProvider.overrideWithValue(db),
      sharedPreferencesProvider.overrideWithValue(prefs),
      rolUsuarioProvider.overrideWith((ref) async => 'admin'),
    ]);
    addTearDown(c.dispose);

    final listo = Completer<List<String>>();
    c.listen(proyeccionVistaProvider, (_, v) {
      if (v.candidatos.isNotEmpty && !listo.isCompleted) {
        listo.complete([for (final x in v.candidatos) x.id]);
      }
    }, fireImmediately: true);
    expect(await listo.future.timeout(const Duration(seconds: 10)), ['ana']);
  });
}
