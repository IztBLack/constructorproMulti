import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/app_database.dart';
import '../../core/format/format.dart';
import '../../core/modulos/modulos.dart';
import '../../core/modulos/modulos_provider.dart';
import '../../core/sync/cloud_providers.dart';
import '../../core/sync/rol_provider.dart';
import '../../core/sync/sync_status.dart';
import '../../core/theme/app_colors.dart';
import '../../data/providers.dart';
import '../../data/repositories_cuadrilla.dart';
import '../../domain/logic/cambio_cuadrilla_service.dart';
import '../common/app_badge.dart';
import '../common/app_snackbar.dart';
import '../common/app_spacing.dart';
import '../common/empty_state_view.dart';
import '../common/error_state_view.dart';
import '../common/insignia_sync.dart';
import '../common/selector_fraccion.dart';
import '../common/sync_status_action.dart';
import '../cuadrillas/cuadrillas_screen.dart' show especialidadLabel;

/// Pase de lista UNIFICADO: pasa lista de todas las obras activas en un día.
class PaseListaScreen extends ConsumerStatefulWidget {
  const PaseListaScreen({super.key});

  @override
  ConsumerState<PaseListaScreen> createState() => _PaseListaScreenState();
}

class _PaseListaScreenState extends ConsumerState<PaseListaScreen> {
  DateTime _dia = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final obrasAsync = ref.watch(obrasProvider);
    final diaMillis = Semana.inicioDia(_dia);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pase de lista'),
        actions: [
          // Aquí más que en ninguna otra pantalla: el pase de lista se captura
          // en la obra, muchas veces sin señal.
          const SyncStatusAction(),
          IconButton(
            icon: const Icon(Icons.chevron_left),
            tooltip: 'Día anterior',
            onPressed: () => setState(() => _dia = _dia.subtract(const Duration(days: 1))),
          ),
          Center(child: Text(Fmt.dayName(_dia))),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            tooltip: 'Día siguiente',
            onPressed: () => setState(() => _dia = _dia.add(const Duration(days: 1))),
          ),
          IconButton(
            icon: const Icon(Icons.calendar_today),
            tooltip: 'Elegir fecha',
            onPressed: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: _dia,
                firstDate: DateTime(2020),
                lastDate: DateTime(2100),
              );
              if (d != null) setState(() => _dia = d);
            },
          ),
        ],
      ),
      body: obrasAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorStateView(
          message: 'No se pudieron cargar las obras.',
          onRetry: () => ref.invalidate(obrasProvider),
        ),
        data: (obras) {
          final activas = obras.where((o) => o.activa).toList();
          if (activas.isEmpty) {
            return const EmptyStateView(
              icon: Icons.event_busy,
              title: 'No hay obras activas.',
              hint: 'Activa una obra para pasar lista.',
            );
          }
          return ListView(
            children: activas
                .map((o) => _ObraPaseLista(obraId: o.id, obraNombre: o.nombre, diaMillis: diaMillis))
                .toList(),
          );
        },
      ),
    );
  }
}

class _ObraPaseLista extends ConsumerWidget {
  final String obraId;
  final String obraNombre;
  final int diaMillis;
  const _ObraPaseLista({required this.obraId, required this.obraNombre, required this.diaMillis});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workers = ref.watch(colaboradoresPorObraProvider(obraId)).asData?.value ?? [];
    final asistencias = ref
            .watch(asistenciasRangoProvider((obraId: obraId, start: diaMillis, end: diaMillis)))
            .asData
            ?.value ??
        [];
    // Cada colaborador se muestra SOLO bajo su última obra asignada, para no
    // duplicarlo cuando está en varias obras a la vez.
    final ultimaObra = ref.watch(ultimaObraPorColaboradorProvider).asData?.value ?? {};
    // Cuadrilla vigente por colaborador (para agrupar y etiquetar la asistencia).
    // Con el módulo de cuadrillas apagado (F0) no se agrupa: todos caen en la
    // lista sin cuadrilla, ordenada por `colaboradores.orden`. Nada se borra.
    final usaCuadrillas =
        ref.watch(modulosProvider).usa(ClaveModulo.cuadrillas);
    final cuadrillaPorColab = !usaCuadrillas
        ? const <String, Cuadrilla>{}
        : ref.watch(cuadrillaPorColaboradorProvider).asData?.value ??
            const <String, Cuadrilla>{};
    // Orden personalizado del pase de lista: SIEMPRE activo (no hay botón de
    // modo). Cada colaborador se puede arrastrar dentro de su grupo; la posición
    // se guarda en `cuadrilla_miembro.orden` (o `colaboradores.orden` para los
    // que no traen cuadrilla) y se sincroniza como el resto de la app.
    final ordenMiembro =
        ref.watch(ordenMiembroPorColaboradorProvider).asData?.value ??
            const <String, int>{};
    final dia = workers
        .where((c) => c.tipoPago == 'DIA')
        .where((c) => ultimaObra[c.id]?.id == obraId)
        .toList();
    if (dia.isEmpty) return const SizedBox.shrink();
    final frac = {for (final a in asistencias) a.colaboradorId: a.fraccion};
    final syncDe = {for (final a in asistencias) a.colaboradorId: a.syncStatus};
    final sinMarcar = dia.where((c) => !frac.containsKey(c.id)).length;
    // El registro completo de cada quien, para que "marcar a todos" pueda
    // deshacerse dejando a cada persona exactamente como estaba.
    final previos = {for (final a in asistencias) a.colaboradorId: a};

