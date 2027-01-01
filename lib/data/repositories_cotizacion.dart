import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:uuid/uuid.dart';

import '../core/db/app_database.dart';
import '../domain/cotizacion_titulo.dart';
import '../domain/logic/presupuesto_calculator.dart';
import '../domain/unicos.dart';

const _uuid = Uuid();

class CotizacionRepository {
  final AppDatabase db;
  CotizacionRepository(this.db);

  Stream<List<Cotizacion>> watchAll() => (db.select(db.cotizaciones)
        ..where((t) => t.deletedAt.isNull())
        // Orden personalizado primero; desempate por fecha desc (lo natural aquí),
        // así que sin posiciones fijadas (orden=0) el aspecto es el de antes.
        ..orderBy([
          (t) => OrderingTerm(expression: t.orden),
          (t) => OrderingTerm(expression: t.fecha, mode: OrderingMode.desc),
        ]))
      .watch();

  /// Alta o reemplazo COMPLETO. Para cambiar un puñado de campos de una
  /// cotización que ya existe hace falta un `update`, no esto: Drift valida la
  /// integridad del INSERT antes de mirar el conflicto, así que un companion
  /// sin `cliente`, `nombreProyecto` y `fecha` lanza `InvalidDataException`
  /// aunque la fila fuera a resolverse como UPDATE. Ver [setTextoFinal].
  Future<void> upsert(CotizacionesCompanion c) =>
      db.into(db.cotizaciones).insertOnConflictUpdate(c);

