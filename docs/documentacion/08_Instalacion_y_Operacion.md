---
titulo: Instalación, despliegue y operación
subtitulo: Documento 08 · Guía para quien administra el sistema
encabezado: Documento 08 — Instalación y operación
Proyecto: ConstructorPro — sistema de gestión de obras
Versión: 1.0
Fecha: 15 de diciembre de 2026
Corte: App móvil 1.9.0 · web en producción · migraciones 0001 a 0050
Elaboró: Equipo de desarrollo
Para quién: Responsable técnico del sistema
---

# 1. Panorama

```mermaid
flowchart LR
  R[Repositorio en GitHub] -->|rama principal| V[Vercel<br/>web]
  R -->|release| A[APK para Android]
  R -->|Actions| I[IPA sin firmar<br/>iOS]
  R -->|Actions| Q[Pruebas]
  S[SQL numerado] -->|a mano, antes de la web| B[(Supabase<br/>producción)]
  V --> B
  A --> B
```
*Figura 1. De dónde sale cada pieza*

| Servicio | Para qué | Dónde se administra |
|---|---|---|
| GitHub | Código, pruebas y descargas | `IztBLack/constructorproMulti` |
| Supabase | Base, cuentas y archivos | Panel del proyecto de producción |
| Vercel | Web | Proyecto `constructorpro` |
| Sentry | Errores | Un proyecto para la web y otro para el móvil |

# 2. Requisitos

| Herramienta | Versión | Necesaria para |
|---|---|---|
| Git | Reciente | Todo |
| Flutter | 3.44.2 | Móvil |
| Android SDK | 36 para compilar, 35 como objetivo | Móvil |
| JDK | 17 o superior | Móvil |
| Node.js | 24 | Web. Con 20 falla una prueba |
| Chrome o Edge | Actual | PDF de la web en local |

Para usar el sistema: Android, un navegador actual o Safari en iPhone. No hace falta servidor propio.

# 3. Ambiente de desarrollo

## 3.1 Móvil

```
git clone https://github.com/IztBLack/constructorproMulti.git
cd constructorproMulti
flutter pub get
dart run build_runner build
flutter run
```

Para abrirla con datos de ejemplo:

```
flutter run --dart-define=LOAD_DEMO=true
```

## 3.2 Web

```
cd web
npm ci
npm run dev
```

Antes, copia `.env.example` como `.env.local` y llena las variables.

