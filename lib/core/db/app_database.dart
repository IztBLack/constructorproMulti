import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../data/tables/tables.dart';

part 'app_database.g.dart';

@DriftDatabase(tables: [
  Obras,
  Puestos,
  Colaboradores,
  ColaboradorSueldo,
  ObraColaborador,
  Asistencias,
  Destajos,
  Cuadrillas,
  CuadrillaMiembro,
  AsignacionCuadrillaObra,
  Cotizaciones,
  Secciones,
  Partidas,
  Pagos,
  Movimientos,
  CatalogoConceptos,
  ArchivosCotizacion,
  ObraPresupuesto,
  ObraCajaNota,
  NotaObra,
  NotaObraRenglon,
  BitacoraEntrada,
  BitacoraFoto,
  BitacoraAclaracion,
  ListaMaterial,
  ListaMaterialRenglon,
  ProyeccionGuardada,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  /// Constructor para tests (DB en memoria).
  AppDatabase.forTesting(super.e);

  static const _uuid = Uuid();

  /// Columnas que una migración acaba de AÑADIR y que el servidor ya tenía
  /// llenas, como `"obras.texto_final"`.
  ///
  /// `addColumn` las deja en NULL en todas las filas locales, y el sync hace
  /// PUSH ANTES QUE PULL. Una fila que estuviera `pending` en ese momento
  /// —editada sin señal— subiría su NULL y BORRARÍA en el servidor un dato que
  /// este teléfono nunca llegó a ver, sin dar ningún error.
  ///
  /// [SyncService] lo vacía en su primer ciclo: persiste la lista y rellena esas
  /// columnas desde el servidor antes de empujar nada. Es estático porque la
  /// migración corre al abrir la base, mucho antes de que exista un SyncService
  /// al que avisarle.
  ///
  /// Dos formatos:
  /// - `"tabla.columna"`: columna NULLABLE; se rellena donde siga en NULL.
  /// - `"tabla.columna@<ms>"`: columna NOT NULL con default, donde el NULL no
  ///   existe y no sirve de señal. Se rellena donde la fila no se haya editado
  ///   desde `<ms>` (el momento de la migración). Ver la v13 → v14.
  static final Set<String> columnasPorLlenar = <String>{};

  @override
  int get schemaVersion => 17;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        beforeOpen: (details) async {
          // Seguridad: los triggers de sync hacen un UPDATE interno; con triggers
          // recursivos apagados (default de SQLite) no se re-disparan.
          await customStatement('PRAGMA recursive_triggers = OFF');
        },
        onCreate: (m) async {
          await m.createAll();
          await _seedInicial();
          await _instalarTriggersSync();
        },
        // Punto ÚNICO de migraciones. La BD es 100% local: si cambias el esquema
        // sin un paso aquí, los usuarios PIERDEN sus datos al actualizar.
        // Al modificar cualquier tabla:
        //   1. Sube `schemaVersion` (de 1 a 2, etc.).
        //   2. Agrega el paso incremental correspondiente, p. ej.:
        //        if (from < 2) await m.addColumn(obras, obras.comentario);
        //   3. Genera el snapshot del esquema Y las clases de prueba. Son DOS
        //      comandos: olvidar el segundo fue lo que dejó la migración v8→v9
        //      sin una sola prueba durante meses.
        //        dart run drift_dev schema dump lib/core/db/app_database.dart \
        //          drift_schemas/
        //        dart run drift_dev schema generate drift_schemas/ \
        //          test/generated_migrations/
        //   4. Agrega `test/data/migration_desde_v<anterior>_test.dart`, calcado
        //      del último. Los que ya existen apuntan a `db.schemaVersion`, así
        //      que no hay que tocarlos al subir de versión.
        // Nunca borres ni recrees tablas con datos del usuario.
        onUpgrade: (m, from, to) async {
          // v1 → v2 (Fase 0 sync): añade columnas de sync a las 13 tablas.
          // Todas con default → addColumn no requiere backfill. Las filas
          // previas quedan con updatedAt=0 (se empujarán al primer sync).
          if (from < 2) {
            final tablas = <TableInfo>[
              obras,
              puestos,
              colaboradores,
              obraColaborador,
              asistencias,
              destajos,
              cotizaciones,
              secciones,
              partidas,
              pagos,
              movimientos,
              catalogoConceptos,
              archivosCotizacion,
            ];
            for (final t in tablas) {
              final cols = t.$columns;
              for (final name in const [
                'empresa_id',
                'created_at',
                'updated_at',
                'server_updated_at',
                'deleted_at',
                'sync_status',
              ]) {
                final col = cols.firstWhere((c) => c.name == name);
                await m.addColumn(t, col);
              }
            }
            // Sello createdAt/updatedAt = ahora para las filas existentes,
            // así no quedan en epoch 0.
            final now = DateTime.now().millisecondsSinceEpoch;
            for (final t in tablas) {
              await customStatement(
                'UPDATE ${t.actualTableName} '
                'SET created_at = $now, updated_at = $now '
                'WHERE created_at = 0',
              );
            }
          }
          // v2 → v3 (Fase 2): triggers que marcan `pending` en cada edición de
          // la app, para que el sync propague también las EDICIONES (no solo
          // altas/borrados).
          if (from < 3) {
            await _instalarTriggersSync();
          }
          // v3 → v4: sueldo por periodo en colaboradores (espeja la web). El
          // diario (salario_personalizado) pasa a DERIVARSE de estos campos.
          // Columnas con default → addColumn sin backfill; las filas previas
          // quedan MENSUAL / 6 días / salario_periodo NULL y conservan su
          // salario_personalizado hasta que se reediten.
          if (from < 4) {
            final hasPeriodo = await m.database.customSelect(
              "SELECT 1 FROM pragma_table_info('colaboradores') WHERE name='periodo_pago'"
            ).get().then((rows) => rows.isNotEmpty);

            // SQL crudo y no `m.addColumn(colaboradores, …)`: estas tres
            // columnas dejaron de existir en `Colaboradores` al mudarse a
            // `colaborador_sueldo` (v10), y un paso histórico no puede depender
            // de la forma ACTUAL de la tabla. Referenciarlas ni siquiera
            // compilaría. Un usuario que salte de v3 a v10 pasa por aquí: se le
            // crean y en el paso v10 se le mudan.
            if (!hasPeriodo) {
              await customStatement(
                "ALTER TABLE colaboradores ADD COLUMN periodo_pago TEXT NOT NULL DEFAULT 'MENSUAL'",
              );
              await customStatement(
                'ALTER TABLE colaboradores ADD COLUMN salario_periodo REAL NULL',
              );
              await customStatement(
                'ALTER TABLE colaboradores ADD COLUMN dias_semana INTEGER NOT NULL DEFAULT 6',
              );
            }
            // Recrea los triggers para que incluyan las columnas nuevas.
            await _instalarTriggersSync();
          }
          // v4 → v5: importación de estado de cuenta (Excel/CSV). `nombre` en
          // movimientos (beneficiario/pagador) + tabla obra_presupuesto
          // (partidas del contrato, espeja Supabase 0008_control_pagos_obra).
          if (from < 5) {
            final hasNombre = await m.database.customSelect(
              "SELECT 1 FROM pragma_table_info('movimientos') WHERE name='nombre'"
            ).get().then((rows) => rows.isNotEmpty);
            
            if (!hasNombre) {
              await m.addColumn(movimientos, movimientos.nombre);
            }

            final hasObraPresupuesto = await m.database.customSelect(
              "SELECT 1 FROM sqlite_master WHERE type='table' AND name='obra_presupuesto'"
            ).get().then((rows) => rows.isNotEmpty);

            if (!hasObraPresupuesto) {
              await m.createTable(obraPresupuesto);
            }
            // Recrea los triggers para que incluyan la columna/tabla nuevas.
            await _instalarTriggersSync();
          }
          // v5 → v6 (Fase 3 puente): `seccion` en obra_presupuesto para que el
          // presupuesto de obra conserve las secciones de la cotización de
          // origen (espeja Supabase 0012). Aditivo con default → sin backfill.
          if (from < 6) {
            final hasSeccion = await m.database.customSelect(
              "SELECT 1 FROM pragma_table_info('obra_presupuesto') WHERE name='seccion'"
            ).get().then((rows) => rows.isNotEmpty);

            if (!hasSeccion) {
              await m.addColumn(obraPresupuesto, obraPresupuesto.seccion);
            }
            // Recrea los triggers para que incluyan la columna nueva.
            await _instalarTriggersSync();
          }
          // v6 → v7: cuadrillas. Tablas nuevas (cuadrillas, cuadrilla_miembro,
          // asignacion_cuadrilla_obra) + columna `cuadrilla_id` nullable en
          // asistencias y destajos. Todo ADITIVO: createTable + addColumn con
          // default/nullable → sin backfill; las filas previas quedan intactas.
          if (from < 7) {
            Future<bool> tablaExiste(String name) => m.database
                .customSelect(
                  "SELECT 1 FROM sqlite_master WHERE type='table' AND name='$name'",
                )
                .get()
                .then((rows) => rows.isNotEmpty);
            Future<bool> columnaExiste(String tabla, String col) => m.database
                .customSelect(
                  "SELECT 1 FROM pragma_table_info('$tabla') WHERE name='$col'",
                )
                .get()
                .then((rows) => rows.isNotEmpty);

            if (!await tablaExiste('cuadrillas')) {
              await m.createTable(cuadrillas);
            }
            if (!await tablaExiste('cuadrilla_miembro')) {
              await m.createTable(cuadrillaMiembro);
            }
            if (!await tablaExiste('asignacion_cuadrilla_obra')) {
              await m.createTable(asignacionCuadrillaObra);
            }
            if (!await columnaExiste('asistencias', 'cuadrilla_id')) {
              await m.addColumn(asistencias, asistencias.cuadrillaId);
            }
            if (!await columnaExiste('destajos', 'cuadrilla_id')) {
              await m.addColumn(destajos, destajos.cuadrillaId);
            }
            // Recrea los triggers para cubrir las tablas/columnas nuevas
            // (createTable NO instala el trigger mark_pending).
            await _instalarTriggersSync();
          }
          // v7 → v8 (capa de tesorería, paridad web 0017/0023/0024):
          //   · cotizaciones.iva_porcentaje  → IVA congelado por cotización.
          //   · movimientos.comprobante_uri  → ruta del comprobante en Storage.
          //   · obra_caja_nota (tabla nueva) → nota de conciliación por obra.
          // Todo ADITIVO: addColumn con default/nullable + createTable → sin
          // backfill; las filas previas quedan intactas (iva_porcentaje = 16,
          // comprobante_uri = NULL). Idempotente: verifica existencia primero.
          if (from < 8) {
            Future<bool> columnaExiste(String tabla, String col) => m.database
                .customSelect(
                  "SELECT 1 FROM pragma_table_info('$tabla') WHERE name='$col'",
                )
                .get()
                .then((rows) => rows.isNotEmpty);
            Future<bool> tablaExiste(String name) => m.database
                .customSelect(
                  "SELECT 1 FROM sqlite_master WHERE type='table' AND name='$name'",
                )
                .get()
                .then((rows) => rows.isNotEmpty);

            if (!await columnaExiste('cotizaciones', 'iva_porcentaje')) {
              await m.addColumn(cotizaciones, cotizaciones.ivaPorcentaje);
            }
            if (!await columnaExiste('movimientos', 'comprobante_uri')) {
              await m.addColumn(movimientos, movimientos.comprobanteUri);
            }
            if (!await tablaExiste('obra_caja_nota')) {
              await m.createTable(obraCajaNota);
            }
            // Recrea los triggers para cubrir la tabla/columnas nuevas
            // (createTable NO instala el trigger mark_pending).
            await _instalarTriggersSync();
          }
          // v8 → v9 (orden personalizado, paridad web 0026): columna `orden`
          // (bigint, default 0) en las 7 tablas reordenables a mano. Aditivo con
          // default → addColumn sin backfill; las filas previas quedan orden=0 y
          // conservan su orden natural (nombre/fecha) hasta el primer arrastre.
          // El MODO (nombre|personalizado) NO se guarda aquí: vive en
          // empresa_config.ui_orden (Supabase), que el móvil lee directo + caché.
          if (from < 9) {
            Future<bool> columnaExiste(String tabla, String col) => m.database
                .customSelect(
                  "SELECT 1 FROM pragma_table_info('$tabla') WHERE name='$col'",
                )
                .get()
                .then((rows) => rows.isNotEmpty);

            final reordenables = <TableInfo>[
              cuadrillas,
              cuadrillaMiembro,
              colaboradores,
              obras,
              cotizaciones,
              puestos,
              catalogoConceptos,
            ];
            for (final t in reordenables) {
              if (!await columnaExiste(t.actualTableName, 'orden')) {
                final col = t.$columns.firstWhere((c) => c.name == 'orden');
                await m.addColumn(t, col);
              }
            }
            // Recrea los triggers para que el UPDATE de `orden` marque pending y
            // el sync propague la posición nueva.
            await _instalarTriggersSync();
          }
          // v9 → v10 (SEGURIDAD, paridad Supabase 0027): el SUELDO sale de
          // `colaboradores` a su propia tabla `colaborador_sueldo`.
          //
          // No es modelado, es permisos: la RLS filtra filas y no columnas, así
          // que mientras el sueldo viviera en `colaboradores` no había manera de
          // dejar que el rol `colaborador` leyera los nombres de sus compañeros
          // —los necesita para el pase de lista— sin dejarle leer lo que cobran.
          // Con la tabla aparte, el pull no le baja nada y el dato NUNCA llega a
          // su teléfono. Ver `supabase/migrations/0027_sueldo_tabla_aparte.sql`.
          if (from < 10) {
            if (!await _tablaExiste('colaborador_sueldo')) {
              await m.createTable(colaboradorSueldo);
            }

            // Copia solo a quien tiene sueldo capturado: una fila vacía por cada
            // colaborador no aporta nada y se subiría al servidor en el push.
            // `INSERT OR IGNORE` para que reintentar la migración sea inocuo.
            if (await _columnaExiste('colaboradores', 'salario_periodo')) {
              final now = DateTime.now().millisecondsSinceEpoch;
              await customStatement(
                'INSERT OR IGNORE INTO colaborador_sueldo ('
                '  colaborador_id, salario_personalizado, periodo_pago,'
                '  salario_periodo, dias_semana,'
                '  empresa_id, created_at, updated_at, server_updated_at,'
                '  deleted_at, sync_status'
                ') SELECT '
                '  id, salario_personalizado,'
                "  COALESCE(periodo_pago, 'MENSUAL'), salario_periodo,"
                '  COALESCE(dias_semana, 6),'
                '  empresa_id, COALESCE(created_at, $now), $now, NULL,'
                "  NULL, 'pending'"
                ' FROM colaboradores'
                ' WHERE deleted_at IS NULL'
                '   AND (salario_personalizado IS NOT NULL'
                '        OR salario_periodo IS NOT NULL)',
              );

              // Y ahora sí, fuera de `colaboradores`. SQLite no sabe soltar
              // varias columnas de un golpe: `alterTable` reconstruye la tabla
              // con la forma nueva y copia el resto de los datos.
              await m.alterTable(TableMigration(colaboradores));
            }

            // `createTable` y `alterTable` NO instalan el trigger mark_pending, y
            // la reconstrucción de `colaboradores` se lleva por delante el suyo.
            // Sin esto, editar a alguien dejaría de marcarlo `pending` y sus
            // cambios no volverían a subir jamás.
            await _instalarTriggersSync();
          }

          // v10 → v11: párrafo final editable por cotización (Supabase 0032).
          // Columna nullable y sin backfill: NULL significa "usa el texto
          // general", que es exactamente el comportamiento de siempre, así que
          // ninguna cotización existente cambia de aspecto al actualizar.
          if (from < 11) {
            await m.addColumn(cotizaciones, cotizaciones.textoFinal);
          }

          // v11 → v12: notas de obra (tratos con socios, Supabase 0031). Dos
          // tablas NUEVAS: no se toca ni una fila existente. `createTable` no
          // instala el trigger `mark_pending`, y sin él las notas se editarían
          // sin marcarse `pending` y jamás subirían al servidor.
          if (from < 12) {
            if (!await _tablaExiste('nota_obra')) {
              await m.createTable(notaObra);
            }
            if (!await _tablaExiste('nota_obra_renglon')) {
              await m.createTable(notaObraRenglon);
            }
            await _instalarTriggersSync();
          }

          // v12 → v13: párrafo final propio del ESTADO DE CUENTA, que cuelga de
          // la obra porque ese documento se emite por obra (Supabase 0032).
          //
          // A diferencia de la v10→v11, aquí la columna del servidor NO nace
          // vacía: la web lleva escribiéndola desde la 0032. Por eso se apunta
          // en [columnasPorLlenar] — sin eso, una obra `pending` se llevaría por
          // delante el párrafo que escribió la oficina.
          if (from < 13) {
            await m.addColumn(obras, obras.textoFinal);
            columnasPorLlenar.add('obras.texto_final');
          }

          // v13 → v14: las dos opciones de impresión de la nota de obra
          // (Supabase 0034): el apartado «Para» cuando no hay nombre, y el
          // desglose del porcentaje en las deducciones.
          //
          // Las dos son NOT NULL con default, así que `addColumn` las llena en
          // TODAS las filas de una vez y ninguna queda en NULL. Pero el default
          // NO es lo que hay en el servidor: la v1.3.1 ya bajó estas notas y
          // DESCARTÓ las dos columnas (no existían aquí), y el pull es
          // incremental, así que no las vuelve a traer. Sin relleno, el PDF del
          // móvil saldría distinto al de la web y, peor, editar la nota en el
          // teléfono subiría el default y pisaría lo que el dueño eligió.
          //
          // Por eso entran en [columnasPorLlenar] con el sufijo `@<ms>`: el
          // modo "fila intacta" de `SyncService.sqlRellenoColumnaIntacta`, que
          // copia el valor del servidor solo a las filas que nadie editó desde
          // este momento (`updated_at <= ms`). Una fila editada después de
          // actualizar conserva lo que el usuario vio y eligió.
          //
          // Los defaults son los que hacen que migrar no cambie ningún
          // documento ya emitido salvo donde el dueño lo pidió: `mostrar_para`
          // en true deja el encabezado como estaba, y `mostrar_porcentaje` en
          // false ES el cambio que se encargó —las deducciones viejas dejan de
          // enseñar el «− 4%»—, igual que en el servidor.
          //
          // Las dos columnas van GUARDADAS: quien venga de v11 o antes acaba de
          // pasar por el `createTable` del paso v11 → v12, que crea las tablas
          // con el esquema de HOY —o sea, con estas dos columnas ya puestas— y
          // entonces el `ALTER TABLE` de aquí reventaría con "duplicate column".
          //
          // Solo se apunta lo que de verdad se AÑADIÓ aquí: si la tabla nació
          // en el paso v11 → v12, todavía no tiene filas bajadas sin estas
          // columnas y su primer pull (cursor vacío) las trae completas.
          if (from < 14) {
            final ahora = DateTime.now().millisecondsSinceEpoch;
            if (!await _columnaExiste('nota_obra', 'mostrar_para')) {
              await m.addColumn(notaObra, notaObra.mostrarPara);
              columnasPorLlenar.add('nota_obra.mostrar_para@$ahora');
            }
            if (!await _columnaExiste(
                'nota_obra_renglon', 'mostrar_porcentaje')) {
              await m.addColumn(
                  notaObraRenglon, notaObraRenglon.mostrarPorcentaje);
              columnasPorLlenar
                  .add('nota_obra_renglon.mostrar_porcentaje@$ahora');
            }
          }

          // v14 → v15: bitácora de obra (Supabase 0041 + 0042). Tres tablas
          // NUEVAS, como las notas en la v11 → v12: no se toca ni una fila
          // existente. Igual que entonces, `createTable` NO instala el trigger
          // `mark_pending`: sin él, editar una entrada no la marcaría `pending`
          // y la edición jamás subiría.
          //
          // Nada que rellenar: el pull baja estas tablas completas la primera
          // vez (su cursor nace vacío), con todas sus columnas.
          if (from < 15) {
            if (!await _tablaExiste('bitacora_entrada')) {
              await m.createTable(bitacoraEntrada);
            }
            if (!await _tablaExiste('bitacora_foto')) {
              await m.createTable(bitacoraFoto);
            }
            if (!await _tablaExiste('bitacora_aclaracion')) {
              await m.createTable(bitacoraAclaracion);
            }
            await _instalarTriggersSync();
          }
          // v15 → v16: LISTAS DE MATERIAL (Supabase 0050). Tablas nuevas, como la
          // bitácora en la v15: se crean sin tocar nada de lo que había y se
          // reinstalan los triggers, porque `createTable` no pone el de
          // `mark_pending` y sin él palomear un renglón no subiría.
          if (from < 16) {
            if (!await _tablaExiste('lista_material')) {
              await m.createTable(listaMaterial);
            }
            if (!await _tablaExiste('lista_material_renglon')) {
              await m.createTable(listaMaterialRenglon);
            }
            await _instalarTriggersSync();
          }

          // v16 → v17: proyecciones de nómina guardadas con nombre (Supabase
          // 0051; la tabla ya existía en producción). Tabla NUEVA: no toca ni
          // una fila existente. Va en `SyncService.pushOrder` desde el día uno
          // porque su espejo ya está en el servidor.
          //
          // `createTable` no instala el trigger `mark_pending`: sin reinstalar,
          // renombrar una proyección no la marcaría `pending` y no subiría.
          //
          // Esta rama nació como «v14» en agosto, pero ese número (y el 15 y
          // el 16) ya los publicó la app en los teléfonos; reusarlo dejaría a
          // la 1.9.0 sin crear la tabla. Por eso entra como v17.
          if (from < 17) {
            if (!await _tablaExiste('proyeccion_guardada')) {
              await m.createTable(proyeccionGuardada);
            }
            await _instalarTriggersSync();
          }
        },
      );

  /// ¿Existe esta tabla en la base local?
  Future<bool> _tablaExiste(String nombre) => customSelect(
        "SELECT 1 FROM sqlite_master WHERE type='table' AND name='$nombre'",
      ).get().then((rows) => rows.isNotEmpty);

  /// ¿Existe esta columna en esta tabla?
  Future<bool> _columnaExiste(String tabla, String col) => customSelect(
        "SELECT 1 FROM pragma_table_info('$tabla') WHERE name='$col'",
      ).get().then((rows) => rows.isNotEmpty);

  /// Instala, por tabla, un trigger `AFTER UPDATE` que marca la fila como
  /// `pending` y refresca `updated_at` cuando la app edita datos. La condición
  /// `NEW.sync_status = OLD.sync_status` evita dispararse en las escrituras del
  /// propio sync (push marca `synced`, soft-delete marca `pending`: ambos
  /// CAMBIAN sync_status). Idempotente (recrea los triggers).
  Future<void> _instalarTriggersSync() async {
    const nowExpr = "CAST((julianday('now') - 2440587.5) * 86400000 AS INTEGER)";
    
    final existingTables = await customSelect(
      "SELECT name FROM sqlite_master WHERE type='table'"
    ).get().then((rows) => rows.map((r) => r.read<String>('name')).toSet());

    for (final t in allTables) {
      final name = t.actualTableName;
      if (!existingTables.contains(name)) continue;

      final pk = t.$primaryKey.map((c) => c.name).toList();
      if (pk.isEmpty) continue;
      final pkWhere = pk.map((c) => '$c = NEW.$c').join(' AND ');
      await customStatement('DROP TRIGGER IF EXISTS trg_${name}_mark_pending');
      await customStatement(
        'CREATE TRIGGER trg_${name}_mark_pending '
        'AFTER UPDATE ON $name '
        'WHEN NEW.sync_status = OLD.sync_status '
        'BEGIN '
        "UPDATE $name SET sync_status = 'pending', updated_at = $nowExpr "
        'WHERE $pkWhere; '
        'END',
      );
    }
  }

  // ---------------- Obras ----------------
  Stream<List<Obra>> watchObras() => (select(obras)
        ..where((t) => t.deletedAt.isNull())
        ..orderBy([(t) => OrderingTerm(expression: t.nombre)]))
      .watch();

  Future<void> upsertObra(ObrasCompanion obra) =>
      into(obras).insertOnConflictUpdate(obra);

  Future<void> deleteObra(String id) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return (update(obras)..where((t) => t.id.equals(id))).write(
      ObrasCompanion(
        deletedAt: Value(now),
        updatedAt: Value(now),
        syncStatus: const Value('pending'),
      ),
    );
  }

  Future<int> contarObras() async {
    final count = countAll();
    final q = selectOnly(obras)
      ..addColumns([count])
      ..where(obras.deletedAt.isNull());
    return (await q.getSingle()).read(count) ?? 0;
  }

  // ---------------- Catálogo ----------------
  Future<int> contarCatalogo() async {
    final count = countAll();
    final q = selectOnly(catalogoConceptos)
      ..addColumns([count])
      ..where(catalogoConceptos.deletedAt.isNull());
    return (await q.getSingle()).read(count) ?? 0;
  }

  /// [contarCatalogo] vigilado: Ajustes enseña el número a la vista y tiene
  /// que cambiar en cuanto se agregan, borran o vacían conceptos.
  Stream<int> vigilarConteoCatalogo() {
    // Conceptos DISTINTOS: con copias repetidas el conteo decía 1000 cuando
    // eran 270.
    final count = catalogoConceptos.clave.upper().count(distinct: true);
    final q = selectOnly(catalogoConceptos)
      ..addColumns([count])
      ..where(catalogoConceptos.deletedAt.isNull());
    return q.watchSingle().map((r) => r.read(count) ?? 0);
  }

  // ---------------- Sync nube ----------------
  /// Todas las tablas de la base local. Cada una es espejo de una tabla del
  /// servidor (lleva `SyncCols`), así que lo que se haga "a toda la base" se
  /// hace recorriendo esta lista: una tabla nueva queda incluida sola, sin que
  /// alguien tenga que acordarse de agregarla (que es como el viejo `restablecerTodo` y
  /// el sellado se quedaron viejos).
  Iterable<String> get tablasLocales =>
      allTables.map((t) => t.actualTableName);

  /// Sella `empresa_id` en las filas locales que se crearon SIN empresa (sin
  /// cuenta, o antes de vincular) y las marca `pending` para que el push las
  /// suba a la empresa vigente. Idempotente.
  ///
  /// Solo adopta filas vacías. Antes adoptaba también las de OTRA empresa (para
  /// re-subir tras un reset de la BD en la nube), y eso es lo que mezclaba dos
  /// cuentas en un mismo teléfono: las filas de la anterior quedaban
  /// etiquetadas como de la nueva y el servidor las rechazaba para siempre. Un
  /// teléfono con datos de otra empresa ahora es un cambio de cuenta
  /// (`clasificarEntrada`), que se resuelve vaciando, no reetiquetando.
  ///
  /// El catálogo base (seed, `es_personalizado = 0`) NO se sube: se siembra en
  /// el servidor al crear la empresa (RPC `crear_empresa`). Si selláramos y
  /// subiéramos el seed local, cada tableta generaría UUIDs distintos →
  /// duplicados masivos en Supabase. En cambio, los conceptos que el USUARIO
  /// haya creado (`es_personalizado = 1`) SÍ se sellan y suben.
  Future<void> sellarEmpresaId(String empresaId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await transaction(() async {
      for (final t in tablasLocales) {
        final soloDelUsuario =
            t == 'catalogo_conceptos' ? ' AND es_personalizado = 1' : '';
        await customStatement(
          "UPDATE $t SET empresa_id = ?, updated_at = ?, sync_status = 'pending' "
          "WHERE (empresa_id IS NULL OR empresa_id = '')$soloDelUsuario",
          [empresaId, now],
        );
      }
    });
  }

  /// Empresas distintas que aparecen en las filas locales (sin `''`). Si hay
  /// alguna que no es la de la sesión, el teléfono tiene datos de otra cuenta.
  Future<Set<String>> empresasEnBase() async {
    final union = tablasLocales
        .map((t) => "SELECT DISTINCT empresa_id AS e FROM $t "
            "WHERE empresa_id IS NOT NULL AND empresa_id != ''")
        .join(' UNION ');
    final rows = await customSelect(union).get();
    return rows.map((r) => r.read<String>('e')).toSet();
  }

  /// Cambios que se perderían si se vaciara la base ahora:
  /// - lo que no ha llegado a la nube (`pending`, `error`) o espera una
  ///   decisión (`conflict`);
  /// - lo que la nube no acepta para esta cuenta (`ajena`): puede ser de otra
  ///   cuenta, pero también trabajo propio de alguien que ya no tiene acceso,
  ///   así que nunca se borra sin avisar;
  /// - lo que el sync dejó `skipped` porque no podía subir (un id viejo que no
  ///   es UUID, evidencia de bitácora rechazada): solo existe en este teléfono.
  ///   Salvo lo ya borrado, y las asistencias que la persona decidió «Dejar
  ///   solo en este teléfono» en la pantalla de conflictos. Esas también quedan
  ///   `skipped`, pero con todos sus ids válidos, y así se distinguen.
  ///
  /// Cuenta las fotos de la bitácora sin subir, porque cada una es una fila de
  /// `bitacora_foto`. No cuenta el catálogo base sembrado (`es_personalizado =
  /// 0`): nunca se sube, y el servidor tiene el suyo.
  Future<int> contarSinSubir() async {
    var total = 0;
    for (final t in tablasLocales) {
      final soloDelUsuario =
          t == 'catalogo_conceptos' ? ' AND es_personalizado = 1' : '';
      final omitidas = switch (t) {
        _ when t.startsWith('bitacora_') => "sync_status = 'skipped'",
        'asistencias' => "sync_status = 'skipped' AND deleted_at IS NULL "
            'AND ($_asistenciaConIdViejo)',
        _ => "sync_status = 'skipped' AND deleted_at IS NULL",
      };
      final row = await customSelect(
        "SELECT COUNT(*) AS n FROM $t "
        "WHERE (sync_status IN ('pending', 'error', 'conflict', 'ajena') "
        "OR ($omitidas))$soloDelUsuario",
      ).getSingle();
      total += row.read<int>('n');
    }
    return total;
  }

  /// Alguna de las llaves de la asistencia no tiene forma de UUID (el mismo
  /// criterio con el que el push la omite).
  static final _asistenciaConIdViejo = [
    for (final c in ['id', 'colaborador_id', 'obra_id', 'cuadrilla_id'])
      "($c IS NOT NULL AND $c != '' AND $c NOT GLOB '$_globUuid')",
  ].join(' OR ');

  static final _globUuid =
      [8, 4, 4, 4, 12].map((n) => '[0-9a-fA-F]' * n).join('-');

  /// Filas que el sync apartó porque la nube no las acepta para esta cuenta
  /// (estado `ajena`). Se vigila para que la pantalla de nube ofrezca rehacer
  /// la copia mientras queden (decisión D2).
  Stream<int> vigilarApartadas() {
    final suma = tablasLocales
        .map((t) => "(SELECT COUNT(*) FROM $t WHERE sync_status = 'ajena')")
        .join(' + ');
    return customSelect('SELECT $suma AS n', readsFrom: allTables.toSet())
        .watchSingle()
        .map((r) => r.read<int>('n'));
  }

  /// Deja la base como recién instalada: borra TODAS las tablas y vuelve a
  /// sembrar el catálogo base. Es el paso que faltaba al cambiar de cuenta
  /// (la base conservaba los datos de la anterior) y lo que usa
  /// "Restablecer todo".
  ///
  /// Borra de verdad, sin tombstones: lo que hubiera en la nube sigue allá. Por
  /// eso quien la llame revisa antes [contarSinSubir].
  Future<void> vaciarDatosLocales() async {
    await transaction(() async {
      // `delete()` de Drift y no un DELETE crudo: así las pantallas abiertas
      // (que escuchan streams de estas tablas) se enteran y se vacían.
      for (final t in allTables) {
        await delete(t).go();
      }
      await _seedInicial();
    });
  }

  /// Siembra el catálogo base desde el asset JSON la primera vez.
  Future<void> _seedInicial() async {
    final raw = await rootBundle.loadString('assets/catalogo_base.json');
    final List<dynamic> data = json.decode(raw) as List<dynamic>;
    await batch((b) {
      for (final item in data) {
        final m = item as Map<String, dynamic>;
        b.insert(
          catalogoConceptos,
          CatalogoConceptosCompanion.insert(
            id: _uuid.v4(),
            clave: m['clave'] as String,
            descripcion: m['descripcion'] as String,
            unidad: m['unidad'] as String,
            precioUnitarioDefault: Value(
                (m['precioUnitarioDefault'] as num).toDouble()),
            categoria: m['categoria'] as String,
            // El catálogo base es una AYUDA local: no se sube. Antes cada
            // teléfono (y cada «Rehacer la copia» o cambio de cuenta) lo
            // sembraba con ids nuevos y lo subía: en el servidor la misma
            // clave llegó a estar 6 veces. Si alguien edita un concepto, el
            // trigger lo marca `pending` y ése sí sube.
            syncStatus: const Value('skipped'),
          ),
        );
      }
    });
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'constructorpro.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
