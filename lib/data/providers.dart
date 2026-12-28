import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart'; // StateProvider

import '../core/db/app_database.dart';
import '../core/settings/settings_provider.dart'; // sharedPreferencesProvider
import '../domain/logic/cambio_cuadrilla_service.dart';
import '../domain/logic/movimiento_colaborador_service.dart';
import 'backup/backup_service.dart';
import 'maintenance_repository.dart';
import 'orden_personalizado.dart';
import '../core/sync/cloud_providers.dart';
import 'pdf_config_service.dart';
import 'textos_pdf_service.dart';
import '../core/pdf/pdf_config.dart';
import '../core/pdf/textos_finales.dart';
import 'repositories.dart';
import 'repositories_obra.dart';
import 'repositories_cuadrilla.dart';
import 'repositories_cotizacion.dart';
import 'repositories_lista_material.dart';
import 'repositories_nota_obra.dart';
import 'repositories_bitacora.dart';
import 'repositories_proyeccion.dart';
import '../core/storage/fotos_bitacora_storage.dart';

/// Pestañas del shell inferior, en su orden. Se guardan por NOMBRE y no por
/// índice: con los módulos (F0) una pestaña puede desaparecer y los índices se
/// recorren; "Cotizar" tiene que seguir siendo "Cotizar".
enum HomeTab { obras, cotizar, equipo, resumen, config }

/// Pestaña seleccionada del shell inferior (para accesos rápidos del dashboard).
final homeTabProvider = StateProvider<HomeTab>((ref) => HomeTab.obras);

/// IVA por defecto (%) configurable, persistido en SharedPreferences.
/// Notifier síncrono: la UI lee el valor directo (sin AsyncValue) y `set()`
/// actualiza el estado y notifica a todos los observadores sin invalidación manual.
final ivaPorcentajeProvider =
    NotifierProvider<IvaNotifier, double>(IvaNotifier.new);

class IvaNotifier extends Notifier<double> {
  static const _key = 'iva_pct';

  @override
  double build() => ref.read(sharedPreferencesProvider).getDouble(_key) ?? 16.0;

  Future<void> set(double v) async {
    state = v;
    await ref.read(sharedPreferencesProvider).setDouble(_key, v);
  }
}

/// Instancia única de la base de datos Drift. Se sobreescribe en main() con la
/// instancia real; lanzar por defecto evita abrir una SEGUNDA conexión SQLite al
/// mismo archivo si algún punto de entrada olvidara el override.
final databaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError(
      'databaseProvider debe sobreescribirse en main() (ver main.dart).');
});

// ---------------- Orden personalizado ----------------
/// Escribe la columna `orden` de las tablas reordenables (sync normal de Drift).
final ordenRepositoryProvider = Provider<OrdenRepository>(
    (ref) => OrdenRepository(ref.watch(databaseProvider)));

/// Servicio del MODO de orden (Supabase `empresa_config.ui_orden` + caché).
final ordenModoServiceProvider = Provider<OrdenModoService>(
    (ref) => OrdenModoService(ref.watch(sharedPreferencesProvider)));

/// Estado reactivo del modo por lista. Arranca del caché (síncrono) y refresca
/// desde Supabase en segundo plano; `setModo` escribe caché + servidor.
final ordenModoProvider =
    NotifierProvider<OrdenModoNotifier, Map<String, String>>(
        OrdenModoNotifier.new);

class OrdenModoNotifier extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() {
    Future.microtask(() async {
      final m = await ref.read(ordenModoServiceProvider).refrescar();
      state = m;
    });
    return ref.read(ordenModoServiceProvider).todos;
  }

  String modoDe(String listKey) => state[listKey] ?? modoNombre;
  bool esPersonalizado(String listKey) => modoDe(listKey) == modoPersonalizado;

  Future<void> setModo(String listKey, String modo) async {
    state = await ref.read(ordenModoServiceProvider).setModo(listKey, modo);
  }
}

// ---------------- Aspecto compartido de los PDF ----------------
/// Servicio del aspecto (Supabase `empresa_config.pdf_config` + caché).
final pdfConfigServiceProvider = Provider<PdfConfigService>(
    (ref) => PdfConfigService(ref.watch(sharedPreferencesProvider)));

/// Estado reactivo del aspecto. Arranca del caché y refresca desde el servidor.
final pdfAspectoProvider =
    NotifierProvider<PdfAspectoNotifier, AspectoPdf>(PdfAspectoNotifier.new);

