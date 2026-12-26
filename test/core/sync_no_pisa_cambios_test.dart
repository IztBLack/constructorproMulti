import 'dart:convert';
import 'dart:io';

import 'package:constructorpro/core/db/app_database.dart';
import 'package:constructorpro/core/sync/sync_metadata.dart';
import 'package:constructorpro/core/sync/sync_service.dart';
import 'package:constructorpro/data/repositories_obra.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Un PostgREST falso: el push y el pull pasan por el cliente real de Supabase
/// y por HTTP, así que se prueba la fila que de verdad viaja.
class _Servidor {
  _Servidor(this._http) {
    _http.listen(_atender);
  }

  final HttpServer _http;
  String get url => 'http://${_http.address.host}:${_http.port}';

  /// Lo que devuelve un GET (el pull).
  List<Map<String, dynamic>> filas = [];

  /// Lo recibido por POST.
  final recibido = <Map<String, dynamic>>[];

  /// Corre con la petición ya en el servidor y antes de responder: ahí es
  /// donde alguien edita la fila mientras viaja.
  Future<void> Function()? duranteElEnvio;

  /// Rechazo del siguiente POST: (código, mensaje).
  (String, String)? rechazo;

  /// Regla del servidor sobre cada fila que llega; null = aceptada.
  (String, String)? Function(Map<String, dynamic> fila)? regla;

  Future<void> _atender(HttpRequest r) async {
    final cuerpo = await utf8.decodeStream(r);
    Object? respuesta = filas;
    if (r.method == 'POST') {
      final fila = jsonDecode(cuerpo) as Map<String, dynamic>;
      recibido.add(fila);
      final gancho = duranteElEnvio;
      duranteElEnvio = null;
      await gancho?.call();
      var error = rechazo ?? regla?.call(fila);
      rechazo = null;
      // `obra_caja_nota` (migración 0023) no tiene `created_at`.
      if (r.uri.path.endsWith('/obra_caja_nota') &&
          fila.containsKey('created_at')) {
        error = (
          'PGRST204',
          "Could not find the 'created_at' column of 'obra_caja_nota' in the "
              'schema cache'
        );
      }
      if (error != null) {
        r.response.statusCode = 400;
        respuesta = {'code': error.$1, 'message': error.$2};
      } else {
        final sello = {'server_updated_at': 777};
        final objeto = (r.headers.value('accept') ?? '').contains('object');
        respuesta = objeto ? sello : [sello];
      }
    }
    r.response.headers.contentType = ContentType.json;
    r.response.write(jsonEncode(respuesta));
    await r.response.close();
  }

  Future<void> cerrar() => _http.close(force: true);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const empresa = '00000000-0000-4000-8000-00000000000e';
  const obra = '00000000-0000-4000-8000-000000000001';
  const ana = '00000000-0000-4000-8000-000000000002';
  const asist = '00000000-0000-4000-8000-000000000003';

  late AppDatabase db;
  late _Servidor srv;
  late SyncService sync;

