part of 'proyeccion_screen.dart';

// ═══════════════════════════════════════════════════════════════════════════
// La proyección en un teléfono: lista en vez de tabla
// ═══════════════════════════════════════════════════════════════════════════

/// El total, fijo arriba mientras la lista se desplaza: sin él a la vista,
/// mover un día no diría cuánto cambia la raya. También es lo que recuerda en
/// todo momento que esto es una proyección y no la nómina.
class _TotalFijo extends StatelessWidget {
  const _TotalFijo({required this.vista, required this.delta});
  final ProyeccionVista vista;
  final double? delta;

  @override
  Widget build(BuildContext context) {
    final c = context.colores;
    final t = Theme.of(context).textTheme;
    final r = vista.resultado;
    final total = vista.redondeada.total;
    final obra = vista.nombreObraFiltro;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            obra.isEmpty ? 'Raya proyectada' : 'Raya proyectada de $obra',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.bodySmall?.copyWith(color: c.textMuted),
          ),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Una cifra de dinero nunca se corta con «…»: si no cabe, encoge.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  Fmt.money(total.mostrado),
                  style: t.headlineSmall?.copyWith(
                    color: c.textStrong,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (delta != null)
                AppBadge(
                  '${delta! > 0 ? '+' : '−'}${Fmt.money(delta!.abs())}',
                  tone: delta! > 0 ? BadgeTone.success : BadgeTone.danger,
                ),
            ],
          ),
          Text(
            [
              r.personas == 1 ? '1 persona' : '${r.personas} personas',
              textoDias(r.diasHombre),
              if (r.totalAjustes != 0) 'ajustes ${Fmt.money(r.totalAjustes)}',
              if (total.redondeado) 'exacto ${Fmt.money(total.exacto)}',
            ].join(' · '),
            style: t.bodySmall?.copyWith(color: c.textMuted),
          ),
          const SizedBox(height: 10),
          _FirmeYEstimado(resultado: r),
        ],
      ),
    );
  }
}

class _ListaProyeccion extends ConsumerStatefulWidget {
  const _ListaProyeccion({
    required this.vista,
    required this.grupos,
    required this.plazas,
  });
  final ProyeccionVista vista;

  /// Ya agrupados como en la tabla. Con [_Grupo.nombre] nulo no hay encabezado.
  final List<_Grupo> grupos;
  final ({int cuantas, double monto}) plazas;

  @override
  ConsumerState<_ListaProyeccion> createState() => _ListaProyeccionState();
}

class _ListaProyeccionState extends ConsumerState<_ListaProyeccion> {
  final _abiertas = <String>{};