    // Agrupa por cuadrilla vigente. Los que no tienen cuadrilla caen bajo la
    // clave null ("Sin cuadrilla").
    final grupos = <String?, List<Colaborador>>{};
    for (final c in dia) {
      final cid = cuadrillaPorColab[c.id]?.id;
      (grupos[cid] ??= []).add(c);
    }
    // Orden de miembros DENTRO de cada grupo: por su posición manual. Los que
    // pertenecen a una cuadrilla usan `cuadrilla_miembro.orden`; los "sin
    // cuadrilla" usan `colaboradores.orden`. Desempata el nombre.
    for (final entry in grupos.entries) {
      final enCuadrilla = entry.key != null;
      entry.value.sort((a, b) {
        final oa = enCuadrilla ? (ordenMiembro[a.id] ?? 0) : a.orden;
        final ob = enCuadrilla ? (ordenMiembro[b.id] ?? 0) : b.orden;
        final byOrden = oa.compareTo(ob);
        return byOrden != 0 ? byOrden : a.nombre.compareTo(b.nombre);
      });
    }
    // Orden de los GRUPOS: cuadrillas primero (por su `orden`), "Sin cuadrilla"
    // al final; desempata el nombre.
    Cuadrilla? cuadrillaDe(String? id) =>
        id == null ? null : cuadrillaPorColab.values.firstWhere((q) => q.id == id);
    final claves = grupos.keys.toList()
      ..sort((a, b) {
        if (a == null) return 1;
        if (b == null) return -1;
        final qa = cuadrillaDe(a)!;
        final qb = cuadrillaDe(b)!;
        final byOrden = qa.orden.compareTo(qb.orden);
        return byOrden != 0 ? byOrden : qa.nombre.compareTo(qb.nombre);
      });

