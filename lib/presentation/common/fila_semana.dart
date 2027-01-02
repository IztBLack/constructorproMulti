import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import 'app_badge.dart';
import 'lista_agrupada.dart';

/// La semana de una persona en UNA fila: lo que en tableta y en la web es un
/// renglón de la tabla. En un teléfono la tabla dejaba fuera medio renglón
/// (viernes a domingo y el total), así que aquí los siete días van bajo el
/// nombre y el total a la derecha. Ver `docs/DISENO_MOVIL.md` §3.

/// Desde este ancho cabe la tabla completa; por debajo va la lista.
const double anchoMinimoTablaSemana = 600;

/// Con la letra más grande que esto, lo que iba al lado baja de renglón.
const double _escalaApilada = 1.3;

double _escala(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) / 10;

const _letras = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
const _cortos = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
const _largos = [
  'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo', //
];

/// Nombre completo del día (0 = lunes), para textos y lector de pantalla.
String nombreDia(int indice) => _largos[indice];

/// «1 día», «4.5 días», «6 días».
String textoDias(double n) {
  final cifra = n == n.roundToDouble()
      ? n.toStringAsFixed(0)
      : n.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
  return '$cifra ${n == 1 ? 'día' : 'días'}';
}

/// Qué pasó (o se espera) ese día. Además del color cambia la FORMA: relleno,
/// contorno o letra tachada, porque al sol el color solo no se distingue.
enum EstadoDia { asistio, falto, estimado, otraObra, vacio }

class DiaSemana {
  const DiaSemana({
    required this.indice,
    required this.numero,
    required this.estado,
    required this.simbolo,
    required this.descripcion,
    this.icono,
    this.parcial = false,
    this.onTap,
  });

  final int indice; // 0 = lunes … 6 = domingo
  final int numero; // día del mes
  final EstadoDia estado;

  /// Lo que se ve dentro del botón: «1», «½», «+», las iniciales de la obra…
  final String simbolo;

  /// Reemplaza a [simbolo] en el botón grande (una palomita junto a la fecha se
  /// entiende mejor que «1 · 1»).
  final IconData? icono;

  /// Medio día o tres cuartos: en la fila cerrada se ve [simbolo] y no la letra.
  final bool parcial;

  /// Lo mismo en palabras, para el lector de pantalla.
  final String descripcion;
  final VoidCallback? onTap;

  bool get _cuenta => estado != EstadoDia.vacio;
}

({Color fondo, Color texto, Color borde}) _pinta(AppColors c, EstadoDia e) {
  final p = switch (e) {
    EstadoDia.asistio => paletaDeTono(c, BadgeTone.success),
    EstadoDia.falto => paletaDeTono(c, BadgeTone.danger),
    EstadoDia.estimado => paletaDeTono(c, BadgeTone.info),
    EstadoDia.otraObra => paletaDeTono(c, BadgeTone.warning),
    EstadoDia.vacio => (fondo: c.surface, texto: c.textMuted),
  };
  return (
    fondo: p.fondo,
    texto: p.texto,
    borde: e == EstadoDia.vacio ? c.borderStrong : p.texto,
  );
}

class FilaSemana extends StatelessWidget {
  const FilaSemana({
    super.key,
    required this.icono,
    required this.tono,
    required this.titulo,
    required this.etiqueta,
    required this.abierta,
    required this.onAlternar,
    this.insignia,
    this.subtitulo,
    this.avisoSubtitulo = false,
    this.valor,
    this.detalleValor,
    this.dias = const [],
    this.acciones = const [],
  });

  final IconData icono;
  final BadgeTone tono;
  final String titulo;
  final String? insignia;
  final String? subtitulo;

  /// Pinta el subtítulo como aviso («prestado de Alfaro»).
  final bool avisoSubtitulo;
  final Widget? valor;
  final String? detalleValor;
  final List<DiaSemana> dias;

  /// Lo que aparece al abrir la fila, debajo de los días.
  final List<Widget> acciones;

  /// La fila entera dicha en una frase, para el lector de pantalla.
  final String etiqueta;
  final bool abierta;
  final VoidCallback onAlternar;