  @override
  Widget build(BuildContext context) {
    final vista = widget.vista;
    final c = context.colores;
    final sueltas = vista.resultado.lineasCuadrilla
        .where((l) => !l.repartido)
        .toList();

    final items = <Widget>[
      _BannerModo(compacto: true),
      if (widget.plazas.cuantas > 0)
        _AvisoPlazas(
          cuantas: widget.plazas.cuantas,
          monto: widget.plazas.monto,
          total: vista.redondeada.total.mostrado,
          todas: widget.plazas.cuantas == vista.resultado.renglones.length,
        ),
      _ControlesLista(vista: vista),
      if (vista.resultado.renglones.isEmpty)
        vista.cargando
            ? const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            : const _ProyeccionVacia()
      else ...[
        for (final g in widget.grupos)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (g.nombre != null) _EncabezadoGrupoLista(grupo: g),
                GrupoLista(children: [for (final r in g.renglones) _fila(r)]),
              ],
            ),
          ),
        if (sueltas.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: GrupoLista(
              titulo: 'Ajustes a cuadrillas',
              children: [for (final l in sueltas) _ajusteDeCuadrilla(l)],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: _TotalPorDia(vista: vista),
        ),
      ],
    ];

    return ColoredBox(
      color: c.page,
      child: ListView.builder(
        padding: EdgeInsets.zero,
        itemCount: items.length,
        itemBuilder: (_, i) => items[i],
      ),
    );
  }

  Widget _ajusteDeCuadrilla(LineaCuadrilla l) {
    final nombre = widget.vista.nombreCuadrilla[l.cuadrillaId] ?? 'Cuadrilla';
    return FilaLista(
      icono: Icons.groups_outlined,
      tono: BadgeTone.accent,
      titulo: '${l.ajuste.tipo.label} · $nombre',
      subtitulo: l.ajuste.nota.isEmpty ? 'A la cuadrilla' : l.ajuste.nota,
      valor: Fmt.money(l.montoConSigno),
      // La misma hoja que en la tabla, con «Quitar» adentro.
      onTap: () => mostrarAjusteSheet(
        context,
        ref,
        destino: DestinoAjuste.cuadrilla,
        destinoId: l.ajuste.destinoId,
        titulo: nombre,
        existente: l.ajuste,
      ),
    );
  }

  Widget _fila(ProyeccionRenglon r) {
    final vista = widget.vista;
    final t = Theme.of(context).textTheme;
    final c = context.colores;
    final id = r.colaborador.id;
    final obraBase = ref.watch(
      proyeccionEstadoProvider.select(
        (e) => e.obraBaseDe(id, vista.obraPorColaborador[id] ?? ''),
      ),
    );
    final obra = vista.nombreObra[obraBase] ?? '';
    final visitante = vista.obraFiltro != null && obraBase != vista.obraFiltro;
    final plaza = esPlaza(id);
    final raya = vista.redondeada.raya(r);
    final lunes = ref.watch(semanaProyeccionProvider);
    final subtitulo = visitante
        ? 'Prestado de $obra'
        : r.esDestajista
        ? ['A destajo', if (obra.isNotEmpty) obra].join(' · ')
        : '${r.puestoNombre} · ${Fmt.money(r.salarioDia)}/día';
    final detalle = [
      if (!r.esDestajista) textoDias(r.diasTotales),
      if (r.ajustes != 0)
        '${r.ajustes > 0 ? '+' : '−'}${Fmt.money(r.ajustes.abs())}',
    ].join(' · ');
    final dias = [
      if (!r.esDestajista)
        for (final celda in r.celdas) _dia(r, celda, lunes),
    ];
    final cuentan = [
      for (final celda in r.celdas)
        if (!celda.prestado && celda.fraccion > 0) nombreDia(celda.indice),
    ];

    return FilaSemana(
      key: ValueKey('fila-$id'),
      icono: plaza ? Icons.person_add_alt : Icons.person_outline,
      tono: plaza ? BadgeTone.accent : BadgeTone.success,
      titulo: r.colaborador.nombre,
      insignia: plaza ? 'plaza' : null,
      subtitulo: subtitulo,
      avisoSubtitulo: visitante,
      valor: MontoConRedondeo(
        monto: raya,
        alineacion: CrossAxisAlignment.end,
        estilo: t.bodyLarge?.copyWith(
          fontWeight: FontWeight.w600,
          color: c.textStrong,
        ),
      ),
      detalleValor: detalle.isEmpty ? null : detalle,
      dias: dias,
      etiqueta: [
        r.colaborador.nombre,
        if (plaza) 'plaza sin contratar',
        subtitulo,
        Fmt.money(raya.mostrado),
        if (detalle.isNotEmpty) detalle,
        if (!r.esDestajista && cuentan.isNotEmpty) cuentan.join(', '),
      ].join(', '),
      abierta: _abiertas.contains(id),
      onAlternar: () => setState(
        () => _abiertas.contains(id) ? _abiertas.remove(id) : _abiertas.add(id),
      ),
      acciones: [
        if (r.esDestajista)
          OutlinedButton.icon(
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Cambiar destajo'),
            onPressed: vista.soloLectura
                ? null
                : () => _pedirDestajo(context, ref, r),
          ),
        TextButton(
          onPressed: () => mostrarFichaPersona(context, id),
          child: const Text('Ver su ficha'),
        ),
        _MenuRenglon(renglon: r),
        if (r.destajoIncongruente)
          Text(
            'Estimaste menos que los ${Fmt.money(r.destajoCapturado)} ya '
            'registrados.',
            style: t.bodySmall?.copyWith(color: c.danger),
          ),
      ],
    );
  }

  DiaSemana _dia(ProyeccionRenglon r, CeldaDia celda, int lunes) {
    final numero = DateTime.fromMillisecondsSinceEpoch(
      fechaDelDia(lunes, celda.indice),
    ).day;
    if (celda.prestado) {
      final obra = widget.vista.nombreObra[celda.obraId] ?? '';
      return DiaSemana(
        indice: celda.indice,
        numero: numero,
        estado: EstadoDia.otraObra,
        simbolo: _iniciales(obra),
        descripcion: 'ese día se va a ${obra.isEmpty ? 'otra obra' : obra}',
        // Los préstamos se mueven en su ficha, donde se ve a qué obra van.
        onTap: () => mostrarFichaPersona(context, r.colaborador.id),
      );
    }
    final real = celda.origen == OrigenCelda.real;
    final asistio = celda.fraccion > 0;
    return DiaSemana(
      indice: celda.indice,
      numero: numero,
      estado: switch (celda.origen) {
        OrigenCelda.real => asistio ? EstadoDia.asistio : EstadoDia.falto,
        OrigenCelda.proyectada => EstadoDia.estimado,
        OrigenCelda.vacia => EstadoDia.vacio,
      },
      simbolo: real && !asistio
          ? '–'
          : celda.origen == OrigenCelda.vacia
          ? '+'
          : simboloFraccion(celda.fraccion),
      icono:
          celda.fraccion == 1 &&
              (real || celda.origen == OrigenCelda.proyectada)
          ? Icons.check
          : null,
      parcial: real && asistio && celda.fraccion < 1,
      descripcion: _descripcionCelda(celda),
      onTap: widget.vista.soloLectura
          ? null
          : () => celda.bloqueada
                ? _avisarBloqueada(context, ref)
                : ref
                      .read(proyeccionEstadoProvider.notifier)
                      .alternarDia(r.colaborador.id, celda.indice),
    );
  }
}