  /// Fija el párrafo final propio de esta cotización. `null` borra el propio y
  /// devuelve el documento al texto general de la empresa.
  ///
  /// Gemelo de `ObraRepository.setTextoFinal`. Este pasó un tiempo escrito como
  /// un [upsert] parcial, que en el teléfono lanzaba en cuanto se tocaba
  /// "Guardar": la tarjeta se veía bien y el texto no llegaba a ninguna parte.
  Future<void> setTextoFinal(String id, String? texto) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return (db.update(db.cotizaciones)..where((t) => t.id.equals(id))).write(
      CotizacionesCompanion(
        textoFinal: Value(texto),
        updatedAt: Value(now),
        syncStatus: const Value('pending'),
      ),
    );
  }

  Future<Cotizacion?> getById(String id) => (db.select(db.cotizaciones)
        ..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
      .getSingleOrNull();

  /// Baja lógica en cascada: tombstone de cotización + sus secciones, partidas,
  /// pagos y archivos. Nunca borrado físico (el sync resucitaría las filas).
  Future<void> delete(String id) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction(() async {
      final secs = await (db.select(db.secciones)
            ..where((t) => t.cotizacionId.equals(id)))
          .get();
      for (final s in secs) {
        await (db.update(db.partidas)..where((t) => t.seccionId.equals(s.id)))
            .write(PartidasCompanion(
                deletedAt: Value(now),
                updatedAt: Value(now),
                syncStatus: const Value('pending')));
      }
      await (db.update(db.secciones)..where((t) => t.cotizacionId.equals(id)))
          .write(SeccionesCompanion(
              deletedAt: Value(now),
              updatedAt: Value(now),
              syncStatus: const Value('pending')));
      await (db.update(db.pagos)..where((t) => t.cotizacionId.equals(id)))
          .write(PagosCompanion(
              deletedAt: Value(now),
              updatedAt: Value(now),
              syncStatus: const Value('pending')));
      await (db.update(db.archivosCotizacion)
            ..where((t) => t.cotizacionId.equals(id)))
          .write(ArchivosCotizacionCompanion(
              deletedAt: Value(now),
              updatedAt: Value(now),
              syncStatus: const Value('pending')));
      await (db.update(db.cotizaciones)..where((t) => t.id.equals(id)))
          .write(CotizacionesCompanion(
              deletedAt: Value(now),
              updatedAt: Value(now),
              syncStatus: const Value('pending')));
    });
  }

  /// Valor "pipeline": suma de cotizaciones PENDIENTES (BORRADOR / ENVIADA).
  /// Por cotización aplica el mismo contrato que [PresupuestoCalculator]:
  /// base = subtotal − descuento%, total = base (+16% de IVA si lleva IVA).
  /// Espejo del totalPipeline del dashboard de Kotlin. Reactivo.
  Stream<double> watchPipeline() {
    final query = db.select(db.cotizaciones).join([
      leftOuterJoin(
          db.secciones, db.secciones.cotizacionId.equalsExp(db.cotizaciones.id)),
      leftOuterJoin(
          db.partidas, db.partidas.seccionId.equalsExp(db.secciones.id)),
    ])
      ..where(db.cotizaciones.estado.isIn(['BORRADOR', 'ENVIADA']) &
          db.cotizaciones.deletedAt.isNull() &
          db.secciones.deletedAt.isNull() &
          db.partidas.deletedAt.isNull());
    return query.watch().map((rows) {
      // subtotal por cotización + flag de IVA + % de descuento
      final subtotal = <String, double>{};
      final iva = <String, bool>{};
      final descuento = <String, double>{};
      for (final r in rows) {
        final cot = r.readTable(db.cotizaciones);
        iva[cot.id] = cot.ivaEnabled;
        descuento[cot.id] =
            PresupuestoCalculator.acotarDescuento(cot.descuento);
        final p = r.readTableOrNull(db.partidas);
        if (p != null) {
          subtotal[cot.id] =
              (subtotal[cot.id] ?? 0) + p.cantidad * p.precioUnitario;
        } else {
          subtotal.putIfAbsent(cot.id, () => 0);
        }
      }
      var total = 0.0;
      subtotal.forEach((id, sub) {
        final base = sub - sub * ((descuento[id] ?? 0) / 100.0);
        total += (iva[id] ?? false) ? base * 1.16 : base;
      });
      return total;
    });
  }

  /// Cotización ligada a una obra (por obraId o por cotizacionOrigen).
  Future<Cotizacion?> cotizacionDeObra(String obraId) async {
    final porObra = await (db.select(db.cotizaciones)
          ..where((t) => t.obraId.equals(obraId) & t.deletedAt.isNull())
          ..limit(1))
        .getSingleOrNull();
    if (porObra != null) return porObra;
    final obra = await (db.select(db.obras)
          ..where((t) => t.id.equals(obraId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    final origen = obra?.cotizacionOrigenId;
    if (origen == null) return null;
    return (db.select(db.cotizaciones)
          ..where((t) => t.id.equals(origen) & t.deletedAt.isNull()))
        .getSingleOrNull();
  }

  Future<void> cambiarEstado(String cotId, String estado) =>
      (db.update(db.cotizaciones)..where((t) => t.id.equals(cotId)))
          .write(CotizacionesCompanion(estado: Value(estado)));

  /// Estados destino válidos desde [estado] (fuera del envío). BORRADOR sale
  /// solo con [enviar]; CONVERTIDA es terminal. Espeja las transiciones del web.
  static const Map<String, List<String>> transicionesPermitidas = {
    'BORRADOR': [],
    'ENVIADA': ['BORRADOR', 'ACEPTADA', 'RECHAZADA'],
    'ACEPTADA': ['BORRADOR', 'RECHAZADA'],
    'RECHAZADA': ['BORRADOR', 'ENVIADA'],
    'CONVERTIDA': [],
  };

  /// Envía la cotización (BORRADOR → ENVIADA). Valida que tenga ≥1 partida viva.
  /// Devuelve un mensaje de error, o null si tuvo éxito. (La vinculación a un
  /// cliente del portal se administra desde la web; el móvil solo marca estado.)
  Future<String?> enviar(String cotId) async {
    final cot = await (db.select(db.cotizaciones)
          ..where((t) => t.id.equals(cotId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    if (cot == null) return 'Cotización no encontrada.';
    if (cot.estado != 'BORRADOR') {
      return 'Solo se puede enviar una cotización en borrador.';
    }
    final row = await db.customSelect(
      'SELECT COUNT(*) AS c FROM partidas p '
      'JOIN secciones s ON s.id = p.seccion_id '
      'WHERE s.cotizacion_id = ? AND p.deleted_at IS NULL AND s.deleted_at IS NULL',
      variables: [Variable(cotId)],
    ).getSingle();
    final n = (row.data['c'] as int?) ?? 0;
    if (n == 0) return 'Agrega al menos una partida antes de enviar.';
    await cambiarEstado(cotId, 'ENVIADA');
    return null;
  }

  /// Liga la cotización a una obra existente (sin crear una nueva).
  Future<void> vincularAObra(String cotId, String obraId) =>
      (db.update(db.cotizaciones)..where((t) => t.id.equals(cotId)))
          .write(CotizacionesCompanion(obraId: Value(obraId)));

  /// Clona la cotización con todas sus secciones y partidas.
  Future<String> duplicar(String cotId) async {
    final nuevaId = _uuid.v4();
    await db.transaction(() async {
      final orig = await (db.select(db.cotizaciones)
            ..where((t) => t.id.equals(cotId)))
          .getSingle();
      await db.into(db.cotizaciones).insert(CotizacionesCompanion.insert(
            id: nuevaId,
            cliente: orig.cliente,
            // Sin nombre no se inventa uno: la copia se queda igual de
            // vacia (igual que en la web).
            nombreProyecto: orig.nombreProyecto.isEmpty
                ? ''
                : '${orig.nombreProyecto} (copia)',
            ubicacion: Value(orig.ubicacion),
            fecha: DateTime.now().millisecondsSinceEpoch,
            estado: const Value('BORRADOR'),
            ivaEnabled: Value(orig.ivaEnabled),
            // Una copia conserva la tasa congelada del original; NO re-toma el
            // global vigente (que pudo cambiar desde que se creó la original).
            ivaPorcentaje: Value(orig.ivaPorcentaje),
            descuento: Value(orig.descuento),
            notas: Value(orig.notas),
          ));
      final secs = await (db.select(db.secciones)
            ..where((t) => t.cotizacionId.equals(cotId) & t.deletedAt.isNull()))
          .get();
      for (final s in secs) {
        final nuevaSecId = _uuid.v4();
        await db.into(db.secciones).insert(SeccionesCompanion.insert(
            id: nuevaSecId, cotizacionId: nuevaId, nombre: s.nombre, orden: Value(s.orden)));
        final parts = await (db.select(db.partidas)
              ..where((t) => t.seccionId.equals(s.id) & t.deletedAt.isNull()))
            .get();
        for (final p in parts) {
          await db.into(db.partidas).insert(PartidasCompanion.insert(
              id: _uuid.v4(), seccionId: nuevaSecId, clave: Value(p.clave),
              descripcion: p.descripcion, unidad: Value(p.unidad),
              cantidad: p.cantidad, precioUnitario: p.precioUnitario, orden: Value(p.orden)));
        }
      }
    });
    return nuevaId;
  }

  /// Crea una obra a partir de la cotización, copia su presupuesto (partidas
  /// agrupadas por sección → obra_presupuesto) y la marca como CONVERTIDA.
  /// Idempotente: si la cotización ya se convirtió, devuelve la obra existente.
  Future<String> convertirEnObra(Cotizacion c) async {
    if (c.obraId != null && c.obraId!.isNotEmpty) return c.obraId!;
    final obraId = _uuid.v4();
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction(() async {
      await db.into(db.obras).insert(ObrasCompanion.insert(
            id: obraId,
            // La obra SI necesita nombre para ubicarla en sus listas, y la
            // cotizacion pudo quedarse sin el (es opcional).
            nombre: tituloCotizacion(
                nombreProyecto: c.nombreProyecto,
                ubicacion: c.ubicacion,
                cliente: c.cliente),
            cliente: Value(c.cliente),
            ubicacion: Value(c.ubicacion),
            fechaInicio: now,
            cotizacionOrigenId: Value(c.id),
          ));
      // Copia el presupuesto de la cotización conservando las secciones: cada
      // partida se vuelve un renglón de obra_presupuesto con el nombre de su
      // sección. La UI de la obra agrupa por sección y muestra sus totales.
      final secs = await (db.select(db.secciones)
            ..where((t) => t.cotizacionId.equals(c.id) & t.deletedAt.isNull())
            ..orderBy([(t) => OrderingTerm(expression: t.orden)]))
          .get();
      var orden = 0;
      for (final s in secs) {
        final parts = await (db.select(db.partidas)
              ..where((t) => t.seccionId.equals(s.id) & t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm(expression: t.orden)]))
            .get();
        for (final p in parts) {
          final concepto = p.clave.isNotEmpty
              ? '${p.clave} ${p.descripcion}'
              : p.descripcion;
          await db.into(db.obraPresupuesto).insert(
                ObraPresupuestoCompanion.insert(
                  id: _uuid.v4(),
                  obraId: obraId,
                  concepto: Value(concepto),
                  seccion: Value(s.nombre),
                  unidad: Value(p.unidad),
                  cantidad: Value(p.cantidad),
                  precioUnitario: Value(p.precioUnitario),
                  orden: Value(orden++),
                ),
              );
        }
      }
      await (db.update(db.cotizaciones)..where((t) => t.id.equals(c.id)))
          .write(CotizacionesCompanion(
              estado: const Value('CONVERTIDA'), obraId: Value(obraId)));
    });
    return obraId;
  }
}

class SeccionRepository {
  final AppDatabase db;
  SeccionRepository(this.db);

  Stream<List<Seccion>> watchByCotizacion(String cotId) =>
      (db.select(db.secciones)
            ..where((t) => t.cotizacionId.equals(cotId) & t.deletedAt.isNull())
            ..orderBy([(t) => OrderingTerm(expression: t.orden)]))
          .watch();

  Future<void> insert(String cotId, String nombre, int orden) =>
      db.into(db.secciones).insert(SeccionesCompanion.insert(
            id: _uuid.v4(),
            cotizacionId: cotId,
            nombre: nombre,
            orden: Value(orden),
          ));

  Future<void> rename(String id, String nombre) =>
      (db.update(db.secciones)..where((t) => t.id.equals(id)))
          .write(SeccionesCompanion(nombre: Value(nombre)));

  Future<void> delete(String id) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction(() async {
      await (db.update(db.partidas)..where((t) => t.seccionId.equals(id)))
          .write(PartidasCompanion(
              deletedAt: Value(now),
              updatedAt: Value(now),
              syncStatus: const Value('pending')));
      await (db.update(db.secciones)..where((t) => t.id.equals(id)))
          .write(SeccionesCompanion(
              deletedAt: Value(now),
              updatedAt: Value(now),
              syncStatus: const Value('pending')));
    });
  }
}

class PartidaRepository {
  final AppDatabase db;
  PartidaRepository(this.db);

  /// Todas las partidas de una cotización (vía join con secciones).
  Stream<List<Partida>> watchDeCotizacion(String cotId) {
    final q = db.select(db.partidas).join([
      innerJoin(db.secciones, db.secciones.id.equalsExp(db.partidas.seccionId)),
    ])
      ..where(db.secciones.cotizacionId.equals(cotId) &
          db.partidas.deletedAt.isNull() &
          db.secciones.deletedAt.isNull());
    return q.map((row) => row.readTable(db.partidas)).watch();
  }

  Future<void> upsert(PartidasCompanion p) =>
      db.into(db.partidas).insertOnConflictUpdate(p);

  Future<void> delete(String id) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return (db.update(db.partidas)..where((t) => t.id.equals(id))).write(
      PartidasCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        syncStatus: const Value('pending'),
      ),
    );
  }

  /// Aplica un factor (ej. 1.10 = +10%) al precio de TODAS las partidas de la
  /// cotización.
  Future<int> ajustarPrecios(String cotId, double factor) async {
    final partidas = await watchDeCotizacion(cotId).first;
    await db.transaction(() async {
      for (final p in partidas) {
        await (db.update(db.partidas)..where((t) => t.id.equals(p.id)))
            .write(PartidasCompanion(precioUnitario: Value(p.precioUnitario * factor)));
      }
    });
    return partidas.length;
  }

  String newId() => _uuid.v4();
}

class PagoRepository {
  final AppDatabase db;
  PagoRepository(this.db);

  Stream<List<Pago>> watchByCotizacion(String cotId) => (db.select(db.pagos)
        ..where((t) => t.cotizacionId.equals(cotId) & t.deletedAt.isNull())
        ..orderBy([(t) => OrderingTerm(expression: t.fecha, mode: OrderingMode.desc)]))
      .watch();

  Future<void> add({
    required String cotId,
    required int fecha,
    required double monto,
    required String metodo,
    required String concepto,
  }) =>
      db.into(db.pagos).insert(PagosCompanion.insert(
            id: _uuid.v4(),
            cotizacionId: cotId,
            fecha: fecha,
            monto: monto,
            metodo: metodo,
            concepto: concepto,
          ));

  Future<void> delete(String id) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return (db.update(db.pagos)..where((t) => t.id.equals(id))).write(
      PagosCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        syncStatus: const Value('pending'),
      ),
    );
  }
}