class PdfAspectoNotifier extends Notifier<AspectoPdf> {
  @override
  AspectoPdf build() {
    Future.microtask(() async {
      state = await ref.read(pdfConfigServiceProvider).refrescar();
    });
    return ref.read(pdfConfigServiceProvider).aspecto;
  }

  Future<void> guardar(AspectoPdf a) async {
    state = await ref.read(pdfConfigServiceProvider).guardar(a);
  }
}

/// La configuración COMPLETA con la que se genera cualquier PDF del móvil.
///
/// Junta las tres piezas que hoy viven en sitios distintos a propósito:
///   · el aspecto, que es de la empresa y se comparte con la web;
///   · el nombre, que sale del registro de la empresa (una sola fuente);
///   · el logo y la firma, que siguen siendo archivos del dispositivo.
///
/// Todo el que vaya a imprimir debe pedir ESTA y no `PdfPrefs.load()`, que solo
/// conoce lo local y por eso imprimía con un color distinto al de la oficina.
final pdfConfigEfectivaProvider = FutureProvider<PdfConfig>((ref) async {
  final aspecto = await ref.watch(pdfConfigServiceProvider).refrescar();
  final nombre = await ref.watch(empresaNombreProvider.future);
  final locales = await PdfPrefs.load();

  return aspecto.aPdfConfig(
    empresaNombre: (nombre?.trim().isNotEmpty ?? false)
        ? nombre!.trim()
        : locales.empresaNombre,
    logoPath: locales.logoPath,
    firmaPath: locales.firmaPath,
  );
});

// ---------------- Texto general del pie de los PDF ----------------
/// Servicio del texto general (Supabase `empresa_config.pdf_textos` + caché).
final textosPdfServiceProvider = Provider<TextosPdfService>(
    (ref) => TextosPdfService(ref.watch(sharedPreferencesProvider)));

/// Estado reactivo del texto general por tipo de documento. Mismo trato que
/// [ordenModoProvider]: arranca del caché (síncrono, sirve sin señal) y refresca
/// desde Supabase en segundo plano.
final textosPdfProvider =
    NotifierProvider<TextosPdfNotifier, Map<TipoDocumento, String>>(
        TextosPdfNotifier.new);

class TextosPdfNotifier extends Notifier<Map<TipoDocumento, String>> {
  @override
  Map<TipoDocumento, String> build() {
    Future.microtask(() async {
      state = await ref.read(textosPdfServiceProvider).refrescar();
    });
    return ref.read(textosPdfServiceProvider).textos;
  }

  Future<void> setTexto(TipoDocumento tipo, String texto) async {
    state = await ref.read(textosPdfServiceProvider).setTexto(tipo, texto);
  }
}

// ---------------- Repositorios ----------------
final obraRepositoryProvider = Provider<ObraRepository>(
    (ref) => ObraRepository(ref.watch(databaseProvider)));

final puestoRepositoryProvider = Provider<PuestoRepository>(
    (ref) => PuestoRepository(ref.watch(databaseProvider)));

final colaboradorRepositoryProvider = Provider<ColaboradorRepository>(
    (ref) => ColaboradorRepository(ref.watch(databaseProvider)));

final backupServiceProvider = Provider<BackupService>(
    (ref) => BackupService(ref.watch(databaseProvider)));

final asistenciaRepositoryProvider = Provider<AsistenciaRepository>(
    (ref) => AsistenciaRepository(ref.watch(databaseProvider)));

final destajoRepositoryProvider = Provider<DestajoRepository>(
    (ref) => DestajoRepository(ref.watch(databaseProvider)));

final cuadrillaRepositoryProvider = Provider<CuadrillaRepository>(
    (ref) => CuadrillaRepository(ref.watch(databaseProvider)));

final movimientoRepositoryProvider = Provider<MovimientoRepository>(
    (ref) => MovimientoRepository(ref.watch(databaseProvider)));

final obraPresupuestoRepositoryProvider = Provider<ObraPresupuestoRepository>(
    (ref) => ObraPresupuestoRepository(ref.watch(databaseProvider)));

final obraCajaNotaRepositoryProvider = Provider<ObraCajaNotaRepository>(
    (ref) => ObraCajaNotaRepository(ref.watch(databaseProvider)));

/// Notas de trato con socios (Supabase 0031).
final notaObraRepositoryProvider = Provider<NotaObraRepository>(
    (ref) => NotaObraRepository(ref.watch(databaseProvider)));

/// Dónde viven las fotos de la bitácora en el teléfono (carpeta de soporte de la
/// app, que Android no vacía como la caché).
final fotosBitacoraStorageProvider =
    Provider<FotosBitacoraStorage>((ref) => FotosBitacoraStorage());

