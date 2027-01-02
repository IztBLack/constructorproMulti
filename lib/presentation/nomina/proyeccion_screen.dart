import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/app_database.dart' as db;
import '../../core/format/format.dart';
import '../../core/sync/rol_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/providers.dart';
import '../../domain/asistencia/fracciones.dart';
import '../../domain/logic/proyeccion_nomina.dart';
import '../../domain/models/models.dart' as dom;
import '../common/app_badge.dart';
import '../common/app_snackbar.dart';
import '../common/empty_state_view.dart';
import '../common/fila_semana.dart';
import '../common/lista_agrupada.dart';
import 'ajuste_sheet.dart';
import 'ficha_persona.dart';
import '../../domain/logic/redondeo_proyeccion.dart';
import 'agregar_masivo_sheet.dart';
import 'proyecciones_guardadas_sheet.dart';
import 'redondeo_sheet.dart';
import 'proyeccion_controller.dart';
import 'proyeccion_pdf.dart';
import 'proyeccion_tabla.dart';

part 'proyeccion_lista.dart';

/// Anchos de la tabla. Se declaran juntos porque el encabezado, el cuerpo y el
/// pie TIENEN que medir lo mismo: son tres filas independientes que solo se ven
/// como una tabla si sus columnas coinciden al pixel.
class _Col {
  /// Mínimos. En un teléfono la tabla mide esto y se desplaza de lado; en una
  /// pantalla más ancha crece (ver [_Anchos.para]).
  static const nombre = 168.0;
  static const dia = 44.0;
  static const dias = 52.0;
  static const subtotal = 108.0;
  static const menu = 40.0;

  static const desplazable = dia * 7 + dias + subtotal + menu;
}

/// Los anchos ya resueltos para el ancho de pantalla que toca.
///
/// Existe porque con anchos FIJOS la tabla medía 677 px y en la tableta se
/// quedaba pegada a la izquierda con media pantalla muerta, mientras los
/// nombres se truncaban en 168 px («Camilo Martínez …») teniendo espacio de
/// sobra al lado. Los mismos números en un teléfono siguen siendo correctos:
/// ahí no sobra nada y todo se queda en el mínimo.
class _Anchos {
  const _Anchos({
    required this.nombre,
    required this.dia,
    required this.dias,
    required this.subtotal,
    required this.menu,
  });

  final double nombre;
  final double dia;
  final double dias;
  final double subtotal;
  final double menu;

  double get desplazable => dia * 7 + dias + subtotal + menu;

  /// Lo que mide la tabla completa, incluido el divisor de 1 px.
  double get total => nombre + 1 + desplazable;

  /// Reparte [disponible] entre las columnas.
  ///
  /// El sobrante se da PRIMERO al nombre, que es la columna que de verdad lo
  /// necesita —ahí van nombre, puesto y salario— pero con tope: una columna de
  /// nombres de 700 px se ve absurda y aleja el subtotal del renglón. Lo que
  /// quede después se reparte entre los días, que ganan blanco alrededor de la
  /// palomita sin cambiar de significado.
  factory _Anchos.para(double disponible, [double escala = 1]) {
    // 1 px del divisor vertical entre la mitad fija y la desplazable.
    final sobra =
        disponible - (_Col.nombre + _Col.desplazable) * escala - 1;
    if (sobra <= 0) {
      return _Anchos(
        nombre: _Col.nombre * escala,
        dia: _Col.dia * escala,
        dias: _Col.dias * escala,
        subtotal: _Col.subtotal * escala,
        menu: _Col.menu * escala,
      );
    }

    final extraNombre = sobra.clamp(0.0, 132.0); // hasta 300 en total
    var resto = sobra - extraNombre;

    // El resto entre las 9 columnas desplazables (7 días + días + subtotal),
    // con tope por columna para que no queden celdas gigantes y vacías.
    final extraDia = (resto / 9).clamp(0.0, 20.0);
    resto -= extraDia * 9;
    final extraAncha = (resto / 2).clamp(0.0, 60.0);

    return _Anchos(
      nombre: _Col.nombre * escala + extraNombre,
      dia: _Col.dia * escala + extraDia,
      dias: _Col.dias * escala + extraDia,
      subtotal: _Col.subtotal * escala + extraAncha,
      menu: _Col.menu * escala,
    );
  }
}

/// Ancho máximo de TODO el contenido: cinta de totales, controles y tabla.
///
/// Es el mismo número para los tres a propósito. La cinta repartía sus métricas
/// con `Expanded` sobre el ancho completo, así que en la tableta «RAYA
/// PROYECTADA» quedaba a la izquierda y «DÍAS-HOMBRE» a media pantalla, con un
/// vacío enorme en medio — mientras la tabla, más angosta, iba por su lado. Con
/// un solo ancho compartido las tres bandas se alinean y la pantalla se lee
/// como una sola composición en vez de tres cosas sueltas.
const _anchoMaxContenido = 1100.0;

/// Centra y limita el ancho de una banda de la pantalla.
class _Columna extends StatelessWidget {
  const _Columna({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _anchoMaxContenido),
          child: child,
        ),
      );
}

const _altoRenglon = 52.0;
const _altoGrupo = 38.0;
const _escalaMaxima = 1.4;

/// Cuánto crece la letra del teléfono. Las medidas de la tabla se multiplican
/// por esto, o los nombres y las fechas se cortarían dentro de su celda.
double _escalaDe(BuildContext context) =>
    (MediaQuery.textScalerOf(context).scale(10) / 10)
        .clamp(1.0, _escalaMaxima);

const _nombresDia = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
const _mesesCortos = [
  '', 'ene', 'feb', 'mar', 'abr', 'may', 'jun',
  'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
];

/// Proyección de nómina: arma la raya ESPERADA de una semana.
///
/// Es un escenario, no una captura. Nada de lo que se toca aquí escribe en
/// `asistencias` ni en `destajos` — de ahí la franja azul permanente y el
/// punteado de las celdas estimadas.
class ProyeccionScreen extends ConsumerStatefulWidget {
  const ProyeccionScreen({super.key, this.obraId});

  /// Si viene, la pantalla abre filtrada a esa obra (entrada desde el detalle
  /// de obra). Null = todas las obras activas (entrada desde Resumen).
  final String? obraId;

  @override
  ConsumerState<ProyeccionScreen> createState() => _ProyeccionScreenState();
}

