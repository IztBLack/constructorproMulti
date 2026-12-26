import 'package:constructorpro/core/db/app_database.dart';
import 'package:constructorpro/core/format/format.dart';
import 'package:constructorpro/data/nomina_en_caja.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:uuid/uuid.dart';

/// «Registrar nómina en caja»: antes guardaba `nomina_id = 'nom_…'`, que no es
/// un UUID, y esas salidas nunca subían a la nube.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('es_MX'));

  const o1 = '00000000-0000-4000-8000-000000000001';
  const o2 = '00000000-0000-4000-8000-000000000002';
  final lunes = Semana.inicioSemana(DateTime(2026, 12, 16));
  final lunesSiguiente = Semana.inicioSemana(DateTime(2026, 12, 23));

  late AppDatabase db;
  late NominaEnCaja caja;
  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    caja = NominaEnCaja(db);
  });
  tearDown(() => db.close());

  Future<void> salida(String id,
          {String? nominaId,
          String concepto = 'Otra cosa',
          String estado = 'skipped',
          int? borrada}) =>
      db.into(db.movimientos).insert(MovimientosCompanion.insert(
          id: id,
          obraId: o1,
          fecha: lunes,
          tipo: 'SALIDA',
          categoria: 'NOMINA',
          concepto: concepto,
          monto: 100,
          metodoPago: 'Efectivo',
          nominaId: Value(nominaId),
          deletedAt: Value(borrada),
          syncStatus: Value(estado)));

  Future<Movimiento> mov(String id) =>
      (db.select(db.movimientos)..where((t) => t.id.equals(id))).getSingle();

  final viejo = 'nom_${lunes}_$o1';

  test('el id es un UUID, fijo por semana y obra', () {
    final id = NominaEnCaja.idDeSemana(lunes, o1);
    expect(Uuid.isValidUUID(fromString: id), isTrue);
    expect(NominaEnCaja.idDeSemana(lunes, o1), id);
    expect(NominaEnCaja.idDeSemana(lunes, o2), isNot(id));
    expect(NominaEnCaja.idDeSemana(lunesSiguiente, o1), isNot(id));
  });

  test('el concepto es el mismo texto que escribe la web', () {
    expect(NominaEnCaja.conceptoDeSemana(lunes),
        'Nómina 14 dic 2026 – 20 dic 2026');
  });

  group('no registra dos veces la semana', () {
    Future<bool> registrar({String obra = o1, int? semana}) => caja.registrar(
        obraId: obra, lunes: semana ?? lunes, total: 100);

    test('ya registrada con esta versión', () async {
      expect(await registrar(), isTrue);
      expect(await registrar(), isFalse);
      expect(await registrar(obra: o2), isTrue);
      expect(await registrar(semana: lunesSiguiente), isTrue);
      expect(await db.select(db.movimientos).get(), hasLength(3));
    });

    test('ya registrada con el id viejo', () async {
      await salida('m1', nominaId: viejo);
      expect(await registrar(), isFalse);
    });

    test('ya registrada en la web: sin nomina_id, mismo concepto', () async {
      await salida('m1',
          concepto: NominaEnCaja.conceptoDeSemana(lunes), estado: 'synced');
      expect(await registrar(), isFalse);
    });

    test('si la anterior se borró, se puede volver a registrar', () async {
      await salida('m1', nominaId: viejo, borrada: 1);
      expect(await registrar(), isTrue);
    });
  });

  group('reparar las que nunca subieron', () {
    test('pasan a un id válido y vuelven a pending; la segunda pasada no hace '
        'nada', () async {
      await salida('m1', nominaId: viejo);
      expect(await caja.repararIdsViejos(), 1);
      final m = await mov('m1');
      expect((m.nominaId, m.syncStatus, m.monto),
          (NominaEnCaja.idDeSemana(lunes, o1), 'pending', 100));
      expect(await caja.repararIdsViejos(), 0);
    });

    test('la que también está en la web no se sube dos veces, y se recoge si '
        'alguien borra la otra', () async {
      await salida('web',
          concepto: NominaEnCaja.conceptoDeSemana(lunes), estado: 'synced');
      await salida('m1', nominaId: viejo);
      expect(await caja.repararIdsViejos(), 0);
      expect((await mov('m1')).syncStatus, 'skipped');
      // La caja lo avisa en la que no subió, no en la de la web.
      final movs = await db.select(db.movimientos).get();
      expect(movs.where((m) => NominaEnCaja.esRepetida(m, movs)).map((m) => m.id),
          ['m1']);
      expect((await mov('m1')).deletedAt, isNull, reason: 'no se borra nada');

      await db.customStatement(
          "UPDATE movimientos SET deleted_at = 1 WHERE id = 'web'");
      expect(await caja.repararIdsViejos(), 1);
    });

    test('dos de la misma semana en el teléfono: sube una', () async {
      await salida('m1', nominaId: viejo);
      await salida('m2', nominaId: viejo);
      expect(await caja.repararIdsViejos(), 1);
      expect((await mov('m1')).syncStatus, 'pending');
      expect((await mov('m2')).syncStatus, 'skipped');
    });

    test('no toca otros movimientos ni las borradas', () async {
      await salida('web', estado: 'synced');
      await salida('m1', nominaId: viejo, borrada: 1);
      expect(await caja.repararIdsViejos(), 0);
      expect((await mov('web')).syncStatus, 'synced');
    });
  });
}
