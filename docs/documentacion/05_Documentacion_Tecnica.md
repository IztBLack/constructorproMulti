---
titulo: Documentación técnica
subtitulo: Documento 05 · Arquitectura, componentes, cálculos y seguridad
encabezado: Documento 05 — Documentación técnica
Proyecto: ConstructorPro — sistema de gestión de obras
Versión: 1.0
Fecha: 15 de diciembre de 2026
Corte: App móvil 1.9.0 · web en producción · migraciones 0001 a 0050
Elaboró: Equipo de desarrollo
Para quién: Quien programa, revisa o da mantenimiento
Base: Documento 03 — Diseño del sistema
---

# 1. Introducción

Explica cómo está construido ConstructorPro: qué piezas tiene, cómo se comunican, dónde vive cada regla y qué hay que cuidar al cambiarlo. El Documento 03 describió el diseño antes de programar; este describe el resultado.

| Para saber… | Ver |
|---|---|
| Qué hace cada función | Documento 04 |
| Qué guarda cada tabla y quién la lee | Documento 06 |
| Cómo instalar, publicar y recuperar | Documento 08 |
| Qué está probado | Documento 09 |

# 2. Vista general

## 2.1 Contexto

```mermaid
flowchart TB
  S([Supervisor / residente]) --> M
  D([Administrador]) --> M
  D --> W
  C([Contador, compras, almacén]) --> W
  K([Cliente]) --> P
  subgraph App[ConstructorPro]
    M[App móvil<br/>Flutter · base local]
    W[Web de oficina<br/>Next.js · /admin y /campo]
    P[Portal del cliente<br/>Next.js · /cliente]
  end
  M <-->|sincroniza cuando hay señal| N
  W <-->|en línea| N
  P <-->|en línea| N
  N[(Supabase<br/>PostgreSQL · Auth · Storage)]
  M -.errores.-> E[Sentry]
  W -.errores.-> E
  G[GitHub Releases] -->|APK| M
```
*Figura 1. Contexto del sistema*

No hay un servidor propio entre las aplicaciones y la base. La web y el móvil hablan directo con Supabase, y por eso **la seguridad vive en la base de datos**, no en las pantallas.

## 2.2 Tecnologías

| Parte | Tecnología |
|---|---|
| App móvil | Flutter 3.44.2, Dart ≥ 3.12.2, Material 3 |
| Estado en el móvil | Riverpod 3 |
| Base local | Drift 2.34 sobre SQLite. Esquema versión 16, 26 tablas |
| Web | Next.js 16 (App Router), React 19, TypeScript 5, Tailwind 4 |
| Nube | Supabase: PostgreSQL, autenticación y almacenamiento de archivos |
| PDF en el móvil | `pdf` y `printing` |
| PDF en la web | HTML impreso con Chromium (`puppeteer-core` y `@sparticuz/chromium`) |
| Excel y CSV | `excel` y `csv` en el móvil; `exceljs` en la web |
| Lectura de PDF | `pdfjs-dist`, solo en la web |
| Pruebas | `flutter_test`; Vitest con PGlite, un PostgreSQL embebido |
| Errores | Sentry, un proyecto por plataforma |
| Hospedaje web | Vercel |
| Distribución Android | APK en GitHub Releases |
| Integración continua | GitHub Actions |

## 2.3 Repositorio

```
/                     App Flutter
├── lib/              Código del móvil (core, data, domain, pdf, presentation)
├── test/             67 archivos de prueba del móvil
├── assets/           Catálogo base de 239 conceptos
├── android/          Proyecto nativo y widgets en Kotlin
├── ios/              Proyecto nativo de iOS
├── drift_schemas/    Foto de cada versión del esquema local
├── supabase/         Migraciones SQL numeradas
├── docs/             Documentación, planes y auditorías
├── tools/            Utilerías para corregir respaldos
├── web/              App Next.js
│   ├── src/app/      Rutas: admin, cliente, campo, login, onboarding…
│   ├── src/lib/      Reglas, cálculos y acceso a datos
│   ├── src/components/
│   └── src/db/       Pruebas contra PostgreSQL embebido y datos demo
└── .github/workflows Calidad (web y móvil) y compilación de iOS
```

# 3. Decisiones de arquitectura

