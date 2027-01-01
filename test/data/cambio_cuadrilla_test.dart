import 'package:constructorpro/core/db/app_database.dart';
import 'package:constructorpro/data/repositories.dart';
import 'package:constructorpro/data/repositories_cuadrilla.dart';
import 'package:constructorpro/data/repositories_obra.dart';
import 'package:constructorpro/domain/logic/cambio_cuadrilla_service.dart';
import 'package:constructorpro/domain/logic/movimiento_colaborador_service.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

/// Cambio permanente de cuadrilla desde el pase de lista: membresía, etiqueta
/// de asistencias (día del pase y días previos de la semana), jefe y sync.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Semana fija: lun 14, mar 15, MIÉ 16 (día del pase) de dic 2026.
  final lunes = DateTime(2026, 12, 14).millisecondsSinceEpoch;
  final martes = DateTime(2026, 12, 15).millisecondsSinceEpoch;
  final miercoles = DateTime(2026, 12, 16).millisecondsSinceEpoch;
  final jueves = DateTime(2026, 12, 17).millisecondsSinceEpoch;
  final viernes = DateTime(2026, 12, 18).millisecondsSinceEpoch;
  final domingoPrevio = DateTime(2026, 12, 13).millisecondsSinceEpoch;

  late AppDatabase db;
  late CuadrillaRepository repo;
  late CambioCuadrillaService svc;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = CuadrillaRepository(db);
    svc = CambioCuadrillaService(db, repo);
    await db
        .into(db.colaboradores)
        .insert(
          ColaboradoresCompanion.insert(
            id: 'c1',
            nombre: 'Pedro',
            puestoId: 'p1',
            tipoPago: 'DIA',
          ),
        );
    for (final o in ['o1', 'o2']) {
      await db
          .into(db.obras)
          .insert(ObrasCompanion.insert(id: o, nombre: o, fechaInicio: 0));
    }
    for (final q in ['qA', 'qB', 'qC']) {
      await repo.upsert(
        CuadrillasCompanion(
          id: Value(q),
          nombre: Value(q),
          especialidad: const Value('X'),
        ),
      );
    }
  });
  tearDown(() => db.close());

  Future<void> asistencia(
    String id,
    String obra,
    int fecha,
    String? cuad, {
    double fraccion = 1.0,
    int? deletedAt,
  }) async {
    await db
        .into(db.asistencias)
        .insert(
          AsistenciasCompanion.insert(
            id: id,
            colaboradorId: 'c1',
            obraId: obra,
            fecha: fecha,
            fraccion: fraccion,
            cuadrillaId: Value(cuad),
            deletedAt: Value(deletedAt),
          ),
        );
  }

  Future<Asistencia> fila(String id) =>
      (db.select(db.asistencias)..where((t) => t.id.equals(id))).getSingle();

  Future<List<CuadrillaMiembroData>> vigentes() => (db.select(
    db.cuadrillaMiembro,
  )..where((t) => t.fechaSalida.isNull() & t.deletedAt.isNull())).get();

  Future<ResultadoCambioCuadrilla> cambiar(
    DiasPrevios d, {
    String? origen = 'qA',
    int? dia,
  }) => svc.cambiarDeCuadrilla(
    colaboradorId: 'c1',
    obraId: 'o1',
    cuadrillaOrigenId: origen,
    cuadrillaDestinoId: 'qB',
    fechaDia: dia ?? miercoles,
    diasPrevios: d,
  );

  test(
    'cambio simple: cierra origen con fechaSalida y queda vigente en destino',
    () async {
      await repo.agregarMiembro(cuadrillaId: 'qA', colaboradorId: 'c1');
      await cambiar(DiasPrevios.seQuedan);

      final v = await vigentes();
      expect(v.map((m) => m.cuadrillaId), ['qB']);
      final viejo = await (db.select(
        db.cuadrillaMiembro,
      )..where((t) => t.cuadrillaId.equals('qA'))).getSingle();
      expect(viejo.fechaSalida, isNotNull);
    },
  );

  test('el día del pase se re-etiqueta a la destino', () async {
    await repo.agregarMiembro(cuadrillaId: 'qA', colaboradorId: 'c1');
    await asistencia('hoy', 'o1', miercoles, 'qA', fraccion: 0.5);
    await cambiar(DiasPrevios.seQuedan);
    final h = await fila('hoy');
    expect(h.cuadrillaId, 'qB');
    expect(h.fraccion, 0.5);
  });

  test('seQuedan deja lunes/martes en la cuadrilla de origen', () async {
    await repo.agregarMiembro(cuadrillaId: 'qA', colaboradorId: 'c1');
    await asistencia('lun', 'o1', lunes, 'qA');
    await asistencia('mar', 'o1', martes, 'qA');
    final r = await cambiar(DiasPrevios.seQuedan);
    expect((await fila('lun')).cuadrillaId, 'qA');
    expect((await fila('mar')).cuadrillaId, 'qA');
    expect(r.diasReetiquetados, 0);
  });

  test('pasanANueva mueve lunes/martes y respeta lo demás', () async {
    await repo.agregarMiembro(cuadrillaId: 'qA', colaboradorId: 'c1');
    await asistencia('lun', 'o1', lunes, 'qA', fraccion: 0.5);
    await asistencia('mar', 'o1', martes, 'qA');
    await asistencia('semPrev', 'o1', domingoPrevio, 'qA');
    await asistencia('otraObra', 'o2', martes, 'qA');
    await asistencia('borrada', 'o1', miercoles, 'qA', deletedAt: 1);
    await asistencia('otraCuad', 'o1', jueves, 'qC');

    final r = await cambiar(DiasPrevios.pasanANueva, dia: viernes);

    expect(r.diasReetiquetados, 2);
    expect((await fila('lun')).cuadrillaId, 'qB');
    expect((await fila('lun')).fraccion, 0.5); // jornada intacta
    expect((await fila('mar')).cuadrillaId, 'qB');
    expect((await fila('semPrev')).cuadrillaId, 'qA');
    expect((await fila('otraObra')).cuadrillaId, 'qA');
    expect((await fila('borrada')).cuadrillaId, 'qA');
    expect((await fila('otraCuad')).cuadrillaId, 'qC');
    // Nada se borra.
    expect((await db.select(db.asistencias).get()).length, 6);
  });

  test('si era jefe del origen, se limpia y se reporta', () async {
    await repo.agregarMiembro(cuadrillaId: 'qA', colaboradorId: 'c1');
    await repo.setJefe('qA', 'c1');
    final r = await cambiar(DiasPrevios.seQuedan);
    expect(r.cuadrillasSinJefe, ['qA']);
    final q = await (db.select(
      db.cuadrillas,
    )..where((t) => t.id.equals('qA'))).getSingle();
    expect(q.jefeColaboradorId, isNull);
  });

  test('si no era jefe, no se reporta ni se toca al jefe', () async {
    await db
        .into(db.colaboradores)
        .insert(
          ColaboradoresCompanion.insert(
            id: 'c2',
            nombre: 'Luis',
            puestoId: 'p1',
            tipoPago: 'DIA',
          ),
        );
    await repo.agregarMiembro(cuadrillaId: 'qA', colaboradorId: 'c1');
    await repo.agregarMiembro(cuadrillaId: 'qA', colaboradorId: 'c2');
    await repo.setJefe('qA', 'c2');
    final r = await cambiar(DiasPrevios.seQuedan);
    expect(r.cuadrillasSinJefe, isEmpty);
    final q = await (db.select(
      db.cuadrillas,
    )..where((t) => t.id.equals('qA'))).getSingle();
    expect(q.jefeColaboradorId, 'c2');
  });

  test(
    'jefe de varias cuadrillas vigentes: se avisa de TODAS las que deja',
    () async {
      // Datos viejos: vigente en qA y qC, jefe de las dos.
      await repo.agregarMiembro(cuadrillaId: 'qA', colaboradorId: 'c1');
      await repo.agregarMiembro(cuadrillaId: 'qC', colaboradorId: 'c1');
      await repo.setJefe('qA', 'c1');
      await repo.setJefe('qC', 'c1');
      final r = await cambiar(DiasPrevios.seQuedan);
      expect(r.cuadrillasSinJefe.toSet(), {'qA', 'qC'});
    },
  );

  test(
    'origen null: sin membresía que cerrar; etiqueta solo filas sin cuadrilla',
    () async {
      await asistencia('lun', 'o1', lunes, null);
      await asistencia('mar', 'o1', martes, 'qC');
      final r = await cambiar(DiasPrevios.pasanANueva, origen: null);
      expect(r.cuadrillasSinJefe, isEmpty);
      expect(r.diasReetiquetados, 1);
      expect((await fila('lun')).cuadrillaId, 'qB');
      expect((await fila('mar')).cuadrillaId, 'qC');
      expect((await vigentes()).map((m) => m.cuadrillaId), ['qB']);
    },
  );

  test('destino == origen lanza ArgumentError', () async {
    expect(
      () => svc.cambiarDeCuadrilla(
        colaboradorId: 'c1',
        obraId: 'o1',
        cuadrillaOrigenId: 'qB',
        cuadrillaDestinoId: 'qB',
        fechaDia: miercoles,
        diasPrevios: DiasPrevios.seQuedan,
      ),
      throwsArgumentError,
    );
  });

  test(
    'contarDiasPrevios cuenta solo lunes..día anterior, esa obra y etiqueta',
    () async {
      await asistencia('lun', 'o1', lunes, 'qA');
      await asistencia('mar', 'o1', martes, 'qA');
      await asistencia('hoy', 'o1', viernes, 'qA');
      await asistencia('semPrev', 'o1', domingoPrevio, 'qA');
      await asistencia('otraObra', 'o2', lunes, 'qA');
      await asistencia('borrada', 'o1', miercoles, 'qA', deletedAt: 1);
      await asistencia('otraCuad', 'o1', jueves, 'qC');
      Future<int> contar(String? o, int f) => svc.contarDiasPrevios(
        colaboradorId: 'c1',
        obraId: 'o1',
        cuadrillaOrigenId: o,
        fechaDia: f,
      );
      expect(await contar('qA', viernes), 2);
      expect(await contar('qA', lunes), 0); // lunes: no hay previos
      expect(await contar(null, viernes), 0);
    },
  );

  test(
    'reemplazarMembresia cierra varias vigentes y revive una antigua',
    () async {
      await repo.agregarMiembro(cuadrillaId: 'qA', colaboradorId: 'c1');
      await repo.agregarMiembro(cuadrillaId: 'qC', colaboradorId: 'c1');
      await repo.setJefe('qC', 'c1');
      await repo.agregarMiembro(cuadrillaId: 'qB', colaboradorId: 'c1');
      await repo.quitarMiembro('qB', 'c1'); // membresía antigua en destino

      final sinJefe = await repo.reemplazarMembresia(
        colaboradorId: 'c1',
        cuadrillaDestinoId: 'qB',
      );

      expect(sinJefe, ['qC']);
      expect((await vigentes()).map((m) => m.cuadrillaId), ['qB']);
      final filas = await db.select(db.cuadrillaMiembro).get();
      expect(filas.length, 3); // se revivió la fila, no se duplicó
    },
  );

  test('las ediciones quedan pending para el sync', () async {
    await repo.agregarMiembro(cuadrillaId: 'qA', colaboradorId: 'c1');
    await repo.setJefe('qA', 'c1');
    await asistencia('lun', 'o1', lunes, 'qA');
    await asistencia('hoy', 'o1', miercoles, 'qA');
    for (final t in ['asistencias', 'cuadrilla_miembro', 'cuadrillas']) {
      await db.customStatement("UPDATE $t SET sync_status = 'synced'");
    }

    await cambiar(DiasPrevios.pasanANueva);

    Future<String> estado(String t, String where) async =>
        (await db
                .customSelect('SELECT sync_status s FROM $t WHERE $where')
                .getSingle())
            .read<String>('s');
    expect(await estado('asistencias', "id = 'lun'"), 'pending');
    expect(await estado('asistencias', "id = 'hoy'"), 'pending');
    expect(await estado('cuadrilla_miembro', "cuadrilla_id = 'qA'"), 'pending');
    expect(await estado('cuadrillas', "id = 'qA'"), 'pending');
  });

  group('mover a otra obra', () {
    late MovimientoColaboradorService mov;
    setUp(() {
      mov = MovimientoColaboradorService(
          ColaboradorRepository(db), AsistenciaRepository(db), db, repo);
    });

    test('con cuadrilla elegida: deja la anterior, avisa del jefe y la '
        'asistencia de hoy en destino nace etiquetada', () async {
      await repo.agregarMiembro(cuadrillaId: 'qA', colaboradorId: 'c1');
      await repo.setJefe('qA', 'c1');
      final sinJefe = await mov.moverAObra(
          obraOrigenId: 'o1',
          obraDestinoId: 'o2',
          colaboradorId: 'c1',
          fechaHoy: miercoles,
          cuadrillaDestinoId: 'qB');
      expect(sinJefe, ['qA']);
      expect((await vigentes()).map((m) => m.cuadrillaId), ['qB']);
      final hoy = await (db.select(db.asistencias)
            ..where((t) => t.obraId.equals('o2') & t.fecha.equals(miercoles)))
          .getSingle();
      expect(hoy.cuadrillaId, 'qB');
    });

    test('"No, solo mover": conserva su cuadrilla', () async {
      await repo.agregarMiembro(cuadrillaId: 'qA', colaboradorId: 'c1');
      final sinJefe = await mov.moverAObra(
          obraOrigenId: 'o1',
          obraDestinoId: 'o2', colaboradorId: 'c1', fechaHoy: miercoles);
      expect(sinJefe, isEmpty);
      expect((await vigentes()).map((m) => m.cuadrillaId), ['qA']);
    });
  });
}
