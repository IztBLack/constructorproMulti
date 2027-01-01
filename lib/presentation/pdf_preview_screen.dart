import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../core/pdf/pdf_config.dart';
import '../core/theme/app_colors.dart';
import '../data/providers.dart';
import 'common/app_snackbar.dart';
import 'common/app_spacing.dart';
import 'common/error_state_view.dart';
import 'pdf_opciones.dart';

/// Abre la vista previa de un documento, ya armado con la personalización de
/// la empresa. Las opciones se cambian AHÍ, viendo el papel: antes se
/// preguntaban en un diálogo, a ciegas, antes de enseñar nada.
///
/// [generar] vuelve a armar el documento con cada cambio de opciones, así que
/// los datos se leen ANTES de llamar aquí y no dentro de él.
Future<void> abrirVistaPdf(
  BuildContext context,
  WidgetRef ref, {
  required String titulo,
  String? subtitulo,
  required String filename,
  required Future<Uint8List> Function(PdfConfig config) generar,
  Set<OpcionPdf> opciones = opcionesSinFirmas,
  String? notaOpciones,
}) async {
  final config = await ref.read(pdfConfigEfectivaProvider.future);
  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PdfPreviewScreen(
        titulo: titulo,
        subtitulo: subtitulo,
        filename: filename,
        configInicial: config,
        generar: generar,
        opciones: opciones,
        notaOpciones: notaOpciones,
      ),
    ),
  );
}

/// El documento, sus opciones y las dos salidas: imprimir y compartir.
///
/// En el teléfono las opciones suben en un panel que deja ver el papel; en una
/// pantalla ancha se quedan fijas a la derecha.
class PdfPreviewScreen extends StatefulWidget {
  const PdfPreviewScreen({
    super.key,
    required this.titulo,
    this.subtitulo,
    required this.filename,
    required this.configInicial,
    required this.generar,
    this.opciones = opcionesSinFirmas,
    this.notaOpciones,
  });

  final String titulo;
  final String? subtitulo;

  /// Nombre con el que se comparte/descarga el archivo.
  final String filename;
  final PdfConfig configInicial;
  final Future<Uint8List> Function(PdfConfig config) generar;
  final Set<OpcionPdf> opciones;

  /// Aclaración al pie del panel (p. ej. por qué no se puede quitar la marca).
  final String? notaOpciones;

  /// Desde aquí el panel cabe fijo junto al documento.
  static const anchoPanelFijo = 840.0;

  @override
  State<PdfPreviewScreen> createState() => _PdfPreviewScreenState();
}

class _PdfPreviewScreenState extends State<PdfPreviewScreen> {
  late final _config = ValueNotifier<PdfConfig>(widget.configInicial);
  late Future<Uint8List> _bytes;

  /// Cambia con cada documento: el visor vuelve a dibujar cuando la función es
  /// otra, no cuando cambia lo que devuelve.
  late LayoutCallback _entregar;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _armar();
  }

  @override
  void dispose() {
    _config.dispose();
    super.dispose();
  }

  void _armar() {
    final config = _config.value;
    final bytes = Future(() => widget.generar(config));
    // Quien muestra el error es el visor; sin esto, uno que nadie alcanzó a
    // esperar (se cambió otra opción) saldría como error suelto.
    bytes.ignore();
    _bytes = bytes;
    _entregar = (PdfPageFormat _) => bytes;
  }

  void _cambiar(PdfConfig config) {
    _config.value = config;
    setState(_armar);
  }

  Future<void> _sacar(Future<void> Function(Uint8List bytes) accion) async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    try {
      await accion(await _bytes);
    } catch (e) {
      debugPrint('[pdf] $e');
      if (mounted) {
        showAppSnack(
          context,
          'No se pudo preparar el documento. Intenta de nuevo.',
          tone: SnackTone.danger,
        );
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  void _imprimir() => _sacar(
    (b) => Printing.layoutPdf(name: widget.filename, onLayout: (_) => b),
  );

  void _compartir() => _sacar(
    (b) => Printing.sharePdf(bytes: b, filename: widget.filename),
  );

  Widget _panel() => PanelOpcionesPdf(
    config: _config,
    opciones: widget.opciones,
    nota: widget.notaOpciones,
    onCambio: _cambiar,
  );

  void _abrirOpciones() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    // Sin velo: la gracia es ver cómo cambia el papel.
    barrierColor: context.colores.surface.withValues(alpha: 0),
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.6,
    ),
    builder: (_) => _panel(),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colores;
    final t = Theme.of(context).textTheme;
    final fijo =
        MediaQuery.sizeOf(context).width >= PdfPreviewScreen.anchoPanelFijo;

    final visor = PdfPreview(
      build: _entregar,
      useActions: false,
      canDebug: false,
      maxPageWidth: 760,
      pdfFileName: widget.filename,
      padding: AppSpacing.allMd,
      scrollViewDecoration: BoxDecoration(color: c.surfaceMuted),
      onError: (_, _) => ErrorStateView(
        message: 'No se pudo armar el documento. Tus datos están a salvo.',
        onRetry: () => setState(_armar),
      ),
    );

    return Scaffold(
      backgroundColor: c.surfaceMuted,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.titulo, maxLines: 1, overflow: TextOverflow.ellipsis),
            if (widget.subtitulo?.isNotEmpty ?? false)
              Text(
                widget.subtitulo!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.bodySmall?.copyWith(color: c.textMuted),
              ),
          ],
        ),
      ),
      body: fijo
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: visor),
                Container(
                  width: 340,
                  decoration: BoxDecoration(
                    color: c.surface,
                    border: Border(left: BorderSide(color: c.border)),
                  ),
                  padding: const EdgeInsets.only(top: AppSpacing.lg),
                  // El `Material` es para las ondas de los switches.
                  child: Material(
                    type: MaterialType.transparency,
                    child: _panel(),
                  ),
                ),
              ],
            )
          : visor,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: c.surface,
          border: Border(top: BorderSide(color: c.border)),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                if (!fijo) ...[
                  Expanded(
                    child: _Accion(
                      icono: Icons.tune,
                      texto: 'Opciones',
                      onPressed: _abrirOpciones,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                ],
                Expanded(
                  child: _Accion(
                    icono: Icons.print_outlined,
                    texto: 'Imprimir',
                    onPressed: _ocupado ? null : _imprimir,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _Accion(
                    icono: Icons.ios_share,
                    texto: 'Compartir',
                    principal: true,
                    onPressed: _ocupado ? null : _compartir,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Botón de la barra. El texto encoge antes que partirse («Compar-tir»): son
/// tres en el ancho de un teléfono.
class _Accion extends StatelessWidget {
  const _Accion({
    required this.icono,
    required this.texto,
    required this.onPressed,
    this.principal = false,
  });
  final IconData icono;
  final String texto;
  final VoidCallback? onPressed;
  final bool principal;

  @override
  Widget build(BuildContext context) {
    final hijo = FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, size: 18),
          const SizedBox(width: 6),
          Text(texto, maxLines: 1),
        ],
      ),
    );
    const relleno = EdgeInsets.symmetric(horizontal: 8);
    return principal
        ? FilledButton(
            style: FilledButton.styleFrom(padding: relleno),
            onPressed: onPressed,
            child: hijo,
          )
        : OutlinedButton(
            style: OutlinedButton.styleFrom(padding: relleno),
            onPressed: onPressed,
            child: hijo,
          );
  }
}