Las decisiones DA-01 a DA-11 del Documento 03 siguen vigentes. Estas se agregaron al construir:

| ID | Decisión | Por qué | Consecuencia |
|---|---|---|---|
| DA-12 | Los datos con privacidad distinta van en tabla aparte (sueldos, datos fiscales, IMSS, salud, márgenes). | La seguridad por fila filtra renglones, no columnas. | Más tablas 1 a 1, pero nadie recibe un dato que no debe ver. |
| DA-13 | Lo que se envía al cliente se guarda como copia fija. | Sirve de evidencia si hay una diferencia. | Para corregir se cancela y se hace otro. |
| DA-14 | Las operaciones que cruzan reglas pasan por funciones protegidas en la base. | Enviar, autorizar, emitir o pagar debe validar todo en un solo lugar. | La web no escribe directo en esos estados. |
| DA-15 | El cierre de 24 horas de la bitácora usa la hora del servidor. | El reloj del teléfono se puede cambiar. | Una entrada capturada sin señal se cierra 24 horas después de subir. |
| DA-16 | La web es la primera en recibir módulos nuevos; el móvil los oculta hasta tenerlos. | Permite entregar por partes sin romper teléfonos con versiones anteriores. | 9 de 21 módulos están en el móvil. |
| DA-17 | El dinero delicado se calcula en centavos enteros. | Evita diferencias de un centavo entre la web y la base. | Aplica a estimaciones, IVA cobrado y estado de cuenta. |
| DA-18 | Las pruebas de base corren las migraciones reales en PGlite. | Se prueban permisos y reglas sin Docker ni producción. | Cada migración nueva se prueba antes de aplicarse. |
| DA-19 | `/campo` no consulta nada en el servidor. | Su HTML es igual para todos y se puede guardar para abrir sin señal. | Agregar una consulta de servidor rompe el uso sin conexión. |
| DA-20 | Cada rol nuevo entra por lista blanca. | Un rol desconocido no debe ver más de la cuenta. | Hay que agregarlo de forma explícita. |

# 4. App móvil

## 4.1 Capas

```mermaid
flowchart TB
  P[presentation<br/>pantallas y controles] --> D[domain<br/>modelos y cálculos puros]
  P --> R[data<br/>repositorios y respaldo]
  R --> D
  R --> C[core<br/>base, sincronización, tema, formato]
  P --> C
  X[pdf] --> D
  P --> X
```
*Figura 2. Capas del móvil*

| Carpeta | Contenido |
|---|---|
| `lib/main.dart` | Arranque: registro de errores, preferencias, base y tema. |
| `lib/core/db` | Base Drift, migraciones y disparadores locales. |
| `lib/core/sync` | Motor de sincronización, roles, cambio de cuenta y bitácora. |
| `lib/core/modulos` | Catálogo de módulos, espejo del de la web. |
| `lib/core/storage` | Rutas, comprobantes y fotos de bitácora. |
| `lib/core/theme` | Colores y tema claro y oscuro. |
| `lib/core/widgets_inicio` | Datos para los widgets de Android. |
| `lib/core/notifications` | Recordatorio semanal de nómina. |
| `lib/core/crash` | Registro local de errores y envío a Sentry. |
| `lib/data` | Tablas, repositorios, orden personalizado, respaldo y datos de ejemplo. |
| `lib/domain` | Cálculos, importadores y reglas de bitácora y listas. No dependen de Flutter. |
| `lib/pdf` | Documentos PDF. |
| `lib/presentation` | Pantallas por módulo y componentes comunes. |

## 4.2 Navegación

Cinco pestañas fijas: Obras, Cotizar, Equipo, Inicio y Ajustes. El detalle de la obra tiene Equipo, Asistencia, Nómina y Caja; Bitácora, Notas, Listas de material, Importar y Proyectar están en su menú. Las pestañas de módulos apagados desaparecen.

## 4.3 Base local

- 26 tablas, espejo de las de la nube que usa el móvil.
- Cada fila lleva `sync_status`: `pending`, `synced`, `error`, `conflict` o `skipped`.
- Un disparador por tabla marca `pending` en cada edición.
- Cada versión del esquema tiene su migración y su prueba con datos dentro (de la 6 a la 16).

## 4.4 Interfaz

