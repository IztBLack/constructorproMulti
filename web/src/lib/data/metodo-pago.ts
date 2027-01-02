/// El móvil guarda «Transferencia» y la web «TRANSFERENCIA»: son el mismo
/// método. Comparar siempre por esta clave.
export function claveMetodo(metodo: string | null | undefined): string {
  return (metodo ?? '').trim().toUpperCase();
}

/// Opciones y valor inicial del selector al capturar o editar.
///
/// Un método guardado que no está en la lista se agrega como opción: si no, el
/// `<select>` caería en la primera y al guardar cambiaría el dato sin avisar.
export function selectorMetodo(
  guardado: string | null | undefined,
  base: readonly string[],
): { opciones: readonly string[]; inicial: string } {
  if (guardado == null) return { opciones: base, inicial: 'EFECTIVO' };
  const clave = claveMetodo(guardado);
  if (base.includes(clave)) return { opciones: base, inicial: clave };
  return { opciones: [guardado, ...base], inicial: guardado };
}
