import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/pdf/pdf_config.dart';
import '../core/theme/app_colors.dart';
import 'common/app_badge.dart';
import 'common/app_spacing.dart';
import 'common/lista_agrupada.dart';

/// Lo que se puede ajustar de un documento. Cada uno ofrece solo lo que de
/// verdad le cambia algo: un interruptor que no hace nada parece descompuesto.
enum OpcionPdf { compacto, mayusculas, firmas, marca }

/// La mayoría de los documentos no llevan renglones de firma.
const opcionesSinFirmas = {
  OpcionPdf.compacto,
  OpcionPdf.mayusculas,
  OpcionPdf.marca,
};

/// Marcas de agua a un toque: lo que se guarda y cómo se lee en el botón.
const marcasSugeridas = {
  '': 'Ninguna',
  'BORRADOR': 'Borrador',
  'COPIA': 'Copia',
  'PAGADO': 'Pagado',
};

/// Los ajustes de ESTE documento. Parten de la personalización de la empresa y
/// no la cambian: eso se hace en Ajustes → Documentos PDF.
class PanelOpcionesPdf extends StatelessWidget {
  const PanelOpcionesPdf({
    super.key,
    required this.config,
    required this.onCambio,
    required this.opciones,
    this.nota,
  });

  final ValueListenable<PdfConfig> config;
  final ValueChanged<PdfConfig> onCambio;
  final Set<OpcionPdf> opciones;
  final String? nota;

  Future<void> _otraMarca(BuildContext context, PdfConfig cfg) async {
    final ctrl = TextEditingController(text: cfg.watermark);
    final texto = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Marca de agua'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 20,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Texto',
            hintText: 'Cotización',
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Poner marca'),
          ),
        ],
      ),
    );
    if (texto != null) {
      onCambio(config.value.copyWith(watermark: texto.trim()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colores;
    final t = Theme.of(context).textTheme;
    return ValueListenableBuilder<PdfConfig>(
      valueListenable: config,
      builder: (context, cfg, _) {
        Widget interruptor(
          String titulo,
          String detalle,
          bool valor,
          ValueChanged<bool> alCambiar,
        ) => SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          title: Text(titulo),
          subtitle: Text(
            detalle,
            style: t.bodySmall?.copyWith(color: c.textMuted),
          ),
          value: valor,
          onChanged: alCambiar,
        );

        return ListView(
          shrinkWrap: true,
          padding: EdgeInsets.only(
            bottom: AppSpacing.lg + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Semantics(
                header: true,
                child: Text(
                  'Opciones',
                  style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ),
            if (opciones.contains(OpcionPdf.compacto))
              interruptor(
                'Compacto',
                'Márgenes más chicos: cabe más en cada hoja',
                cfg.modoCompacto,
                (v) => onCambio(cfg.copyWith(modoCompacto: v)),
              ),
            if (opciones.contains(OpcionPdf.mayusculas))
              interruptor(
                'Todo en mayúsculas',
                'También los nombres y los conceptos',
                cfg.mayusculas,
                (v) => onCambio(cfg.copyWith(mayusculas: v)),
              ),
            if (opciones.contains(OpcionPdf.firmas))
              interruptor(
                'Mostrar firmas',
                'Los dos renglones para firmar, al final',
                cfg.mostrarFirmas,
                (v) => onCambio(cfg.copyWith(mostrarFirmas: v)),
              ),
            if (opciones.contains(OpcionPdf.marca))
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Marca de agua', style: t.bodyLarge),
                    AppSpacing.gapSm,
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final MapEntry(key: marca, value: nombre)
                            in marcasSugeridas.entries)
                          ChoiceChip(
                            showCheckmark: false,
                            label: Text(nombre),
                            selected: cfg.watermark == marca,
                            onSelected: (_) =>
                                onCambio(cfg.copyWith(watermark: marca)),
                          ),
                        // Una propia (o la de los ajustes de la empresa) se ve
                        // elegida, con su texto.
                        ChoiceChip(
                          showCheckmark: false,
                          label: Text(
                            marcasSugeridas.containsKey(cfg.watermark)
                                ? 'Otra…'
                                : cfg.watermark,
                          ),
                          selected: !marcasSugeridas.containsKey(
                            cfg.watermark,
                          ),
                          onSelected: (_) => _otraMarca(context, cfg),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            if (nota != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Text(
                  nota!,
                  style: t.bodySmall?.copyWith(color: c.textMuted),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Un documento del menú «Crear un PDF».
class DocumentoPdf {
  const DocumentoPdf({
    required this.icono,
    required this.tono,
    required this.titulo,
    required this.detalle,
    required this.abrir,
  });
  final IconData icono;
  final BadgeTone tono;
  final String titulo;

  /// De qué trata y para quién es: «Interno: entradas y salidas».
  final String detalle;
  final Future<void> Function() abrir;
}

/// Menú para elegir el documento. Se ofrece lo mismo desde cualquier pestaña:
/// antes el botón dependía de en cuál estuvieras parado.
Future<void> elegirDocumentoPdf(
  BuildContext context, {
  String titulo = 'Crear un PDF',
  required List<DocumentoPdf> documentos,
}) async {
  final elegido = await showModalBottomSheet<DocumentoPdf>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (ctx) => SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.paddingOf(ctx).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              titulo,
              style: Theme.of(
                ctx,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          AppSpacing.gapMd,
          GrupoLista(
            children: [
              for (final d in documentos)
                FilaLista(
                  icono: d.icono,
                  tono: d.tono,
                  titulo: d.titulo,
                  subtitulo: d.detalle,
                  onTap: () => Navigator.pop(ctx, d),
                ),
            ],
          ),
        ],
      ),
    ),
  );
  if (elegido != null && context.mounted) await elegido.abrir();
}