- Colores solo por `context.colores`; texto solo por el tema. Las reglas están en `docs/DISENO_MOVIL.md`.
- Los formularios usan una hoja inferior común (`hoja_formulario.dart`).
- Los montos se leen con `leerNumero`, que acepta «1,500» y «$1,500».
- 80 pruebas revisan el contraste AA y detienen la compilación si alguna falla.

## 4.5 Widgets de Android

La app calcula los datos y los deja en el almacenamiento compartido; el dibujo es nativo, en Kotlin. Se actualizan al guardar, al sincronizar y al volver a la app. Nunca incluyen dinero y se vacían al cerrar sesión.

| Grupo | Widgets |
|---|---|
| Datos del teléfono | Pase de lista de hoy, Avisos de la oficina, Acciones rápidas, Hoy en las obras |
| Datos de la oficina | Material de la obra, Lo que toca esta semana, Por aprobar, Seguridad de hoy, Garantías abiertas, Herramienta en obra |

# 5. Web

## 5.1 Áreas

| Ruta | Quién entra | Notas |
|---|---|---|
| `/` | Público | Página de bienvenida y descarga de la app |
| `/login`, `/recuperar`, `/nueva-contrasena` | Público | Acceso |
| `/onboarding` | Usuario sin empresa | Crear empresa o canjear código |
| `/admin` | Personal | Oficina. Se arma en el servidor en cada visita |
| `/campo` | Personal | Pase de lista. Se arma en el navegador y abre sin señal |
| `/cliente` | Cliente | Portal |
| `/privacidad`, `/terminos`, `/soporte` | Público | Borradores, sin indexar |
| `/offline` | Todos | Respaldo cuando no hay red |

## 5.2 Capas

| Carpeta | Responsabilidad |
|---|---|
| `src/app` | Rutas, pantallas y acciones de servidor |
| `src/lib/data` | Consultas a Supabase por tema |
| `src/lib/<módulo>` | Reglas y cálculos puros, con pruebas |
| `src/lib/auth` | Roles, permisos de pantalla y cuenta |
| `src/lib/offline` | Cola de marcas y copias locales |
| `src/lib/pdf` y `src/lib/*/documento-*-html.ts` | Documentos imprimibles |
| `src/lib/modulos.ts` | Única lista de módulos: nombres, rutas, menú y dependencias |
| `src/lib/guia` | Textos de ayuda y recorrido guiado |
| `src/components` | Componentes visuales |

## 5.3 Menú

Con pocos módulos la barra es plana. Con muchos se agrupa en Obras, Gente, Dinero y Operación (`nav-categorias.ts`). Cada enlace se filtra por módulo prendido y por rol.

## 5.4 Documentos PDF

Cada documento es una función que devuelve HTML. La vista previa lo muestra en pantalla y la descarga lo imprime con Chromium. En Vercel se usa el binario de `@sparticuz/chromium`; en una computadora se busca Chrome o Edge, o la ruta de `CHROME_PATH`.

> Una ruta nueva de descarga debe agregarse a `outputFileTracingIncludes` en `next.config.ts`. Si no, funciona en la computadora y falla en producción.

## 5.5 App instalable

El service worker (`public/sw.js`) guarda solo archivos estáticos, íconos, `/offline` y `/campo`. No debe guardar páginas de `/admin` ni `/cliente`, ni respuestas de Supabase: contienen datos de una empresa y el dispositivo puede compartirse.

# 6. Nube

## 6.1 Base de datos

77 tablas, 450 políticas, 136 disparadores y 121 funciones. El detalle está en el Documento 06.

```mermaid
erDiagram
  EMPRESAS ||--o{ USUARIOS_EMPRESA : tiene
  EMPRESAS ||--|| EMPRESA_CONFIG : configura
  CLIENTES ||--o{ OBRAS : contrata
  CLIENTES ||--o{ COTIZACIONES : recibe
  COTIZACIONES ||--o{ SECCIONES : agrupa
  SECCIONES ||--o{ PARTIDAS : contiene
  COTIZACIONES |o--o| OBRAS : "se convierte en"
  OBRAS ||--o{ OBRA_PRESUPUESTO : presupuesta
  OBRAS ||--o{ MOVIMIENTOS : registra
  OBRAS ||--o{ ASISTENCIAS : recibe
  OBRAS ||--o{ DESTAJOS : paga
  COLABORADORES ||--o{ ASISTENCIAS : asiste
  COLABORADORES ||--o{ DESTAJOS : cobra
  COLABORADORES ||--o| COLABORADOR_SUELDO : gana
  PUESTOS ||--o{ COLABORADORES : clasifica
  CUADRILLAS ||--o{ CUADRILLA_MIEMBRO : forma
  COLABORADORES ||--o{ CUADRILLA_MIEMBRO : integra
```
*Figura 3. Núcleo del modelo de datos*