| Variable | Obligatoria | Para qué |
|---|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` | Sí | Dirección del proyecto de Supabase |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | Sí | Clave pública |
| `TZ` | Sí en Vercel | `America/Mexico_City`. Evita que las asistencias cambien de día |
| `NEXT_PUBLIC_SENTRY_DSN` | No | Reporte de errores |
| `NEXT_PUBLIC_SITE_URL` | No | Dirección pública para enlaces |
| `NEXT_PUBLIC_TURNSTILE_SITE_KEY` | No | Verificación contra robots en el acceso |
| `CHROME_PATH` | No | Navegador para PDF si no está en la ruta normal |

> Nunca pongas la clave `service_role` en estos archivos. Salta toda la seguridad.

## 3.3 Datos de demostración

`web/scripts/demo-seis-meses.mjs` escribe un SQL con seis meses de una constructora ficticia. Necesita una empresa ya creada y el identificador de su administrador. No se conecta a nada: revisa el archivo y córrelo tú. Úsalo en una empresa de prueba, no en una real.

# 4. Instalar desde cero

## 4.1 Base de datos

1. Crea un proyecto en Supabase.
2. En el editor SQL, corre los archivos de `supabase/migrations` en orden, del 0001 en adelante.
3. **Omite la 0030.** Es una salida de emergencia.
4. Copia la dirección del proyecto y la clave pública.
5. En Authentication → URL Configuration, pon la dirección de la web en **Site URL** y en **Redirect URLs**.
6. Configura el envío de correo (SMTP) si vas a usar recuperación de contraseña e invitaciones con volumen.

## 4.2 Web

1. En Vercel, importa el repositorio.
2. En **Root Directory** elige `web`.
3. Agrega las variables de la sección 3.2, incluida `TZ`.
4. Despliega y entra a `/login` para crear la primera empresa.

## 4.3 Móvil

La dirección y la clave pública de Supabase están en `lib/core/sync/supabase_config.dart`. Cámbialas si usas otro proyecto y compila de nuevo.

# 5. Publicar una versión

## 5.1 Orden correcto

1. **Base de datos.** Las migraciones solo agregan, así que la versión anterior sigue funcionando.
2. **Web.**
3. **Móvil.**

Hacerlo al revés deja pantallas que piden columnas que no existen.

## 5.2 Aplicar una migración

1. Comprueba que las pruebas de `web/src/db` pasan.
2. Haz un respaldo (sección 6).
3. Corre el archivo completo en el editor SQL, dentro de `begin; … commit;`.
4. Verifica que la tabla o columna existe.
5. Actualiza la foto del esquema (`web/src/db/pglite/esquema-prod.json`) para que la prueba de comparación siga siendo válida.

No hay historial automático: el proyecto no usa el CLI de Supabase. Anota cada migración aplicada en el Documento 10.

## 5.3 Publicar la web

Cada integración a la rama principal se publica sola. Cada solicitud de cambio genera una dirección de prueba.

**Regresar a la versión anterior:** en Vercel → Deployments, elige la última buena y usa **Promote to Production**.

## 5.4 Publicar Android

1. Sube la versión en `pubspec.yaml`, por ejemplo `1.9.1+28`. El número después del `+` siempre aumenta.
2. Corre el script de compilación. Analiza, prueba y compila:

```
.\build_release.ps1
```

3. Instala el APK **encima** de la versión anterior en un teléfono y comprueba que los datos siguen.
4. Publica:

```
gh release create v1.9.1 build\app\outputs\flutter-apk\constructorpro.apk --title "ConstructorPro 1.9.1 (Android)"
```

> El archivo debe llamarse exactamente `constructorpro.apk`. El botón de descarga de la web apunta a la versión más reciente con ese nombre. Publicar el release ya actualiza el portal.

**Regresar:** marca como «Latest» el release anterior. Android no permite instalar un número menor encima; hay que publicar una versión nueva con el código anterior.

## 5.5 La firma de Android

Android solo acepta una actualización firmada con la misma llave. Las versiones publicadas usan la llave de depuración de la computadora donde se compilan, porque no existe `android/key.properties`.

| Riesgo | Consecuencia |
|---|---|
| Se pierde esa computadora o su llave | Nadie puede actualizar: habría que desinstalar, y lo no sincronizado se pierde |
| Se compila en otra computadora | La instalación falla por firma distinta |

**Qué hacer:** respalda el archivo `debug.keystore` de la carpeta `.android` del usuario en un lugar seguro y distinto. Para publicar en Play Store se necesita una llave propia; planéalo como un cambio de aplicación, avisando antes que todos sincronicen.

## 5.6 iOS

GitHub Actions compila un IPA sin firmar en cada cambio de la rama principal y lo deja en el release `sidestore`. Se instala con SideStore y sirve solo para uso propio. Los clientes usan la web instalable. Para distribuir una app hace falta una cuenta de Apple Developer.

# 6. Respaldo y recuperación

| Qué | Cómo | Cada cuándo |
|---|---|---|
| Base de datos | Copia con `pg_dump` o los respaldos del plan de Supabase | Semanal y antes de cada migración |
| Archivos | Descarga de los nueve contenedores | Mensual |
| Teléfono sin cuenta | Ajustes → Guardar un respaldo | Semanal |
| Llave de Android | Copia fuera de la computadora | Una vez, y al cambiar de equipo |
| Código | GitHub | En cada cambio |

> Revisa qué respaldos incluye tu plan de Supabase. En el plan gratuito no des por hecho que existen: haz tu propia copia y comprueba que se puede restaurar.

## 6.1 Recuperar

| Situación | Pasos |
|---|---|
| Teléfono perdido | 1. Quita el acceso de la persona si hace falta. 2. Instala en otro. 3. Inicia sesión: todo baja. |
| Teléfono con datos raros | 1. Sincroniza. 2. Ajustes → Rehacer la copia de este teléfono. |
| Algo se borró por error | Los registros conservan su fecha de baja (`deleted_at`). Se restauran en la base quitando esa fecha y actualizando `updated_at`. |
| Migración con error | Al correrla en una transacción no queda a medias. Corrige y repite. |
| Se perdió la base | Crea un proyecto, restaura la copia, cambia las variables de la web y publica una versión móvil con la nueva dirección. |

# 7. Operación diaria

## 7.1 Revisiones

| Frecuencia | Qué revisar |
|---|---|
| Diario | Errores nuevos en Sentry |
| Semanal | Que la web responda, respaldo hecho y espacio de archivos |
| Mensual | Uso frente a los límites de Supabase y Vercel, usuarios que ya no deben tener acceso |
| Trimestral | Restaurar un respaldo de prueba y actualizar dependencias |

## 7.2 Usuarios

Se administran desde la web (Documento 07, §11.1). Desde la base solo se corrige lo que la pantalla no permita. Siempre debe quedar un administrador.

## 7.3 Incidentes

| Síntoma | Revisa primero |
|---|---|
| La web no carga | Estado de Vercel y último despliegue |
| Nadie puede entrar | Estado de Supabase. El plan gratuito pausa proyectos sin uso |
| El enlace del correo lleva a otra dirección | Redirect URLs en Supabase |
| Un teléfono no sube cambios | Ajustes → Nube: el detalle técnico dice la tabla y la causa |
| Un PDF falla solo en producción | `outputFileTracingIncludes` en `next.config.ts` |
| Las asistencias salen un día antes | Variable `TZ` en Vercel |
| El botón de descarga da error | Nombre del archivo en el último release |
| «Permission denied» tras una migración | Políticas o permisos de la función nueva |

## 7.4 Soporte a un usuario

1. Pide versión de la app, rol y qué intentaba hacer.
2. Pide el detalle con **Copiar para soporte** o **Enviar registro de errores**.
3. Busca el error en Sentry por versión.
4. Revisa el registro de actividad de la empresa.
5. No pidas contraseñas ni códigos.

# 8. Seguridad operativa

| Práctica | Detalle |
|---|---|
| Tokens | Solo en `.env.tokens`, fuera de git. Renuévalos si se comparten o al menos cada seis meses |
| Acceso a paneles | Verificación en dos pasos en GitHub, Supabase y Vercel |
| Clave `service_role` | No sale del panel de Supabase |
| Bajas de personal | Quita el acceso el mismo día |
| Cambios de permisos | Siempre por migración con prueba, no a mano |
| Datos personales | No los copies a correos, hojas de cálculo ni ambientes de prueba |

# 9. Pendientes para abrir el servicio al público

- [ ] Completar los datos del responsable, plazos y jurisdicción en las páginas legales.
- [ ] Definir correo, horario y plazo de respuesta de soporte.
- [ ] Integrar a la rama principal lo que ya está publicado en el APK.
- [ ] Respaldar la llave de Android.
- [ ] Probar la restauración de un respaldo.
- [ ] Corregir las brechas de prioridad alta del Documento 04, §10.
