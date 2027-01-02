/// Redondeo de dinero al centavo. ESPEJO de `web/src/lib/data/dinero.ts`.
///
/// Regla del proyecto: se calcula con todos los decimales y se redondea cada
/// importe que se ENSEÑA (la raya de una persona, una partida). Los totales
/// suman esos importes ya redondeados, para que cuadren con lo que está a la
/// vista. Módulo PURO.
library;

double aCentavos(double n) => (n * 100).roundToDouble() / 100;

/// Importe de una partida: cantidad × precio, al centavo.
double importePartida(double cantidad, double precioUnitario) =>
    aCentavos(cantidad * precioUnitario);