```mermaid
erDiagram
  OBRAS ||--o{ ORDEN_CAMBIO : "extras"
  OBRAS ||--o| OBRA_CONTRATO : "condiciones"
  OBRAS ||--o{ ESTIMACIONES : cobra
  ESTIMACIONES ||--o{ ESTIMACION_RENGLON : detalla
  OBRA_PRESUPUESTO ||--o{ AVANCE_PARTIDA : mide
  OBRAS ||--o{ REQUISICIONES : pide
  REQUISICIONES ||--o{ REQUISICION_RENGLON : detalla
  PROVEEDORES ||--o{ ORDENES_COMPRA : surte
  REQUISICION_RENGLON |o--o{ ORDEN_COMPRA_RENGLON : "se compra en"
  ORDENES_COMPRA ||--o{ ORDEN_COMPRA_RENGLON : detalla
  ORDENES_COMPRA ||--o{ RECEPCIONES : entrega
  ORDENES_COMPRA ||--o{ PAGOS_PROVEEDOR : paga
  PAGOS_PROVEEDOR ||--|| MOVIMIENTOS : "genera salida"
  OBRAS ||--o{ BITACORA_ENTRADA : documenta
  BITACORA_ENTRADA ||--o{ BITACORA_FOTO : muestra
  BITACORA_ENTRADA ||--o{ BITACORA_ACLARACION : aclara
  SUBCONTRATISTA ||--o{ SUBCONTRATO : firma
  SUBCONTRATO ||--o{ SUBCONTRATO_PAGO : paga
```
*Figura 4. Módulos de constructora*

## 6.2 Migraciones

Son archivos SQL numerados en `supabase/migrations`. Solo agregan y se pueden correr dos veces sin daño.

| Rango | Contenido |
|---|---|
| 0001–0005 | Empresas, esquema base, seguridad por fila, códigos y alta de empresa |
| 0006–0012 | Clientes, archivos, estado de cuenta, sueldo por periodo y reaprobación |
| 0013–0016 | Cierre de una escalada de permisos, colaborador, cuadrillas y tope de jornada |
| 0017–0025 | Ajustes, usuarios y roles, aislamiento, límite de intentos, contador, comprobantes y socios |
| 0026–0034 | Orden propio, sueldo en tabla aparte, notas de trato y párrafo final |
| 0035–0041 | Módulos, extras, fiscal, compras, estimaciones, cumplimiento, bitácora y programa |
| 0042–0048 | Roles de organización, seguridad, garantías, herramienta, endurecimiento e IVA de obra |
| 0050 | Listas de material |

> **0030 no se aplica.** Es una salida de emergencia que deshace la 0029. El número **0049** está reservado para la proyección guardada: la tabla ya existe en producción y su archivo sigue en una rama sin integrar, ahí con el número 0034.

## 6.3 Archivos

Nueve contenedores privados (Documento 06, §5). La ruta inicia con el identificador de la empresa y las políticas comparan esa carpeta con la empresa del usuario. Para ver un archivo se genera un enlace temporal.

# 7. Sincronización del móvil

## 7.1 Cómo funciona

```mermaid
sequenceDiagram
  participant U as Usuario
  participant T as Teléfono (Drift)
  participant S as Motor
  participant N as Supabase
  U->>T: Marca asistencia sin señal
  T->>T: Guarda la fila como pendiente
  Note over S: Vuelve la señal
  S->>T: Lee pendientes y errores
  S->>N: Sube: padres antes que hijos
  N-->>S: Acepta o rechaza cada fila
  S->>T: Marca sincronizado, error o conflicto
  S->>N: Pide lo cambiado desde el último marcador
  N-->>S: Filas nuevas, editadas y bajas
  S->>T: Aplica si el cambio local no es más nuevo
```
*Figura 5. Ciclo de sincronización*