class _ProyeccionScreenState extends ConsumerState<ProyeccionScreen> {
  @override
  void initState() {
    super.initState();
    // El filtro de obra es un provider global (lo comparte el diálogo de
    // candidatos), así que se fija al entrar en vez de guardarse en el widget.
    if (widget.obraId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(obraFiltroProyeccionProvider.notifier).state = widget.obraId;
      });
    }
  }

  /// Siembra el escenario en cuanto hay datos, una sola vez por semana.
  ///
  /// Va en un post-frame y no dentro de `build` porque escribir en un provider
  /// mientras se construye el árbol es justo lo que Riverpod prohíbe.
  void _sembrarSiHaceFalta() {
    final notifier = ref.read(proyeccionEstadoProvider.notifier);
    if (!notifier.necesitaSiembra) return;

    final sugeridos = ref.read(participantesSugeridosProvider);
    if (sugeridos.isEmpty) return; // todavía no cargan los colaboradores

    final colabs =
        ref.read(colaboradoresProvider).asData?.value ?? const <db.Colaborador>[];
    final sueldos = ref.read(sueldosPorColaboradorProvider).asData?.value ??
        const <String, db.ColaboradorSueldoRow>{};
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      notifier.sembrar(
        participantes: sugeridos,
        // El sueldo (y con él los días/semana) vive en `colaborador_sueldo`
        // desde el esquema v10. Sin fila → 6, el default de la tabla.
        diasPorColaborador: {
          for (final c in colabs) c.id: sueldos[c.id]?.diasSemana ?? 6,
        },
        destajoCapturado: ref.read(destajoCapturadoSemanaProvider),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    // Puerta de rol. La navegación ya esconde la entrada, pero la pantalla se
    // defiende sola: un deep link o una ruta guardada no deben poder saltársela.
    if (!ref.watch(puedeVerSueldosProvider)) {
      return Scaffold(
        appBar: AppBar(title: const Text('Proyección de nómina')),
        body: const EmptyStateView(
          icon: Icons.lock_outline,
          title: 'No tienes acceso a la proyección de nómina.',
          hint: 'Solo los socios, los supervisores y el contador pueden verla.',
        ),
      );
    }

    _sembrarSiHaceFalta();

    final vista = ref.watch(proyeccionVistaProvider);
    final colores = context.colores;
    final enLista =
        MediaQuery.sizeOf(context).width < anchoMinimoTablaSemana;
    final letraDelTelefono = MediaQuery.textScalerOf(context);

    final pantalla = Scaffold(
      backgroundColor: colores.page,
      appBar: _appBar(context),
      body: enLista
          ? _cuerpoLista(vista, letraDelTelefono)
          : Column(
        children: [
          const _BannerModo(),
          _CintaTotales(
              // La llave por semana descarta el total anterior al cambiar de
              // semana: si no, el delta anunciaría como «cambio» el salto entre
              // dos escenarios distintos.
              key: ValueKey(ref.watch(semanaProyeccionProvider)),
              resultado: vista.resultado,
              redondeada: vista.redondeada,
              plazas: _resumenPlazas(vista),
              obraNombre: vista.nombreObraFiltro),
          if (_resumenPlazas(vista).cuantas > 0)
            _AvisoPlazas(
              cuantas: _resumenPlazas(vista).cuantas,
              monto: _resumenPlazas(vista).monto,
              total: vista.redondeada.total.mostrado,
            ),
          _Controles(vista: vista),
          Expanded(child: _cuerpo(context, vista)),
        ],
      ),
      bottomNavigationBar: _BarraAcciones(vista: vista),
    );
    // Tope de letra para la tabla y las barras, que son densas: al 200 % se
    // comían el alto y no quedaban renglones. La lista del teléfono y la ficha
    // de cada persona sí crecen completas.
    return MediaQuery.withClampedTextScaling(
        maxScaleFactor: _escalaMaxima, child: pantalla);
  }

  /// En el teléfono: el total fijo y TODO lo demás desplazable, para que los
  /// avisos no le quiten a la gente su lugar en una pantalla chica.
  Widget _cuerpoLista(ProyeccionVista vista, TextScaler letra) => Column(
        children: [
          _CintaTotales(
              key: ValueKey(ref.watch(semanaProyeccionProvider)),
              resultado: vista.resultado,
              redondeada: vista.redondeada,
              plazas: _resumenPlazas(vista),
              obraNombre: vista.nombreObraFiltro,
              enLista: vista),
          Expanded(
            child: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: letra),
                child: _ListaProyeccion(
                    vista: vista,
                    grupos: _grupos(vista),
                    plazas: _resumenPlazas(vista)),
              ),
            ),
          ),
        ],
      );

  // ── Barra superior ────────────────────────────────────────────────────────

  PreferredSizeWidget _appBar(BuildContext context) {
    final lunes = ref.watch(semanaProyeccionProvider);
    // Se observa el escenario (no solo se lee) para que el punto de «hay
    // cambios» aparezca en cuanto se mueve algo.
    final escenario = ref.watch(proyeccionEstadoProvider);
    final hayGente = escenario.participantes.isNotEmpty;
    final hayPlazas = escenario.participantes.any(esPlaza);
    final hayEquipo = escenario.participantes.any((id) => !esPlaza(id));
    final tocado = ref.read(proyeccionEstadoProvider.notifier).tocado;

    final sesion = ref.watch(sesionProyeccionProvider);

    // En un teléfono la semana baja a su propia línea: junto al título lo dejaba
    // en «Proyec…», y con una guardada abierta no se sabía cuál era.
    final angosta =
        MediaQuery.sizeOf(context).width < anchoMinimoTablaSemana;
    final semana = <Widget>[
      IconButton(
        icon: const Icon(Icons.chevron_left),
        tooltip: 'Semana anterior',
        onPressed: () => _moverSemana(-1),
      ),
      Center(
        child: Text(_rangoSemana(lunes),
            style: Theme.of(context).textTheme.labelLarge),
      ),
      IconButton(
        icon: const Icon(Icons.chevron_right),
        tooltip: 'Semana siguiente',
        onPressed: () => _moverSemana(1),
      ),
      // Avisa que hay trabajo sin guardar ANTES de tocar un chevrón que lo
      // borraría. En palabras: un punto de color no lo entendía nadie.
      if (tocado && !sesion.soloLectura)
        const Center(
          child: Padding(
            padding: EdgeInsets.only(left: 4),
            child: AppBadge('Sin guardar', tone: BadgeTone.warning),
          ),
        ),
    ];

    return AppBar(
      bottom: angosta
          ? PreferredSize(
              preferredSize: const Size.fromHeight(48),
              child: SizedBox(
                height: 48,
                // Con letra grande encoge en vez de desbordarse.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(mainAxisSize: MainAxisSize.min, children: semana),
                ),
              ),
            )
          : null,
      // El título dice QUÉ proyección se está viendo. Con memoria, «Proyección
      // de nómina» a secas ya no identifica nada: puede haber diez guardadas.
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(sesion.tieneArchivo ? sesion.nombre : 'Proyección de nómina',
              maxLines: 1, overflow: TextOverflow.ellipsis),
          if (sesion.tieneArchivo)
            Text(
              sesion.soloLectura ? 'Solo lectura' : 'Editando',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: context.colores.textMuted, fontSize: 11),
            ),
        ],
      ),
      actions: [
        if (!angosta) ...semana,
        PopupMenuButton<String>(
          onSelected: (v) async {
            // «Ir a la semana actual» tira el escenario igual que un chevrón:
            // pregunta lo mismo.
            if (v == 'hoy' && await _confirmarCambioDeSemana()) {
              ref
                  .read(sesionProyeccionProvider.notifier)
                  .irASemana(lunesDeLaSemana(DateTime.now()));
            }
            if (v == 'reiniciar') _confirmarReinicio();
            if (v == 'vacia') _nuevaVacia();
            if (v == 'quitarTodos') _quitarATodos();
            if (v == 'quitarEquipo') _quitarATodos(dejarPlazas: true);
            if (v == 'guardadas' && context.mounted) {
              await mostrarProyeccionesGuardadas(context);
            }
            if (v == 'redondeo' && context.mounted) {
              await mostrarRedondeoSheet(context);
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(
                value: 'guardadas',
                child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.folder_open_outlined, size: 20),
                    title: Text('Proyecciones guardadas…'))),
            PopupMenuItem(
              value: 'redondeo',
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calculate_outlined, size: 20),
                title: const Text('Redondear cifras…'),
                subtitle: Text(
                    ref.read(proyeccionEstadoProvider).redondeo.resumenCorto,
                    style: const TextStyle(fontSize: 11)),
              ),
            ),
            const PopupMenuDivider(),
            const PopupMenuItem(
                value: 'hoy', child: Text('Ir a la semana actual')),
            const PopupMenuItem(
                value: 'vacia', child: Text('Nueva proyección vacía')),
            if (!sesion.soloLectura && hayGente)
              const PopupMenuItem(
                  value: 'quitarTodos', child: Text('Quitar a todos')),
            if (!sesion.soloLectura && hayGente && hayPlazas && hayEquipo)
              const PopupMenuItem(
                  value: 'quitarEquipo',
                  child: Text('Quitar al equipo y dejar las plazas')),
            const PopupMenuItem(
                value: 'reiniciar', child: Text('Reiniciar la proyección')),
          ],
        ),
      ],
    );
  }

  /// Cambia de semana, preguntando si hay trabajo que se perdería.
  ///
  /// El escenario vive en memoria y cambiar de semana lo borra: los chevrones
  /// hacen el mismo daño que «Reiniciar», que sí confirmaba. Antes se llevaban
  /// entera la semana armada sin decir nada.
  Future<void> _moverSemana(int direccion) async {
    if (!await _confirmarCambioDeSemana()) return;

    final actual = ref.read(semanaProyeccionProvider);
    final lunes = DateTime.fromMillisecondsSinceEpoch(actual);
    ref.read(sesionProyeccionProvider.notifier).irASemana(
        DateTime(lunes.year, lunes.month, lunes.day + 7 * direccion)
            .millisecondsSinceEpoch);
  }

  /// `true` si se puede tirar el escenario: o no había nada armado, o el
  /// usuario dijo que sí.
  Future<bool> _confirmarCambioDeSemana() async {
    if (!ref.read(proyeccionEstadoProvider.notifier).tocado) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cambiar de semana?'),
        content: const Text(
            'Se pierde lo que armaste en esta semana: los días, los salarios, '
            'los destajos y los ajustes. Si lo quieres conservar, guárdalo antes.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Quedarme aquí')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Ir de todos modos')),
        ],
      ),
    );
    return ok == true && mounted;
  }

  /// Empieza sin nadie, para armar una proyección solo con puestos ficticios.
  Future<void> _nuevaVacia() async {
    if (ref.read(proyeccionEstadoProvider.notifier).tocado) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('¿Empezar una proyección vacía?'),
          content: const Text(
              'Tienes cambios sin guardar en pantalla y se van a perder.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Empezar vacía')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    ref.read(sesionProyeccionProvider.notifier).nuevaVacia();
  }

  /// No pregunta porque se puede deshacer: el aviso devuelve el escenario entero.
  void _quitarATodos({bool dejarPlazas = false}) {
    final notifier = ref.read(proyeccionEstadoProvider.notifier);
    final deshacer =
        ref.read(proyeccionEstadoProvider.notifier).puntoDeRegreso();
    if (!notifier.quitarATodos(dejarPlazas: dejarPlazas)) return;
    showAppSnack(
      context,
      dejarPlazas
          ? 'Se quitó al equipo. Quedan solo las plazas.'
          : 'Se quitó a todos de la proyección.',
      onUndo: deshacer,
    );
  }

  Future<void> _confirmarReinicio() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Reiniciar la proyección?'),
        content: const Text(
            'Se vuelve a la propuesta inicial y se pierde lo que hayas movido: '
            'días, salarios, destajos y ajustes. No afecta al pase de lista.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Reiniciar')),
        ],
      ),
    );
    if (ok == true && mounted) {
      // `nueva()` y no `reiniciar()` a secas: también suelta la guardada, para
      // que «Guardar» no la reemplace por el escenario vacío.
      ref.read(sesionProyeccionProvider.notifier).nueva();
    }
  }

  // ── Cuerpo ────────────────────────────────────────────────────────────────

  /// Cuántas plazas hipotéticas hay en pantalla y cuánto suman.
  ///
  /// Se calcula sobre los renglones YA calculados y con el redondeo aplicado,
  /// para que la resta de la cinta («sin ellas la raya es de…») cuadre con lo
  /// que se está enseñando arriba.
  ({int cuantas, double monto}) _resumenPlazas(ProyeccionVista vista) {
    var cuantas = 0;
    var monto = 0.0;
    for (final r in vista.resultado.renglones) {
      if (!esPlaza(r.colaborador.id)) continue;
      cuantas++;
      monto += vista.redondeada.raya(r).mostrado;
    }
    return (cuantas: cuantas, monto: monto);
  }

    Widget _cuerpo(BuildContext context, ProyeccionVista vista) {
    if (vista.cargando && vista.resultado.renglones.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (vista.resultado.renglones.isEmpty) {
      return const _ProyeccionVacia();
    }

    final colores = context.colores;
    // Los anchos se resuelven con el ancho REAL disponible, no con constantes:
    // en la tableta sobraban ~900 px que quedaban en negro a la derecha
    // mientras los nombres se truncaban.
    return LayoutBuilder(
      builder: (context, restricciones) {
        // El mismo tope que la cinta y los controles, para que las tres bandas
        // queden alineadas en vez de cada una con su propio ancho.
        final disponible = restricciones.maxWidth < _anchoMaxContenido
            ? restricciones.maxWidth
            : _anchoMaxContenido;
        final escala = _escalaDe(context);
        final anchos = _Anchos.para(disponible, escala);
        // Si aun creciendo sobra lugar —una tableta ancha—, la tabla se CENTRA
        // en vez de quedarse pegada a la izquierda. Estirar siete columnas de
        // palomita hasta llenar 1600 px daría celdas enormes y vacías; unos
        // márgenes parejos se leen como una decisión y no como un hueco.
        final tabla = TablaCongelada(
          anchoColumnaFija: anchos.nombre,
          altoEncabezado: 46 * escala,
          altoPie: 54 * escala,
          colorBorde: colores.border,
          colorEncabezado: colores.surfaceMuted,
          encabezadoFijo: const _EncabezadoNombre(),
          encabezadoDesplazable: _EncabezadoDias(vista: vista, anchos: anchos),
          renglones: _renglones(context, vista, anchos),
          pieFijo: const _PieFijo(),
          pieDesplazable:
              _PieTotales(
                  resultado: vista.resultado,
                  redondeada: vista.redondeada,
                  anchos: anchos),
        );

        if (anchos.total >= restricciones.maxWidth) return tabla;
        return Center(
          child: SizedBox(width: anchos.total, child: tabla),
        );
      },
    );
  }

  /// Su obra, con la que le haya puesto el escenario encima.
  String _obraDe(ProyeccionVista vista, String id) => ref
      .read(proyeccionEstadoProvider)
      .obraBaseDe(id, vista.obraPorColaborador[id] ?? '');

  /// La gente agrupada como se pidió. La usan la tabla y la lista, para que las
  /// dos enseñen los mismos grupos con los mismos subtotales.
  List<_Grupo> _grupos(ProyeccionVista vista) {
    final agrupar = ref.watch(agruparProyeccionProvider);
    final todos = vista.resultado.renglones;
    if (agrupar == AgruparPor.ninguno) {
      return [(nombre: null, cuadrillaId: null, subtotal: 0, renglones: todos)];
    }

    final porGrupo = <String, List<ProyeccionRenglon>>{};
    for (final r in todos) {
      final clave = agrupar == AgruparPor.obra
          ? _obraDe(vista, r.colaborador.id)
          : (r.cuadrillaId ?? '');
      (porGrupo[clave] ??= []).add(r);
    }
    return [
      for (final MapEntry(key: clave, value: items) in porGrupo.entries)
        (
          nombre: agrupar == AgruparPor.obra
              ? (vista.nombreObra[clave] ?? 'Sin obra')
              : (vista.nombreCuadrilla[clave] ?? 'Sin cuadrilla'),
          // Solo una cuadrilla real admite un ajuste dirigido a ella; un grupo
          // por obra o el cajón de «sin cuadrilla» no tienen a quién cargárselo.
          cuadrillaId:
              agrupar == AgruparPor.cuadrilla && clave.isNotEmpty ? clave : null,
          // Se suma lo MOSTRADO y no lo exacto: con redondeo activo, un subtotal
          // exacto debajo de renglones redondeados no cuadraría con lo que se ve.
          subtotal: vista.redondeada.subtotalDe(items).mostrado,
          renglones: items,
        ),
    ];
  }

  /// Arma los renglones ya agrupados. Cada grupo mete una fila de encabezado con
  /// su subtotal, que es la cifra que de verdad se compara entre cuadrillas.
  List<RenglonTabla> _renglones(
      BuildContext context, ProyeccionVista vista, _Anchos anchos) {
    final resultado = vista.resultado;
    final escala = _escalaDe(context);
    final salida = <RenglonTabla>[];

    void agregarRenglon(ProyeccionRenglon r) {
      salida.add(RenglonTabla(
        alto: _altoRenglon * escala,
        fijo: _CeldaNombre(renglon: r, vista: vista),
        desplazable: _CeldaDatos(renglon: r, vista: vista, anchos: anchos),
      ));
    }

    for (final g in _grupos(vista)) {
      if (g.nombre != null) {
        salida.add(RenglonTabla(
          alto: _altoGrupo * escala,
          esGrupo: true,
          fijo: _EtiquetaGrupo(nombre: g.nombre!, cuantos: g.renglones.length),
          desplazable: _SubtotalGrupo(
            subtotal: g.subtotal,
            cuadrillaId: g.cuadrillaId,
            nombreCuadrilla: g.nombre!,
            anchos: anchos,
          ),
        ));
      }
      g.renglones.forEach(agregarRenglon);
    }

    // Ajustes de cuadrilla que NO se repartieron: son parte del total y tienen
    // que verse, o el gran total no cuadraría con la suma de los renglones.
    for (final linea in resultado.lineasCuadrilla.where((l) => !l.repartido)) {
      salida.add(RenglonTabla(
        alto: _altoRenglon * escala,
        fijo: _LineaCuadrillaNombre(
          nombre: vista.nombreCuadrilla[linea.cuadrillaId] ?? 'Cuadrilla',
          ajuste: linea.ajuste,
        ),
        desplazable: _LineaCuadrillaMonto(linea: linea, anchos: anchos),
      ));
    }

    return salida;
  }
}

