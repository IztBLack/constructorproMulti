import 'package:drift/drift.dart';

import '../../core/db/app_database.dart';
import '../../core/format/format.dart';
import '../../data/repositories_cuadrilla.dart';

/// Qué hacer con los días ya pasados de la semana al cambiar de cuadrilla.
enum DiasPrevios { seQuedan, pasanANueva }

class ResultadoCambioCuadrilla {
  /// Cuadrillas que dejó siendo su jefe (ya quedaron sin jefe). Normalmente
  /// solo la de origen, pero con datos viejos pudo estar vigente en varias y
  /// todas se cierran: la UI avisa de cada una para que ninguna quede sin jefe
  /// en silencio.
  final List<String> cuadrillasSinJefe;

  /// Filas de días previos re-etiquetadas (0 si [DiasPrevios.seQuedan]).
  final int diasReetiquetados;

  const ResultadoCambioCuadrilla({
    this.cuadrillasSinJefe = const [],
    this.diasReetiquetados = 0,
  });
}

/// Cambia a un colaborador de cuadrilla de forma PERMANENTE desde el pase de
/// lista (solo entre cuadrillas de la misma obra; eso lo garantiza la UI).
///
/// Nunca borra asistencias: `asistencias.cuadrilla_id` es solo una etiqueta
/// (no entra en nómina; ver `AsistenciaRepository.setFraccion`), así que
/// re-etiquetar conserva jornada y pago. El sync de las ediciones lo cubren los
/// triggers `mark_pending`, que además refrescan `updated_at`.
class CambioCuadrillaService {
  CambioCuadrillaService(this.db, this.cuadrillas);
  final AppDatabase db;
  final CuadrillaRepository cuadrillas;

  /// Condición común: filas vivas del colaborador en la obra, del lunes de la
  /// semana de [fechaDia] hasta el día anterior, con la etiqueta de origen.
  /// Un origen null casa con las filas sin etiqueta.
  Expression<bool> _previos(
    $AsistenciasTable t, {
    required String colaboradorId,
    required String obraId,
    required String? cuadrillaOrigenId,
    required int fechaDia,
  }) {
    final lunes = Semana.inicioSemana(
      DateTime.fromMillisecondsSinceEpoch(fechaDia),
    );
    return t.colaboradorId.equals(colaboradorId) &
        t.obraId.equals(obraId) &
        t.deletedAt.isNull() &
        t.fecha.isBiggerOrEqualValue(lunes) &
        t.fecha.isSmallerThanValue(fechaDia) &
        (cuadrillaOrigenId == null
            ? t.cuadrillaId.isNull()
            : t.cuadrillaId.equals(cuadrillaOrigenId));
  }

  /// Cuántos días previos de la semana (lunes..día anterior a [fechaDia]) tiene
  /// el colaborador en [obraId] etiquetados con [cuadrillaOrigenId] (null = sin
  /// etiqueta). La UI solo pregunta "¿qué hacemos con lunes y martes?" si > 0.
  Future<int> contarDiasPrevios({
    required String colaboradorId,
    required String obraId,
    required String? cuadrillaOrigenId,
    required int fechaDia,
  }) async {
    final filas =
        await (db.select(db.asistencias)..where(
              (t) => _previos(
                t,
                colaboradorId: colaboradorId,
                obraId: obraId,
                cuadrillaOrigenId: cuadrillaOrigenId,
                fechaDia: fechaDia,
              ),
            ))
            .get();
    return filas.length;
  }

  Future<ResultadoCambioCuadrilla> cambiarDeCuadrilla({
    required String colaboradorId,
    required String obraId,
    required String? cuadrillaOrigenId,
    required String cuadrillaDestinoId,
    required int fechaDia,
    required DiasPrevios diasPrevios,
  }) {
    if (cuadrillaOrigenId == cuadrillaDestinoId) {
      throw ArgumentError(
        'La cuadrilla destino debe ser distinta a la de origen.',
      );
    }
    return db.transaction(() async {
      // Membresía: cierra las vigentes y abre la destino; devuelve las que dejó
      // siendo jefe.
      final sinJefe = await cuadrillas.reemplazarMembresia(
        colaboradorId: colaboradorId,
        cuadrillaDestinoId: cuadrillaDestinoId,
      );

      // El día del pase: la fila ya capturada pasa a la nueva etiqueta.
      await (db.update(db.asistencias)..where(
            (t) =>
                t.colaboradorId.equals(colaboradorId) &
                t.obraId.equals(obraId) &
                t.fecha.equals(fechaDia) &
                t.deletedAt.isNull(),
          ))
          .write(AsistenciasCompanion(cuadrillaId: Value(cuadrillaDestinoId)));

      var reetiquetados = 0;
      if (diasPrevios == DiasPrevios.pasanANueva) {
        reetiquetados =
            await (db.update(db.asistencias)..where(
                  (t) => _previos(
                    t,
                    colaboradorId: colaboradorId,
                    obraId: obraId,
                    cuadrillaOrigenId: cuadrillaOrigenId,
                    fechaDia: fechaDia,
                  ),
                ))
                .write(
                  AsistenciasCompanion(cuadrillaId: Value(cuadrillaDestinoId)),
                );
      }

      return ResultadoCambioCuadrilla(
        cuadrillasSinJefe: sinJefe,
        diasReetiquetados: reetiquetados,
      );
    });
  }
}
