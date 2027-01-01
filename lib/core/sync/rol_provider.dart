import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/settings_provider.dart';
import 'cloud_providers.dart';
import 'cuenta_local.dart';
import 'supabase_config.dart';

/// Clave del rol cacheado en SharedPreferences (para resolver offline).
const _kRolUsuario = 'rol_usuario';

/// Decisión PURA de permiso (sin red), para poder testearla y reusarla.
///
/// Regla CONSERVADORA: solo se restringe cuando el rol es CONOCIDO y es uno de
/// los roles de solo-lectura para operación ('contador' o 'colaborador'). Ante
/// cualquier otro caso —null, cadena vacía, 'admin', 'supervisor' o un rol
/// desconocido— se concede acceso total. NUNCA queremos bloquear a un admin por
/// un fallo de red o por un valor que no supimos leer: preferimos que el push
/// rechace una escritura ilegítima (ya existe el indicador de error de sync) a
/// esconderle acciones a quien sí tiene permiso.
///
/// La CAJA no se restringe aquí: el contador SÍ la usa (ver migración 0022).
///
/// Roles de la migración 0042 (F6):
///   · `compras` y `almacen` → solo lectura, como el contador: su trabajo vive
///     en la web (compras y material, D6) y el servidor les rechazaría obras,
///     asistencias y cotizaciones. Mostrarles el botón solo dejaría filas en
///     `error` en el indicador de sync.
///   · `residente` → sí edita: es un supervisor limitado a sus obras (D4). La
///     RLS ya le baja SOLO sus obras, así que lo que ve es lo que puede tocar.
/// Un rol que esta versión no conoce sigue concediendo acceso (regla de arriba):
/// el sync nunca se rompe por eso —cada fila rechazada queda en `error` y el
/// resto sigue— y el servidor nunca le da más permisos de los que tiene.
bool puedeEditarOperacionSegunRol(String? rol) {
  return !_rolesSoloLectura.contains(rol);
}

const _rolesSoloLectura = {'contador', 'colaborador', 'compras', 'almacen'};

/// Roles con acceso a los SUELDOS (nómina y proyección).
///
/// Esta es una LISTA BLANCA, al revés que [puedeEditarOperacionSegunRol], y la
/// diferencia es deliberada. Aquella protege una acción (editar); esta protege
/// la EXHIBICIÓN del salario de cada persona junto a su nombre, más la raya
/// completa de la semana. Un rol nuevo que se agregue mañana debe tener que
/// pedir este permiso explícitamente en vez de heredarlo por omisión.
///
/// Quién entra y por qué, contra los roles que existen hoy:
///   · `admin` (socio) — sí. Es su dinero.
///   · `supervisor` — sí. Ya escribe nómina, obras y presupuesto (0014), así que
///     no se le esconde nada que no pueda ver de todos modos.
///   · `colaborador` — NO. Es staff de campo: captura asistencia y gasto. Aunque
///     RLS le deja LEER `colaboradores`, no hay razón para ponerle enfrente la
///     raya de sus compañeros.
///   · `contador` — SÍ, desde 2026-08-17. Es quien necesita saber cuánto
///     efectivo tener listo el sábado, y 0022 ya le da lectura de `asistencias`,
///     `destajos` y `colaboradores`. Entra en SOLO LECTURA: mover el escenario
///     sigue dependiendo de [puedeEditarOperacionSegunRol].
///   · `cliente` — NO, nunca. Ve su obra desde el portal y jamás la nómina.
///
/// Espeja `ROLES_SUELDOS` de la web (`web/src/lib/auth/sueldos.ts`). Las dos
/// listas tienen que decir lo mismo: si se separan, la oficina y la obra dejan
/// de coincidir en quién ve la raya.
///   · `residente` (0042) — SÍ, la raya de SUS obras: la RLS le deja leer
///     `colaborador_sueldo` solo de quien trabaja en ellas.
///   · `compras` / `almacen` (0042) — NO.
const _rolesSueldos = {'admin', 'supervisor', 'contador', 'residente'};

/// ¿Este rol puede ver sueldos (nómina y proyección)?
///
/// Un rol nulo o vacío CONCEDE acceso, igual que el resto del gate de roles,
/// pero por una razón distinta a «no bloquear a un admin por un fallo de red»:
/// la app funciona 100% offline y sin cuenta en la nube. Sin sesión no hay
/// `usuarios_empresa` que consultar, y ese caso es la instalación local de un
/// solo dueño — negarle su propia nómina dejaría la app inservible. En cuanto
/// hay sesión, el rol es conocido y la lista blanca aplica.
bool puedeVerSueldosSegunRol(String? rol) {
  if (rol == null || rol.isEmpty) return true;
  return _rolesSueldos.contains(rol);
}

/// ¿Puede escribir sueldos, plantilla y proyecciones guardadas?
///
/// Lista blanca igual a la RLS de `colaborador_sueldo`, `colaboradores`,
/// `puestos` y `proyeccion_guardada`: solo admin y supervisor. El residente SÍ
/// edita su obra, pero esas tablas se las rechaza el servidor (0042, 0051), y
/// una escritura rechazada se queda viva solo en su teléfono. Sin rol (uso local
/// sin cuenta) se concede, como en el resto.
bool puedeEditarSueldosSegunRol(String? rol) =>
    rol == null || rol.isEmpty || rol == 'admin' || rol == 'supervisor';

