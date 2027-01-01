import 'package:constructorpro/core/db/app_database.dart';
import 'package:constructorpro/data/repositories.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// A quién se le paga en una obra: los asignados y quien trabajó ahí en la
/// semana, aunque ya no esté asignado.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const inicio = 1000, fin = 2000;
  late AppDatabase db;
  late ColaboradorRepository repo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = ColaboradorRepository(db);
  });
  tearDown(() => db.close());

  Future<void> persona(String id,
          {String tipo = 'DIA', bool activo = true, int? borrada}) =>
      db.into(db.colaboradores).insert(ColaboradoresCompanion.insert(
          id: id,
          nombre: id,
          puestoId: 'p',
          tipoPago: tipo,
          activo: Value(activo),
          deletedAt: Value(borrada)));

  Future<void> asignar(String id, {String obra = 'o1', int? salida}) =>
      db.into(db.obraColaborador).insert(ObraColaboradorCompanion.insert(
          obraId: obra,
          colaboradorId: id,
          fechaIngreso: 0,
          fechaSalida: Value(salida)));

  Future<void> asistencia(String id,
          {String obra = 'o1',
          int fecha = 1500,
          double fraccion = 1,
          int? borrada}) =>
      db.into(db.asistencias).insert(AsistenciasCompanion.insert(
          id: 'a-$id-$obra-$fecha',
          colaboradorId: id,
          obraId: obra,
          fecha: fecha,
          fraccion: fraccion,
          deletedAt: Value(borrada)));

  Future<List<String>> nombres() async => [
        for (final c in await repo.watchParaNomina('o1', inicio, fin).first)
          c.nombre
      ];

  test('incluye a los asignados y a quien trabajó y ya salió, sin repetir',
      () async {
    await persona('asignado');
    await asignar('asignado');
    await asistencia('asignado');
    await persona('sin marcas');
    await asignar('sin marcas');
    await persona('salió');
    await asignar('salió', salida: 1600);
    await asistencia('salió');
    await persona('baja', activo: false);
    await asignar('baja');
    await asistencia('baja', fecha: inicio);
    await persona('destajista', tipo: 'DESTAJO');
    await asignar('destajista', salida: 1600);
    await db.into(db.destajos).insert(DestajosCompanion.insert(
        id: 'd1',
        colaboradorId: 'destajista',
        obraId: 'o1',
        fecha: fin,
        concepto: 'Muro',
        monto: 900));

    expect(await nombres(),
        unorderedEquals(['asignado', 'sin marcas', 'salió', 'baja', 'destajista']));
  });

  test('no incluye a quien no trabajó aquí en esas fechas', () async {
    for (final n in ['otra semana', 'otra obra', 'en cero', 'marca borrada']) {
      await persona(n);
      await asignar(n, salida: 1600);
    }
    await asistencia('otra semana', fecha: fin + 1);
    await asistencia('otra obra', obra: 'o2');
    await asistencia('en cero', fraccion: 0);
    await asistencia('marca borrada', borrada: 1);
    await persona('eliminado', borrada: 1);
    await asistencia('eliminado');
    await persona('baja sin marcas', activo: false);
    await asignar('baja sin marcas');

    expect(await nombres(), isEmpty);
  });

  test('se actualiza solo al marcar asistencia', () async {
    await persona('salió');
    await asignar('salió', salida: 1600);
    final vistas = repo
        .watchParaNomina('o1', inicio, fin)
        .map((l) => l.length);
    final esperado = expectLater(vistas, emitsInOrder([0, 1]));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await asistencia('salió');
    await esperado;
  });
}