/// Un grupo de la tabla o de la lista. Sin nombre = vista «Plano».
typedef _Grupo = ({
  String? nombre,
  String? cuadrillaId,
  double subtotal,
  List<ProyeccionRenglon> renglones,
});

class _ProyeccionVacia extends StatelessWidget {
  const _ProyeccionVacia();

  @override
  Widget build(BuildContext context) => const EmptyStateView(
        icon: Icons.group_add_outlined,
        title: 'No hay nadie en la proyección.',
        hint: 'Con «Agregar» metes a gente del equipo o plazas ficticias: '
            'puesto o apodo, sueldo y cuántas personas.',
      );
}

String _rangoSemana(int lunesMillis) {
  final lunes = DateTime.fromMillisecondsSinceEpoch(lunesMillis);
  final domingo = DateTime(lunes.year, lunes.month, lunes.day + 6);
  final mismoMes = lunes.month == domingo.month;
  return mismoMes
      ? '${lunes.day}–${domingo.day} ${_mesesCortos[lunes.month]}'
      : '${lunes.day} ${_mesesCortos[lunes.month]} – '
          '${domingo.day} ${_mesesCortos[domingo.month]}';
}

// ═══════════════════════════════════════════════════════════════════════════
// Franja de modo
// ═══════════════════════════════════════════════════════════════════════════