/// Bitácora de obra (Supabase 0041 + 0042).
final bitacoraRepositoryProvider = Provider<BitacoraRepository>((ref) =>
    BitacoraRepository(ref.watch(databaseProvider),
        ref.watch(fotosBitacoraStorageProvider)));

/// Proyecciones de nómina guardadas con nombre (esquema local v17, Supabase 0051).
final proyeccionRepositoryProvider = Provider<ProyeccionRepository>(
    (ref) => ProyeccionRepository(ref.watch(databaseProvider)));

/// La lista de proyecciones guardadas, la más reciente primero.
final proyeccionesGuardadasProvider =
    StreamProvider<List<ProyeccionGuardadaRow>>(
        (ref) => ref.watch(proyeccionRepositoryProvider).watchTodas());

// ---------------- Streams ----------------
final obrasProvider = StreamProvider<List<Obra>>(
    (ref) => ref.watch(obraRepositoryProvider).watchAll());

final puestosProvider = StreamProvider<List<Puesto>>(
    (ref) => ref.watch(puestoRepositoryProvider).watchAll());

final colaboradoresProvider = StreamProvider<List<Colaborador>>(
    (ref) => ref.watch(colaboradorRepositoryProvider).watchAll());

/// `colaboradorId → sueldo`. Vacío en un dispositivo cuyo usuario no puede ver
/// sueldos: el pull no le baja la tabla `colaborador_sueldo` (RLS de 0027), así
/// que el dato nunca llega al teléfono. La nómina cae al salario del puesto.
final sueldosPorColaboradorProvider =
    StreamProvider<Map<String, ColaboradorSueldoRow>>(
        (ref) => ref.watch(colaboradorRepositoryProvider).watchSueldos());

/// colaboradorId → obras activas asignadas (un colaborador puede tener varias).
final colaboradorObrasProvider = StreamProvider<Map<String, List<Obra>>>(
    (ref) => ref.watch(colaboradorRepositoryProvider).watchObrasPorColaborador());

/// Conteo de conceptos en el catálogo. Vigilado: el valor que Ajustes enseña
/// a la vista no puede quedarse viejo al vaciar o editar el catálogo.
final catalogoCountProvider = StreamProvider<int>(
    (ref) => ref.watch(databaseProvider).vigilarConteoCatalogo());

// ---------------- Providers por obra (familia) ----------------
final colaboradoresPorObraProvider =
    StreamProvider.family<List<Colaborador>, String>((ref, obraId) =>
        ref.watch(colaboradorRepositoryProvider).watchActivosPorObra(obraId));

/// A quién se le paga en la obra en ese rango (ver
/// [ColaboradorRepository.watchParaNomina]).
final colaboradoresNominaProvider =
    StreamProvider.family<List<Colaborador>, RangoObra>((ref, r) => ref
        .watch(colaboradorRepositoryProvider)
        .watchParaNomina(r.obraId, r.start, r.end));

final movimientosPorObraProvider =
    StreamProvider.family<List<Movimiento>, String>((ref, obraId) =>
        ref.watch(movimientoRepositoryProvider).watchByObra(obraId));

final movimientosTodosProvider = StreamProvider<List<Movimiento>>(
    (ref) => ref.watch(movimientoRepositoryProvider).watchAll());

/// Partidas del presupuesto de una obra (para el import/reconciliación y la
/// pantalla de estado de cuenta).
final partidasPresupuestoPorObraProvider =
    StreamProvider.family<List<ObraPresupuestoRow>, String>((ref, obraId) =>
        ref.watch(obraPresupuestoRepositoryProvider).watchByObra(obraId));

/// Nota de conciliación de caja de una obra (o null si no hay).
final obraCajaNotaProvider =
    StreamProvider.family<ObraCajaNotaRow?, String>((ref, obraId) =>
        ref.watch(obraCajaNotaRepositoryProvider).watch(obraId));

/// Las notas de trato de una obra, con sus renglones.
final notasDeObraProvider =
    StreamProvider.family<List<NotaConRenglones>, String>((ref, obraId) =>
        ref.watch(notaObraRepositoryProvider).watchDeObra(obraId));

/// La línea de tiempo de la bitácora de una obra, con fotos y aclaraciones.
final bitacoraDeObraProvider =
    StreamProvider.family<List<EntradaConDetalle>, String>((ref, obraId) =>
        ref.watch(bitacoraRepositoryProvider).watchDeObra(obraId));