  @override
  Widget build(BuildContext context) {
    final c = context.colores;
    final t = Theme.of(context).textTheme;
    final apilada = _escala(context) > _escalaApilada;

    final nombre = Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          titulo,
          style: t.bodyLarge?.copyWith(
            fontWeight: FontWeight.w600,
            color: c.textStrong,
          ),
        ),
        if (insignia != null) AppBadge(insignia!, tone: BadgeTone.accent),
      ],
    );
    final detalle = Text(
      subtitulo ?? '',
      style: t.bodySmall?.copyWith(
        color: avisoSubtitulo ? c.warning : c.textMuted,
        fontWeight: avisoSubtitulo ? FontWeight.w600 : null,
      ),
    );
    final monto = Column(
      crossAxisAlignment: apilada
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        ?valor,
        if (detalleValor != null)
          Text(detalleValor!, style: t.bodySmall?.copyWith(color: c.textMuted)),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          // Nodo propio: si no, TalkBack la junta con el título del grupo.
          container: true,
          button: true,
          expanded: abierta,
          label: etiqueta,
          excludeSemantics: true,
          onTap: onAlternar,
          child: InkWell(
            onTap: onAlternar,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MosaicoIcono(icono, tono: tono),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (apilada) ...[
                          nombre,
                          if (subtitulo != null) detalle,
                          const SizedBox(height: 4),
                          monto,
                        ] else
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    nombre,
                                    if (subtitulo != null) ...[
                                      const SizedBox(height: 2),
                                      detalle,
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              monto,
                            ],
                          ),
                        // Abierta, los botones de abajo dicen lo mismo.
                        if (dias.isNotEmpty && !abierta) ...[
                          const SizedBox(height: 8),
                          _DiasChicos(dias),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    abierta ? Icons.expand_less : Icons.expand_more,
                    size: 20,
                    color: c.textMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (abierta)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (dias.isNotEmpty) _DiasGrandes(dias),
                if (acciones.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: acciones,
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// Los siete días de un vistazo. No se tocan (son chicos): toda la fila abre
/// los botones grandes.
class _DiasChicos extends StatelessWidget {
  const _DiasChicos(this.dias);
  final List<DiaSemana> dias;

  @override
  Widget build(BuildContext context) {
    final c = context.colores;
    final t = Theme.of(context).textTheme;
    // Siete en una línea siempre: la letra crece con tope o no cabrían.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: _escalaApilada,
      child: Builder(
        builder: (context) => Row(
          children: [
            for (final d in dias)
              Expanded(
                child: Builder(
                  builder: (context) {
                    final p = _pinta(c, d.estado);
                    return Container(
                      height: 24 * _escala(context).clamp(1.0, _escalaApilada),
                      margin: const EdgeInsets.only(right: 4),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: p.fondo,
                        border: Border.all(
                          color: d.estado == EstadoDia.vacio
                              ? p.borde
                              : p.fondo,
                        ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        d.parcial ? d.simbolo : _letras[d.indice],
                        style: t.labelSmall?.copyWith(
                          color: p.texto,
                          fontWeight: d._cuenta
                              ? FontWeight.w700
                              : FontWeight.w400,
                          decoration: d.estado == EstadoDia.falto
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Los mismos días, en botones para el dedo.
class _DiasGrandes extends StatelessWidget {
  const _DiasGrandes(this.dias);
  final List<DiaSemana> dias;

  @override
  Widget build(BuildContext context) {
    final c = context.colores;
    final t = Theme.of(context).textTheme;
    const aire = 4.0;
    return LayoutBuilder(
      builder: (context, r) {
        // Con letra grande van en dos renglones: siete no caben sin cortarse.
        final porRenglon = _escala(context) > _escalaApilada ? 4 : 7;
        final ancho = (r.maxWidth - aire * (porRenglon - 1)) / porRenglon;
        return Wrap(
          spacing: aire,
          runSpacing: aire,
          children: [
            for (final d in dias)
              SizedBox(
                width: ancho,
                child: Builder(
                  builder: (context) {
                    final p = _pinta(c, d.estado);
                    return Semantics(
                      button: d.onTap != null,
                      label:
                          '${nombreDia(d.indice)} ${d.numero}: '
                          '${d.descripcion}',
                      excludeSemantics: true,
                      onTap: d.onTap,
                      child: Material(
                        color: p.fondo,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            AppTheme.radiusMd,
                          ),
                          side: BorderSide(color: p.borde),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: d.onTap,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 64),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _cortos[d.indice],
                                  maxLines: 1,
                                  style: t.labelSmall?.copyWith(color: p.texto),
                                ),
                                Text(
                                  '${d.numero}',
                                  style: t.labelSmall?.copyWith(color: p.texto),
                                ),
                                if (d.icono != null)
                                  Icon(d.icono, size: 20, color: p.texto)
                                else
                                  Text(
                                    d.simbolo,
                                    maxLines: 1,
                                    style: t.titleSmall?.copyWith(
                                      color: p.texto,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}