/// Aviso permanente de que esto NO es la nómina.
///
/// No se puede cerrar a propósito: el riesgo real de esta pantalla es que
/// alguien confunda un escenario con la raya y pague con él.
class _BannerModo extends ConsumerWidget {
  const _BannerModo({this.compacto = false});

  /// En la lista del teléfono: dice los colores de sus días, en menos palabras.
  final bool compacto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colores;
    final simulando = ref.watch(
        proyeccionEstadoProvider.select((e) => e.simularCompleta));
    final sesion = ref.watch(sesionProyeccionProvider);

    // El aviso de solo lectura manda sobre los demás: es la información que
    // explica por qué la pantalla no responde a los toques, y llega antes que
    // cualquier matiz sobre lo capturado.
    if (sesion.soloLectura) {
      return Container(
        width: double.infinity,
        color: c.neutralSoft,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(Icons.visibility_outlined, size: 17, color: c.textMuted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Solo lectura. Estás consultando «${sesion.nombre}» sin poder '
                'cambiarla.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: c.text, fontWeight: FontWeight.w600),
              ),
            ),
            TextButton(
              onPressed: () =>
                  ref.read(sesionProyeccionProvider.notifier).editarLaAbierta(),
              child: const Text('Editar'),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      color: simulando ? c.warningSoft : c.infoSoft,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Icon(simulando ? Icons.science_outlined : Icons.info_outline,
              size: 17, color: simulando ? c.warning : c.info),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              simulando
                  ? 'Hipótesis: se ignora lo capturado y puedes mover toda la '
                      'semana. Nada de esto toca el pase de lista.'
                  : compacto
                      ? 'Estás proyectando: en azul, tu estimado; en verde, lo '
                          'ya capturado.'
                      : 'Estás proyectando. Las celdas con color ya están '
                          'capturadas; las punteadas son estimaciones tuyas.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: simulando ? c.warning : c.info,
                  fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Cinta de totales
// ═══════════════════════════════════════════════════════════════════════════

/// Cinta de totales.
///
/// Es `Stateful` solo por el delta: para decir QUÉ cambió hay que recordar
/// cuánto valía el total antes del último toque, y eso no cabe en un valor
/// derivado.
class _CintaTotales extends StatefulWidget {
  const _CintaTotales(
      {super.key,
      required this.resultado,
      required this.obraNombre,
      required this.redondeada,
      required this.plazas,
      this.enLista});
  final ProyeccionResultado resultado;

  /// Con valor, se pinta compacta para la lista del teléfono ([_TotalFijo]).
  final ProyeccionVista? enLista;

  /// El mismo resultado, visto con el redondeo del escenario.
  final ProyeccionRedondeada redondeada;

  /// Cuántas plazas hipotéticas hay y cuánto suman. Es la cifra que la cinta
  /// tiene que confesar: un total que mezcla gente real con gente imaginaria y
  /// se presenta como uno solo es un número que alguien lleva al banco.
  final ({int cuantas, double monto}) plazas;

  /// Nombre de la obra que se está viendo, vacío si son todas.
  final String obraNombre;

  @override
  State<_CintaTotales> createState() => _CintaTotalesState();
}

class _CintaTotalesState extends State<_CintaTotales> {
  double? _delta;
  late double _totalPrevio = widget.resultado.total;
  int _generacion = 0;

  @override
  void didUpdateWidget(_CintaTotales viejo) {
    super.didUpdateWidget(viejo);
    final diferencia = widget.resultado.total - _totalPrevio;
    _totalPrevio = widget.resultado.total;
    if (diferencia.abs() < 0.005) return;

    // El aviso se borra solo. La generación evita que el temporizador de un
    // cambio viejo apague el delta de uno nuevo cuando se toca dos veces
    // seguidas.
    final gen = ++_generacion;
    setState(() => _delta = diferencia);
    Future.delayed(const Duration(milliseconds: 2600), () {
      if (mounted && gen == _generacion) setState(() => _delta = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.enLista case final vista?) {
      return _TotalFijo(vista: vista, delta: _delta);
    }
    final c = context.colores;
    final resultado = widget.resultado;
    return Container(
      color: c.surface,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: _Columna(
          child: Column(
        children: [
          Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 3,
            child: _Metrica(
              // Con filtro el total NO es el global: es el de esa obra, con los
              // días prestados que llegaron y sin los que se fueron. Decirlo
              // evita leer una cifra parcial como si fuera la de la empresa.
              etiqueta: widget.obraNombre.isEmpty
                  ? 'Raya proyectada'
                  : 'Raya de ${widget.obraNombre}',
              valor: Fmt.money(widget.redondeada.total.mostrado),
              grande: true,
              delta: _delta,
              // Con redondeo activo, el exacto viaja debajo: nunca se enseña
              // una cifra redondeada sin decir de dónde salió.
              original: widget.redondeada.total.redondeado
                  ? widget.redondeada.total.exacto
                  : null,
            ),
          ),
          Expanded(
            flex: 2,
            child: _Metrica(
              etiqueta: 'Días-hombre',
              valor: _sinCeros(resultado.diasHombre),
              detalle: '${resultado.personas} personas',
            ),
          ),
          if (resultado.totalAjustes != 0)
            Expanded(
              flex: 2,
              child: _Metrica(
                etiqueta: 'Ajustes',
                valor: Fmt.money(resultado.totalAjustes),
                color: resultado.totalAjustes < 0 ? c.danger : c.success,
                detalle: 'destajos, anticipos\ny descuentos',
              ),
            ),
        ],
      ),
          const SizedBox(height: 10),
          _FirmeYEstimado(resultado: resultado),
        ],
      )),
    );
  }
}

/// Qué parte del total ya está en el pase de lista y cuál es estimación.
///
/// Con los mismos colores que los días: verde lo capturado, azul lo estimado.
class _FirmeYEstimado extends StatelessWidget {
  const _FirmeYEstimado({required this.resultado});
  final ProyeccionResultado resultado;

  @override
  Widget build(BuildContext context) {
    final c = context.colores;
    final t = Theme.of(context).textTheme;
    final firme = resultado.totalCapturado;
    final estimado = resultado.totalProyectado;
    // Los descuentos pueden dejar una parte en negativo: la barra solo reparte
    // lo positivo, y las cifras dicen lo exacto.
    final f = firme > 0 ? firme : 0.0;
    final e = estimado > 0 ? estimado : 0.0;
    final parte = f + e == 0 ? 0.0 : f / (f + e);
    Widget cifra(double monto, String que, Color color) => Text(
          '${Fmt.money(monto)} $que',
          style: t.bodySmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: parte,
              minHeight: 8,
              color: c.success,
              backgroundColor: f + e == 0 ? c.borderStrong : c.info,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          children: [
            cifra(firme, 'ya capturado', c.success),
            cifra(estimado, 'estimado', c.info),
          ],
        ),
      ],
    );
  }
}