    final children = <Widget>[];
    for (final cid in claves) {
      final miembros = grupos[cid]!;
      final cuadrilla = cid == null
          ? null
          : cuadrillaPorColab.values.firstWhere((q) => q.id == cid);
      // Encabezado de grupo con acción "marcar todos". Los que no tienen
      // cuadrilla llevan el suyo si hay cuadrillas arriba: sin él parecen de la
      // última. Si nadie tiene cuadrilla no hay nada que separar.
      if (cuadrilla != null || claves.length > 1) {
        children.add(_CuadrillaHeader(
          titulo: cuadrilla == null
              ? 'Sin cuadrilla'
              : '${cuadrilla.nombre} · '
                  '${especialidadLabel(cuadrilla.especialidad)}',
          onMarcarTodos: () => _marcarTodosCompleto(
            context,
            ref,
            miembros: miembros,
            cuadrillaId: cid,
            previos: previos,
          ),
        ));
      }
      // Miembros ARRASTRABLES: mantén presionado un colaborador y suéltalo donde
      // quieras. Reordena SOLO dentro de su grupo (arrastrar entre cuadrillas
      // sería cambiar de cuadrilla, que se hace en otra pantalla). El arrastre
      // solo escribe la columna `orden`; nunca toca la asistencia.
      children.add(ReorderableListView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        // Evita el "handle" de escritorio; en móvil el arrastre es por
        // mantener presionado, que es justo lo que se pidió.
        buildDefaultDragHandles: true,
        itemCount: miembros.length,
        onReorder: (oldIndex, newIndex) {
          if (newIndex > oldIndex) newIndex -= 1;
          final ids = miembros.map((m) => m.id).toList();
          final movido = ids.removeAt(oldIndex);
          ids.insert(newIndex, movido);
          final repo = ref.read(ordenRepositoryProvider);
          if (cid != null) {
            repo.reordenar(
              tabla: 'cuadrilla_miembro',
              pkCols: const ['cuadrilla_id', 'colaborador_id'],
              pksEnOrden: ids.map((id) => [cid, id]).toList(),
            );
          } else {
            repo.reordenarPorId('colaboradores', ids);
          }
        },
        itemBuilder: (context, i) {
          final c = miembros[i];
          return _PaseListaRow(
            key: ValueKey('${obraId}_${c.id}_$diaMillis'),
            obraId: obraId,
            colaboradorId: c.id,
            nombre: c.nombre,
            diaMillis: diaMillis,
            fraccionInicial: frac[c.id],
            syncStatus: syncDe[c.id],
            // Con el módulo apagado el grupo "sin cuadrilla" NO significa que
            // no la tengan: solo no se enseña. Ausente = la etiqueta que ya
            // tenga la fila se respeta (ver `setFraccion`).
            cuadrilla: usaCuadrillas ? Value(cid) : const Value.absent(),
          );
        },
      ));
    }

    // Alta rápida al pie de la obra: en campo aparece gente que no está dada de
    // alta y el pase de lista se detiene ahí. Solo para admin/supervisor porque
    // es lo que permite la RLS (0014 y 0027): si se la enseñáramos a un
    // colaborador, crearía la persona en su teléfono y el servidor la
    // rechazaría al subir — una pérdida silenciosa.
    if (ref.watch(puedeEditarOperacionProvider)) {
      children.add(Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(left: 12, top: 4, bottom: 4),
          child: TextButton.icon(
            icon: const Icon(Icons.person_add_alt),
            label: const Text('Agregar persona'),
            onPressed: () => _altaRapida(context, ref),
          ),
        ),
      ));
    }

    return ExpansionTile(
      initiallyExpanded: true,
      title: Text(obraNombre, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text(sinMarcar == 0
          ? '${dia.length} trabajador(es) · todos marcados'
          : '${dia.length} trabajador(es) · $sinMarcar sin marcar'),
      children: children,
    );
  }

  /// "Marcar a todos completo": día completo a cada miembro de la cuadrilla,
  /// SIN diálogo y CON deshacer.
  ///
  /// Toca la raya de toda la cuadrilla de un golpe, así que no puede ser una
  /// acción sin vuelta atrás. La web pregunta antes ("los que tengan ½ o ¾ se
  /// sobrescriben"); aquí se hace al revés —primero se marca y el aviso dice
  /// cuántos se sobrescribieron— porque en la obra se usa varias veces al día
  /// y deshacer cuesta un toque solo cuando hace falta. El Deshacer dura 8 s y
  /// no 6: con guantes, el dedo tarda en llegar.
  Future<void> _marcarTodosCompleto(
    BuildContext context,
    WidgetRef ref, {
    required List<Colaborador> miembros,
    required String? cuadrillaId,
    required Map<String, Asistencia> previos,
  }) async {
    final repo = ref.read(asistenciaRepositoryProvider);
    // Se captura antes de los await: las escrituras de setFraccion hacen
    // rebuild de la lista y dejarían este context inválido después.
    final messenger = ScaffoldMessenger.of(context);
    // T0: espeja el trigger 0016. A cada miembro se le omite si marcar día
    // completo aquí lo pasaría de 1 jornada ese día sumando todas las obras;
    // así "marcar a todos" no crea filas que la nube rechazaría.
    final omitidos = <String>[];
    final cambiados = <Colaborador>[];
    var sobrescritos = 0;
    for (final c in miembros) {
      final previa = previos[c.id]?.fraccion ?? 0.0;
      if (previa == 1.0) continue;
      final otras = await repo.fraccionOtrasObras(c.id, diaMillis, obraId);
      if (1.0 + otras > 1.0 + 1e-9) {
        omitidos.add(c.nombre);
        continue;
      }
      await repo.setFraccion(
        obraId: obraId,
        colaboradorId: c.id,
        fecha: diaMillis,
        fraccion: 1.0,
        cuadrillaId: Value(cuadrillaId),
      );
      cambiados.add(c);
      if (previa > 0) sobrescritos++;
    }
    if (!messenger.mounted) return;

    final partes = [
      if (cambiados.isEmpty && omitidos.isEmpty)
        'Todos ya tenían día completo.'
      else if (cambiados.isNotEmpty)
        'Día completo a ${cambiados.length} persona(s).',
      if (sobrescritos == 1)
        '1 tenía ½ o ¾ y se sobrescribió.'
      else if (sobrescritos > 1)
        '$sobrescritos tenían ½ o ¾ y se sobrescribieron.',
      if (omitidos.isNotEmpty)
        'No se marcaron ${omitidos.length}: ya tienen jornada ese día en otra '
            'obra (${omitidos.join(', ')}).',
    ];
    showAppSnackEn(
      messenger,
      partes.join(' '),
      tone: omitidos.isEmpty ? SnackTone.success : SnackTone.warning,
      duracion: const Duration(seconds: 8),
      // Deshacer deja a cada quien como estaba: su fracción y su etiqueta de
      // cuadrilla. A quien no tenía registro se le quita la marca: dejarlo en 0
      // sería apuntarle una falta que nadie puso.
      onUndo: cambiados.isEmpty
          ? null
          : () async {
              for (final c in cambiados) {
                final antes = previos[c.id];
                if (antes == null) {
                  await repo.quitarMarca(
                    obraId: obraId,
                    colaboradorId: c.id,
                    fecha: diaMillis,
                  );
                  continue;
                }
                await repo.setFraccion(
                  obraId: obraId,
                  colaboradorId: c.id,
                  fecha: diaMillis,
                  fraccion: antes.fraccion,
                  cuadrillaId: Value(antes.cuadrillaId),
                );
              }
            },
    );
  }

  /// Da de alta a alguien y lo asigna a ESTA obra, sin salir del pase de lista.
  ///
  /// Pide lo mínimo para que la nómina salga bien: nombre, puesto y —si se
  /// sabe— el sueldo por día. Todo lo demás (teléfono, contacto de emergencia)
  /// se completa después en Equipo; pedirlo aquí convertiría "apuntar al que
  /// llegó" en un formulario de alta, que es justo lo que hace que la gente lo
  /// anote en un papel.
  /// Abre el selector: traer a alguien del equipo o crear a quien no exista.
  ///
  /// Se enseña TODO el equipo, no solo el de esta obra, porque el "+" existe
  /// justo para traer a quien no está aquí. Y traer a alguien que ya está en
  /// otra obra lo MUEVE —`asignarObra` cierra la anterior—, así que la fila lo
  /// avisa antes de que se toque.
  Future<void> _altaRapida(BuildContext context, WidgetRef ref) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _HojaAgregarPersona(obraId: obraId, obraNombre: obraNombre),
    );
  }
}