/// Rol del usuario actual, resuelto desde Supabase (`usuarios_empresa`, igual
/// que `resolverEmpresaYsellar`) y cacheado en SharedPreferences para funcionar
/// offline.
///
/// Estrategia offline-first: si hay red, consulta el servidor —la fuente de
/// verdad— y actualiza el cache; si no, cae al último rol conocido. Sin sesión,
/// o si no se pudo resolver nada, devuelve null → acceso total (conservador).
final rolUsuarioProvider = FutureProvider<String?>((ref) async {
  // Re-evalúa al cambiar la sesión (login/logout/refresh).
  final user = ref.watch(currentUserProvider);
  final prefs = ref.watch(sharedPreferencesProvider);

  // Sin sesión no restringimos nada (no hay obra/cotización que editar en la
  // pantalla de login, y devolver el rol de una cuenta anterior sería incorrecto).
  if (user == null) return null;

  final cache = prefs.getString(_kRolUsuario);
  try {
    final rows = await SupabaseConfig.client
        .from('usuarios_empresa')
        .select('rol')
        // La RLS le enseña a la oficina las filas de TODA su empresa: sin este
        // filtro podía tocarle el rol de otra persona.
        .eq('user_id', user.id)
        // Con dos empresas manda la más antigua, como en la web.
        .order('created_at', ascending: true)
        .limit(1);
    if (rows.isEmpty) return cache;
    final rol = rows.first['rol'] as String?;
    if (rol != null) await prefs.setString(_kRolUsuario, rol);
    return rol ?? cache;
  } catch (e) {
    // Offline / fallo de red: usamos el último rol conocido. No bloqueamos.
    debugPrint('[rol_provider] no se pudo resolver el rol: $e');
    return cache;
  }
});

/// Helper booleano listo para la UI: ¿este usuario puede crear/editar/borrar
/// operación (obras, cotizaciones, nómina, presupuesto)?
///
/// CONSERVADOR: mientras el rol carga, o si hubo error, se concede acceso total
/// —no queremos ocultarle acciones a un admin mientras la red resuelve—. Solo se
/// restringe con un rol CONOCIDO y de solo-lectura.
final puedeEditarOperacionProvider = Provider<bool>((ref) {
  return ref.watch(rolUsuarioProvider).maybeWhen(
        data: puedeEditarOperacionSegunRol,
        orElse: () => true,
      );
});

/// Ver [puedeEditarSueldosSegunRol]. Mientras el rol carga se niega.
final puedeEditarSueldosProvider = Provider<bool>((ref) {
  return ref.watch(rolUsuarioProvider).maybeWhen(
        data: puedeEditarSueldosSegunRol,
        orElse: () => false,
      );
});

/// ¿Puede ELIMINAR una obra completa? Solo admin y supervisor. El residente
/// edita sus obras pero no las borra (0042): el servidor le rechaza la obra y,
/// en cambio, sí le acepta los borrados en cascada, así que en la nube quedaba
/// la obra viva y vacía, sin movimientos ni asistencias.
bool puedeEliminarObraSegunRol(String? rol, {required bool conCuenta}) {
  // Sin cuenta es la instalación local de un solo dueño. Con cuenta y rol
  // desconocido se niega: borrar de más cuesta más que esperar a tener señal.
  if (rol == null || rol.isEmpty) return !conCuenta;
  return rol == 'admin' || rol == 'supervisor';
}

/// Mientras el rol carga, o si falla, se niega.
final puedeEliminarObraProvider = Provider<bool>((ref) {
  final conSesion = ref.watch(currentUserProvider) != null;
  final prefs = ref.watch(sharedPreferencesProvider);
  return ref.watch(rolUsuarioProvider).maybeWhen(
        // Al cerrar sesión los datos se quedan y lo borrado sube al volver a
        // entrar: mientras sean de una cuenta, manda el último rol conocido.
        data: (rol) => puedeEliminarObraSegunRol(
          conSesion ? rol : prefs.getString(_kRolUsuario),
          conCuenta: conSesion || CuentaLocal(prefs).dueno != null,
        ),
        orElse: () => false,
      );
});

/// ¿Puede cambiar a alguien de cuadrilla? LISTA BLANCA que espeja la RLS de
/// `cuadrillas` y `cuadrilla_miembro` (0015): solo admin y supervisor escriben;
/// a los demás el servidor les rechazaría el cambio al subir. Rol nulo o vacío
/// = instalación local sin cuenta (ver [puedeVerSueldosSegunRol]).
bool puedeCambiarCuadrillaSegunRol(String? rol) {
  if (rol == null || rol.isEmpty) return true;
  return rol == 'admin' || rol == 'supervisor';
}

/// Mientras el rol carga se niega, como [puedeVerSueldosProvider].
final puedeCambiarCuadrillaProvider = Provider<bool>((ref) {
  return ref.watch(rolUsuarioProvider).maybeWhen(
        data: puedeCambiarCuadrillaSegunRol,
        orElse: () => false,
      );
});

/// ¿Se le muestran los sueldos (nómina y proyección) a este usuario?
///
/// A diferencia de [puedeEditarOperacionProvider], mientras el rol CARGA se
/// niega el acceso. Es un cambio de polaridad a propósito: ocultar un botón
/// medio segundo de más no le rompe el trabajo a nadie, y enseñar la raya de la
/// plantilla a un colaborador durante ese medio segundo sí sería una fuga. El
/// caso «sin sesión» no pasa por aquí: ahí el provider resuelve a `null` con
/// `data` y la lista blanca ya lo concede.
final puedeVerSueldosProvider = Provider<bool>((ref) {
  return ref.watch(rolUsuarioProvider).maybeWhen(
        data: puedeVerSueldosSegunRol,
        orElse: () => false,
      );
});
