import { notFound } from 'next/navigation';
import { getObra, listMovimientosByObra } from '@/lib/data/obras';
import { listPresupuestoObra } from '@/lib/data/presupuesto-obra';
import { getNotaCaja } from '@/lib/data/caja-nota';
import { getNombreEmpresa } from '@/lib/data/empresa';
import { getEmpresaConfig } from '@/lib/data/empresa-config';
import { listExtrasAprobadosObra } from '@/lib/data/cambios';
import { getIvaEstadoCuenta } from '@/lib/data/iva-obra';
import { construirCajaDocumentoHtml } from '@/lib/obra/documento-caja-html';
import { LinkButton } from '@/components/ui';
import { VistaDocumento } from '@/components/pdf/vista-documento';

export const dynamic = 'force-dynamic';

interface Props {
  params: Promise<{ id: string }>;
}

export default async function CajaPdfPage({ params }: Props) {
  const { id } = await params;

  const [
    { data: obra, error },
    { data: partidas },
    { data: movimientos },
    notaCaja,
    nombreEmpresa,
    { pdf },
    extras,
    iva,
  ] = await Promise.all([
    getObra(id),
    listPresupuestoObra(id),
    listMovimientosByObra(id),
    getNotaCaja(id),
    getNombreEmpresa(),
    getEmpresaConfig(),
    // Costo total = presupuesto + extras aprobados; con IVA, lo cobrado se
    // separa. Si falla (0036/0047 sin aplicar): cero extras y sin IVA.
    listExtrasAprobadosObra(id),
    getIvaEstadoCuenta(id),
  ]);

  if (error) {
    return <div className="p-8 text-sm text-red-700">No se pudo cargar la obra: {error}</div>;
  }
  if (!obra) notFound();

  const html = construirCajaDocumentoHtml({
    obra,
    partidas,
    movimientos,
    notaCaja,
    nombreEmpresa: nombreEmpresa ?? 'ConstructorPro',
    pdf,
    extras: extras.error ? [] : extras.data,
    iva,
  });

  return (
    <VistaDocumento
      html={html}
      volverHref={`/admin/obras/${obra.id}`}
      descargarHref={`/admin/obras/${obra.id}/pdf/descargar`}
      extra={
        <LinkButton href={`/admin/obras/${obra.id}/estado-cuenta-cliente`} variant="secondary" size="sm">
          Ver el estado de cuenta del cliente
        </LinkButton>
      }
    />
  );
}