class ArchivoRepository {
  final AppDatabase db;
  ArchivoRepository(this.db);

  Stream<List<ArchivoCotizacion>> watchByCotizacion(String cotId) =>
      (db.select(db.archivosCotizacion)
            ..where((t) => t.cotizacionId.equals(cotId) & t.deletedAt.isNull())
            ..orderBy([(t) => OrderingTerm(expression: t.fechaAgregado, mode: OrderingMode.desc)]))
          .watch();

  Future<void> add({
    required String cotId,
    required String tipo, // 'IMAGEN' | 'PDF'
    required String nombre,
    required String uri,
  }) =>
      db.into(db.archivosCotizacion).insert(ArchivosCotizacionCompanion.insert(
            id: _uuid.v4(),
            cotizacionId: cotId,
            tipo: tipo,
            nombre: nombre,
            uri: uri,
            fechaAgregado: DateTime.now().millisecondsSinceEpoch,
          ));

  Future<void> delete(String id) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return (db.update(db.archivosCotizacion)..where((t) => t.id.equals(id)))
        .write(ArchivosCotizacionCompanion(
      deletedAt: Value(now),
      updatedAt: Value(now),
      syncStatus: const Value('pending'),
    ));
  }
}

class CatalogoRepository {
  final AppDatabase db;
  CatalogoRepository(this.db);