  setUp(() async {
    // El binding de pruebas contesta 400 a todo; aquí sí hay un servidor.
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    srv = _Servidor(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    sync = SyncService(
      db: db,
      metadata: SyncMetadata(await SharedPreferences.getInstance()),
      client: SupabaseClient(srv.url, 'llave',
          authOptions: const AuthClientOptions(autoRefreshToken: false)),
    );
  });
  tearDown(() async {
    await srv.cerrar();
    await db.close();
  });

  Future<void> altaObra({String estado = 'pending', int updatedAt = 1000}) =>
      db.into(db.obras).insert(ObrasCompanion.insert(
          id: obra,
          nombre: 'Local',
          fechaInicio: 0,
          updatedAt: Value(updatedAt),
          syncStatus: Value(estado)));

  Future<Obra> laObra() => db.select(db.obras).getSingle();

  Map<String, dynamic> obraDelServidor({required int updatedAt}) => {
        'id': obra,
        'nombre': 'Servidor',
        'cliente': '',
        'ubicacion': '',
        'fecha_inicio': 0,
        'activa': true,
        'empresa_id': empresa,
        'created_at': 0,
        'updated_at': updatedAt,
        'server_updated_at': 500,
        'deleted_at': null,
      };

  Future<void> altaAsistencia({String estado = 'pending'}) =>
      db.into(db.asistencias).insert(AsistenciasCompanion.insert(
          id: asist,
          colaboradorId: ana,
          obraId: obra,
          fecha: 0,
          fraccion: 1,
          updatedAt: const Value(1000),
          syncStatus: Value(estado)));

  group('push', () {
    test('sin cambios durante el envío, la fila queda synced con su sello',
        () async {
      await altaObra();
      expect(await sync.pushTablaParaPruebas('obras', empresa), 0);
      final o = await laObra();
      expect((o.syncStatus, o.serverUpdatedAt, o.empresaId),
          ('synced', 777, empresa));
    });

    test('lo editado mientras viajaba sigue pendiente y sube después',
        () async {
      await altaObra();
      srv.duranteElEnvio = () => (db.update(db.obras)
            ..where((t) => t.id.equals(obra)))
          .write(const ObrasCompanion(nombre: Value('Corregido')));

      await sync.pushTablaParaPruebas('obras', empresa);
      expect((await laObra()).syncStatus, 'pending');

      await sync.pushTablaParaPruebas('obras', empresa);
      expect(srv.recibido.last['nombre'], 'Corregido');
      expect((await laObra()).syncStatus, 'synced');
    });

    test('lo detecta aunque la edición caiga en el mismo milisegundo',
        () async {
      await altaObra();
      srv.duranteElEnvio = () async {
        await db.customStatement("UPDATE obras SET nombre = 'Corregido'");
        // Deja el reloj como estaba al enviar.
        await db.customStatement(
            "UPDATE obras SET updated_at = 1000, sync_status = 'error'");
      };
      await sync.pushTablaParaPruebas('obras', empresa);
      expect((await laObra()).syncStatus, isNot('synced'));
    });

    test('la asistencia que choca por jornada sigue llegando a conflictos',
        () async {
      await altaAsistencia();
      srv.rechazo = ('23514', 'más de 1 jornada');
      await sync.pushTablaParaPruebas('asistencias', empresa);

      final conflictos =
          await AsistenciaRepository(db).watchConflictos().first;
      expect(conflictos.map((c) => c.id), [asist]);
    });
  });

  test('mover a alguien de A a B y regresarlo el mismo día no termina en '
      'conflicto', () async {
    const otraObra = '00000000-0000-4000-8000-000000000004';
    const asistB = '00000000-0000-4000-8000-000000000005';
    // La nube quedó con la ida (A=0, B=1); el teléfono ya tiene el regreso
    // (A=1, B=0) sin subir, con A guardada antes que B.
    final enNube = <String, num>{asist: 0, asistB: 1};
    srv.regla = (fila) {
      final nuevo = {...enNube, fila['id'] as String: fila['fraccion'] as num};
      if (nuevo.values.fold<num>(0, (a, b) => a + b) > 1) {
        return ('23514', 'más de 1 jornada');
      }
      enNube.addAll(nuevo);
      return null;
    };
    await altaAsistencia();
    await db.into(db.asistencias).insert(AsistenciasCompanion.insert(
        id: asistB, colaboradorId: ana, obraId: otraObra, fecha: 0, fraccion: 0));

    await sync.pushTablaParaPruebas('asistencias', empresa);

    expect(enNube, {asist: 1, asistB: 0});
    final estados =
        (await db.select(db.asistencias).get()).map((a) => a.syncStatus);
    expect(estados, everyElement('synced'));
  });

  group('nota de caja', () {
    test('sube sin created_at, que el servidor no tiene', () async {
      await ObraCajaNotaRepository(db).upsert(obra, 'A favor \$200');
      expect(await sync.pushTablaParaPruebas('obra_caja_nota', empresa), 0);
      expect(srv.recibido.single['nota'], 'A favor \$200');
      expect(srv.recibido.single, isNot(contains('created_at')));
    });

    test('la que se había atorado en error se reintenta y sube', () async {
      await ObraCajaNotaRepository(db).upsert(obra, 'Atorada');
      await db.customStatement("UPDATE obra_caja_nota SET sync_status='error'");
      expect(await sync.pushTablaParaPruebas('obra_caja_nota', empresa), 0);
      final n = await db.select(db.obraCajaNota).getSingle();
      expect(n.syncStatus, 'synced');
    });
  });

  group('pull', () {
    for (final estado in ['pending', 'error']) {
      test('no pisa una fila $estado más nueva que la del servidor', () async {
        await altaObra(estado: estado);
        srv.filas = [obraDelServidor(updatedAt: 900)];
        await sync.pullTablaParaPruebas('obras');
        final o = await laObra();
        expect((o.nombre, o.syncStatus), ('Local', estado));
      });
    }

    test('si lo del servidor es más nuevo, gana el servidor', () async {
      await altaObra(estado: 'error');
      srv.filas = [obraDelServidor(updatedAt: 2000)];
      await sync.pullTablaParaPruebas('obras');
      final o = await laObra();
      expect((o.nombre, o.syncStatus), ('Servidor', 'synced'));
    });

    test('una fila synced se actualiza como siempre', () async {
      await altaObra(estado: 'synced');
      srv.filas = [obraDelServidor(updatedAt: 900)];
      await sync.pullTablaParaPruebas('obras');
      expect((await laObra()).nombre, 'Servidor');
    });

    test('un conflicto sin resolver no desaparece al bajar datos', () async {
      await altaAsistencia(estado: 'conflict');
      srv.filas = [
        {
          'id': asist,
          'colaborador_id': ana,
          'obra_id': obra,
          'fecha': 0,
          'fraccion': 0.5,
          'empresa_id': empresa,
          'created_at': 0,
          'updated_at': 900,
          'server_updated_at': 500,
          'deleted_at': null,
        }
      ];
      await sync.pullTablaParaPruebas('asistencias');
      final a = await db.select(db.asistencias).getSingle();
      expect((a.fraccion, a.syncStatus), (1.0, 'conflict'));
    });
  });
}