/// Aviso de que parte del total no es gente contratada.
class _AvisoPlazas extends StatelessWidget {
  const _AvisoPlazas(
      {required this.cuantas,
      required this.monto,
      required this.total,
      this.todas = false});
  final int cuantas;
  final double monto;
  final double total;

  /// No hay nadie contratado: la resta daría cero y no dice nada.
  final bool todas;

  @override
  Widget build(BuildContext context) {
    final c = context.colores;
    return Container(
      width: double.infinity,
      color: c.accentSoft,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Icon(Icons.groups_2_outlined, size: 17, color: c.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              todas
                  ? 'Todas son plazas sin contratar.'
                  : 'Incluye ${cuantas == 1 ? '1 plaza' : '$cuantas plazas'} '
              'todavía sin contratar por ${Fmt.money(monto)}. '
              'Sin ${cuantas == 1 ? 'ella' : 'ellas'} la raya es de '
              '${Fmt.money(total - monto)}.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: c.accent, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

String _sinCeros(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

class _Metrica extends StatelessWidget {
  const _Metrica({
    required this.etiqueta,
    required this.valor,
    this.detalle,
    this.grande = false,
    this.color,
    this.delta,
    this.original,
  });

  final String etiqueta;
  final String valor;
  final String? detalle;
  final bool grande;
  final Color? color;

  /// Cifra exacta, cuando [valor] viene redondeado. Se pinta en chiquito.
  final double? original;

  /// Cuánto se movió el total con el último toque. Se muestra unos segundos.
  final double? delta;

  @override
  Widget build(BuildContext context) {
    final c = context.colores;
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(etiqueta.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.labelSmall
                ?.copyWith(color: c.textMuted, letterSpacing: 0.8, fontSize: 10)),
        const SizedBox(height: 2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(valor,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: (grande ? t.headlineSmall : t.titleMedium)?.copyWith(
                      color: color ?? c.textStrong,
                      fontWeight: FontWeight.bold,
                      fontFeatures: const [FontFeature.tabularFigures()])),
            ),
            // Decir QUÉ cambió, no solo cambiar el número: sin esto, mover un
            // día repinta un total distinto y toca adivinar cuánto se movió.
            if (delta != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: delta! > 0 ? c.successSoft : c.dangerSoft,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                    '${delta! > 0 ? '+' : '−'}${Fmt.money(delta!.abs())}',
                    style: t.labelMedium?.copyWith(
                        color: delta! > 0 ? c.success : c.danger,
                        fontWeight: FontWeight.bold,
                        fontFeatures: const [FontFeature.tabularFigures()])),
              ),
            ],
          ],
        ),
        if (original != null)
          Text('antes ${Fmt.money(original!)}',
              style: t.bodySmall?.copyWith(
                  color: c.textMuted,
                  fontSize: 10.5,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        if (detalle != null)
          Text(detalle!,
              style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: 11)),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Controles
// ═══════════════════════════════════════════════════════════════════════════

class _Controles extends ConsumerWidget {
  const _Controles({required this.vista});
  final ProyeccionVista vista;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colores;
    final obraFiltro = ref.watch(obraFiltroProyeccionProvider);
    final agrupar = ref.watch(agruparProyeccionProvider);
    final simulando =
        ref.watch(proyeccionEstadoProvider.select((e) => e.simularCompleta));

    return Container(
      color: c.surface,
      padding: const EdgeInsets.fromLTRB(12, 0, 4, 8),
      child: _Columna(
          child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            DropdownButton<String?>(
              value: obraFiltro,
              underline: const SizedBox.shrink(),
              isDense: true,
              hint: const Text('Todas las obras'),
              items: [
                const DropdownMenuItem(value: null, child: Text('Todas las obras')),
                ...vista.nombreObra.entries.map((e) =>
                    DropdownMenuItem(value: e.key, child: Text(e.value))),
              ],
              onChanged: (v) =>
                  ref.read(obraFiltroProyeccionProvider.notifier).state = v,
            ),
            const SizedBox(width: 12),
            SegmentedButton<AgruparPor>(
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: const [
                ButtonSegment(value: AgruparPor.cuadrilla, label: Text('Cuadrilla')),
                ButtonSegment(value: AgruparPor.obra, label: Text('Obra')),
                ButtonSegment(value: AgruparPor.ninguno, label: Text('Plano')),
              ],
              selected: {agrupar},
              onSelectionChanged: (s) =>
                  ref.read(agruparProyeccionProvider.notifier).state = s.first,
            ),
            const SizedBox(width: 12),
            FilterChip(
              label: const Text('Simular semana completa'),
              selected: simulando,
              onSelected: (v) => ref
                  .read(proyeccionEstadoProvider.notifier)
                  .setSimularCompleta(v),
            ),
          ],
        ),
      )),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Encabezados de la tabla
// ═══════════════════════════════════════════════════════════════════════════

class _EncabezadoNombre extends StatelessWidget {
  const _EncabezadoNombre();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text('COLABORADOR',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: context.colores.textMuted,
                  fontSize: 10,
                  letterSpacing: 0.8)),
        ),
      );
}

/// A quién se le puede mover ese día: los destajistas no tienen días (prenderles
/// celdas no cambiaría el cálculo) y lo capturado no se toca sin simular.
({List<String> ids, Set<String> bloqueados}) _movibles(
    WidgetRef ref, ProyeccionVista vista, int dia) {
  final simulando = ref.read(proyeccionEstadoProvider).simularCompleta;
  final ids = vista.resultado.renglones
      .where((r) => r.colaborador.tipoPago == dom.TipoPago.dia)
      .map((r) => r.colaborador.id)
      .toList();
  return (
    ids: ids,
    bloqueados: {
      for (final id in ids)
        if (!simulando && (vista.diasBloqueados[id]?.contains(dia) ?? false)) id,
    },
  );
}

void _alternarColumna(WidgetRef ref, ProyeccionVista vista, int dia) {
  final m = _movibles(ref, vista, dia);
  ref
      .read(proyeccionEstadoProvider.notifier)
      .alternarColumna(dia, m.ids, bloqueados: m.bloqueados);
}

/// Si tocar ese día lo apagaría: la misma regla de `alternarColumna`.
bool _todosTienenDia(WidgetRef ref, ProyeccionVista vista, int dia) {
  final m = _movibles(ref, vista, dia);
  final estado = ref.read(proyeccionEstadoProvider);
  final movibles = m.ids.where((id) => !m.bloqueados.contains(id));
  return movibles.isNotEmpty && movibles.every((id) => estado.tieneDia(id, dia));
}

/// Encabezado de los siete días. Cada día es un botón: prende o apaga la
/// columna completa para todos los que se puedan mover.
class _EncabezadoDias extends ConsumerWidget {
  const _EncabezadoDias({required this.vista, required this.anchos});
  final ProyeccionVista vista;
  final _Anchos anchos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colores;
    final t = Theme.of(context).textTheme;
    final lunes = ref.watch(semanaProyeccionProvider);
    final hoy = indiceDiaSemana(lunes, Semana.inicioDia(DateTime.now()));

    return SizedBox(
      width: anchos.desplazable,
      child: Row(
        children: [
          for (var d = 0; d < 7; d++)
            SizedBox(
              width: anchos.dia,
              child: InkWell(
                onTap: () => _alternarColumna(ref, vista, d),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(_nombresDia[d],
                        style: t.labelSmall?.copyWith(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: d == hoy
                                ? c.info
                                : (d == 6 ? c.textMuted : c.textStrong))),
                    Text(
                        '${DateTime.fromMillisecondsSinceEpoch(fechaDelDia(lunes, d)).day}',
                        style: t.labelSmall
                            ?.copyWith(fontSize: 9, color: c.textMuted)),
                  ],
                ),
              ),
            ),
          _celdaTitulo('DÍAS', anchos.dias, context),
          _celdaTitulo('SUBTOTAL', anchos.subtotal, context),
          SizedBox(width: anchos.menu),
        ],
      ),
    );
  }

  Widget _celdaTitulo(String texto, double ancho, BuildContext context) =>
      SizedBox(
        width: ancho,
        child: Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(texto,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: context.colores.textMuted,
                    fontSize: 10,
                    letterSpacing: 0.6)),
          ),
        ),
      );
}

