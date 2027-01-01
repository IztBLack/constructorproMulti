import 'package:drift/drift.dart';

/// Tablas Drift que espejan las 13 entidades Room del proyecto Kotlin.
/// IDs como TEXT (UUID), fechas como INTEGER (epoch millis).
///
/// Fase 0 (sync nube): cada tabla lleva el bloque [SyncCols] vía mixin —
/// `empresaId`, `createdAt`, `updatedAt`, `serverUpdatedAt`, `deletedAt`,
/// `syncStatus`. La app sigue 100% offline; estas columnas solo habilitan
/// el sync offline-first (LWW por fila, tombstones, cursor de pull).

/// Columnas de sincronización comunes a todas las tablas.
mixin SyncCols on Table {
  /// Llave multitenant + RLS. Vacío mientras no haya backend.
  TextColumn get empresaId => text().withDefault(const Constant(''))();

  /// Alta (UTC ms). 0 en filas previas a la migración.
  IntColumn get createdAt => integer().withDefault(const Constant(0))();

  /// Última edición de cliente (UTC ms). Árbitro local de LWW + dirty flag.
  IntColumn get updatedAt => integer().withDefault(const Constant(0))();

  /// Lo pone Postgres; árbitro de LWW y cursor de pull. Null hasta sincronizar.
  IntColumn get serverUpdatedAt => integer().nullable()();

  /// Tombstone / soft-delete (UTC ms). Las queries de UI filtran IS NULL.
  IntColumn get deletedAt => integer().nullable()();

  /// 'pending'  → cambio local sin subir (se empuja en el próximo push).
  /// 'synced'   → ya reconciliado con el servidor.
  /// 'error'    → falló al subir; TRANSITORIO, se reintenta cada ciclo.
  /// 'skipped'  → no sincronizable (p. ej. id legacy no-UUID); terminal, no se
  ///             reintenta ni cuenta para el indicador de error.
  TextColumn get syncStatus =>
      text().withDefault(const Constant('pending'))();
}

/// Posición manual dentro de su lista (orden personalizado con drag). 0 = sin
/// fijar; el desempate secundario es el orden natural de la lista (nombre/fecha).
/// Espeja `orden bigint` de Supabase (migración 0026) y viaja en el sync normal
/// (es una columna común, no jsonb). El MODO (nombre|personalizado) NO vive aquí:
/// se guarda en `empresa_config.ui_orden` y se lee directo de Supabase + caché.
mixin Orderable on Table {
  IntColumn get orden => integer().withDefault(const Constant(0))();
}

class Obras extends Table with SyncCols, Orderable {
  TextColumn get id => text()();
  TextColumn get nombre => text()();
  TextColumn get cliente => text().withDefault(const Constant(''))();
  TextColumn get ubicacion => text().withDefault(const Constant(''))();
  IntColumn get fechaInicio => integer()();
  BoolColumn get activa => boolean().withDefault(const Constant(true))();
  TextColumn get cotizacionOrigenId => text().nullable()();
  TextColumn get pdfConfigJson => text().nullable()();