/// Listas de material de una obra (Supabase 0050), con sus renglones.
final listaMaterialRepositoryProvider = Provider<ListaMaterialRepository>(
    (ref) => ListaMaterialRepository(ref.watch(databaseProvider)));

final listasDeObraProvider =
    StreamProvider.family<List<ListaConRenglones>, String>((ref, obraId) =>
        ref.watch(listaMaterialRepositoryProvider).watchDeObra(obraId));

/// Una lista concreta, para su pantalla.
final listaMaterialProvider =
    StreamProvider.family<ListaConRenglones?, String>((ref, listaId) =>
        ref.watch(listaMaterialRepositoryProvider).watchUna(listaId));

/// Una nota concreta, para la pantalla del editor.
final notaObraProvider =
    StreamProvider.family<NotaConRenglones?, String>((ref, notaId) =>
        ref.watch(notaObraRepositoryProvider).watchUna(notaId));

/// Colaboradores a medio registrar (alta por nombre sin completar). Alimenta el
/// aviso global; se calcula de los DATOS, no de lo que pasó en esta sesión, así
/// que vuelve a salir al abrir la app de nuevo mientras el pendiente siga ahí.
/// `colaboradorId → obras activas donde está`. Lo usa el "+" del pase de lista
/// para avisar de dónde se va a mover a alguien antes de tocarlo.
final obrasPorColaboradorProvider = StreamProvider<Map<String, List<Obra>>>(
    (ref) => ref.watch(colaboradorRepositoryProvider).watchObrasPorColaborador());

final incompletosProvider = StreamProvider<List<Colaborador>>(
    (ref) => ref.watch(colaboradorRepositoryProvider).watchIncompletos());

typedef RangoObra = ({String obraId, int start, int end});

final asistenciasRangoProvider =
    StreamProvider.family<List<Asistencia>, RangoObra>((ref, r) => ref
        .watch(asistenciaRepositoryProvider)
        .watchRango(r.obraId, r.start, r.end));

/// colaboradorId → última obra activa asignada (mayor fechaIngreso).
/// Usado por el pase de lista para mostrar a cada colaborador una sola vez.
final ultimaObraPorColaboradorProvider = StreamProvider<Map<String, Obra>>(
    (ref) => ref
        .watch(colaboradorRepositoryProvider)
        .watchUltimaObraActivaPorColaborador());

/// Clave para la familia de asistencias semanales multi-obra. `colaboradorIds`
/// es un String de IDs ordenados unidos por ',' (no `List<String>` crudo: Dart no
/// da igualdad estructural de listas en records y causaría cache-miss/rebuilds).
typedef RangoColaboradores = ({String colaboradorIds, int start, int end});

/// Asistencias de la semana para un conjunto de colaboradores, SIN filtrar obra.
/// SOLO para overlay visual de la tabla semanal. NO usar para cálculo de nómina
/// (esa usa asistenciasRangoProvider, filtrado por obraId).
final asistenciasSemanaTodasObrasProvider =
    StreamProvider.family<List<Asistencia>, RangoColaboradores>((ref, r) {
  final ids = r.colaboradorIds.isEmpty ? <String>[] : r.colaboradorIds.split(',');
  return ref
      .watch(asistenciaRepositoryProvider)
      .watchSemanaTodasObras(ids, r.start, r.end);
});

final movimientoColaboradorServiceProvider =
    Provider<MovimientoColaboradorService>((ref) => MovimientoColaboradorService(
          ref.watch(colaboradorRepositoryProvider),
          ref.watch(asistenciaRepositoryProvider),
          ref.watch(databaseProvider),
          ref.watch(cuadrillaRepositoryProvider),
        ));

final cambioCuadrillaServiceProvider = Provider<CambioCuadrillaService>((ref) =>
    CambioCuadrillaService(ref.watch(databaseProvider), ref.watch(cuadrillaRepositoryProvider)));

final destajosRangoProvider =
    StreamProvider.family<List<Destajo>, RangoObra>((ref, r) =>
        ref.watch(destajoRepositoryProvider).watchRango(r.obraId, r.start, r.end));

typedef Rango = ({int start, int end});

/// Destajos de la semana en TODAS las obras. Para la proyección de nómina, que
/// razona por persona y no por obra.
final destajosRangoTodasObrasProvider =
    StreamProvider.family<List<Destajo>, Rango>((ref, r) => ref
        .watch(destajoRepositoryProvider)
        .watchRangoTodasObras(r.start, r.end));

