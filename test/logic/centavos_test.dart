import 'package:constructorpro/core/db/app_database.dart';
import 'package:constructorpro/domain/logic/nomina_calculator.dart';
import 'package:constructorpro/domain/logic/presupuesto_calculator.dart';
import 'package:constructorpro/domain/logic/proyeccion_nomina.dart';
import 'package:constructorpro/domain/mappers.dart';
import 'package:constructorpro/domain/models/models.dart' as dom;
import 'package:flutter_test/flutter_test.dart';

/// Los totales dan lo que la persona espera leer, sin centavos perdidos.
void main() {
  ColaboradorSueldoRow ficha(double? diario,
          {double? monto = 2000, String periodo = 'SEMANAL'}) =>
      ColaboradorSueldoRow(
        colaboradorId: 'c1',
        empresaId: '',
        salarioPersonalizado: diario,
        periodoPago: periodo,
        salarioPeriodo: monto,
        diasSemana: 6,
        createdAt: 0,
        updatedAt: 0,
        syncStatus: 'synced',
      );

  double raya(double? diario, double dias) => const NominaCalculator()
      .calcular(
        colaboradores: [
          dom.Colaborador(
              id: 'c1',
              nombre: 'Ana',
              puestoId: '',
              tipoPago: dom.TipoPago.dia,
              salarioPersonalizado: diario),
        ],
        asistencias: [
          dom.Asistencia(
              colaboradorId: 'c1', obraId: 'o', fecha: 0, fraccion: dias),
        ],
        destajos: const [],
        puestos: const [],
      )
      .totalNomina;

  test('2,000 por semana pagan 2,000 en seis días', () {
    final diario = salarioDiarioDesdePeriodo(2000, PeriodoPago.semanal, 6);
    expect(raya(diario, 6), 2000);
    expect(raya(diario, 2.5), 833.33);
  });

  test('una ficha vieja, guardada a centavos, también paga completo', () {
    expect(raya(diarioDeFicha(ficha(333.33)), 6), 2000);
  });

  test('se respeta un diario que no sale del sueldo del periodo', () {
    expect(diarioDeFicha(ficha(400)), 400);
    expect(diarioDeFicha(ficha(400, monto: null)), 400);
    expect(diarioDeFicha(ficha(null)), isNull);
    expect(diarioDeFicha(null), isNull);
  });

  test('en la proyección, lo capturado y lo proyectado suman la raya', () {
    const lunes = 1767592800000;
    final plaza = PlazaProyectada(
      id: 'plaza:1',
      etiqueta: 'Peón',
      puestoId: '',
      sueldo: const SueldoProyectado(
          periodo: PeriodoPago.semanal, monto: 2000, diasSemana: 6),
    );
    final r = const ProyeccionCalculator().calcular(
      estado: ProyeccionEstado(
        lunesMillis: lunes,
        participantes: const ['plaza:1'],
        diasProyectados: const {
          'plaza:1': {1, 2, 3, 4, 5},
        },
      ),
      colaboradores: [plaza.comoColaborador],
      puestos: const [],
      asistenciasReales: [
        dom.Asistencia(
            colaboradorId: 'plaza:1',
            obraId: 'o',
            fecha: fechaDelDia(lunes, 0),
            fraccion: 1),
      ],
      destajosReales: const [],
      cuadrillaPorColaborador: const {},
      obraPorColaborador: const {},
    );
    final renglon = r.renglones.single;
    expect(renglon.baseCapturada, 333.33);
    expect(renglon.baseProyectada, 1666.67);
    expect(renglon.total, 2000);
  });

  test('el total de la cotización suma las partidas que se ven', () {
    final t = const PresupuestoCalculator().calcular(
      partidas: const [
        dom.Partida(cantidad: 12.5, precioUnitario: 18.75), // 234.375
        dom.Partida(cantidad: 12.5, precioUnitario: 18.75),
      ],
      ivaEnabled: true,
    );
    expect(t.subtotal, 468.76);
    expect(t.iva, 75);
    expect(t.total, 543.76);
  });
}
