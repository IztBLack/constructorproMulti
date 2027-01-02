import 'package:constructorpro/core/db/app_database.dart';
import 'package:constructorpro/data/demo_data.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// «Cargar datos de ejemplo» vacía tablas: solo puede correr sobre un teléfono
/// sin nada capturado.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('con algo capturado no toca nada', () async {
    await db.into(db.obras).insert(ObrasCompanion.insert(
        id: 'mia', nombre: 'Mi obra', fechaInicio: 0));
    expect(await DemoData.generar(db), isFalse);
    expect((await db.select(db.obras).get()).single.nombre, 'Mi obra');
    expect(await db.select(db.colaboradores).get(), isEmpty);
  });

  test('en un teléfono vacío carga los ejemplos, una sola vez', () async {
    expect(await DemoData.generar(db), isTrue);
    expect(await db.select(db.obras).get(), isNotEmpty);
    expect(await DemoData.generar(db), isFalse);
  });
}
