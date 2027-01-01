import '../core/db/app_database.dart';
import 'logic/nomina_calculator.dart';
import 'mappers.dart';

/// La raya de una obra a partir de las filas de la base local.
///
/// Es el ÚNICO camino de las filas al calculador para la nómina (pestaña, PDF
/// de la obra y PDF global). [sueldos] es obligatorio a propósito: antes cada
/// pantalla mapeaba a mano y las tres olvidaron el sueldo personal, así que
/// pagaban el salario del puesto a quien tiene uno propio.
NominaSummary nominaDeObra({
  required List<Colaborador> colaboradores,
  required Map<String, ColaboradorSueldoRow> sueldos,
  required List<Asistencia> asistencias,
  required List<Destajo> destajos,
  required List<Puesto> puestos,
}) =>
    const NominaCalculator().calcular(
      colaboradores: [
        for (final c in colaboradores)
          colaboradorToDomain(c, sueldo: sueldos[c.id]),
      ],
      asistencias: asistencias.map(asistenciaToDomain).toList(),
      destajos: destajos.map(destajoToDomain).toList(),
      puestos: puestos.map(puestoToDomain).toList(),
    );
