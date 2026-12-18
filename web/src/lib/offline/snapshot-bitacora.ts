/// Copia local de las obras, para poder elegir una sin señal.
///
/// La guarda entre empresas va en la clave: cada copia es de UN usuario y solo se
/// lee la de la sesión guardada (`usuarioLocal`), así que en un teléfono
/// compartido nadie ve las obras de otro.

import { cargarBitacoraCampo, type DatosBitacoraCampo } from '@/lib/data/bitacora-cliente';
import { STORE_SNAPSHOTS, idbGet, idbPut } from './idb';

/// `pl|` es obligatorio: `podarSnapshots()` borra lo viejo que no lo lleve.
const clave = (userId: string) => `pl|bitacora|${userId}`;

interface Registro {
  clave: string;
  datos: DatosBitacoraCampo;
  guardadoEn: number;
}

/** Trae las obras del servidor y deja la copia. Lanza si no hay sesión o red. */
export async function actualizarObrasBitacora(userId: string): Promise<DatosBitacoraCampo> {
  const datos = await cargarBitacoraCampo(userId);
  // Sin espacio para la copia igual se puede capturar ahora.
  await idbPut<Registro>(STORE_SNAPSHOTS, { clave: clave(userId), datos, guardadoEn: Date.now() }).catch(() => {});
  return datos;
}

export async function leerObrasBitacora(userId: string): Promise<DatosBitacoraCampo | null> {
  return (await idbGet<Registro>(STORE_SNAPSHOTS, clave(userId)))?.datos ?? null;
}
