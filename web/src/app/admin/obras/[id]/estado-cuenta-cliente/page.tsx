import { notFound } from 'next/navigation';
import { VistaDocumento } from '@/components/pdf/vista-documento';
import { construirEstadoCuentaClienteHtml } from '@/lib/cliente/documento-estado-cuenta-html';
import { getNombreEmpresa } from '@/lib/data/empresa';
import { getEmpresaConfig } from '@/lib/data/empresa-config';
import { getEstadoCuentaObraAdmin } from '@/lib/data/estado-cuenta-obra-admin';
import { hoyMxMs } from '@/lib/data/tz';

export const dynamic = 'force-dynamic';

/** Vista previa del estado de cuenta PARA EL CLIENTE, desde oficina: solo lo que
 *  ha pagado. Mismos datos y mismo documento que la ruta `/descargar`. */
export default async function EstadoCuentaClientePage({
  params,
}: {
  params: Promise<{ id: string }>;
}) {
  const { id } = await params;
  const [{ obra, estado, error }, nombreEmpresa, { pdf }] = await Promise.all([
    getEstadoCuentaObraAdmin(id),
    getNombreEmpresa(),
    getEmpresaConfig(),
  ]);
  if (error) {
    return <div className="p-8 text-sm text-red-700">No se pudo cargar la obra: {error}</div>;
  }
  if (!obra) notFound();

  return (
    <VistaDocumento
      html={construirEstadoCuentaClienteHtml({
        obra,
        estado,
        nombreEmpresa: nombreEmpresa ?? 'ConstructorPro',
        pdf,
        hoy: hoyMxMs(),
      })}
      volverHref={`/admin/obras/${id}`}
      descargarHref={`/admin/obras/${id}/estado-cuenta-cliente/descargar`}
    />
  );
}
