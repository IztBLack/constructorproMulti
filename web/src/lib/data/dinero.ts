/// Redondeo de dinero al centavo. ESPEJO de `lib/domain/logic/dinero.dart`.
///
/// Regla del proyecto: se calcula con todos los decimales y se redondea cada
/// importe que se ENSEÑA (la raya de una persona, una partida). Los totales
/// suman esos importes ya redondeados, para que cuadren con lo que está a la
/// vista.

/// Medio centavo se aleja del cero, como `roundToDouble` de Dart.
export function aCentavos(n: number): number {
  return (Math.sign(n) * Math.round(Math.abs(n) * 100)) / 100;
}

interface ConImporte {
  cantidad: number;
  precio_unitario: number;
}

/// Importe de una partida: cantidad × precio, al centavo.
export function importePartida(p: ConImporte): number {
  return aCentavos(p.cantidad * p.precio_unitario);
}

export function sumaPartidas(partidas: readonly ConImporte[]): number {
  return aCentavos(partidas.reduce((acc, p) => acc + importePartida(p), 0));
}

/// Descuento, IVA y total de un presupuesto, cada uno al centavo. Espeja
/// `PresupuestoCalculator.calcular` del móvil.
export function desglosar(subtotal: number, descuentoPct: number, ivaPct: number) {
  const descuentoMonto = aCentavos(subtotal * (descuentoPct / 100));
  const base = aCentavos(subtotal - descuentoMonto);
  const ivaMonto = aCentavos(base * (ivaPct / 100));
  return { descuentoMonto, base, ivaMonto, total: aCentavos(base + ivaMonto) };
}

/// Precios nuevos para que el total quede en `objetivo`, conservando la
/// proporción entre partidas. Lo que se pierde al redondear cada una se carga a
/// la de mayor importe. Con IVA hay totales que ningún precio alcanza al
/// centavo; en ese caso queda a uno de distancia.
export function preciosParaObjetivo(
  partidas: readonly ConImporte[],
  objetivo: number,
  descuentoPct: number,
  ivaPct: number,
): number[] {
  const totalDe = (precios: number[]) =>
    desglosar(
      sumaPartidas(partidas.map((p, i) => ({ ...p, precio_unitario: precios[i] }))),
      descuentoPct,
      ivaPct,
    ).total;

  const factor = objetivo / totalDe(partidas.map((p) => p.precio_unitario));
  let precios = partidas.map((p) => p.precio_unitario * factor);

  let mayor = 0;
  partidas.forEach((p, i) => {
    if (importePartida(p) > importePartida(partidas[mayor])) mayor = i;
  });
  const porPeso = (1 - descuentoPct / 100) * (1 + ivaPct / 100);
  let falta = aCentavos(objetivo - totalDe(precios));
  for (let intento = 0; intento < 3 && falta !== 0; intento++) {
    const prueba = [...precios];
    // El importe de la partida mayor se mueve en centavos enteros.
    const importe = aCentavos(partidas[mayor].cantidad * precios[mayor] + falta / porPeso);
    prueba[mayor] = importe / partidas[mayor].cantidad;
    const nueva = aCentavos(objetivo - totalDe(prueba));
    if (Math.abs(nueva) >= Math.abs(falta)) break;
    precios = prueba;
    falta = nueva;
  }
  return precios;
}
