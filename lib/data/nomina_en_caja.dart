import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../core/db/app_database.dart';
import '../core/format/format.dart';
import 'repositories_obra.dart';

/// La nómina semanal registrada como UNA salida de caja.
///
/// `movimientos.nomina_id` es `uuid` sin FK en el servidor (0002): solo sirve
/// para reconocer la semana. La web lo deja en NULL y reconoce la semana por el
/// CONCEPTO («Nómina 14 dic 2026 – 20 dic 2026»), así que aquí se miran las dos
/// cosas.
class NominaEnCaja {
  NominaEnCaja(this.db);

  final AppDatabase db;

  static const _uuid = Uuid();

  /// `nom_<lunes en ms>_<obraId>`: lo que guardaba la app hasta la 1.10. No es
  /// un UUID, y por eso esas filas nunca subieron.
  static final _viejo = RegExp(r'^nom_(\d+)_');

  /// UUID v5 de (lunes, obra): el mismo en cualquier teléfono. Usa la fecha y
  /// no los milisegundos, que cambian con la zona horaria.
  static String idDeSemana(int lunes, String obraId) {
    final d = DateTime.fromMillisecondsSinceEpoch(lunes);
    return _uuid.v5(Namespace.url.value,
        'constructorpro:nomina:${d.year}-${d.month}-${d.day}:$obraId');
  }

  /// El mismo texto que escribe la web (`registrarNominaEnCajaAction`): es su
  /// única seña para no registrar dos veces la semana.
  static String conceptoDeSemana(int lunes) =>
      'Nómina ${Fmt.date(lunes)} – ${Fmt.date(Semana.finSemana(lunes))}';

  static int? _lunesDeIdViejo(String? nominaId) {
    final ms = _viejo.firstMatch(nominaId ?? '')?.group(1);
    return ms == null ? null : int.tryParse(ms);
  }

  static bool _esDeLaSemana(Movimiento m, int lunes) {
    final idSemana = idDeSemana(lunes, m.obraId);
    if (m.nominaId == idSemana) return true;
    final lunesViejo = _lunesDeIdViejo(m.nominaId);
    if (lunesViejo != null && idDeSemana(lunesViejo, m.obraId) == idSemana) {
      return true;
    }
    return m.concepto.trim() == conceptoDeSemana(lunes);
  }

  /// ¿[m] es una nómina con id viejo cuya semana ya tiene otra salida entre
  /// [vivas] (los movimientos sin borrar de su obra)? Dos viejas de la misma
  /// semana no cuentan entre sí: al reparar la primera, ya es la otra salida
  /// de la segunda.
  static bool esRepetida(Movimiento m, Iterable<Movimiento> vivas) {
    final lunes = _lunesDeIdViejo(m.nominaId);
    return lunes != null &&
        vivas.any((o) =>
            o.id != m.id &&
            o.tipo == 'SALIDA' &&
            o.categoria == 'NOMINA' &&
            _lunesDeIdViejo(o.nominaId) == null &&
            _esDeLaSemana(o, lunes));
  }

  Future<List<Movimiento>> _nominasVivas(String obraId) =>
      (db.select(db.movimientos)
            ..where((t) =>
                t.obraId.equals(obraId) &
                t.tipo.equals('SALIDA') &
                t.categoria.equals('NOMINA') &
                t.deletedAt.isNull()))
          .get();

  /// ¿Esta semana ya tiene su salida en la caja de la obra? Cuenta lo del
  /// teléfono y lo que ya bajó de la web.
  Future<bool> yaRegistrada(String obraId, int lunes) async =>
      (await _nominasVivas(obraId)).any((m) => _esDeLaSemana(m, lunes));

  /// Registra la nómina. `false` si la semana ya estaba registrada (no escribe
  /// nada).
  Future<bool> registrar({
    required String obraId,
    required int lunes,
    required double total,
  }) =>
      db.transaction(() async {
        if (await yaRegistrada(obraId, lunes)) return false;
        await MovimientoRepository(db).add(
          obraId: obraId,
          fecha: DateTime.now().millisecondsSinceEpoch,
          tipo: 'SALIDA',
          categoria: 'NOMINA',
          concepto: conceptoDeSemana(lunes),
          monto: total,
          metodoPago: 'Efectivo',
          nominaId: idDeSemana(lunes, obraId),
        );
        return true;
      });

  /// Da un id válido a las nóminas guardadas con `nom_…` y las deja `pending`
  /// para que suban. Devuelve cuántas reparó. Idempotente.
  ///
  /// NO toca la que ya tiene otra salida de la misma semana y obra (la
  /// registraron también en la web, o dos veces en el teléfono): subirla
  /// duplicaría el gasto en la nube. Esa se queda como estaba, marcada «No se
  /// subió» en la caja, hasta que alguien borre una de las dos; entonces la
  /// siguiente pasada la recoge sola.
  ///
  /// Se llama DESPUÉS del pull, para comparar contra lo que haya en la web.
  Future<int> repararIdsViejos() => db.transaction(() async {
        final viejas = await (db.select(db.movimientos)
              ..where((t) =>
                  t.nominaId.like('nom%') &
                  t.deletedAt.isNull() &
                  t.syncStatus.isIn(const ['pending', 'error', 'skipped']))
              ..orderBy([
                (t) => OrderingTerm(expression: t.fecha),
                (t) => OrderingTerm(expression: t.id),
              ]))
            .get();
        var reparadas = 0;
        for (final m in viejas) {
          final lunes = _lunesDeIdViejo(m.nominaId);
          if (lunes == null) continue;
          if (esRepetida(m, await _nominasVivas(m.obraId))) continue;
          await (db.update(db.movimientos)..where((t) => t.id.equals(m.id)))
              .write(MovimientosCompanion(
            nominaId: Value(idDeSemana(lunes, m.obraId)),
            syncStatus: const Value('pending'),
          ));
          reparadas++;
        }
        return reparadas;
      });
}