// ═══════════════════════════════════════════════════════════════════════════
// Renglones
// ═══════════════════════════════════════════════════════════════════════════

class _EtiquetaGrupo extends StatelessWidget {
  const _EtiquetaGrupo({required this.nombre, required this.cuantos});
  final String nombre;
  final int cuantos;

  @override
  Widget build(BuildContext context) {
    final c = context.colores;
    return Container(
      color: c.surfaceMuted,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          Flexible(
            child: Text(nombre,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .labelLarge
                    ?.copyWith(color: c.textStrong, fontSize: 12.5)),
          ),
          const SizedBox(width: 6),
          Text('$cuantos',
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: c.textMuted, fontSize: 10)),
        ],
      ),
    );
  }
}

class _SubtotalGrupo extends ConsumerWidget {
  const _SubtotalGrupo({
    required this.subtotal,
    required this.cuadrillaId,
    required this.nombreCuadrilla,
    required this.anchos,
  });

  final double subtotal;
  final String? cuadrillaId;
  final String nombreCuadrilla;
  final _Anchos anchos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colores;
    return Container(
      width: anchos.desplazable,
      color: c.surfaceMuted,
      child: Row(
        children: [
          const Spacer(),
          if (cuadrillaId != null)
            IconButton(
              iconSize: 17,
              visualDensity: VisualDensity.compact,
              tooltip: 'Ajuste a $nombreCuadrilla',
              icon: Icon(Icons.playlist_add, color: c.textMuted),
              onPressed: () => mostrarAjusteSheet(
                context,
                ref,
                destino: DestinoAjuste.cuadrilla,
                destinoId: cuadrillaId!,
                titulo: nombreCuadrilla,
              ),
            ),
          SizedBox(
            width: anchos.subtotal,
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(Fmt.money(subtotal),
                  textAlign: TextAlign.right,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: c.textStrong,
                      fontSize: 12.5,
                      fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ),
          SizedBox(width: anchos.menu),
        ],
      ),
    );
  }
}

/// Mitad congelada de un renglón: nombre, puesto y la puerta a su ficha.
///
/// El nombre es lo único que SIEMPRE se ve —no se va con el scroll horizontal—,
/// así que de él cuelga todo lo de la persona: sus días, su $/día, sus ajustes y
/// su salida de la proyección.
class _CeldaNombre extends ConsumerWidget {
  const _CeldaNombre({required this.renglon, required this.vista});
  final ProyeccionRenglon renglon;
  final ProyeccionVista vista;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colores;
    final t = Theme.of(context).textTheme;
    final id = renglon.colaborador.id;
    final obraBase = ref.watch(proyeccionEstadoProvider.select(
        (e) => e.obraBaseDe(id, vista.obraPorColaborador[id] ?? '')));
    final obra = vista.nombreObra[obraBase] ?? '';
    // Quien llegó prestado a la obra que se está viendo: se dice de dónde es,
    // para que no parezca de la casa con menos días.
    final visitante =
        vista.obraFiltro != null && obraBase != vista.obraFiltro;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: InkWell(
        onTap: () => mostrarFichaPersona(context, renglon.colaborador.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(renglon.colaborador.nombre,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: t.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: c.textStrong,
                                  fontSize: 13.5)),
                        ),
                        // Una plaza se distingue SIEMPRE de una persona: el
                        // renglón se ve igual y el dinero cuenta igual, pero
                        // detrás no hay nadie contratado.
                        if (esPlaza(renglon.colaborador.id)) ...[
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: c.accentSoft,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text('plaza',
                                style: t.bodySmall?.copyWith(
                                    color: c.accent,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ],
                    ),
                    Text(
                        visitante
                            ? 'prestado de $obra'
                            : renglon.esDestajista
                                ? 'A destajo · $obra'
                                : '${renglon.puestoNombre} · ${Fmt.money(renglon.salarioDia)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: t.bodySmall?.copyWith(
                            color: visitante ? c.warning : c.textMuted,
                            fontWeight:
                                visitante ? FontWeight.w600 : FontWeight.normal,
                            fontSize: 11)),
                  ],
                ),
              ),
              // La pista de que el renglón se abre. Sin ella, el nombre se lee
              // como una etiqueta y nadie descubre la ficha.
              Icon(Icons.chevron_right, size: 16, color: c.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mitad desplazable de un renglón: las siete celdas, los días, el subtotal y
/// el menú.
class _CeldaDatos extends ConsumerWidget {
  const _CeldaDatos({required this.renglon, required this.vista, required this.anchos});
  final ProyeccionRenglon renglon;
  final ProyeccionVista vista;
  final _Anchos anchos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colores;
    final t = Theme.of(context).textTheme;

    return Container(
      width: anchos.desplazable,
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          if (renglon.esDestajista)
            // Los siete días se colapsan en un solo campo: a destajo el pago no
            // lo mueve la asistencia.
            SizedBox(
              width: anchos.dia * 7,
              child: _CampoDestajo(renglon: renglon),
            )
          else
            for (final celda in renglon.celdas)
              SizedBox(
                width: anchos.dia,
                child: _Celda(
                  celda: celda,
                  colaboradorId: renglon.colaborador.id,
                  nombreObraDia: vista.nombreObra[celda.obraId] ?? '',
                ),
              ),
          SizedBox(
            width: anchos.dias,
            child: Text(
                renglon.esDestajista ? '—' : _sinCeros(renglon.diasTotales),
                textAlign: TextAlign.right,
                style: t.bodyMedium?.copyWith(
                    color: c.text,
                    fontFeatures: const [FontFeature.tabularFigures()])),
          ),
          SizedBox(
            width: anchos.subtotal,
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  MontoConRedondeo(
                    monto: vista.redondeada.raya(renglon),
                    alineacion: CrossAxisAlignment.end,
                    estilo: t.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600, color: c.textStrong),
                  ),
                  if (renglon.ajustes != 0)
                    Text(
                        '${renglon.ajustes > 0 ? '+' : ''}${Fmt.money(renglon.ajustes)}',
                        style: t.bodySmall?.copyWith(
                            fontSize: 10,
                            color:
                                renglon.ajustes < 0 ? c.danger : c.success)),
                ],
              ),
            ),
          ),
          SizedBox(
            width: anchos.menu,
            child: _MenuRenglon(renglon: renglon),
          ),
        ],
      ),
    );
  }
}

String _descripcionCelda(CeldaDia celda) => switch (celda.origen) {
      OrigenCelda.real when celda.fraccion > 0 =>
        'asistió (capturado, ${_sinCeros(celda.fraccion)})',
      OrigenCelda.real => 'faltó (capturado)',
      OrigenCelda.proyectada => 'se espera que asista',
      OrigenCelda.vacia => 'no cuenta',
    };

/// Una celda de día.
///
/// Los cuatro estados se distinguen por FORMA además de por color (relleno vs.
/// punteado, palomita vs. guion vs. punto): el color solo no comunica, y esta
/// tabla se lee a la intemperie con el sol pegando en la pantalla.
class _Celda extends ConsumerWidget {
  const _Celda({
    required this.celda,
    required this.colaboradorId,
    required this.nombreObraDia,
  });

  final CeldaDia celda;
  final String colaboradorId;

  /// Nombre de la obra de ESE día. Solo se usa cuando está prestado.
  final String nombreObraDia;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colores;

    late final Color fondo;
    late final Color tinta;
    late final IconData icono;
    late final BoxBorder? borde;

    // Un día prestado se ve pero no cuenta aquí: ámbar, con las iniciales de la
    // obra a la que se fue. Va PRIMERO porque manda sobre cualquier otro estado
    // —lo que hay que entender de esa celda es que está en otro lado.
    if (celda.prestado) {
      return _CeldaPrestada(celda: celda, nombreObra: nombreObraDia);
    }

