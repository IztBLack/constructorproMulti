import '../models/models.dart';
import 'dinero.dart';

/// Totales de un presupuesto/cotización.
class PresupuestoTotales {
  final double subtotal;
  final double descuento; // monto del descuento
  final double iva;
  final double total;
  final double saldoRestante;

  const PresupuestoTotales({
    required this.subtotal,
    this.descuento = 0.0,
    required this.iva,
    required this.total,
    required this.saldoRestante,
  });
}

/// Porta la lógica de cálculo de presupuesto del proyecto Kotlin.
///
/// Reglas (contrato):
/// - subtotal = Σ(cantidad × precioUnitario)
/// - descuento = subtotal × (descuentoPorcentaje/100), acotado a 0–100 %
/// - base = subtotal − descuento
/// - iva = base × (ivaPercentage/100)  (solo si ivaEnabled)
/// - total = base + iva
/// - saldoRestante = total − totalPagado
class PresupuestoCalculator {
  const PresupuestoCalculator();

  /// El descuento que de verdad se aplica: entre 0 y 100, como en la web. Sin
  /// tope, un 150 % tecleado de más deja el total en negativo.
  static double acotarDescuento(double porcentaje) =>
      porcentaje.clamp(0.0, 100.0).toDouble();

  PresupuestoTotales calcular({
    required List<Partida> partidas,
    required bool ivaEnabled,
    double ivaPercentage = 16.0,
    double descuentoPorcentaje = 0.0,
    double totalPagado = 0.0,
  }) {
    // Cada cifra al centavo, para que sumen lo que se lee en pantalla y en el
    // PDF. Espejo de `desglosar` (web/src/lib/data/dinero.ts).
    final subtotal =
        aCentavos(partidas.fold<double>(0.0, (acc, p) => acc + p.total));
    final descuento =
        aCentavos(subtotal * (acotarDescuento(descuentoPorcentaje) / 100.0));
    final base = aCentavos(subtotal - descuento);
    final iva = ivaEnabled ? aCentavos(base * (ivaPercentage / 100.0)) : 0.0;
    final total = aCentavos(base + iva);
    return PresupuestoTotales(
      subtotal: subtotal,
      descuento: descuento,
      iva: iva,
      total: total,
      saldoRestante: total - totalPagado,
    );
  }

  /// % aportado de una partida/sección: gasto/total × 100 (0 si total ≤ 0).
  double porcentajeAportado({required double gasto, required double total}) {
    if (total <= 0) return 0.0;
    return (gasto / total) * 100.0;
  }
}