  /// Entre copias del mismo concepto gana la que ya está en la nube y, luego,
  /// la editada más reciente (ver [unicos]).
  static int _preferencia(CatalogoConcepto c) =>
      (c.syncStatus == 'synced' ? 1 << 50 : 0) + c.updatedAt;

  static List<CatalogoConcepto> sinRepetidos(Iterable<CatalogoConcepto> l) =>
      unicos(l,
          llave: (c) => llaveConcepto(c.clave, c.descripcion),
          preferencia: _preferencia);

  Future<List<CatalogoConcepto>> buscar(String query) async {
    final q = '%$query%';
    final filas = await (db.select(db.catalogoConceptos)
          ..where((t) =>
              (t.clave.like(q) | t.descripcion.like(q) | t.categoria.like(q)) &
              t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm(expression: t.clave)])
          // Holgura: con copias repetidas, 50 filas podían ser 8 conceptos.
          ..limit(400))
        .get();
    return sinRepetidos(filas).take(50).toList();
  }

  Stream<List<CatalogoConcepto>> watchAll() => (db.select(db.catalogoConceptos)
        ..where((t) => t.deletedAt.isNull())
        ..orderBy([
          (t) => OrderingTerm(expression: t.categoria),
          (t) => OrderingTerm(expression: t.clave),
        ]))
      .watch()
      .map(sinRepetidos);

  Future<void> upsert(CatalogoConceptosCompanion c) =>
      db.into(db.catalogoConceptos).insertOnConflictUpdate(c);

  Future<void> delete(String id) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return (db.update(db.catalogoConceptos)..where((t) => t.id.equals(id)))
        .write(CatalogoConceptosCompanion(
      deletedAt: Value(now),
      updatedAt: Value(now),
      syncStatus: const Value('pending'),
    ));
  }

  /// Re-siembra el catálogo oficial desde el asset, sin duplicar claves existentes.
  /// Devuelve cuántos conceptos se agregaron.
  Future<int> cargarOficial() async {
    final raw = await rootBundle.loadString('assets/catalogo_base.json');
    final List<dynamic> data = json.decode(raw) as List<dynamic>;
    final existentes = (await db.select(db.catalogoConceptos).get())
        .map((c) => c.clave)
        .toSet();
    var agregados = 0;
    await db.batch((b) {
      for (final item in data) {
        final m = item as Map<String, dynamic>;
        final clave = m['clave'] as String;
        if (existentes.contains(clave)) continue;
        existentes.add(clave);
        agregados++;
        b.insert(
          db.catalogoConceptos,
          CatalogoConceptosCompanion.insert(
            id: _uuid.v4(),
            clave: clave,
            descripcion: m['descripcion'] as String,
            unidad: m['unidad'] as String,
            precioUnitarioDefault: Value((m['precioUnitarioDefault'] as num).toDouble()),
            categoria: m['categoria'] as String,
          ),
        );
      }
    });
    return agregados;
  }

  String newId() => _uuid.v4();
}