| Aspecto | Comportamiento |
|---|---|
| Cuándo corre | Al abrir, al recuperar la red, 3 segundos después de cada escritura y cada 25 segundos. También con «Sincronizar ahora». |
| Orden de subida | Puestos, colaboradores, sueldos, obras, notas, listas, cuadrillas, presupuesto, cotizaciones, asignaciones, asistencias, destajos, movimientos, catálogo y archivos. |
| Repetición | Se sube por identificador: enviar dos veces da el mismo resultado. |
| Fila con error | No detiene a las demás y se reintenta. |
| Bajada | Por tabla y por marcador, usando `server_updated_at`. |
| Choque de ediciones | Gana la más reciente por fila. |
| Bajas | Viajan como `deleted_at`. |
| Columna nueva | Se copia de la nube antes de la primera subida, para que un vacío local no borre datos buenos. |

## 7.2 Casos especiales

| Caso | Qué hace |
|---|---|
| Más de una jornada en el día | La fila pasa a `conflict` y la persona decide en la pantalla de conflictos. |
| Fila con identificador inválido | Se aparta como `skipped` y no se reintenta. |
| Datos de otra cuenta en el teléfono | No se suben. Se pide volver a esa cuenta o descartarlos. |
| Bitácora | Sube por su propio camino: entrada, fotos y aclaraciones. Si se rechaza, se conserva el texto. |

## 7.3 Pase de lista web

Las marcas se guardan en IndexedDB con la llave obra, persona y fecha. Volver a marcar reemplaza la anterior. Cada marca conserva la hora en que se capturó, no la de envío. Tras tres rechazos permanentes deja de reintentarse sola, pero se conserva y se puede reintentar a mano. Las marcas de otra empresa no se envían ni se borran: salen cuando vuelve a entrar esa cuenta. Si un día no tiene copia guardada, se usa la gente del último día guardado, sin marcas y con aviso.

# 8. Cálculos

Viven en funciones puras con pruebas. Las que existen en las dos plataformas son gemelas: si se cambia una, se cambia la otra.

| Cálculo | Móvil | Web |
|---|---|---|
| Nómina | `nomina_calculator.dart` | `data/nomina-calculo.ts` |
| Proyección | `proyeccion_nomina.dart` | `data/proyeccion-nomina.ts` |
| Sueldo por periodo | `salario_periodo.dart` | `data/salario.ts` |
| Presupuesto | `presupuesto_calculator.dart` | `data/cotizaciones.ts` |
| Notas de trato | `notas_obra_calculo.dart` | `data/notas-obra-calculo.ts` |
| Estado de cuenta | `estado_cuenta_calculator.dart` | `cliente/estado-cuenta-calculo.ts` |
| Listas de material | `listas_calculo.dart` | `listas/calculo.ts` |
| Párrafo final | `textos_finales.dart` | `pdf/textos-finales.ts` |
| Estimaciones | – | `estimaciones/calculo.ts` |
| Utilidad | – | `rentabilidad/calculo.ts` |
| Compras | – | `compras/calculo.ts` |
| Días hábiles y vencimientos | – | `cumplimiento/` |

## 8.1 Nómina

```
salario diario = sueldo propio, o el del puesto, o 0
por día        = suma de fracciones × salario diario
por destajo    = suma de destajos
total          = suma de todos
```

La semana va de lunes a domingo. Cada persona cobra por un solo esquema: a quien cobra por día no se le suman destajos y viceversa. La proyección no tiene fórmula propia: arma asistencias supuestas y llama a este mismo cálculo.

> Usa el sueldo actual, no el que tenía la persona en esa fecha (Documento 04, BR-01).

## 8.2 Sueldo por periodo

| Días por semana | Semanal | Quincenal | Mensual |
|---|---|---|---|
| 5 | ÷ 5 | ÷ 10.83 | ÷ 21.67 |
| 6 | ÷ 6 | ÷ 13 | ÷ 26 |
| 7 | ÷ 7 | ÷ 15.17 | ÷ 30.33 |

## 8.3 Presupuesto y estado de cuenta