    if (celda.origen == OrigenCelda.real) {
      final asistio = celda.fraccion > 0;
      fondo = asistio ? c.successSoft : c.dangerSoft;
      tinta = asistio ? c.success : c.danger;
      icono = asistio ? Icons.check : Icons.remove;
      borde = null;
    } else if (celda.origen == OrigenCelda.proyectada) {
      fondo = Colors.transparent;
      tinta = c.info;
      icono = Icons.check;
      borde = Border.all(color: c.info);
    } else {
      // Un «+» fantasma, no un punto: el punto se leía como «deshabilitado» y
      // nadie descubría que la tabla se edita. Vacío y «toca aquí» tienen que
      // verse distinto.
      fondo = Colors.transparent;
      tinta = c.textMuted;
      icono = Icons.add;
      borde = Border.all(color: c.borderStrong);
    }

    final bloqueada = celda.bloqueada;

    return Semantics(
      button: !bloqueada,
      label: '${_nombresDia[celda.indice]}: ${_descripcionCelda(celda)}',
      child: InkWell(
        onTap: () => bloqueada
            ? _avisarBloqueada(context)
            : ref
                .read(proyeccionEstadoProvider.notifier)
                .alternarDia(colaboradorId, celda.indice),
        child: Center(
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: fondo,
              border: borde,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(icono, size: 18, color: tinta),
                // Marca de «esto ya está capturado»: un punto en la esquina.
                // Distingue lo real de lo proyectado sin depender del color de
                // fondo.
                if (bloqueada)
                  Positioned(
                    right: 3,
                    bottom: 3,
                    child: Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                          color: tinta.withValues(alpha: 0.6),
                          shape: BoxShape.circle),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _avisarBloqueada(BuildContext context) => showAppSnack(
        context,
        'Ese día ya está en el pase de lista. Prende «Simular semana completa» '
        'para moverlo aquí sin afectar lo real.',
        tone: SnackTone.warning,
      );
}

/// Un día que se fue prestado a otra obra.
///
/// Se pinta con las INICIALES de la obra destino, no con un hueco: quien mira la
/// raya de Alfaro tiene que entender por qué esa persona trae menos días, y «se
/// fue a Boticaria» contesta la pregunta que sigue.
class _CeldaPrestada extends StatelessWidget {
  const _CeldaPrestada({required this.celda, required this.nombreObra});
  final CeldaDia celda;
  final String nombreObra;

  @override
  Widget build(BuildContext context) {
    final c = context.colores;
    final obra = nombreObra.isEmpty ? 'otra obra' : nombreObra;
    final iniciales = _iniciales(nombreObra);

    return Semantics(
      label: '${_nombresDia[celda.indice]}: ese día se va a $obra',
      child: Tooltip(
        message: 'Ese día se va a $obra',
        child: Center(
          child: Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.warningSoft,
              border: Border.all(color: c.warning),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(iniciales,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: c.warning,
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold)),
          ),
        ),
      ),
    );
  }
}

Future<void> _pedirDestajo(
    BuildContext context, WidgetRef ref, ProyeccionRenglon renglon) async {
  final monto = await pedirMonto(
    context,
    titulo: 'Destajo estimado de la semana',
    ayuda: '${renglon.colaborador.nombre} · es el TOTAL de la semana, '
        'no un extra sobre lo ya registrado.',
    inicial: renglon.destajo,
  );
  if (monto != null) {
    ref
        .read(proyeccionEstadoProvider.notifier)
        .setDestajo(renglon.colaborador.id, monto);
  }
}

/// Campo de monto de un destajista.
class _CampoDestajo extends ConsumerWidget {
  const _CampoDestajo({required this.renglon});
  final ProyeccionRenglon renglon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colores;
    final t = Theme.of(context).textTheme;

    return InkWell(
      onTap: () => _pedirDestajo(context, ref, renglon),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          border: Border.all(color: c.accent),
          borderRadius: BorderRadius.circular(9),
        ),
        alignment: Alignment.centerLeft,
        child: Row(
          children: [
            Icon(Icons.edit_outlined, size: 14, color: c.accent),
            const SizedBox(width: 8),
            Text(Fmt.money(renglon.destajo),
                style: t.bodyMedium?.copyWith(
                    color: c.accent,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()])),
            const SizedBox(width: 8),
            if (renglon.destajoIncongruente)
              Flexible(
                child: Text(
                    'menos que los ${Fmt.money(renglon.destajoCapturado)} ya registrados',
                    maxLines: 2,
                    style: t.bodySmall?.copyWith(color: c.danger, fontSize: 10)),
              )
            else
              Text('estimado de la semana',
                  style:
                      t.bodySmall?.copyWith(color: c.textMuted, fontSize: 10.5)),
          ],
        ),
      ),
    );
  }
}

class _MenuRenglon extends ConsumerWidget {
  const _MenuRenglon({required this.renglon});
  final ProyeccionRenglon renglon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      icon: Icon(Icons.more_vert, size: 18, color: context.colores.textMuted),
      tooltip: 'Opciones de ${renglon.colaborador.nombre}',
      onSelected: (v) async {
        final notifier = ref.read(proyeccionEstadoProvider.notifier);
        switch (v) {
          case 'ficha':
            await mostrarFichaPersona(context, renglon.colaborador.id);
          case 'ajuste':
            await mostrarAjusteSheet(
              context,
              ref,
              destino: DestinoAjuste.colaborador,
              destinoId: renglon.colaborador.id,
              titulo: renglon.colaborador.nombre,
            );
          case 'salario':
            final monto = await pedirMonto(
              context,
              titulo: 'Salario por día',
              ayuda: '${renglon.colaborador.nombre} · solo dentro de esta '
                  'proyección. No cambia su sueldo en el catálogo.',
              inicial: renglon.salarioDia,
            );
            if (monto != null) {
              final id = renglon.colaborador.id;
              notifier.setSalario(id, monto,
                  diasSemana:
                      ref.read(proyeccionVistaProvider).diasPorColaborador[id]);
            }
          case 'quitar':
            // Se guarda el escenario COMPLETO antes de quitar: deshacer tiene
            // que devolver también sus días, su salario y sus ajustes.
            final deshacer =
        ref.read(proyeccionEstadoProvider.notifier).puntoDeRegreso();
            notifier.quitar(renglon.colaborador.id);
            if (context.mounted) {
              showAppSnack(
                context,
                '${renglon.colaborador.nombre} salió de la proyección. '
                'Sigue dado de alta en la app.',
                onUndo: deshacer,
              );
            }
        }
      },
      itemBuilder: (_) => [
        // La ficha también cuelga del nombre; aquí queda como atajo para quien
        // ya venía usando este menú.
        const PopupMenuItem(
            value: 'ficha', child: Text('Ver todo de esta persona…')),
        const PopupMenuItem(
            value: 'ajuste',
            child: Text('Agregar destajo, anticipo o descuento…')),
        if (!renglon.esDestajista)
          const PopupMenuItem(
              value: 'salario', child: Text(r'Cambiar $/día…')),
        const PopupMenuItem(
            value: 'quitar', child: Text('Quitar de la proyección')),
      ],
    );
  }
}

class _LineaCuadrillaNombre extends ConsumerWidget {
  const _LineaCuadrillaNombre({required this.nombre, required this.ajuste});
  final String nombre;
  final AjusteProyeccion ajuste;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colores;
    final t = Theme.of(context).textTheme;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: InkWell(
        // Un ajuste de cuadrilla también se corrige: se toca su renglón y se
        // abre la misma hoja con «Quitar» dentro.
        onTap: () => mostrarAjusteSheet(
          context,
          ref,
          destino: DestinoAjuste.cuadrilla,
          destinoId: ajuste.destinoId,
          titulo: nombre,
          existente: ajuste,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${ajuste.tipo.label} · $nombre',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodyMedium?.copyWith(
                      color: c.accent,
                      fontWeight: FontWeight.w600,
                      fontSize: 13)),
              Text(ajuste.nota.isEmpty ? 'a la cuadrilla' : ajuste.nota,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodySmall?.copyWith(color: c.textMuted, fontSize: 11)),
            ],
          ),
        ),
      ),
    );
  }
}