  /// Párrafo final del ESTADO DE CUENTA DEL CLIENTE de esta obra (0032).
  ///
  /// Cuelga de la obra y no de un documento propio porque el estado de cuenta
  /// se emite POR OBRA: no existe una fila "estado de cuenta" que pueda llevar
  /// el suyo. Mismo criterio que `texto-final.ts` en la web.
  ///
  /// NULL = "no tengo el mío", igual que en [Cotizaciones.textoFinal].
  TextColumn get textoFinal => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Puestos extends Table with SyncCols, Orderable {
  TextColumn get id => text()();
  TextColumn get nombre => text()();
  RealColumn get salarioDiaDefault => real().withDefault(const Constant(0.0))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('Colaborador')
class Colaboradores extends Table with SyncCols, Orderable {
  TextColumn get id => text()();
  TextColumn get nombre => text()();
  TextColumn get puestoId => text()();
  TextColumn get tipoPago => text()(); // "DIA" | "DESTAJO"
  TextColumn get telefono => text().withDefault(const Constant(''))();
  TextColumn get contactoNombre => text().withDefault(const Constant(''))();
  TextColumn get contactoTelefono => text().withDefault(const Constant(''))();
  TextColumn get contactoParentesco => text().withDefault(const Constant(''))();
  BoolColumn get activo => boolean().withDefault(const Constant(true))();

  /// El SUELDO no vive aquí: está en [ColaboradorSueldo], tabla aparte, desde el
  /// esquema v10. Ver el porqué en esa clase.

  @override
  Set<Column> get primaryKey => {id};
}

/// El sueldo de un colaborador, 1-a-1 con [Colaboradores].
///
/// Vive en su propia tabla, y no como cuatro columnas de `colaboradores`, por
/// una razón de SEGURIDAD y no de modelado: la RLS de Postgres filtra filas, no
/// columnas, así que mientras el sueldo estuviera en `colaboradores` no había
/// forma de dejar que el rol `colaborador` leyera los nombres de sus compañeros
/// —los necesita para el pase de lista— sin dejarle leer también lo que cobran.
/// Con la tabla aparte, su policy niega la lectura entera y el pull del móvil
/// simplemente no le baja nada: el sueldo NUNCA llega a su teléfono. Espeja
/// `supabase/migrations/0027_sueldo_tabla_aparte.sql`.
///
/// Sin fila = sin sueldo capturado, que es lo mismo que los cuatro campos en su
/// default. Por eso no se crea una fila vacía por cada colaborador.
@DataClassName('ColaboradorSueldoRow')
class ColaboradorSueldo extends Table with SyncCols {
  TextColumn get colaboradorId => text()();

  /// Salario diario (MXN/día) que consume la nómina. **Derivado** del sueldo por
  /// periodo: se recalcula desde [salarioPeriodo] + [periodoPago] + [diasSemana];
  /// no se edita a mano. Nullable → usa el salario del puesto.
  RealColumn get salarioPersonalizado => real().nullable()();

  /// Esquema de captura del sueldo base: "SEMANAL" | "QUINCENAL" | "MENSUAL".
  TextColumn get periodoPago =>
      text().withDefault(const Constant('MENSUAL'))();

  /// Monto del sueldo tal cual lo captura el usuario, para el periodo elegido.
  RealColumn get salarioPeriodo => real().nullable()();

  /// Días trabajados por semana (5, 6 o 7) usados como divisor a diario.
  IntColumn get diasSemana => integer().withDefault(const Constant(6))();

  @override
  Set<Column> get primaryKey => {colaboradorId};
}

class ObraColaborador extends Table with SyncCols {
  TextColumn get obraId => text()();
  TextColumn get colaboradorId => text()();
  IntColumn get fechaIngreso => integer()();
  IntColumn get fechaSalida => integer().nullable()();
  RealColumn get salarioDiaOverride => real().nullable()();

  @override
  Set<Column> get primaryKey => {obraId, colaboradorId};
}

class Asistencias extends Table with SyncCols {
  TextColumn get id => text()();
  TextColumn get colaboradorId => text()();
  TextColumn get obraId => text()();
  IntColumn get fecha => integer()();
  RealColumn get fraccion => real()(); // 0.0, 0.5, 0.75, 1.0

  /// Cuadrilla bajo la que se capturó (opcional). El dato de asistencia sigue
  /// siendo INDIVIDUAL; esto solo agrupa el pase de lista para reportes. Null
  /// en filas previas a la migración v7 y cuando el colaborador no trae cuadrilla.
  TextColumn get cuadrillaId => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
        {colaboradorId, obraId, fecha}
      ];
}

class Destajos extends Table with SyncCols {
  TextColumn get id => text()();
  TextColumn get colaboradorId => text()();
  TextColumn get obraId => text()();
  IntColumn get fecha => integer()();
  TextColumn get concepto => text()();
  RealColumn get monto => real()();

  /// Cuadrilla a la que se atribuye el destajo (opcional). Habilita a futuro la
  /// "bolsa de cuadrilla" que el cabo reparte. El monto sigue siendo por fila
  /// (individual); esto solo etiqueta el grupo. Null en filas previas a v7.
  TextColumn get cuadrillaId => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cuadrilla = equipo de colaboradores por especialidad, con un jefe (cabo).
/// Es GLOBAL por empresa (identidad estable) y se asigna a obras vía
/// [AsignacionCuadrillaObra], de modo que rota entre obras conservando historial.
@DataClassName('Cuadrilla')
class Cuadrillas extends Table with SyncCols, Orderable {
  TextColumn get id => text()();
  TextColumn get nombre => text()();