```
subtotal   = suma(cantidad × precio unitario)
base       = subtotal − descuento %
total      = base + IVA %

costo total  = presupuesto + extras aprobados        (sin IVA)
recibido     = suma de entradas de caja              (con IVA)
base cobrada = entrada ÷ (1 + tasa), por cada entrada
pendiente    = costo total − base cobrada
```

La tasa de la obra sale del contrato; si no hay, de la cotización de origen. Si una entrada cobró una estimación, se usa el IVA de esa estimación.

## 8.4 Estimación

```
bruto         = suma(cantidad del periodo × precio)
amortización  = % del bruto, sin pasar del anticipo pendiente
subtotal      = bruto − amortización
total         = subtotal + IVA
fondo         = % del bruto
retenciones   = % del bruto o monto fijo
neto          = total − fondo − retenciones
```

Ejemplo: bruto de $5,000 con 30 % de amortización, IVA de 16 %, fondo de 5 % y 5 al millar. Amortización $1,500, subtotal $3,500, IVA $560, total $4,060, fondo $250, retención $25. **El cliente paga $3,785.**

## 8.5 Utilidad

```
contratado  = presupuesto + extras aprobados
costo real  = salidas de caja
            + raya calculada que aún no está en caja
            + pagos a socios que aún no están en caja
utilidad    = contratado − costo real
proyección  = costo real ÷ avance
```

Los dos «aún no está en caja» evitan contar doble. El avance se toma de las partidas; si no hay, del capturado a mano; si tampoco, de lo cobrado. El semáforo es verde si el margen proyectado llega al objetivo, amarillo si le faltan hasta 5 puntos y rojo si le faltan más o hay pérdida. El objetivo inicial es 15 %.

## 8.6 Plazos

Los días hábiles excluyen sábados, domingos y descansos obligatorios de la Ley Federal del Trabajo. No se descuentan los días que cada dependencia declara inhábiles, así que el aviso llega antes y no tarde.

| Aviso | Regla |
|---|---|
| Registro SIROC | 5.º día hábil después del inicio |
| Documentos | Pronto a 30 días, urgente a 15, vencido al pasar la fecha |
| REPSE | Renovación desde 3 meses antes |
| ICSOE y SISUB | Día 17 de enero, mayo y septiembre, o el siguiente hábil |

# 9. Seguridad

## 9.1 Modelo

```mermaid
flowchart LR
  U[Usuario con sesión] --> A{¿Pertenece a<br/>la empresa?}
  A -->|no| X[Sin filas]
  A -->|sí| B{¿Su rol puede?}
  B -->|no| X
  B -->|residente| C{¿La obra es suya?}
  B -->|cliente| D{¿La ficha es suya?}
  B -->|otro| OK[Permitido]
  C -->|sí| OK
  C -->|no| X
  D -->|sí| OK
  D -->|no| X
```
*Figura 6. Cómo decide la base*

- Todas las tablas públicas tienen seguridad por fila.
- `auth_tiene_rol`, `auth_residente_obra` y `auth_cliente_empresa_ids` resuelven quién es el usuario.
- Los permisos en pantalla (`roles.ts`, `rol_provider.dart`) solo evitan mostrar botones inútiles.
- En el móvil, «editar» es permisivo ante la duda y «ver sueldos» es restrictivo.

## 9.2 Controles

| Riesgo | Control |
|---|---|
| Ver datos de otra empresa | Políticas por `empresa_id` y pruebas por rol |
| Adivinar un código | 8 intentos en 15 minutos, bloqueo de 15 minutos |
| Escalar permisos con un código | El supervisor solo puede generar códigos de colaborador o cliente, nunca de un rol superior. La pantalla de usuarios es solo del administrador |
| Quedarse sin administrador | Disparador `exigir_admin_en_empresa` |
| Alterar evidencia | Copias fijas, bitácora cerrada y préstamos inmutables |
| Cambiar un gasto ligado a un pago | El rol de campo no puede editar movimientos ligados |
| Archivos ajenos | Contenedores privados, carpeta por empresa y enlaces temporales |
| Archivos peligrosos | Lista de formatos y tamaño máximo por contenedor |
| Borrado accidental | Baja lógica; borrado físico de obras, personas y presupuesto solo del administrador |
| No saber quién cambió algo | Tabla `actividad`, que no admite cambios |

