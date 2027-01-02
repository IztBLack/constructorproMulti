import 'dart:async';
import 'dart:io';

import 'package:constructorpro/core/db/app_database.dart';
import 'package:constructorpro/core/format/format.dart';
import 'package:constructorpro/core/modulos/modulos.dart';
import 'package:constructorpro/core/modulos/modulos_provider.dart';
import 'package:constructorpro/core/pdf/pdf_config.dart';
import 'package:constructorpro/core/settings/settings_provider.dart';
import 'package:constructorpro/core/sync/cloud_providers.dart';
import 'package:constructorpro/core/sync/rol_provider.dart';
import 'package:constructorpro/core/theme/app_theme.dart';
import 'package:constructorpro/data/demo_data.dart';
import 'package:constructorpro/data/providers.dart';
import 'package:constructorpro/data/repositories_lista_material.dart';
import 'package:constructorpro/data/repositories_nota_obra.dart';
import 'package:constructorpro/domain/listas/listas_calculo.dart';
import 'package:constructorpro/domain/logic/notas_obra_calculo.dart';
import 'package:constructorpro/presentation/asistencia/pase_lista_screen.dart';
import 'package:constructorpro/presentation/bitacora/bitacora_screen.dart';
import 'package:constructorpro/presentation/bitacora/entrada_form_screen.dart';
import 'package:constructorpro/presentation/colaboradores/colaboradores_screen.dart';
import 'package:constructorpro/presentation/common/app_snackbar.dart';
import 'package:constructorpro/presentation/configuraciones/borrar_datos_screen.dart';
import 'package:constructorpro/presentation/configuraciones/catalogo_screen.dart';
import 'package:constructorpro/presentation/configuraciones/cloud_sync_screen.dart';
import 'package:constructorpro/presentation/configuraciones/config_screen.dart';
import 'package:constructorpro/presentation/configuraciones/conflictos_screen.dart';
import 'package:constructorpro/presentation/configuraciones/modulos_screen.dart';
import 'package:constructorpro/presentation/configuraciones/pdf_config_screen.dart';
import 'package:constructorpro/presentation/configuraciones/puestos_screen.dart';
import 'package:constructorpro/presentation/cotizaciones/cotizacion_detail_screen.dart';
import 'package:constructorpro/presentation/cotizaciones/cotizaciones_screen.dart';
import 'package:constructorpro/presentation/cuadrillas/cuadrillas_screen.dart';
import 'package:constructorpro/presentation/cuadrillas/destajo_cuadrilla_screen.dart';
import 'package:constructorpro/presentation/home_shell.dart';
import 'package:constructorpro/presentation/listas/lista_material_screen.dart';
import 'package:constructorpro/presentation/listas/listas_obra_screen.dart';
import 'package:constructorpro/presentation/nomina/agregar_masivo_sheet.dart';
import 'package:constructorpro/presentation/nomina/ficha_persona.dart';
import 'package:constructorpro/presentation/nomina/proyeccion_screen.dart';
import 'package:constructorpro/presentation/nomina/proyecciones_guardadas_sheet.dart';
import 'package:constructorpro/presentation/nomina/redondeo_sheet.dart';
import 'package:constructorpro/presentation/notas/nota_obra_detail_screen.dart';
import 'package:constructorpro/presentation/notas/notas_obra_screen.dart';
import 'package:constructorpro/presentation/obras/importar_movimientos_screen.dart';
import 'package:constructorpro/presentation/obras/obra_detail_screen.dart';
import 'package:constructorpro/presentation/obras/obras_screen.dart';
import 'package:constructorpro/presentation/onboarding/tutorial_screen.dart';
import 'package:constructorpro/presentation/pdf_opciones.dart';
import 'package:constructorpro/presentation/resumen/resumen_screen.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../soporte/contraste.dart';

class _Todos extends ModulosNotifier {
  @override
  ModulosActivos build() =>
      ModulosActivos(ClaveModulo.values.toSet(), FuenteModulos.servidor);
}

