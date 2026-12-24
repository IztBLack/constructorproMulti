/// Lo que la captura de bitácora en campo necesita del servidor, pedido desde el
/// navegador con la sesión de la persona (la RLS decide qué obras ve).

import { normalizarModulos } from '@/lib/modulos';
import { createClient } from '@/lib/supabase/client';

export interface DatosBitacoraCampo {
  empresaId: string;
  rol: string;
  /** El módulo «Bitácora» está prendido en la empresa. */
  activo: boolean;
  obras: { id: string; nombre: string }[];
}

/** Los mismos roles que `bitacora/actions.ts`; quien manda es la RLS (0041, 0042). */
const ESCRIBEN = ['admin', 'supervisor', 'residente', 'colaborador'];

export function escribeBitacora(d: DatosBitacoraCampo): boolean {
  return d.activo && ESCRIBEN.includes(d.rol);
}

/** Lanza si no hay sesión o red: la pantalla usa entonces la copia guardada. */
export async function cargarBitacoraCampo(userId: string): Promise<DatosBitacoraCampo> {
  const supabase = createClient();
  // La membresía más antigua: la misma empresa que usa el panel.
  const { data: mem, error } = await supabase
    .from('usuarios_empresa')
    .select('empresa_id, rol')
    .eq('user_id', userId)
    .order('created_at', { ascending: true })
    .limit(1)
    .maybeSingle();
  if (error) throw new Error(error.message);
  if (!mem) throw new Error('Tu usuario no tiene una empresa asignada.');

  const [obras, config] = await Promise.all([
    supabase
      .from('obras')
      .select('id, nombre')
      .eq('empresa_id', mem.empresa_id)
      .eq('activa', true)
      .is('deleted_at', null)
      .order('nombre'),
    supabase.from('empresa_config').select('modulos').eq('empresa_id', mem.empresa_id).maybeSingle(),
  ]);
  if (obras.error) throw new Error(obras.error.message);

  return {
    empresaId: mem.empresa_id as string,
    rol: mem.rol as string,
    // Sin poder leerlo se muestra: los módulos son presentación, no permiso.
    activo: config.data ? normalizarModulos(config.data.modulos).includes('bitacora') : true,
    obras: obras.data as { id: string; nombre: string }[],
  };
}