// ---------------- Cuadrillas ----------------
final cuadrillasProvider = StreamProvider<List<Cuadrilla>>(
    (ref) => ref.watch(cuadrillaRepositoryProvider).watchAll());

/// cuadrillaId → nº de miembros vigentes (para la lista de cuadrillas).
final conteoMiembrosCuadrillaProvider = StreamProvider<Map<String, int>>(
    (ref) => ref.watch(cuadrillaRepositoryProvider).watchConteoMiembros());

/// Miembros vigentes de una cuadrilla.
final miembrosDeCuadrillaProvider =
    StreamProvider.family<List<Colaborador>, String>((ref, cuadrillaId) =>
        ref.watch(cuadrillaRepositoryProvider).watchMiembros(cuadrillaId));

/// Cuadrillas asignadas (vigentes) a una obra.
final cuadrillasPorObraProvider =
    StreamProvider.family<List<Cuadrilla>, String>((ref, obraId) =>
        ref.watch(cuadrillaRepositoryProvider).watchCuadrillasPorObra(obraId));

/// colaboradorId → cuadrilla vigente (para etiquetar/agrupar el pase de lista).
final cuadrillaPorColaboradorProvider = StreamProvider<Map<String, Cuadrilla>>(
    (ref) =>
        ref.watch(cuadrillaRepositoryProvider).watchCuadrillaPorColaborador());

/// colaboradorId → `orden` de su membresía vigente (pase de lista personalizado).
final ordenMiembroPorColaboradorProvider = StreamProvider<Map<String, int>>(
    (ref) =>
        ref.watch(cuadrillaRepositoryProvider).watchOrdenMiembroVigente());

// ---------------- Cotizaciones / Presupuesto ----------------
final cotizacionRepositoryProvider = Provider<CotizacionRepository>(
    (ref) => CotizacionRepository(ref.watch(databaseProvider)));
final seccionRepositoryProvider = Provider<SeccionRepository>(
    (ref) => SeccionRepository(ref.watch(databaseProvider)));
final partidaRepositoryProvider = Provider<PartidaRepository>(
    (ref) => PartidaRepository(ref.watch(databaseProvider)));
final pagoRepositoryProvider = Provider<PagoRepository>(
    (ref) => PagoRepository(ref.watch(databaseProvider)));
final catalogoRepositoryProvider = Provider<CatalogoRepository>(
    (ref) => CatalogoRepository(ref.watch(databaseProvider)));

final archivoRepositoryProvider = Provider<ArchivoRepository>(
    (ref) => ArchivoRepository(ref.watch(databaseProvider)));

final archivosProvider = StreamProvider.family<List<ArchivoCotizacion>, String>(
    (ref, cotId) => ref.watch(archivoRepositoryProvider).watchByCotizacion(cotId));

final maintenanceRepositoryProvider = Provider<MaintenanceRepository>(
    (ref) => MaintenanceRepository(ref.watch(databaseProvider)));

final catalogoTodoProvider = StreamProvider<List<CatalogoConcepto>>(
    (ref) => ref.watch(catalogoRepositoryProvider).watchAll());

final cotizacionesProvider = StreamProvider<List<Cotizacion>>(
    (ref) => ref.watch(cotizacionRepositoryProvider).watchAll());

/// Valor total de cotizaciones pendientes (BORRADOR/ENVIADA) — KPI "Pipeline".
final pipelineValueProvider = StreamProvider<double>(
    (ref) => ref.watch(cotizacionRepositoryProvider).watchPipeline());

final seccionesProvider = StreamProvider.family<List<Seccion>, String>(
    (ref, cotId) => ref.watch(seccionRepositoryProvider).watchByCotizacion(cotId));

final partidasDeCotizacionProvider = StreamProvider.family<List<Partida>, String>(
    (ref, cotId) => ref.watch(partidaRepositoryProvider).watchDeCotizacion(cotId));

final pagosProvider = StreamProvider.family<List<Pago>, String>(
    (ref, cotId) => ref.watch(pagoRepositoryProvider).watchByCotizacion(cotId));

/// Movimientos ligados a una cotización (avance por partida).
final movimientosDeCotizacionProvider =
    StreamProvider.family<List<Movimiento>, String>((ref, cotId) =>
        ref.watch(movimientoRepositoryProvider).watchPorCotizacion(cotId));

/// Cotización ligada a una obra (para ligar gastos a partidas).
final cotizacionDeObraProvider = FutureProvider.family<Cotizacion?, String>(
    (ref, obraId) => ref.watch(cotizacionRepositoryProvider).cotizacionDeObra(obraId));
