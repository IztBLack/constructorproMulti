import 'dart:math';

import 'package:drift/drift.dart';

import '../../core/db/app_database.dart';
import '../../data/repositories.dart';
import '../../data/repositories_obra.dart';
import '../../data/repositories_cuadrilla.dart';

/// Orquesta el "mover" de un colaborador a otra obra desde el pase de lista.
///
/// Reasignación NO destructiva: la obra destino pasa a ser su última obra
/// asignada (vía [ColaboradorRepository.asignarObra], que fija fechaIngreso=now)
/// y la jornada del día pasa a destino (la de origen queda en 0). NO se
/// desvincula de la obra anterior: se conserva el historial de los demás días.
/// Todo va en una transacción para no dejar una reasignación a medias.
class MovimientoColaboradorService {
  final ColaboradorRepository colaboradores;
  final AsistenciaRepository asistencias;
  final AppDatabase db;
  final CuadrillaRepository cuadrillas;

  MovimientoColaboradorService(
    this.colaboradores,
    this.asistencias,
    this.db,
    this.cuadrillas,
  );

  /// Si viene [cuadrillaDestinoId] (el usuario eligió una cuadrilla de la obra
  /// destino), la persona deja su cuadrilla anterior y entra a esa
  /// ([CuadrillaRepository.reemplazarMembresia]); la asistencia de hoy en
  /// destino nace ya etiquetada con ella. Sin cuadrilla elegida conserva la
  /// suya: la cuadrilla no depende de la obra.
  ///
  /// Todo va en UNA transacción: antes la membresía se escribía aparte y, si
  /// fallaba, la pantalla decía "sigue en esta obra" cuando ya se había movido.
  /// Devuelve las cuadrillas que dejó siendo su jefe (quedaron sin jefe).
  Future<List<String>> moverAObra({
    required String obraOrigenId,
    required String obraDestinoId,
    required String colaboradorId,
    double? salarioDiaOverride,
    required int fechaHoy,
    double fraccionHoy = 1.0,
    String? cuadrillaDestinoId,
  }) =>
      db.transaction(() async {
        await colaboradores.asignarObra(
          obraId: obraDestinoId,
          colaboradorId: colaboradorId,
          salarioDiaOverride: salarioDiaOverride,
        );
        // La jornada del día se MUEVE: si la obra de origen la conservara, se
        // pagaría doble. Solo se toca esa fecha; lo de otras obras (medio día
        // en una tercera) se queda como está.
        final delDia = await (db.select(db.asistencias)
              ..where((t) =>
                  t.colaboradorId.equals(colaboradorId) &
                  t.fecha.equals(fechaHoy) &
                  t.obraId.isIn([obraOrigenId, obraDestinoId]) &
                  t.deletedAt.isNull()))
            .get();
        double fraccionEn(String obraId) => delDia
            .where((a) => a.obraId == obraId)
            .fold(0.0, (suma, a) => suma + a.fraccion);
        final enOrigen = fraccionEn(obraOrigenId);
        final enDestino = fraccionEn(obraDestinoId);
        // Lo que queda ocupado en obras que no participan en el movimiento.
        final enOtras = await asistencias.fraccionOtrasObras(
                colaboradorId, fechaHoy, obraDestinoId) -
            enOrigen;
        // Sin marca en origen no hay nada que sumar a lo que destino ya tenga.
        // Nunca pasa de 1 jornada (regla 0016) ni le baja a destino.
        final fraccionDestino = enOrigen == 0 && enDestino > 0
            ? enDestino
            : max(enDestino, min(enDestino + fraccionHoy, 1.0 - enOtras));

        if (enOrigen > 0) {
          await asistencias.setFraccion(
            obraId: obraOrigenId,
            colaboradorId: colaboradorId,
            fecha: fechaHoy,
            fraccion: 0,
          );
        }
        await asistencias.setFraccion(
          obraId: obraDestinoId,
          colaboradorId: colaboradorId,
          fecha: fechaHoy,
          fraccion: fraccionDestino,
          // Ausente = respeta la etiqueta que tuviera (regla de setFraccion).
          cuadrillaId: cuadrillaDestinoId == null
              ? const Value.absent()
              : Value(cuadrillaDestinoId),
        );
        if (cuadrillaDestinoId == null) return const <String>[];
        return cuadrillas.reemplazarMembresia(
          colaboradorId: colaboradorId,
          cuadrillaDestinoId: cuadrillaDestinoId,
        );
      });
}
