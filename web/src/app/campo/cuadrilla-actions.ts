'use server';

import { revalidatePath } from 'next/cache';
import { createClient } from '@/lib/supabase/server';
import { getEmpresaUsuario } from '@/lib/data/empresa';
import {
  cambiarDeCuadrilla,
  contarDiasPrevios,
  type CuadrillaSinJefe,
  type ParametrosCambio,
} from '@/lib/data/cambio-cuadrilla';

const SIN_PERMISO = 'No tienes permiso para cambiar a la gente de cuadrilla.';

/// Misma regla que la RLS de `cuadrilla_miembro` (0015). Se revisa aquí porque un
/// UPDATE filtrado por RLS no da error: parecería que sí se hizo.
async function empresaConPermiso(): Promise<string | null> {
  const { empresaId, rol } = await getEmpresaUsuario();
  return rol === 'admin' || rol === 'supervisor' ? empresaId : null;
}

export async function contarDiasPreviosAction(
  p: Omit<ParametrosCambio, 'diasPrevios' | 'destinoId'>,
): Promise<{ dias: number; error?: string }> {
  try {
    if (!(await empresaConPermiso())) return { dias: 0, error: SIN_PERMISO };
    return { dias: await contarDiasPrevios(await createClient(), p) };
  } catch (e) {
    console.error('[campo] contar días previos', e);
    return { dias: 0, error: 'No se pudieron revisar los días de esta semana.' };
  }
}

export async function cambiarDeCuadrillaAction(
  p: ParametrosCambio,
): Promise<{ ok: boolean; error?: string; sinJefe: CuadrillaSinJefe[] }> {
  try {
    const empresaId = await empresaConPermiso();
    if (!empresaId) return { ok: false, error: SIN_PERMISO, sinJefe: [] };
    const sinJefe = await cambiarDeCuadrilla(await createClient(), empresaId, p);
    revalidatePath('/admin/cuadrillas', 'layout');
    return { ok: true, sinJefe };
  } catch (e) {
    console.error('[campo] cambiar de cuadrilla', e);
    return { ok: false, error: e instanceof Error ? e.message : undefined, sinJefe: [] };
  }
}