/// Abre la app entera con datos de ejemplo, en claro y en oscuro, y mide cada
/// texto e ícono contra lo que de verdad tiene detrás. La prueba de la paleta
/// (`app_colors_contrast_test.dart`) garantiza los pares buenos; esta encuentra
/// a quien no los usa.
///
/// `CONTRASTE_CAPTURAS=<carpeta>` guarda además la captura de cada pantalla.
void main() {
  final capturas = Platform.environment['CONTRASTE_CAPTURAS'];

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('es_MX');
    final carpeta = '${Platform.environment['FLUTTER_ROOT']}'
        '/bin/cache/artifacts/material_fonts';
    Future<void> letra(String familia, List<String> archivos) async {
      final f = FontLoader(familia);
      for (final a in archivos) {
        final bytes = File('$carpeta/$a').readAsBytesSync();
        f.addFont(Future.value(ByteData.sublistView(bytes)));
      }
      await f.load();
    }

    await letra('Roboto',
        ['Roboto-Regular.ttf', 'Roboto-Medium.ttf', 'Roboto-Bold.ttf']);
    await letra('MaterialIcons', ['MaterialIcons-Regular.otf']);
    SharedPreferences.setMockInitialValues({});
    // Sin sesión y contra un puerto muerto: nada sale de la máquina.
    await Supabase.initialize(
        url: 'http://127.0.0.1:9',
        publishableKey: 'x',
        debug: false,
        authOptions: const FlutterAuthClientOptions(
            localStorage: EmptyLocalStorage(), detectSessionInUri: false));
  });

  for (final (nombre, tema) in [
    ('claro', AppTheme.light),
    ('oscuro', AppTheme.dark),
  ]) {
    testWidgets('todo se lee (tema $nombre)', (t) async {
      t.view.physicalSize = const Size(411, 1400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      SharedPreferences.setMockInitialValues({'tutorial_visto': true});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      late Obra obra;
      late Cotizacion cotizacion;
      late String notaId, listaId, cuadrillaId, colaboradorId;
      await t.runAsync(() async {
        await DemoData.generar(db);
        obra = (await db.select(db.obras).get()).first;
        final gente = await db.select(db.colaboradores).get();
        await db.into(db.cuadrillas).insert(
            CuadrillasCompanion.insert(id: 'q1', nombre: 'Albañiles'));
        cuadrillaId = 'q1';
        colaboradorId = gente.first.id;
        await db.into(db.cuadrillaMiembro).insert(
            CuadrillaMiembroCompanion.insert(
                cuadrillaId: 'q1',
                colaboradorId: gente.first.id,
                fechaIngreso: obra.fechaInicio));
        // Una falta, para que la semana enseñe todos sus estados.
        await db.into(db.asistencias).insertOnConflictUpdate(
            AsistenciasCompanion.insert(
                id: 'falta-1',
                colaboradorId: gente.last.id,
                obraId: obra.id,
                fecha: Semana.inicioDia(DateTime.now()),
                fraccion: 0));
        cotizacion = (await db.select(db.cotizaciones).get()).first;
        final notas = NotaObraRepository(db);
        notaId = await notas.crear(
            obraId: obra.id,
            empresaId: '',
            destinatario: 'Maestro',
            titulo: 'Barda',
            orden: 100);
        for (final tipo in TipoRenglon.values) {
          await notas.agregarRenglon(
              notaId: notaId,
              empresaId: '',
              tipo: tipo,
              etiqueta: tipo.name,
              monto: 1500,
              texto: 'texto',
              orden: 100);
        }
        final listas = ListaMaterialRepository(db);
        listaId = await listas.crear(
            obraId: obra.id, empresaId: '', titulo: 'Varilla', plano: 'E-1');
        for (final tipo in TipoRenglonLista.values) {
          await listas.agregarRenglon(
              listaId: listaId,
              empresaId: '',
              seccion: 'Cimentación',
              tipo: tipo,
              cantidad: 4,
              descripcion: tipo.name);
        }
      });

      final marco = GlobalKey();
      final fallas = <String>[];
      var medidos = 0;

      Future<void> esperar([int n = 6]) async {
        for (var i = 0; i < n; i++) {
          await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 15)));
          await t.pump(const Duration(milliseconds: 120));
        }
      }

      Future<void> medir(String pantalla) async {
        final m = await medirPantalla(t, marco);
        medidos += m.medidas.length;
        for (final x in m.medidas.where((x) => !x.pasa)) {
          fallas.add('$pantalla · $x');
        }
        if (capturas != null) {
          File('$capturas/$pantalla-$nombre.png').writeAsBytesSync(m.png);
        }
      }

      Future<void> pantalla(String titulo, Widget w,
          [FutureOr<void> Function(BuildContext)? luego]) async {
        late BuildContext dentro;
        // Se desmonta la anterior: [marco] es global y, sin esto, se reusaría
        // el Navigator con sus diálogos abiertos.
        await t.pumpWidget(const SizedBox());
        await t.pump();
        await t.pumpWidget(ProviderScope(
          key: ValueKey(titulo),
          overrides: [
            databaseProvider.overrideWithValue(db),
            sharedPreferencesProvider.overrideWithValue(prefs),
            currentUserProvider.overrideWithValue(null),
            rolUsuarioProvider.overrideWith((ref) async => 'admin'),
            modulosProvider.overrideWith(_Todos.new),
          ],
          child: RepaintBoundary(
            key: marco,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: tema,
              locale: const Locale('es', 'MX'),
              supportedLocales: const [Locale('es', 'MX')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: Builder(builder: (c) {
                dentro = c;
                return w;
              }),
            ),
          ),
        ));
        await esperar();
        if (luego != null) {
          final r = luego(dentro);
          if (r is Future) unawaited(r);
          await esperar();
        }
        Object? e;
        while ((e = t.takeException()) != null) {
          fallas.add('$titulo · excepción: ${'$e'.split('\n').first}');
        }
        await medir(titulo);
      }

      await pantalla('inicio', const HomeShell());
      await pantalla('obras', const ObrasScreen());
      await pantalla('cotizaciones', const CotizacionesScreen());
      await pantalla('equipo', const ColaboradoresScreen());
      await pantalla('resumen', const ResumenScreen());
      await pantalla('ajustes', const ConfigScreen());
      await pantalla('pase-lista', const PaseListaScreen());
      for (final p in PestanaObra.values) {
        await pantalla(
            'obra-${p.name}', ObraDetailScreen(obra: obra, pestanaInicial: p));
      }
      await pantalla('obra-asistencia-semana',
          ObraDetailScreen(obra: obra, pestanaInicial: PestanaObra.asistencia),
          (_) => t.tap(find.text('Semana').first));
      await pantalla(
          'cotizacion', CotizacionDetailScreen(cotizacion: cotizacion));
      await pantalla('cuadrillas', const CuadrillasScreen());
      await pantalla(
          'cuadrilla', CuadrillaDetailScreen(cuadrillaId: cuadrillaId));
      await pantalla(
          'destajo', DestajoCuadrillaScreen(cuadrillaId: cuadrillaId));
      await pantalla('proyeccion', const ProyeccionScreen());
      for (final (hoja, abrir) in <(String, void Function(BuildContext))>[
        ('agregar', mostrarAgregarMasivo),
        ('redondeo', mostrarRedondeoSheet),
        ('guardadas', mostrarProyeccionesGuardadas),
        ('ficha', (c) => mostrarFichaPersona(c, colaboradorId)),
      ]) {
        await pantalla(
            'proyeccion-$hoja', const ProyeccionScreen(), (c) => abrir(c));
      }
      await pantalla('proyeccion-menu', const ProyeccionScreen(),
          (_) => t.tap(find.byIcon(Icons.more_vert).first));
      await pantalla('proyeccion-ver', const ProyeccionScreen(),
          (_) => t.tap(find.text('Ver')));
      // En tableta la proyección y la semana son tablas, con sus propios
      // colores.
      t.view.physicalSize = const Size(1100, 1000);
      await pantalla('proyeccion-tableta', const ProyeccionScreen());
      await pantalla('semana-tableta',
          ObraDetailScreen(obra: obra, pestanaInicial: PestanaObra.asistencia),
          (_) => t.tap(find.text('Semana').first));
      t.view.physicalSize = const Size(411, 1400);
      await pantalla(
          'notas', NotasObraScreen(obraId: obra.id, obraNombre: obra.nombre));
      await pantalla('nota',
          NotaObraDetailScreen(notaId: notaId, obraNombre: obra.nombre));
      await pantalla(
          'bitacora', BitacoraScreen(obraId: obra.id, obraNombre: obra.nombre));
      await pantalla('bitacora-entrada', EntradaFormScreen(obraId: obra.id));
      await pantalla(
          'listas', ListasObraScreen(obraId: obra.id, obraNombre: obra.nombre));
      await pantalla('lista',
          ListaMaterialScreen(listaId: listaId, obraNombre: obra.nombre));
      // A esta altura un precio queda justo debajo del botón flotante: no se ve,
      // así que no se mide.
      t.view.physicalSize = const Size(411, 1430);
      await pantalla('catalogo', const CatalogoScreen());
      t.view.physicalSize = const Size(411, 1400);
      await pantalla('nube', const CloudSyncScreen());
      await pantalla('conflictos', const ConflictosScreen());
      await pantalla('modulos', const ModulosScreen());
      await pantalla('pdf', const PdfConfigScreen());
      await pantalla('puestos', const PuestosScreen());
      await pantalla('borrar', const BorrarDatosScreen());
      await pantalla('importar', ImportarMovimientosScreen(obra: obra));
      await pantalla('tutorial', const TutorialScreen());
      await pantalla(
          'pdf-opciones',
          const Scaffold(),
          (c) => unawaited(showModalBottomSheet<void>(
              context: c,
              builder: (_) => PanelOpcionesPdf(
                  config: ValueNotifier(const PdfConfig(mayusculas: true)),
                  opciones: OpcionPdf.values.toSet(),
                  nota: 'Nota del panel',
                  onCambio: (_) {}))));
      await pantalla('pdf-elegir', ObraDetailScreen(obra: obra),
          (_) => t.tap(find.byTooltip('Crear un PDF')));
      await pantalla('proyeccion-llenar', const ProyeccionScreen(),
          (_) => t.tap(find.text('Llenar días')));
      await pantalla(
          'fecha',
          const Scaffold(),
          (c) => unawaited(showDatePicker(
              context: c,
              initialDate: DateTime(2026, 12, 15),
              firstDate: DateTime(2020),
              lastDate: DateTime(2100))));
      await pantalla(
          'rango',
          const Scaffold(),
          (c) => unawaited(showDateRangePicker(
              context: c,
              initialDateRange: DateTimeRange(
                  start: DateTime(2026, 12, 10), end: DateTime(2026, 12, 15)),
              firstDate: DateTime(2026, 12),
              lastDate: DateTime(2027, 2))));
      await pantalla(
          'hora',
          const Scaffold(),
          (c) => unawaited(showTimePicker(
              context: c, initialTime: const TimeOfDay(hour: 8, minute: 0))));
      for (final tono in SnackTone.values) {
        await pantalla('aviso-${tono.name}', const Scaffold(),
            (c) => showAppSnack(c, 'Aviso', tone: tono, onUndo: () {}));
      }

      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 12));
      unawaited(db.close());
      await t.pump(const Duration(seconds: 1));

      expect(medidos, greaterThan(500), reason: 'las pantallas salieron vacías');
      expect(fallas, isEmpty, reason: '\n${fallas.toSet().join('\n')}\n');
    }, timeout: const Timeout(Duration(minutes: 3)));
  }
}