String _iniciales(String obra) => obra.isEmpty
    ? '?'
    : obra.substring(0, obra.length < 2 ? 1 : 2).toUpperCase();

/// En la lista el aviso trae la salida: el interruptor vive en el menú «Ver».
void _avisarBloqueada(BuildContext context, WidgetRef ref) => showAppSnack(
  context,
  'Ese día ya está en el pase de lista. Simula la semana para moverlo solo '
  'aquí.',
  tone: SnackTone.warning,
  undoLabel: 'Simular',
  onUndo: () =>
      ref.read(proyeccionEstadoProvider.notifier).setSimularCompleta(true),
);

class _EncabezadoGrupoLista extends ConsumerWidget {
  const _EncabezadoGrupoLista({required this.grupo});
  final _Grupo grupo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colores;
    final t = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  '${grupo.nombre} · ${grupo.renglones.length}',
                  style: t.labelLarge?.copyWith(
                    color: c.textMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            if (grupo.cuadrillaId != null)
              IconButton(
                tooltip: 'Ajuste a ${grupo.nombre}',
                icon: Icon(Icons.playlist_add, color: c.textMuted),
                onPressed: () => mostrarAjusteSheet(
                  context,
                  ref,
                  destino: DestinoAjuste.cuadrilla,
                  destinoId: grupo.cuadrillaId!,
                  titulo: grupo.nombre!,
                ),
              )
            else
              const SizedBox(height: AppTheme.touchTarget),
            Text(
              Fmt.money(grupo.subtotal),
              style: t.labelLarge?.copyWith(
                color: c.textStrong,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lo que en la tabla es el pie: cuánta gente y cuánto cuesta cada día.
class _TotalPorDia extends StatelessWidget {
  const _TotalPorDia({required this.vista});
  final ProyeccionVista vista;

  @override
  Widget build(BuildContext context) {
    final c = context.colores;
    final t = Theme.of(context).textTheme;
    final r = vista.resultado;
    final cifra = t.bodyMedium?.copyWith(
      color: c.textStrong,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return GrupoLista(
      titulo: 'Total por día',
      children: [
        for (var d = 0; d < 7; d++)
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${nombreDia(d)[0].toUpperCase()}${nombreDia(d).substring(1)}',
                      style: t.bodyMedium?.copyWith(color: c.textStrong),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      r.personasPorDia[d] == 1
                          ? '1 persona'
                          : '${r.personasPorDia[d]} personas',
                      textAlign: TextAlign.end,
                      style: t.bodySmall?.copyWith(color: c.textMuted),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      Fmt.money(vista.redondeada.costoDia(d).mostrado),
                      textAlign: TextAlign.end,
                      style: cifra,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Filtro y vista en UN renglón. Como fila que se desliza, «Simular semana
/// completa» quedaba fuera de la pantalla y nadie la encontraba.
class _ControlesLista extends ConsumerWidget {
  const _ControlesLista({required this.vista});
  final ProyeccionVista vista;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final agrupar = ref.watch(agruparProyeccionProvider);
    final simulando = ref.watch(
      proyeccionEstadoProvider.select((e) => e.simularCompleta),
    );
    void agruparPor(AgruparPor a) =>
        ref.read(agruparProyeccionProvider.notifier).state = a;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: DropdownButton<String?>(
              value: ref.watch(obraFiltroProyeccionProvider),
              isExpanded: true,
              itemHeight: null, // con letra grande crece en vez de cortarse
              underline: const SizedBox.shrink(),
              items: [
                const DropdownMenuItem(
                  value: null,
                  child: Text('Todas las obras'),
                ),
                ...vista.nombreObra.entries.map(
                  (e) => DropdownMenuItem(
                    value: e.key,
                    child: Text(e.value, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
              onChanged: (v) =>
                  ref.read(obraFiltroProyeccionProvider.notifier).state = v,
            ),
          ),
          PopupMenuButton<VoidCallback>(
            tooltip: 'Cómo ver la proyección',
            onSelected: (accion) => accion(),
            itemBuilder: (_) => [
              CheckedPopupMenuItem(
                checked: agrupar == AgruparPor.cuadrilla,
                value: () => agruparPor(AgruparPor.cuadrilla),
                child: const Text('Por cuadrilla'),
              ),
              CheckedPopupMenuItem(
                checked: agrupar == AgruparPor.obra,
                value: () => agruparPor(AgruparPor.obra),
                child: const Text('Por obra'),
              ),
              CheckedPopupMenuItem(
                checked: agrupar == AgruparPor.ninguno,
                value: () => agruparPor(AgruparPor.ninguno),
                child: const Text('Sin grupos'),
              ),
              const PopupMenuDivider(),
              CheckedPopupMenuItem(
                checked: simulando,
                value: () => ref
                    .read(proyeccionEstadoProvider.notifier)
                    .setSimularCompleta(!simulando),
                child: const Text('Simular semana completa'),
              ),
            ],
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppTheme.touchTarget,
              ),
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.tune, size: 18),
                    SizedBox(width: 6),
                    Text('Ver'),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// El toque al encabezado de un día, que en la lista no existe: elegir un día y
/// prenderlo o apagarlo para todos.
Future<void> _elegirDiaCompleto(
  BuildContext context,
  WidgetRef ref,
  ProyeccionVista vista,
) async {
  final dia = await showDialog<int>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('¿Qué día cambias para todos?'),
      children: [
        for (var d = 0; d < 7; d++)
          SimpleDialogOption(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            onPressed: () => Navigator.pop(ctx, d),
            child: Text(
              _todosTienenDia(ref, vista, d)
                  ? 'Quitar el ${nombreDia(d)}'
                  : 'Marcar el ${nombreDia(d)}',
            ),
          ),
      ],
    ),
  );
  if (dia != null) _alternarColumna(ref, vista, dia);
}