## 9.3 Datos personales

| Dato | Dónde | Quién lo ve |
|---|---|---|
| Sueldo | `colaborador_sueldo` | Administrador, supervisor, contador y residente de su obra |
| NSS, CURP y RFC del trabajador | `colaborador_datos_imss` | Administrador y contador |
| Datos fiscales del cliente | `cliente_fiscal` | Administrador, contador y el propio cliente |
| Datos de salud de un incidente | `incidente_salud` | Solo administrador |

A Sentry no se envían nombres, montos ni datos de clientes, y no se graba la pantalla.

## 9.4 Secretos

- La clave pública de Supabase puede viajar en la web y en la app: protege la base, no la clave.
- La `service_role` **no** debe estar en el repositorio ni en ninguna aplicación.
- Los tokens de operación viven en `.env.tokens`, fuera de git.
- La app nunca pide e.firma, sellos ni contraseñas del SAT, IMSS o Infonavit.

# 10. Integraciones

| Servicio | Uso | Si falla |
|---|---|---|
| Supabase Auth | Cuentas, recuperación de contraseña e invitación de socios | El móvil sigue con la sesión guardada |
| Supabase Storage | Fotos, comprobantes y documentos | Los datos se guardan; el archivo se sube después |
| Sentry | Errores de producción | Queda el registro en el teléfono |
| Vercel | Web | El móvil sigue operando |
| GitHub Releases | Descarga del APK | No afecta a quien ya lo instaló |
| Portales oficiales (SAT, IMSS, STPS, Infonavit) | Solo enlaces | Sin efecto |

# 11. Guía para cambiar el sistema

## 11.1 Agregar una tabla

1. Crea la migración con el siguiente número libre. Debe poder correrse dos veces.
2. Incluye las columnas comunes, la seguridad por fila y sus políticas por rol.
3. Agrega su prueba en `web/src/db`.
4. Si la usa el móvil: tabla en Drift, nueva versión del esquema, migración local con prueba y lugar en el orden de subida.
5. Regenera el Documento 06 (`docs/documentacion/generar`).

## 11.2 Agregar un módulo

1. Regístralo en `web/src/lib/modulos.ts` y en `lib/core/modulos/modulos.dart`.
2. Agrégalo a `modulos_catalogo()` y, si depende de otro, a `modulos_dependencias()`.
3. Define rutas, enlace de menú y roles.
4. Escribe su texto de ayuda en `lib/guia/ayudas.ts`.

## 11.3 Cambiar un cálculo de dinero

1. Cambia las dos versiones, Dart y TypeScript.
2. Agrega el mismo caso a ambas pruebas.
3. Revisa los documentos PDF que muestran ese número.

## 11.4 Agregar un rol

1. Inclúyelo en los valores permitidos de la base y en las funciones de invitación.
2. Crea políticas nuevas sin tocar las existentes.
3. Agrégalo a `roles.ts`, `rol_provider.dart`, `sueldos.ts` y `utilidad.ts` de forma explícita.

## 11.5 Dependencias fijas

| Paquete | Límite | Motivo |
|---|---|---|
| `pdf` | Menor a 3.13 | Versiones nuevas piden un `xml` incompatible con `excel` |
| `printing` | Menor a 5.13 | Arrastra la versión nueva de `pdf` |
| `archive` | Serie 3.x | `excel` depende de ella |

# 12. Deuda técnica

| Tema | Detalle | Riesgo |
|---|---|---|
| Sueldo sin historial | Ver BR-01 | Cambia la raya de semanas pasadas |
| Cálculos divergentes | Estado de cuenta e indicador de cotizaciones del móvil (BR-04, BR-05) | Dos números para la misma obra |
| Ramas sin integrar | Los cambios de formularios y las listas de material están publicados en el APK pero no en la rama principal | El código publicado no es el de `main` |
| Proyección guardada | Tabla en producción sin código en la rama principal | Choque de números de migración |
| Pantallas grandes | `obra_detail_screen.dart` pasa de 2,000 líneas | Cambios más lentos y riesgosos |
| `onReorder` obsoleto | 7 avisos del analizador | Dejará de compilar en una versión futura de Flutter |
| README | Describe la versión 1.3.1 | Confunde a quien llega nuevo |