class _LineaCuadrillaMonto extends ConsumerWidget {
  const _LineaCuadrillaMonto({required this.linea, required this.anchos});
  final LineaCuadrilla linea;
  final _Anchos anchos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colores;
    return Container(
      width: anchos.desplazable,
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          const Spacer(),
          SizedBox(
            width: anchos.subtotal,
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(Fmt.money(linea.montoConSigno),
                  textAlign: TextAlign.right,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: linea.montoConSigno < 0 ? c.danger : c.success,
                      fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ),
          SizedBox(
            width: anchos.menu,
            child: IconButton(
              iconSize: 17,
              icon: Icon(Icons.close, color: c.textMuted),
              tooltip: 'Quitar el ajuste',
              onPressed: () {
                final notifier = ref.read(proyeccionEstadoProvider.notifier);
                final deshacer =
        ref.read(proyeccionEstadoProvider.notifier).puntoDeRegreso();
                notifier.borrarAjuste(linea.ajuste.id);
                showAppSnack(
                  context,
                  '${linea.ajuste.tipo.label} de '
                  '${Fmt.money(linea.ajuste.monto)} quitado.',
                  onUndo: deshacer,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Pie de totales
// ═══════════════════════════════════════════════════════════════════════════

class _PieFijo extends StatelessWidget {
  const _PieFijo();

  @override
  Widget build(BuildContext context) => Container(
        color: context.colores.surfaceMuted,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.centerLeft,
        child: Text('TOTAL POR DÍA',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: context.colores.textMuted,
                fontSize: 10,
                letterSpacing: 0.6)),
      );
}

class _PieTotales extends StatelessWidget {
  const _PieTotales(
      {required this.resultado,
      required this.redondeada,
      required this.anchos});
  final ProyeccionResultado resultado;
  final ProyeccionRedondeada redondeada;
  final _Anchos anchos;

  @override
  Widget build(BuildContext context) {
    final c = context.colores;
    final t = Theme.of(context).textTheme;

    return Container(
      width: anchos.desplazable,
      color: c.surfaceMuted,
      child: Row(
        children: [
          for (var d = 0; d < 7; d++)
            SizedBox(
              width: anchos.dia,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                      resultado.personasPorDia[d] == 0
                          ? '—'
                          : _compacto(redondeada.costoDia(d).mostrado),
                      style: t.labelSmall?.copyWith(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: c.textStrong,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                  Text(
                      resultado.personasPorDia[d] == 0
                          ? ''
                          : '${resultado.personasPorDia[d]}p',
                      style:
                          t.labelSmall?.copyWith(fontSize: 9, color: c.textMuted)),
                ],
              ),
            ),
          SizedBox(
            width: anchos.dias,
            child: Text(_sinCeros(resultado.diasHombre),
                textAlign: TextAlign.right,
                style: t.labelMedium?.copyWith(
                    color: c.text,
                    fontFeatures: const [FontFeature.tabularFigures()])),
          ),
          SizedBox(
            width: anchos.subtotal,
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(Fmt.money(redondeada.total.mostrado),
                  textAlign: TextAlign.right,
                  style: t.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: c.textStrong,
                      fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ),
          SizedBox(width: anchos.menu),
        ],
      ),
    );
  }

  /// Miles abreviados: en 44 px no cabe «$12,120».
  String _compacto(double v) {
    if (v.abs() >= 1000) return '${(v / 1000).toStringAsFixed(1)}k';
    return v.toStringAsFixed(0);
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// Barra de acciones
// ═══════════════════════════════════════════════════════════════════════════

/// Con letra grande encoge en vez de partirse («Agreg-ar»).
class _UnaLinea extends StatelessWidget {
  const _UnaLinea(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) => FittedBox(
      fit: BoxFit.scaleDown, child: Text(texto, maxLines: 1));
}

/// Acción secundaria de la barra: ícono arriba y texto abajo, para que quepan
/// tres junto a «Guardar» en un teléfono angosto.
class _BotonBarra extends StatelessWidget {
  const _BotonBarra(this.icono, this.texto, {required this.onPressed});
  final IconData icono;
  final String texto;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
        style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6)),
        onPressed: onPressed,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icono, size: 20),
            const SizedBox(height: 2),
            _UnaLinea(texto),
          ],
        ),
      );
}

class _BarraAcciones extends ConsumerWidget {
  const _BarraAcciones({required this.vista});
  final ProyeccionVista vista;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colores;
    // Los dos se observan: el escenario cambia al mover algo y la sesión al
    // guardar, y de ahí sale si queda algo pendiente.
    ref.watch(proyeccionEstadoProvider);
    final sesion = ref.watch(sesionProyeccionProvider);
    final pendiente = !sesion.tieneArchivo ||
        ref.read(proyeccionEstadoProvider.notifier).tocado;
    final puedeGuardar = ref.watch(puedeEditarSueldosProvider) &&
        !sesion.soloLectura &&
        pendiente &&
        vista.resultado.renglones.isNotEmpty;
    return SafeArea(
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          border: Border(top: BorderSide(color: c.border)),
        ),
        padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
        // `heightFactor`: un `Center` a secas se estira a toda la pantalla y
        // deja al cuerpo sin lugar.
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Row(
            children: [
              Expanded(
                child: _BotonBarra(
                  Icons.person_add_alt,
                  'Agregar',
                  // No se apaga cuando no quedan candidatos: aunque el equipo
                  // entero esté adentro, siempre se pueden crear plazas nuevas.
                  onPressed: vista.soloLectura
                      ? null
                      : () => mostrarAgregarMasivo(context),
                ),
              ),
              Expanded(
                child: _BotonBarra(
                  Icons.event_available_outlined,
                  'Llenar días',
                  onPressed: vista.soloLectura
                      ? null
                      : () => _elegirRelleno(context, ref),
                ),
              ),
              Expanded(
                child: _BotonBarra(
                  Icons.picture_as_pdf_outlined,
                  'PDF',
                  onPressed: vista.resultado.renglones.isEmpty
                      ? null
                      : () => exportarProyeccionPdf(context, ref, vista),
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8)),
                  onPressed: puedeGuardar ? () => _guardar(context, ref) : null,
                  child: const _UnaLinea('Guardar'),
                ),
              ),
            ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _guardar(BuildContext context, WidgetRef ref) async {
    final nombre = await guardarProyeccionEnPantalla(context, ref);
    if (nombre != null && context.mounted) {
      showAppSnack(context, 'Guardada: $nombre.');
    }
  }

  /// Los rellenos, cada uno con lo que hace. Como menú de una palabra había que
  /// probarlos para saber qué movían.
  Future<void> _elegirRelleno(BuildContext context, WidgetRef ref) async {
    final accion = await showModalBottomSheet<VoidCallback>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) {
        Widget fila(String titulo, String detalle, VoidCallback alElegir) =>
            FilaLista(
              titulo: titulo,
              subtitulo: detalle,
              onTap: () => Navigator.pop(ctx, alElegir),
            );
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              16, 0, 16, 16 + MediaQuery.paddingOf(ctx).bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text('Llenar días',
                    style: Theme.of(ctx)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700)),
              ),
              Text('Lo que ya está en el pase de lista no se mueve.',
                  style: Theme.of(ctx)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: ctx.colores.textMuted)),
              const SizedBox(height: 12),
              GrupoLista(children: [
                fila('Semana completa', 'Lunes a sábado para todos',
                    () => _rellenar(ref, RellenoSemana.lunesASabado)),
                fila('Según sus días', 'Los que trabaja cada quien por semana',
                    () => _rellenar(ref, RellenoSemana.segunSuContrato)),
                fila('Sin sábado', 'Les quita el sábado a todos',
                    () => _rellenar(ref, RellenoSemana.sinSabado)),
                fila('Con domingo', 'Les agrega el domingo a todos',
                    () => _rellenar(ref, RellenoSemana.conDomingo)),
                fila('Un día para todos…', 'Marca o quita el día que elijas',
                    () => _elegirDiaCompleto(context, ref, vista)),
                fila('Limpiar', 'Quita los días estimados',
                    () => _rellenar(ref, RellenoSemana.limpiar)),
              ]),
            ],
          ),
        );
      },
    );
    if (accion != null && context.mounted) accion();
  }

  void _rellenar(WidgetRef ref, RellenoSemana relleno) {
    final estado = ref.read(proyeccionEstadoProvider);
    final ids = vista.resultado.renglones
        .where((r) => r.colaborador.tipoPago == dom.TipoPago.dia)
        .map((r) => r.colaborador.id)
        .toList();
    ref.read(proyeccionEstadoProvider.notifier).rellenar(
          relleno,
          ids,
          diasPorColaborador: vista.diasPorColaborador,
          bloqueadosPorDia:
              estado.simularCompleta ? const {} : vista.diasBloqueados,
        );
  }

}