/// Encabezado de un grupo de cuadrilla dentro del pase de lista, con acción
/// rápida para marcar a todos los miembros como presentes (día completo). El
/// botón dice "Todos completo" porque el nombre largo no cabe junto al de la
/// cuadrilla en un teléfono; el lector de pantalla y la pulsación larga leen el
/// nombre completo.
class _CuadrillaHeader extends StatelessWidget {
  const _CuadrillaHeader({
    required this.titulo,
    required this.onMarcarTodos,
  });

  final String titulo;
  final Future<void> Function() onMarcarTodos;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surfaceContainerHighest,
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
      child: Row(
        children: [
          Icon(Icons.groups, size: 18, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(titulo,
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          Tooltip(
            message: 'Marcar a todos completo',
            excludeFromSemantics: true,
            child: Semantics(
              button: true,
              label: 'Marcar a todos completo. Los que tengan ½ o ¾ se '
                  'sobrescriben; se puede deshacer.',
              excludeSemantics: true,
              child: TextButton.icon(
                icon: const Icon(Icons.done_all, size: 18),
                label: const Text('Todos completo'),
                onPressed: onMarcarTodos,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _SaveState { idle, saving, saved, error }

/// Fila individual de pase de lista con feedback de guardado y targets táctiles
/// grandes para uso en campo (guantes/sol). Mantiene su propio estado de
/// guardado por fila en vez de depender solo de un SnackBar global.
class _PaseListaRow extends ConsumerStatefulWidget {
  const _PaseListaRow({
    super.key,
    required this.obraId,
    required this.colaboradorId,
    required this.nombre,
    required this.diaMillis,
    required this.fraccionInicial,
    this.cuadrilla = const Value.absent(),
    this.syncStatus,
  });

  final String obraId;
  final String colaboradorId;
  final String nombre;
  final int diaMillis;
  /// Null = todavía nadie lo marca, que no es lo mismo que una falta.
  final double? fraccionInicial;
  final Value<String?> cuadrilla;

  /// `sync_status` de la asistencia de hoy (null si todavía no hay registro).
  final String? syncStatus;

  @override
  ConsumerState<_PaseListaRow> createState() => _PaseListaRowState();
}

class _PaseListaRowState extends ConsumerState<_PaseListaRow> {
  late double? _fraccion = widget.fraccionInicial;
  _SaveState _save = _SaveState.idle;

  /// La fila conserva su estado entre reconstrucciones (va con `key`), así que
  /// lo que se escribe desde FUERA de ella —"marcar a todos", su Deshacer, el
  /// sync que baja otro teléfono— no se vería sin esto: el botón seguiría en
  /// el valor viejo aunque la base ya tenga el nuevo.
  @override
  void didUpdateWidget(covariant _PaseListaRow old) {
    super.didUpdateWidget(old);
    if (old.fraccionInicial != widget.fraccionInicial &&
        _save != _SaveState.saving) {
      _fraccion = widget.fraccionInicial;
    }
  }

  Future<void> _guardar(double nueva) async {
    final previa = _fraccion;
    // Guarda de jornada: el servidor (trigger de la migración 0016) RECHAZA que
    // un colaborador acumule más de 1 jornada (suma de `fraccion`) en una misma
    // fecha contando TODAS las obras. Espejamos esa regla aquí, ANTES de
    // escribir: si no, la fila se guardaría local y el push a la nube la
    // rechazaría, dejándola en `sync_status='error'`. Excluimos la obra en curso
    // porque su fracción se reemplaza por [nueva], no se suma sobre la previa.
    final otras = await ref
        .read(asistenciaRepositoryProvider)
        .fraccionOtrasObras(widget.colaboradorId, widget.diaMillis, widget.obraId);
    // Tolerancia pequeña para no rechazar por ruido de punto flotante.
    if (nueva + otras > 1.0 + 1e-9) {
      if (mounted) {
        showAppSnack(
          context,
          '${widget.nombre} ya tiene jornada registrada ese día en otra(s) '
          'obra(s). El total del día no puede pasar de 1.',
          tone: SnackTone.warning,
        );
        // Revierte el control visual a su valor previo: no dejamos el segmento
        // marcado en la fracción rechazada.
        setState(() => _fraccion = previa);
      }
      return;
    }
    setState(() {
      _fraccion = nueva;
      _save = _SaveState.saving;
    });
    try {
      await ref.read(asistenciaRepositoryProvider).setFraccion(
            obraId: widget.obraId,
            colaboradorId: widget.colaboradorId,
            fecha: widget.diaMillis,
            fraccion: nueva,
            cuadrillaId: widget.cuadrilla,
          );
      if (mounted) setState(() => _save = _SaveState.saved);
    } catch (_) {
      if (mounted) {
        setState(() {
          _fraccion = previa; // revertir selección visual
          _save = _SaveState.error;
        });
      }
    }
  }

  /// Reasignación no destructiva: mueve al colaborador a otra obra activa
  /// (esa pasa a ser su última obra) y registra la asistencia de hoy ahí.
  /// Sigue perteneciendo a la obra anterior (historial).
  /// Quita a la persona de ESTA obra. No la borra del sistema: cierra la
  /// asignación (`fechaSalida`), que es baja lógica.
  ///
  /// SIN DIÁLOGO, con DESHACER. Confirmar cada quitada cuesta un paso en el 100%
  /// de los casos para proteger del error en unos pocos; y aquí el error es
  /// barato de revertir, porque `asignarObra` revive la misma relación. El
  /// diálogo se reserva para lo que no se puede deshacer — dar de baja a alguien
  /// de verdad, que vive en Equipo.
  ///
  /// La diferencia importa: eliminar al colaborador dejaría huérfanas sus
  /// asistencias y sus destajos, y la nómina de las semanas ya pagadas perdería
  /// a su sujeto. "Ya no viene a esta obra" no es "nunca existió".
  Future<void> _quitarDeObra() async {
    final repo = ref.read(colaboradorRepositoryProvider);
    await repo.desvincular(widget.obraId, widget.colaboradorId);
    if (!mounted) return;

    showAppSnack(
      context,
      '${widget.nombre} ya no está en esta obra.',
      undoLabel: 'Deshacer',
      onUndo: () => repo.asignarObra(
        obraId: widget.obraId,
        colaboradorId: widget.colaboradorId,
      ),
    );
  }

  Future<void> _moverAObra() async {
    final obras = (ref.read(obrasProvider).asData?.value ?? [])
        .where((o) => o.activa && o.id != widget.obraId)
        .toList();
    if (obras.isEmpty) {
      showAppSnack(context, 'No hay otra obra activa a la cual mover.', tone: SnackTone.warning);
      return;
    }
    final destino = await showModalBottomSheet<String>(
      useSafeArea: true,
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: AppSpacing.allLg,
              child: Text('Mover a ${widget.nombre} a:',
                  style: Theme.of(ctx).textTheme.titleMedium),
            ),
            const Divider(height: 1),
            ...obras.map((o) => ListTile(
                  leading: const Icon(Icons.swap_horiz),
                  title: Text(o.nombre),
                  subtitle: o.cliente.isEmpty ? null : Text(o.cliente),
                  onTap: () => Navigator.pop(ctx, o.id),
                )),
          ],
        ),
      ),
    );
    if (destino == null) return;
    if (!mounted) return;

    // Antes de ejecutar el movimiento, si la obra DESTINO tiene cuadrilla(s)
    // asignada(s), ofrece además meter al colaborador en una de ellas. Leemos la
    // lista vigente una sola vez (no necesitamos el stream aquí).
    final cuadrillas = await ref
        .read(cuadrillaRepositoryProvider)
        .watchCuadrillasPorObra(destino)
        .first;
    if (!mounted) return;

    Cuadrilla? cuadrillaElegida;
    if (cuadrillas.isNotEmpty && ref.read(puedeCambiarCuadrillaProvider)) {
      cuadrillaElegida = await showModalBottomSheet<Cuadrilla>(
        useSafeArea: true,
        context: context,
        builder: (ctx) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: AppSpacing.allLg,
                child: Text(
                    '¿Agregar a ${widget.nombre} a una cuadrilla de esta obra?',
                    style: Theme.of(ctx).textTheme.titleMedium),
              ),
              const Divider(height: 1),
              ...cuadrillas.map((q) => ListTile(
                    leading: const Icon(Icons.groups),
                    title: Text(q.nombre),
                    subtitle: Text(especialidadLabel(q.especialidad)),
                    onTap: () => Navigator.pop(ctx, q),
                  )),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.arrow_forward),
                title: const Text('No, solo mover'),
                onTap: () => Navigator.pop(ctx),
              ),
            ],
          ),
        ),
      );
      if (!mounted) return;
    }

    // Se toman ANTES de escribir: al moverse, la fila sale de esta obra y su
    // State se desecha, así que después no hay `context` ni `ref` propios.
    final messenger = ScaffoldMessenger.of(context);
    final raiz = Navigator.of(context).context;
    final cuadrillasRepo = ref.read(cuadrillaRepositoryProvider);
    final nombre = widget.nombre;
    try {
      // Si eligió una cuadrilla, deja la anterior (antes quedaba en dos a la
      // vez). Con "No, solo mover" conserva su cuadrilla. Todo en una
      // transacción dentro del servicio.
      final sinJefe = await ref
          .read(movimientoColaboradorServiceProvider)
          .moverAObra(
            obraOrigenId: widget.obraId,
            obraDestinoId: destino,
            colaboradorId: widget.colaboradorId,
            fechaHoy: widget.diaMillis,
            fraccionHoy: (_fraccion ?? 0) == 0 ? 1.0 : _fraccion!,
            cuadrillaDestinoId: cuadrillaElegida?.id,
          );
      final extra = cuadrillaElegida != null
          ? ' y se unió a la cuadrilla ${cuadrillaElegida.nombre}'
          : '';
      showAppSnackEn(messenger, '$nombre movido a la otra obra$extra.');
      for (final id in sinJefe) {
        if (!raiz.mounted) break;
        await _avisarSinJefe(raiz, cuadrillasRepo, id);
      }
    } catch (e) {
      debugPrint('[PaseLista] mover a otra obra: $e');
      showAppSnackEn(
        messenger,
        'No se pudo mover a $nombre. Sigue en esta obra; intenta de nuevo.',
        tone: SnackTone.danger,
      );
    }
  }

  /// Cambia a la persona de cuadrilla DENTRO de esta obra (no cambia de obra).
  /// La lógica vive en [CambioCuadrillaService]; aquí solo se pregunta.
  Future<void> _cambiarDeCuadrilla() async {
    if (!ref.read(puedeCambiarCuadrillaProvider)) return;
    final actual = ref.read(cuadrillaPorColaboradorProvider).asData?.value;
    final origen = actual?[widget.colaboradorId];
    final todas = await ref
        .read(cuadrillaRepositoryProvider)
        .watchCuadrillasPorObra(widget.obraId)
        .first;
    if (!mounted) return;
    final opciones = todas.where((q) => q.id != origen?.id).toList();
    if (opciones.isEmpty) {
      showAppSnack(context, 'No hay otra cuadrilla en esta obra.');
      return;
    }
    final destino = await showModalBottomSheet<Cuadrilla>(
      useSafeArea: true,
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: AppSpacing.allLg,
              child: Text(
                'Cambiar a ${widget.nombre} a:',
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
            ),
            const Divider(height: 1),
            ...opciones.map(
              (q) => ListTile(
                leading: const Icon(Icons.groups),
                title: Text(q.nombre),
                subtitle: Text(especialidadLabel(q.especialidad)),
                onTap: () => Navigator.pop(ctx, q),
              ),
            ),
          ],
        ),
      ),
    );
    if (destino == null || !mounted) return;

    final servicio = ref.read(cambioCuadrillaServiceProvider);
    try {
      final previos = await servicio.contarDiasPrevios(
        colaboradorId: widget.colaboradorId,
        obraId: widget.obraId,
        cuadrillaOrigenId: origen?.id,
        fechaDia: widget.diaMillis,
      );
      if (!mounted) return;

      var diasPrevios = DiasPrevios.seQuedan;
      if (previos > 0) {
        final elegido = await _preguntarDiasPrevios(
          dias: previos,
          origen: origen?.nombre ?? 'sin cuadrilla',
          destino: destino.nombre,
        );
        // Tocar fuera o "Cancelar" = no cambiar nada.
        if (elegido == null || !mounted) return;
        diasPrevios = elegido;
      }

      // Se toman ANTES de escribir: al cambiar de cuadrilla la fila pasa a
      // otro grupo de la lista y su State se desecha; el aviso y el snackbar
      // no pueden depender de que siga montada.
      final messenger = ScaffoldMessenger.of(context);
      final raiz = Navigator.of(context).context;
      final cuadrillasRepo = ref.read(cuadrillaRepositoryProvider);
      final nombre = widget.nombre;
      final ResultadoCambioCuadrilla r;
      try {
        r = await servicio.cambiarDeCuadrilla(
          colaboradorId: widget.colaboradorId,
          obraId: widget.obraId,
          cuadrillaOrigenId: origen?.id,
          cuadrillaDestinoId: destino.id,
          fechaDia: widget.diaMillis,
          diasPrevios: diasPrevios,
        );
      } catch (e) {
        debugPrint('[PaseLista] cambiar de cuadrilla: $e');
        showAppSnackEn(
          messenger,
          'No se pudo cambiar a $nombre. Sigue en su cuadrilla; '
          'intenta de nuevo.',
          tone: SnackTone.danger,
        );
        return;
      }
      showAppSnackEn(messenger, '$nombre ahora está en ${destino.nombre}.');
      for (final id in r.cuadrillasSinJefe) {
        if (!raiz.mounted) break;
        await _avisarSinJefe(raiz, cuadrillasRepo, id);
      }
    } catch (e) {
      debugPrint('[PaseLista] cambiar de cuadrilla: $e');
      if (mounted) {
        showAppSnack(
          context,
          'No se pudo cambiar a ${widget.nombre}. Sigue en su cuadrilla; '
          'intenta de nuevo.',
          tone: SnackTone.danger,
        );
      }
    }
  }

  /// Qué hacer con los días ya registrados esta semana. Devuelve null si cancela.
  Future<DiasPrevios?> _preguntarDiasPrevios({
    required int dias,
    required String origen,
    required String destino,
  }) {
    final diasTxt = dias == 1 ? '1 día' : '$dias días';
    return showModalBottomSheet<DiasPrevios>(
      useSafeArea: true,
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: AppSpacing.allLg,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${widget.nombre} ya tiene $diasTxt de esta semana '
                    'con $origen. ¿Con qué cuadrilla se quedan?',
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                  AppSpacing.gapXs,
                  Text(
                    'La jornada y el pago no cambian, solo la cuadrilla en '
                    'la que aparecen.',
                    style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                      color: ctx.colores.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.history),
              title: Text('Se quedan con $origen'),
              onTap: () => Navigator.pop(ctx, DiasPrevios.seQuedan),
            ),
            ListTile(
              leading: const Icon(Icons.arrow_forward),
              title: Text('Pasan a $destino'),
              onTap: () => Navigator.pop(ctx, DiasPrevios.pasanANueva),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.close),
              title: const Text('Cancelar, no cambiar nada'),
              onTap: () => Navigator.pop(ctx),
            ),
          ],
        ),
      ),
    );
  }

  /// Lo que la fila dice de su guardado, en TEXTO y no solo con un ícono de
  /// color: antes era una palomita verde de 18 px que al sol no se veía y que
  /// el lector de pantalla no leía. Es el mismo lenguaje de la bitácora.
  ///
  /// Sin registro no dice nada. "Subido" solo aparece en lo que se tocó en
  /// esta visita: en una lista de treinta personas ya sincronizadas, treinta
  /// "Subido" serían ruido que se deja de leer (la misma razón por la que
  /// [SyncStatusAction] se oculta cuando todo está al día).
  Widget? _estadoGuardado(bool hayNube) {
    switch (_save) {
      case _SaveState.saving:
        return Row(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text('Guardando…', style: Theme.of(context).textTheme.labelSmall),
        ]);
      case _SaveState.error:
        return const AppBadge('No se guardó · toca de nuevo',
            tone: BadgeTone.danger, icon: Icons.error_outline);
      case _SaveState.idle:
      case _SaveState.saved:
        break;
    }
    return switch (widget.syncStatus) {
      null => null,
      // 'error' es transitorio: el sync lo reintenta solo en cada vuelta.
      'pending' || 'error' => InsigniaSync.porSubir(
          texto: hayNube
              ? 'Guardado en el teléfono · se sube después'
              // Sin sesión no hay a dónde subir: prometer "se sube después"
              // sería mentir.
              : 'Guardado en el teléfono'),
      'conflict' => const AppBadge('En conflicto: ya tiene jornada en otra obra',
          tone: BadgeTone.warning, icon: Icons.rule),
      'skipped' => InsigniaSync.noSeSubio(),
      _ => _save == _SaveState.saved ? InsigniaSync.subido() : null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final hayNube = ref.watch(syncStatusProvider).fase != SyncFase.desconectado;
    final estado = _estadoGuardado(hayNube);
    final usaCuadrillas = ref
        .watch(modulosProvider)
        .usa(ClaveModulo.cuadrillas);
    // Con el módulo apagado no se pinta (F0); sin permiso de escritura tampoco.
    final puedeCambiarCuadrilla =
        ref.watch(puedeCambiarCuadrillaProvider) && usaCuadrillas;
    return Padding(
      padding: AppSpacing.rowLg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(widget.nombre)),
              // Un solo control para las dos acciones de la persona. Con dos
              // iconos sueltos la fila se apretaba y el objetivo táctil bajaba
              // de los 48 px que pide el trabajo con guantes.
              PopupMenuButton<String>(
                tooltip: 'Acciones',
                onSelected: (v) {
                  if (v == 'mover') _moverAObra();
                  if (v == 'cuadrilla') _cambiarDeCuadrilla();
                  if (v == 'quitar') _quitarDeObra();
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: 'mover',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.swap_horiz),
                      title: Text('Mover a otra obra'),
                    ),
                  ),
                  if (puedeCambiarCuadrilla)
                    const PopupMenuItem(
                      value: 'cuadrilla',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.group_outlined),
                        title: Text('Cambiar de cuadrilla'),
                      ),
                    ),
                  const PopupMenuItem(
                    value: 'quitar',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.person_remove_outlined),
                      title: Text('Quitar de esta obra'),
                    ),
                  ),
                ],
              ),
            ],
          ),
          // Región viva: TalkBack la vuelve a leer sola cuando cambia, así quien
          // marca sin mirar sabe que quedó guardado sin tener que buscarlo.
          if (estado != null)
            Semantics(
              liveRegion: true,
              container: true,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: estado,
              ),
            ),
          AppSpacing.gapXs,
          SelectorFraccion(
            valor: _fraccion,
            nombre: widget.nombre,
            onChanged: _guardar,
          ),
        ],
      ),
    );
  }
}