  /// Oficio de la cuadrilla: "ALBANILERIA" | "ACERO" | "CIMBRA" |
  /// "INSTALACIONES" | "ACABADOS" | "MIXTA". Texto (no enum en BD) para no
  /// romper el sync si se agregan especialidades nuevas.
  TextColumn get especialidad =>
      text().withDefault(const Constant('MIXTA'))();

  /// El cabo/jefe de cuadrilla. Es un colaborador; debería existir también como
  /// fila en [CuadrillaMiembro]. Nullable: una cuadrilla puede quedar sin jefe
  /// asignado temporalmente.
  TextColumn get jefeColaboradorId => text().nullable()();

  BoolColumn get activa => boolean().withDefault(const Constant(true))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Membresía N:M colaborador ↔ cuadrilla CON HISTORIAL (clon de
/// [ObraColaborador]). `fechaSalida` null = miembro vigente. Permite que un
/// colaborador rote de cuadrilla entre proyectos sin perder el histórico.
class CuadrillaMiembro extends Table with SyncCols, Orderable {
  TextColumn get cuadrillaId => text()();
  TextColumn get colaboradorId => text()();
  IntColumn get fechaIngreso => integer()();
  IntColumn get fechaSalida => integer().nullable()();

  @override
  Set<Column> get primaryKey => {cuadrillaId, colaboradorId};
}

/// Asignación temporal de una cuadrilla a una obra (la cuadrilla rota entre
/// obras según la fase). `fechaFin` null = asignación vigente.
class AsignacionCuadrillaObra extends Table with SyncCols {
  TextColumn get id => text()();
  TextColumn get cuadrillaId => text()();
  TextColumn get obraId => text()();
  IntColumn get fechaInicio => integer()();
  IntColumn get fechaFin => integer().nullable()();

  /// Frente/fase opcional dentro de la obra (ej. "cimbra", "acabados").
  TextColumn get fase => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('Cotizacion')
class Cotizaciones extends Table with SyncCols, Orderable {
  TextColumn get id => text()();
  TextColumn get cliente => text()();
  TextColumn get nombreProyecto => text()();
  TextColumn get ubicacion => text().withDefault(const Constant(''))();
  IntColumn get fecha => integer()();
  TextColumn get estado => text().withDefault(const Constant('BORRADOR'))();
  BoolColumn get ivaEnabled => boolean().withDefault(const Constant(true))();

  /// Tasa de IVA CONGELADA de esta cotización (%). Espeja
  /// `cotizaciones.iva_porcentaje` de Supabase (migración 0017).
  ///
  /// Se toma una foto del IVA global vigente al CREAR la cotización y no vuelve
  /// a cambiar: si mañana cambia el IVA por defecto de la empresa, el total de
  /// esta cotización —que quizá ya firmó un cliente— NO se recalcula. Antes el
  /// móvil leía el global en cada cálculo y re-cotizaba el pasado. El default 16
  /// rellena las filas previas con la tasa que ya tenían quemada en el código,
  /// así ningún total cambia al migrar.
  RealColumn get ivaPorcentaje => real().withDefault(const Constant(16.0))();

  RealColumn get descuento => real().withDefault(const Constant(0.0))();
  TextColumn get notas => text().withDefault(const Constant(''))();
  TextColumn get obraId => text().nullable()();
  TextColumn get pdfConfigJson => text().nullable()();

  /// Párrafo final del PDF solo para esta cotización. Espeja
  /// `cotizaciones.texto_final` de Supabase (migración 0032).
  ///
  /// NULL = "no tengo el mío": se imprime el texto general de la empresa o, si
  /// tampoco hay, el integrado. Es distinto de cadena vacía, que sería "sin
  /// párrafo", y por eso la columna es nullable en vez de tener default ''.
  TextColumn get textoFinal => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('Seccion')
class Secciones extends Table with SyncCols {
  TextColumn get id => text()();
  TextColumn get cotizacionId => text()();
  TextColumn get nombre => text()();
  IntColumn get orden => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

class Partidas extends Table with SyncCols {
  TextColumn get id => text()();
  TextColumn get seccionId => text()();
  TextColumn get clave => text().withDefault(const Constant(''))();
  TextColumn get descripcion => text()();
  TextColumn get unidad => text().withDefault(const Constant(''))();
  RealColumn get cantidad => real()();
  RealColumn get precioUnitario => real()();
  IntColumn get orden => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

class Pagos extends Table with SyncCols {
  TextColumn get id => text()();
  TextColumn get cotizacionId => text()();
  IntColumn get fecha => integer()();
  RealColumn get monto => real()();
  TextColumn get metodo => text()();
  TextColumn get concepto => text()();
  TextColumn get referencia => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Movimientos extends Table with SyncCols {
  TextColumn get id => text()();
  TextColumn get obraId => text()();
  IntColumn get fecha => integer()();
  TextColumn get tipo => text()(); // "ENTRADA" | "SALIDA"
  TextColumn get categoria => text()();
  TextColumn get concepto => text()();
  RealColumn get monto => real()();
  TextColumn get metodoPago => text()();
  TextColumn get referencia => text().withDefault(const Constant(''))();
  TextColumn get nominaId => text().nullable()();
  TextColumn get cotizacionId => text().nullable()();
  TextColumn get seccionId => text().nullable()();
  TextColumn get partidaId => text().nullable()();

  /// Beneficiario/pagador del movimiento (a quién se le pagó / de quién se
  /// recibió). Espeja `movimientos.nombre` de Supabase (migración 0008).
  TextColumn get nombre => text().withDefault(const Constant(''))();

  /// RUTA del comprobante en el bucket privado `comprobantes` de Supabase
  /// Storage (`<empresa_id>/<obra_id>/<uuid>.<ext>`). Espeja
  /// `movimientos.comprobante_uri` de Supabase (migración 0024). Nullable: la
  /// mayoría de los movimientos no traen comprobante. Guarda la RUTA, no la
  /// imagen; el archivo vive en Storage (ver T2 del plan de tesorería).
  TextColumn get comprobanteUri => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Presupuesto de obra por partidas (encabezado tipo "COSTO TOTAL" del Excel
/// "estado de cuenta"). Espeja `public.obra_presupuesto` de Supabase
/// (migración 0008_control_pagos_obra.sql). Ej.: Construcción 344 m² ×
/// 14500 ; Barda 35 m² × 7000 ; Alberca 450000 ; Demolición 240000.
@DataClassName('ObraPresupuestoRow')
class ObraPresupuesto extends Table with SyncCols {
  TextColumn get id => text()();
  TextColumn get obraId => text()();
  TextColumn get concepto => text().withDefault(const Constant(''))();
  /// Sección a la que pertenece la partida (heredada de la cotización de
  /// origen). Vacío para presupuestos capturados/importados sin secciones.
  TextColumn get seccion => text().withDefault(const Constant(''))();
  TextColumn get unidad => text().withDefault(const Constant(''))();
  RealColumn get cantidad => real().withDefault(const Constant(1))();
  RealColumn get precioUnitario => real().withDefault(const Constant(0))();
  IntColumn get orden => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

class CatalogoConceptos extends Table with SyncCols, Orderable {
  TextColumn get id => text()();
  TextColumn get clave => text()();
  TextColumn get descripcion => text()();
  TextColumn get unidad => text()();
  RealColumn get precioUnitarioDefault =>
      real().withDefault(const Constant(0.0))();
  TextColumn get categoria => text()();
  BoolColumn get esPersonalizado => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('ArchivoCotizacion')
class ArchivosCotizacion extends Table with SyncCols {
  TextColumn get id => text()();
  TextColumn get cotizacionId => text()();
  TextColumn get tipo => text()();
  TextColumn get nombre => text()();
  TextColumn get uri => text()();
  IntColumn get fechaAgregado => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Nota de conciliación de caja, una por obra. Espeja `obra_caja_nota` de
/// Supabase (migración 0023): texto libre de la contadora al pie del Excel

/// NOTAS DE OBRA: la cuenta de un trato de palabra con un socio que NO está en
/// el sistema (maestros, subcontratistas). Espeja `nota_obra` de Supabase
/// (migración 0031).
///
/// Varias por obra, una por socio. No es una cotización —esas son el documento
/// formal del cliente, con IVA y aprobación— ni un movimiento de caja, que es
/// dinero que YA se movió: aquí hay proyecciones y acuerdos que todavía no.
///
/// `totalOverride` y `saldoOverride` en NULL significan "usa el calculado". Los
/// números se los asigna la constructora con la que se trabaja y no siempre
/// cuadran con la aritmética, así que la app sugiere y el dueño decide.
@DataClassName('NotaObraRow')
class NotaObra extends Table with SyncCols, Orderable {
  TextColumn get id => text()();
  TextColumn get obraId => text()();

  /// Nombre libre: el socio normalmente no existe en el sistema.
  TextColumn get destinatario => text().withDefault(const Constant(''))();

  /// Puente opcional a `colaboradores` cuando sí está dado de alta.
  TextColumn get colaboradorId => text().nullable()();

  TextColumn get titulo => text().withDefault(const Constant(''))();
  IntColumn get fecha => integer()();
  TextColumn get estado => text().withDefault(const Constant('ABIERTA'))();

  /// Solo cuenta cuando [destinatario] está vacío (0034): si el PDF imprime el
  /// apartado «Para» con una raya para llenarlo a mano o lo quita del todo.
  /// Con nombre el apartado se imprime siempre y esto ni se pregunta.
  BoolColumn get mostrarPara => boolean().withDefault(const Constant(true))();

  RealColumn get totalOverride => real().nullable()();
  RealColumn get saldoOverride => real().nullable()();
  TextColumn get notas => text().withDefault(const Constant(''))();

  /// Párrafo final del PDF solo para esta nota (0032).
  TextColumn get textoFinal => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Los renglones de una nota. Espeja `nota_obra_renglon` (0031).
///
/// `tipo` define el signo y es lo único que la suma necesita:
///   CONCEPTO (+), DEDUCCION (−), PAGO (−), TEXTO (no suma, es un apunte).
///
/// `montoBase` + `porcentaje` documentan la cuenta que se enseña
/// ("62,000 − 4%") y `monto` es el valor que REALMENTE entra en los totales.
@DataClassName('NotaObraRenglonRow')
class NotaObraRenglon extends Table with SyncCols, Orderable {
  TextColumn get id => text()();
  TextColumn get notaId => text()();
  TextColumn get tipo => text().withDefault(const Constant('CONCEPTO'))();
  TextColumn get etiqueta => text().withDefault(const Constant(''))();
  RealColumn get monto => real().nullable()();
  RealColumn get montoBase => real().nullable()();
  RealColumn get porcentaje => real().nullable()();

  /// Solo lo miran las DEDUCCION (0034): si enseñan la cuenta («62,000 − 4% =
  /// 2,480») debajo del concepto o nada más el valor. Default `false` a
  /// propósito: al socio le basta cuánto se le descontó. Ver [muestraDesglose].
  BoolColumn get mostrarPorcentaje =>
      boolean().withDefault(const Constant(false))();

  TextColumn get texto => text().withDefault(const Constant(''))();
  IntColumn get fecha => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// ("DIFERENCIA A FAVOR $20,957 CON…").
///
/// La PK es `obraId` (1-a-1 con la obra), no un id propio, igual que en el
/// servidor. Es tabla aparte y no una columna en `obras` porque en la web la
/// contadora solo tiene LECTURA sobre `obras` y RLS es por fila, no por columna;
/// en el móvil se conserva el mismo modelo para que la sincronización sea
/// copiar y pegar.
@DataClassName('ObraCajaNotaRow')
class ObraCajaNota extends Table with SyncCols {
  TextColumn get obraId => text()();
  TextColumn get nota => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {obraId};
}

// ── Bitácora de obra (Supabase 0041 + 0042) ─────────────────────────────────
//
// Espejo EXACTO de las columnas del servidor: el push manda la fila, y una
// columna que solo existiera aquí rompería cada subida. El archivo de cada foto
// no necesita columna: vive en el teléfono como `bitacora/<foto_id>.<ext>`
// (ver docs/PLAN_BITACORA_MOVIL.md §2.1).
//
// `autor_id`, `autor_nombre` y `registrada_en` los SELLA el servidor al
// insertar y los restaura en cada UPDATE: aquí valen vacío/0 hasta que baja el
// eco. `registrada_en` = 0 significa "todavía no llega", y una entrada así
// cuenta como abierta (el cierre de 24 h corre desde que llega al servidor).

/// Una entrada del día. Espeja `bitacora_entrada`.
@DataClassName('BitacoraEntradaRow')
class BitacoraEntrada extends Table with SyncCols {
  TextColumn get id => text()();
  TextColumn get obraId => text()();

  /// Medianoche del día al que se refiere (epoch ms), no el momento de captura.
  IntColumn get fecha => integer()();

  /// AVANCE | INCIDENCIA | INSTRUCCION | VISITA | CLIMA | OTRO.
  TextColumn get tipo => text().withDefault(const Constant('AVANCE'))();
  TextColumn get texto => text().withDefault(const Constant(''))();

  /// '' (sin anotar) | SOLEADO | NUBLADO | LLUVIA | TORMENTA | CALOR | FRIO | VIENTO.
  TextColumn get clima => text().withDefault(const Constant(''))();

  /// Cuántos había. Con nombres, es su número; sin ellos, el conteo a mano.
  IntColumn get personalPresente => integer().nullable()();

  /// En el servidor es `text[]`; aquí se guarda como JSON (`'["Ana","Beto"]'`)
  /// porque SQLite no tiene arreglos. El sync convierte en los dos sentidos.
  TextColumn get personalNombres =>
      text().withDefault(const Constant('[]'))();

  /// Publicada en el portal del cliente. Nace en false, como en la web.
  BoolColumn get visibleCliente =>
      boolean().withDefault(const Constant(false))();

  TextColumn get autorId => text().nullable()();
  TextColumn get autorNombre => text().withDefault(const Constant(''))();
  IntColumn get registradaEn => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Foto de una entrada. Espeja `bitacora_foto` (máximo 10 vivas por entrada).
///
/// `path` es la ruta en el bucket `bitacora`:
/// `<empresa>/<obra>/<entrada>/<foto_id>.<ext>`. Se fija al crear la fila
/// (el servidor no deja cambiarla) y es UNIQUE allá.
@DataClassName('BitacoraFotoRow')
class BitacoraFoto extends Table with SyncCols, Orderable {
  TextColumn get id => text()();
  TextColumn get entradaId => text()();
  TextColumn get path => text()();
  TextColumn get mime => text().withDefault(const Constant('image/jpeg'))();
  IntColumn get bytes => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Aclaración posterior a una entrada. Espeja `bitacora_aclaracion`: es
/// evidencia, así que no se edita ni se borra nunca (ni en el servidor).
@DataClassName('BitacoraAclaracionRow')
class BitacoraAclaracion extends Table with SyncCols {
  TextColumn get id => text()();
  TextColumn get entradaId => text()();
  TextColumn get texto => text()();
  TextColumn get autorId => text().nullable()();
  TextColumn get autorNombre => text().withDefault(const Constant(''))();
  IntColumn get registradaEn => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

// ── Listas de material (Supabase 0050) ──────────────────────────────────────
//
// Espejo EXACTO de las columnas del servidor: el push genérico manda la fila
// completa. Plan: docs/PLAN_LISTAS_MATERIAL.md (fase 1).

/// Una lista de material de una obra: «Trabes y pasillo», sacada del plano.
@DataClassName('ListaMaterialRow')
class ListaMaterial extends Table with SyncCols, Orderable {
  TextColumn get id => text()();
  TextColumn get obraId => text()();
  TextColumn get titulo => text().withDefault(const Constant(''))();

  /// Clave u hoja del plano de donde sale («E-03»).
  TextColumn get plano => text().withDefault(const Constant(''))();
  IntColumn get fecha => integer()();

  /// ABIERTA | CERRADA.
  TextColumn get estado => text().withDefault(const Constant('ABIERTA'))();
  TextColumn get notas => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Un renglón de la lista. `tipo` PIEZA (cantidad × largo) o LIBRE (cantidad +
/// unidad). Los metros y estribos NO se guardan: se recalculan con
/// `domain/listas/listas_calculo.dart`, igual que en la web.
@DataClassName('ListaMaterialRenglonRow')
class ListaMaterialRenglon extends Table with SyncCols, Orderable {
  TextColumn get id => text()();
  TextColumn get listaId => text()();
  TextColumn get seccion => text().withDefault(const Constant(''))();
  TextColumn get tipo => text().withDefault(const Constant('PIEZA'))();
  TextColumn get descripcion => text().withDefault(const Constant(''))();
  RealColumn get cantidad => real().withDefault(const Constant(0))();

  /// Metros; solo PIEZA. Null = el plano no lo dio (no se supone).
  RealColumn get largo => real().nullable()();
  TextColumn get unidad => text().withDefault(const Constant(''))();

  /// Separación de estribos en cm («estribo 25»).
  RealColumn get separacionCm => real().nullable()();
  TextColumn get nota => text().withDefault(const Constant(''))();

  /// La casilla, con quién y cuándo se palomeó. `marcadoPor` es el uuid del
  /// usuario (null sin sesión: un uuid vacío lo rechazaría el servidor).
  BoolColumn get marcado => boolean().withDefault(const Constant(false))();
  TextColumn get marcadoPor => text().nullable()();
  TextColumn get marcadoPorNombre => text().withDefault(const Constant(''))();
  IntColumn get marcadoAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}


/// Una proyección de nómina guardada con nombre: «Simulación 20 de mayo».
///
/// El escenario vivía en memoria y moría con la pantalla. Guardarlo permite
/// volver a la cuenta que se hizo antes de ir al banco, compararla con otra y
/// duplicarla para probar una variante sin perder la original.
///
/// **El escenario entero va en una sola columna de texto, como JSON**, y no
/// repartido en tres tablas relacionales. Es deliberado: el escenario es un
/// árbol (mapas de conjuntos, plazas, ajustes, configuración de redondeo) que
/// solo esta app entiende y que siempre se lee y se escribe COMPLETO; nadie va a
/// consultar «todas las proyecciones donde Fulanito trabajó el jueves». Tres
/// tablas serían tres migraciones, tres bloques de RLS y un borrado en cascada
/// a mano, a cambio de una consulta que no existe. La forma del JSON la fija
/// `ProyeccionEstado.toJson`, y `esquema` dice con qué versión se escribió.
///
/// Lo CAPTURADO (asistencias, destajos) no se guarda aquí. Al reabrir se vuelve
/// a leer de la base: una proyección de hace dos semanas debe enseñar el pase de
/// lista corregido, no la foto de entonces.
@DataClassName('ProyeccionGuardadaRow')
class ProyeccionGuardada extends Table with SyncCols, Orderable {
  TextColumn get id => text()();
  TextColumn get nombre => text()();

  /// Lunes 00:00 de la semana proyectada, epoch millis. Se sube a columna —en
  /// vez de dejarlo solo dentro del JSON— porque la lista se ordena y se agrupa
  /// por semana, y hacerlo desde el texto obligaría a parsear todas las filas.
  IntColumn get lunesMillis => integer()();

  /// Obra que se estaba viendo, `''` si eran todas. Misma razón: la lista lo
  /// muestra como etiqueta.
  TextColumn get obraFiltro => text().withDefault(const Constant(''))();

  /// `ProyeccionEstado` serializado.
  TextColumn get escenario => text()();

  /// Versión del formato de [escenario] (`ProyeccionEstado.versionEsquema`).
  IntColumn get esquema => integer().withDefault(const Constant(1))();

  /// Total y personas al momento de guardar. Son una FOTO para poder pintar la
  /// lista sin recalcular 20 escenarios: el número de verdad se recalcula al
  /// abrir, y por eso la lista los enseña como «al guardar».
  RealColumn get totalSnapshot => real().withDefault(const Constant(0))();
  IntColumn get personasSnapshot => integer().withDefault(const Constant(0))();

  TextColumn get notas => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {id};
}
