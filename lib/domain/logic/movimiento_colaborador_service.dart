import 'package:drift/drift.dart';

import '../../core/db/app_database.dart';
import '../../data/repositories.dart';
import '../../data/repositories_obra.dart';
import '../../data/repositories_cuadrilla.dart';

/// Orquesta el "mover" de un colaborador a otra obra desde el pase de lista.
///
/// Reasignación NO destructiva: la obra destino pasa a ser su última obra
/// asignada (vía [ColaboradorRepository.asignarObra], que fija fechaIngreso=now)
/// y la asistencia del día se registra en destino. NO se desvincula de la obra
/// anterior: se conserva el historial. Ambos efectos van en una transacción
/// para no dejar una reasignación a medias si falla el registro de asistencia.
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
        await asistencias.setFraccion(
          obraId: obraDestinoId,
          colaboradorId: colaboradorId,
          fecha: fechaHoy,
          fraccion: fraccionHoy,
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
