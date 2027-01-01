import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../pdf/pdf_service.dart';
import '../pdf_opciones.dart';
import '../pdf_preview_screen.dart';
import 'proyeccion_controller.dart';

/// Genera y muestra el PDF de la proyección.
///
/// Usa la misma vista previa que los demás reportes, pero el documento IGNORA la marca de agua configurada y estampa
/// «PROYECCIÓN» de todos modos: ver `PdfService._pageThemeProyeccion`.
Future<void> exportarProyeccionPdf(
  BuildContext context,
  WidgetRef ref,
  ProyeccionVista vista,
) async {
  final obraFiltro = ref.read(obraFiltroProyeccionProvider);
  final alcance = obraFiltro == null
      ? 'Todas las obras activas'
      : 'Obra: ${vista.nombreObra[obraFiltro] ?? ''}';
  final rango = _rango(ref.read(semanaProyeccionProvider));

  final nombre = ref.read(sesionProyeccionProvider).nombre;

  await abrirVistaPdf(
    context,
    ref,
    titulo: nombre.isEmpty ? 'Proyección de nómina' : nombre,
    subtitulo: rango,
    filename: 'proyeccion_nomina.pdf',
    opciones: const {OpcionPdf.compacto, OpcionPdf.mayusculas},
    notaOpciones: 'La marca «PROYECCIÓN» no se quita, para que nadie confunda '
        'esta hoja con la nómina pagada.',
    generar: (config) => PdfService.proyeccionNomina(
      alcance: alcance,
      rango: rango,
      resultado: vista.resultado,
      // El papel imprime lo MISMO que la pantalla, redondeo incluido.
      redondeada: vista.redondeada,
      nombre: nombre,
      nombreCuadrilla: vista.nombreCuadrilla,
      config: config,
    ),
  );
}

/// Rango de la semana en texto. Sin raya larga: la Helvetica base del PDF no
/// tiene Unicode y la dibujaría como un hueco (ver `PdfService.proyeccionNomina`).
String _rango(int lunesMillis) {
  final lunes = DateTime.fromMillisecondsSinceEpoch(lunesMillis);
  final domingo = DateTime(lunes.year, lunes.month, lunes.day + 6);
  String d(DateTime x) =>
      '${x.day.toString().padLeft(2, '0')}/${x.month.toString().padLeft(2, '0')}/${x.year}';
  return '${d(lunes)} al ${d(domingo)}';
}