// ── Agregar personas a la obra desde el pase de lista ───────────────────────

/// Selector del "+": crear a alguien nuevo (solo el nombre) o traer a alguien
/// que ya existe. Gemela del panel de la web (`campo/pase-lista.tsx`).
class _HojaAgregarPersona extends ConsumerStatefulWidget {
  const _HojaAgregarPersona({required this.obraId, required this.obraNombre});

  final String obraId;
  final String obraNombre;

  @override
  ConsumerState<_HojaAgregarPersona> createState() => _HojaAgregarPersonaState();
}

class _HojaAgregarPersonaState extends ConsumerState<_HojaAgregarPersona> {
  final _nuevo = TextEditingController();
  final _filtro = TextEditingController();
  bool _ocupado = false;

  @override
  void dispose() {
    _nuevo.dispose();
    _filtro.dispose();
    super.dispose();
  }

  Future<void> _crear() async {
    final nombre = _nuevo.text.trim();
    // Vacío sin cuenta: se sella al vincular.
    final empresaId = ref.read(empresaIdProvider) ?? '';
    if (nombre.isEmpty) return;

    setState(() => _ocupado = true);
    await ref.read(colaboradorRepositoryProvider).crearPorNombre(
          nombre: nombre,
          obraId: widget.obraId,
          empresaId: empresaId,
        );
    if (!mounted) return;
    Navigator.pop(context);
    showAppSnack(context, '$nombre agregado. Te faltan sus datos.');
  }

