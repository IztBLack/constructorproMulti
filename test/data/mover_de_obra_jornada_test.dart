import 'package:constructorpro/core/db/app_database.dart';
import 'package:constructorpro/data/repositories.dart';
import 'package:constructorpro/data/repositories_cuadrilla.dart';
import 'package:constructorpro/data/repositories_obra.dart';
import 'package:constructorpro/domain/logic/movimiento_colaborador_service.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mover a alguien de obra no puede dejar su jornada en las dos (se pagaría
/// doble), y marcar asistencia sobre una fila borrada tiene que revivirla.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final ayer = DateTime(2026, 12, 15).millisecondsSinceEpoch;
  final hoy = DateTime(2026, 12, 16).millisecondsSinceEpoch;

  late AppDatabase db;
  late AsistenciaRepository asistencias;
  late MovimientoColaboradorService mov;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    asistencias = AsistenciaRepository(db);
    mov = MovimientoColaboradorService(
      ColaboradorRepository(db),
      asistencias,
      db,
      CuadrillaRepository(db),
    );
  });
  tearDown(() => db.close());

  Future<void> fila(
    String obra,
    double fraccion, {
    int? fecha,
    int? deletedAt,
    String estado = 'synced',
  }) => db
      .into(db.asistencias)
      .insert(
        AsistenciasCompanion.insert(
          id: '$obra-${fecha ?? hoy}',
          colaboradorId: 'c1',
          obraId: obra,
          fecha: fecha ?? hoy,
          fraccion: fraccion,
          deletedAt: Value(deletedAt),
          syncStatus: Value(estado),
        ),
      );

  Future<Asistencia?> leer(String obra, {int? fecha}) =>
      (db.select(db.asistencias)..where(
            (t) => t.obraId.equals(obra) & t.fecha.equals(fecha ?? hoy),
          ))
          .getSingleOrNull();

  Future<void> mover(String destino, {double fraccionHoy = 1.0}) =>
      mov.moverAObra(
        obraOrigenId: 'o1',
        obraDestinoId: destino,
        colaboradorId: 'c1',
        fechaHoy: hoy,
        fraccionHoy: fraccionHoy,
      );

  group('mover a otra obra', () {
    test('la jornada pasa a destino y la de origen queda en 0, pendiente de '
        'subir; ayer no se toca', () async {
      await fila('o1', 1.0, fecha: ayer);
      await fila('o1', 1.0);

      await mover('o2');

      expect((await leer('o2'))!.fraccion, 1.0);
      expect((await leer('o1'))!.fraccion, 0.0);
      expect((await leer('o1'))!.syncStatus, 'pending');
      expect((await leer('o1', fecha: ayer))!.fraccion, 1.0);
      expect((await leer('o1', fecha: ayer))!.syncStatus, 'synced');
    });

    test('medio día en una tercera obra: se conserva y no pasa de 1', () async {
      await fila('o3', 0.5);
      await fila('o1', 0.5);

      await mover('o2', fraccionHoy: 0.5);

      expect((await leer('o1'))!.fraccion, 0.0);
      expect((await leer('o2'))!.fraccion, 0.5);
      expect((await leer('o3'))!.fraccion, 0.5);
    });

    test('sin marca en origen y con medio día en otra obra, en destino solo '
        'cabe medio; no se crea fila en origen', () async {
      await fila('o3', 0.5);

      await mover('o2');

      expect((await leer('o2'))!.fraccion, 0.5);
      expect(await leer('o1'), isNull);
    });

    test('destino ya tenía medio día: se suman las dos mitades', () async {
      await fila('o2', 0.5);
      await fila('o1', 0.5);

      await mover('o2', fraccionHoy: 0.5);

      expect((await leer('o2'))!.fraccion, 1.0);
      expect((await leer('o1'))!.fraccion, 0.0);
    });

    test('sin marca en origen no se pisa lo que destino ya tenía', () async {
      await fila('o2', 0.5);

      await mover('o2');

      expect((await leer('o2'))!.fraccion, 0.5);
    });

    test('el dato ya duplicado (1 y 1) queda en una sola jornada', () async {
      await fila('o2', 1.0);
      await fila('o1', 1.0);

      await mover('o2');

      expect((await leer('o2'))!.fraccion, 1.0);
      expect((await leer('o1'))!.fraccion, 0.0);
    });

    test('una fila borrada en origen o destino no cuenta', () async {
      await fila('o2', 0.5, deletedAt: 1);
      await fila('o1', 1.0, deletedAt: 1);

      await mover('o2');

      expect((await leer('o2'))!.fraccion, 1.0);
      expect((await leer('o2'))!.deletedAt, isNull);
      expect((await leer('o1'))!.fraccion, 1.0);
      expect((await leer('o1'))!.deletedAt, 1);
    });
  });

  group('setFraccion sobre una fila borrada', () {
    for (final estado in ['synced', 'skipped']) {
      test('la revive y queda pendiente de subir (estaba $estado)', () async {
        await fila('o1', 1.0, deletedAt: 1, estado: estado);

        await asistencias.setFraccion(
          obraId: 'o1',
          colaboradorId: 'c1',
          fecha: hoy,
          fraccion: 0.5,
        );

        final f = (await leer('o1'))!;
        expect(f.deletedAt, isNull);
        expect(f.fraccion, 0.5);
        expect(f.syncStatus, 'pending');
        final visibles = await asistencias.watchRango('o1', hoy, hoy).first;
        expect(visibles, hasLength(1));
      });
    }
  });
}