  Future<void> _traer(Colaborador c) async {
    setState(() => _ocupado = true);
    await ref
        .read(colaboradorRepositoryProvider)
        .asignarObra(obraId: widget.obraId, colaboradorId: c.id);
    if (!mounted) return;
    Navigator.pop(context);
    showAppSnack(context, '${c.nombre} ahora está en ${widget.obraNombre}.');
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final equipo = ref.watch(colaboradoresProvider).asData?.value ?? [];
    final enObra = ref.watch(colaboradoresPorObraProvider(widget.obraId)).asData?.value ?? [];
    final obrasDe = ref.watch(obrasPorColaboradorProvider).asData?.value ?? {};
    final incompletos = ref.watch(incompletosProvider).asData?.value ?? [];
    final idsIncompletos = incompletos.map((c) => c.id).toSet();

    final yaEstan = enObra.map((c) => c.id).toSet();
    final filtro = _filtro.text.trim().toLowerCase();
    final candidatos = equipo
        .where((c) =>
            c.activo &&
            !yaEstan.contains(c.id) &&
            c.nombre.toLowerCase().contains(filtro))
        .toList();

    return Padding(
      // El teclado no puede tapar los campos: se captura de pie, en la obra.
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom +
            MediaQuery.paddingOf(context).bottom +
            16,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Agregar a ${widget.obraNombre}',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),

        // Crear va PRIMERO: quien abre esto en la obra suele ser porque llegó
        // alguien que no está en la lista.
        Row(children: [
          Expanded(
            child: TextField(
              controller: _nuevo,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Nombre de alguien nuevo',
                helperText: 'Se crea solo con el nombre. Lo demás queda pendiente.',
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: _ocupado || _nuevo.text.trim().isEmpty ? null : _crear,
            child: const Text('Crear'),
          ),
        ]),

        const SizedBox(height: 14),
        const Divider(height: 1),
        const SizedBox(height: 10),

        TextField(
          controller: _filtro,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: '…o busca a alguien del equipo',
            prefixIcon: Icon(Icons.search),
            isDense: true,
          ),
        ),
        const SizedBox(height: 8),

        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 260),
          child: candidatos.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('Todo el equipo ya está en esta obra.',
                      style: TextStyle(color: cs.onSurfaceVariant)),
                )
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: candidatos.length,
                  itemBuilder: (_, i) {
                    final c = candidatos[i];
                    final otras = (obrasDe[c.id] ?? [])
                        .where((o) => o.id != widget.obraId)
                        .map((o) => o.nombre)
                        .toList();
                    return ListTile(
                      dense: true,
                      title: Text(c.nombre),
                      // Se dice de dónde viene: traerlo aquí lo DA DE BAJA de su
                      // obra actual, y eso no debe pasar a ciegas.
                      subtitle: otras.isEmpty
                          ? null
                          : Text('Hoy está en ${otras.join(', ')} · se moverá',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.tertiary)),
                      trailing: idsIncompletos.contains(c.id)
                          ? Chip(
                              label: Text('Sin datos',
                                  style: Theme.of(context).textTheme.labelSmall),
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              backgroundColor: cs.tertiaryContainer,
                              side: BorderSide.none,
                            )
                          : null,
                      onTap: _ocupado ? null : () => _traer(c),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

/// Avisa que una cuadrilla se quedó sin jefe y ofrece nombrar a otro de sus
/// miembros. Se usa al cambiar de cuadrilla y al mover de obra a quien lo era.
///
/// Es función suelta y recibe el `context` del Navigator ([raiz]), no el de la
/// fila: la escritura que la dispara re-agrupa la lista y desecha la fila, y
/// el aviso es justo lo que no se puede perder.
Future<void> _avisarSinJefe(
  BuildContext raiz,
  CuadrillaRepository repo,
  String cuadrillaId,
) async {
  final todas = await repo.getAll();
  final miembros = await repo.watchMiembros(cuadrillaId).first;
  if (!raiz.mounted) return;
  String? nombreCuadrilla;
  for (final q in todas) {
    if (q.id == cuadrillaId) nombreCuadrilla = q.nombre;
  }
  nombreCuadrilla ??= 'La cuadrilla';
  final puedeNombrar = miembros.isNotEmpty;
  final nombrar = await showDialog<bool>(
    context: raiz,
    builder: (ctx) => AlertDialog(
      title: Text('$nombreCuadrilla se quedó sin jefe de cuadrilla'),
      content: Text(
        puedeNombrar
            ? '¿Quieres nombrar a otro de sus integrantes ahora?'
            : 'Ya no tiene integrantes. Cuando agregues a alguien podrás '
                  'nombrar al jefe desde Cuadrillas.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(puedeNombrar ? 'Más tarde' : 'Cerrar'),
        ),
        if (puedeNombrar)
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Nombrar ahora'),
          ),
      ],
    ),
  );
  if (nombrar != true || !raiz.mounted) return;
  final jefe = await showModalBottomSheet<Colaborador>(
    useSafeArea: true,
    context: raiz,
    builder: (ctx) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: AppSpacing.allLg,
            child: Text(
              'Jefe de $nombreCuadrilla',
              style: Theme.of(ctx).textTheme.titleMedium,
            ),
          ),
          const Divider(height: 1),
          ...miembros.map(
            (m) => ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(m.nombre),
              onTap: () => Navigator.pop(ctx, m),
            ),
          ),
        ],
      ),
    ),
  );
  if (jefe == null || !raiz.mounted) return;
  try {
    await repo.setJefe(cuadrillaId, jefe.id);
    if (raiz.mounted) {
      showAppSnack(raiz, '${jefe.nombre} es ahora jefe de $nombreCuadrilla.');
    }
  } catch (e) {
    debugPrint('[PaseLista] nombrar jefe: $e');
    if (raiz.mounted) {
      showAppSnack(
        raiz,
        'No se pudo nombrar al jefe. Intenta de nuevo.',
        tone: SnackTone.danger,
      );
    }
  }
}
