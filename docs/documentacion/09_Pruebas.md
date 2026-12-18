---
titulo: Plan y reporte de pruebas
subtitulo: Documento 09 · Qué se prueba, resultados y qué falta
encabezado: Documento 09 — Pruebas
Proyecto: ConstructorPro — sistema de gestión de obras
Versión: 1.1
Fecha: 15 de diciembre de 2026
Corte: Código de la versión 1.9.0 (rama de listas de material)
Elaboró: Equipo de desarrollo
Base: Documento 02, §9 y Documento 03, §12
---

# 1. Resumen

Las pruebas automáticas se ejecutaron el 15 de diciembre de 2026 sobre el código de la versión publicada.

| Verificación | Resultado |
|---|---|
| Pruebas del móvil | 768 de 768 correctas, en 67 archivos |
| Pruebas de la web y la base | 984 de 984 correctas, en 61 archivos |
| Análisis estático del móvil | Sin errores. 7 avisos por una función obsoleta de Flutter |
| Tipos de TypeScript | Sin errores |
| Estilo de código web | Sin errores |
| **Total** | **1,752 pruebas, 0 fallas** |

La web que está en producción (rama principal, `7606446`) se probó aparte el mismo día: 978 de 978 correctas, en 62 archivos. El total es distinto porque ahí no están las listas de material y sí las pruebas nuevas del pase de lista sin señal.

> Las pruebas de aceptación con el cliente (§5) no se han ejecutado de manera formal. Que las automáticas pasen no las sustituye: tres de ellas (PA-01, PA-04 y PA-12) fallarían hoy por las brechas BR-01, BR-02 y BR-04 del Documento 04.

# 2. Estrategia

| Nivel | Qué revisa | Herramienta | Cuándo corre |
|---|---|---|---|
| Unitarias | Cálculos y reglas puras | `flutter_test`, Vitest | En cada cambio |
| Paridad | Que Dart y TypeScript den lo mismo | Pruebas espejo y casos compartidos | En cada cambio |
| Base de datos | Migraciones, permisos y reglas | Vitest con PGlite | En cada cambio |
| Migración local | Que actualizar la app no pierda datos | Drift, de la versión 6 a la 16 | En cada cambio |
| Pantallas | Comportamiento de vistas clave | Pruebas de widgets | En cada cambio |
| Accesibilidad | Contraste AA | 80 pruebas de color | En cada cambio |
| Dispositivo | Señal, cámara, widgets y PDF | Manual, en teléfono y tableta | Antes de publicar |
| Aceptación | Que resuelva el trabajo real | Manual, con el cliente | Al cerrar cada etapa |

La integración continua corre las automáticas en cada solicitud de cambio y en la rama principal. Web y móvil van por separado para que una falla no esconda la otra.

# 3. Resultados del móvil

| Área | Archivos | Pruebas | Qué cubre |
|---|---|---|---|
| Respaldo | 1 | 2 | Exportar e importar ZIP |
| Núcleo | 6 | 109 | Sincronización de bitácora, cambio de cuenta, archivos y módulos |
| Datos | 25 | 177 | Repositorios, migraciones, conflictos, bajas lógicas y reintentos |
| Dominio | 11 | 185 | Bitácora, importación, listas, números y rechazos |
| Lógica | 11 | 149 | Nómina, proyección, flujo, presupuesto, notas, roles y widgets |
| PDF | 5 | 17 | Documentos y párrafo final |
| Tema | 1 | 80 | Contraste AA claro y oscuro |
| Pantallas | 7 | 49 | Ajustes, bitácora, pase de lista, proyección y módulos |
| **Total** | **67** | **768** | |

# 4. Resultados de la web y la base

| Área | Archivos | Pruebas | Qué cubre |
|---|---|---|---|
| Base: migraciones y esquema | 4 | 49 | Aplicar todo, comparar con producción y datos demo |
| Base: módulos y roles | 3 | 80 | Módulos, permisos por rol y endurecimiento |
| Base: dinero | 4 | 85 | Extras, fiscal, estimaciones e IVA de obra |
| Base: operación | 6 | 127 | Bitácora, compras, cumplimiento, seguridad, herramienta y listas |
| Roles y acceso | 3 | 21 | Pantallas por rol, sueldos y redirecciones |
| Módulos y menú | 2 | 101 | Dependencias, rutas y agrupación |
| Nómina y proyección | 5 | 80 | Raya, sueldo por periodo, zona horaria y proyección |
| Notas de trato | 3 | 63 | Cálculo, lectura de mensajes y PDF |
| Cotizaciones y PDF | 4 | 47 | Documento, título, cambios y textos finales |
| Extras y estado de cuenta | 4 | 33 | Cálculo, IVA y documentos |
| Utilidad | 1 | 36 | Costo, proyección y semáforo |
| Estimaciones y compras | 4 | 51 | Deducciones, totales y documentos |
| Facturación | 4 | 58 | Cálculo, claves, XML y hoja |
| Cumplimiento y subcontratos | 3 | 50 | Días hábiles, vencimientos y contratos |
| Operación | 6 | 61 | Bitácora, programa, seguridad, garantías y herramienta |
| Listas y guía | 5 | 42 | Lectura de notas, ayudas y recorrido |
| **Total** | **61** | **984** | |

# 5. Pruebas de aceptación

Las define el Documento 02, §9. La columna **Hoy** indica lo esperado según el código, no una prueba hecha con el cliente.

| ID | Prueba | Respaldo automático | Hoy |
|---|---|---|---|
| PA-01 | Raya contra Excel, con destajos y un anticipo | Nómina en ambas plataformas | No pasaría: el anticipo no se resta (BR-02) |
| PA-02 | Tres días sin señal y reconectar | Sincronización y reintentos | Lista para ejecutar |
| PA-03 | Más de una jornada en el día | Conflictos y regla en la base | Lista para ejecutar |
| PA-04 | Subir sueldo en la semana 3 | – | No pasaría (BR-01) |
| PA-05 | Aislamiento entre empresas | Permisos por rol | Lista para ejecutar |
| PA-06 | El cliente no ve salidas | Permisos por rol | Lista para ejecutar |
| PA-07 | Cotizar 15 partidas en 10 minutos | Documento y catálogo | Lista para ejecutar |
| PA-08 | Bolsa de $10,000 en 40 / 30 / 30 | Reparto exacto | Pasa si los tres cobran por destajo (BR-03) |
| PA-09 | Importar dos veces el mismo archivo | Duplicados | Lista para ejecutar |
| PA-10 | Apagar y prender un módulo | Módulos | Lista para ejecutar |
| PA-11 | Entrar con cada rol | Permisos por rol | Actualizar: la contadora sí edita la caja |
| PA-12 | Mismos números en móvil y web | Paridad | No pasaría en obras con IVA o extras (BR-04) |
| PA-13 | Proyección sin ajustes igual a la raya | Proyección | Lista para ejecutar |
| PA-14 | Tiempos en el teléfono más barato | – | Falta medir |

## 5.1 Pruebas de la Etapa 3

El Documento 02 dejó estas pruebas por definir.

| ID | Prueba | Pasos | Resultado esperado | Cubre |
|---|---|---|---|---|
| PA-15 | Extra completo | Crear, enviar, aprobar desde el portal | Se suma a la cuenta en renglón aparte y ya no se edita | RF-EXT-01 a 04 |
| PA-16 | Estimación con deducciones | Bruto $5,000, amortización 30 %, IVA 16 %, fondo 5 %, 5 al millar | Neto de $3,785 | RF-EST-04 |
| PA-17 | Estimar de más | Pedir más cantidad que la contratada | Se impide y sugiere un extra | RN-23 |
| PA-18 | Compra de punta a punta | Pedir, aprobar, ordenar, recibir una parte, pagar | Faltante correcto y una sola salida de caja | RF-COM-01 a 07 |
| PA-19 | Cierre de bitácora | Editar una entrada de más de 24 horas | Se rechaza y ofrece aclaración | RN-26 |
| PA-20 | Utilidad sin doble conteo | Registrar la raya en caja y revisar el costo | El costo no sube al registrarla | RF-UTL-01 |
| PA-21 | Plazo SIROC | Obra que inicia en lunes | Vence el lunes siguiente | RN-28 |
| PA-22 | Residente | Abrir una obra que no tiene asignada | No la ve ni por enlace directo | RF-ORG-01 |
| PA-23 | Datos de salud | Entrar como supervisor a un incidente | No ve la lesión | RN-31 |
| PA-24 | Visto bueno | Enviar un extra mayor al monto | Queda en espera | RF-ORG-02 |
| PA-25 | Garantía | Reportar con fotos desde el portal | La oficina lo recibe y el cliente ve la respuesta | RF-POS-02 y 03 |
| PA-26 | Paquete del contador | Descargar un mes con cobros facturados | ZIP con Excel, XML y PDF | RF-FIS-07 |
| PA-27 | Pegar nota de material | Pegar el ejemplo del manual | 9 piezas, 2 secciones y estribos correctos | RF-LIS-02 y 04 |
| PA-28 | Cambio de cuenta | Entrar con otra cuenta con cambios pendientes | Se detiene y pregunta | RF-ACC-05 |

## 5.2 Recorrido de pantallas

El 15 de diciembre de 2026 se recorrió la web de la rama principal en un ambiente local: las migraciones reales, sus permisos y los seis meses de datos de demostración (4 obras, 3,655 asistencias y 293 movimientos).

| Recorrido | Resultado |
|---|---|
| 31 pantallas de oficina con el usuario demo | Todas abrieron sin errores |
| Crear una obra, una cotización y una sección | Se guardaron |
| Registro de una empresa nueva, hasta el último paso | Correcto, sin crearla |
| Generar código, crear cuenta de cliente y canjearlo | Correcto con dos clientes |
| Portal: extra y estimación hasta la confirmación | Correcto, sin confirmar |

El servicio de nube se simuló: no se probaron el correo, la subida de archivos ni la descarga de PDF. No hubo conexión con producción.

# 6. Revisión antes de publicar

| Paso | Cómo |
|---|---|
| Pruebas automáticas en verde | `flutter test` y `npm test` |
| Actualizar sobre la versión anterior | Instalar encima y comprobar que los datos siguen |
| Pase de lista en modo avión | Marcar, reconectar y revisar en la web |
| PDF | Cotización, nómina y estado de cuenta |
| Widgets | Guía `docs/VERIFICACION_WIDGETS.md` |
| Roles | Entrar como supervisor, contador y cliente |
| Tema oscuro y texto grande | Revisar que todo se lea |

# 7. Defectos conocidos

| ID | Defecto | Gravedad | Cómo reproducirlo |
|---|---|---|---|
| BR-01 | La raya pasada cambia al subir un sueldo | Alta | Cambia el sueldo y abre una semana anterior |
| BR-02 | La raya no resta anticipos | Alta | No hay dónde capturarlos en Nómina |
| BR-03 | El destajo de quien cobra por día no suma | Alta | Reparte una bolsa a un miembro por día y abre Nómina |
| BR-04 | Pendiente distinto en móvil y web | Media | Obra con IVA y una entrada registrada |
| BR-06 | Filtro activo ilegible en el móvil | Media | Abre Cotizaciones en tema claro y mira «Todos» |
| BR-05 | Cotizaciones pendientes con IVA fijo | Baja | Cotización al 8 % en borrador |

La prueba de contraste no detecta BR-06 porque revisa pares de colores del tema, no el texto de un filtro seleccionado.

# 8. Cobertura pendiente

- Prueba de extremo a extremo con web, móvil y nube reales.
- Medición de tiempos (PA-14) en un teléfono de 2 GB.
- Instalación de la web en iPhone y uso en modo avión.
- Pruebas automáticas de las pantallas web. El recorrido de §5.2 fue guiado y hay que repetirlo en cada versión.

# 9. Cómo ejecutar

Móvil, desde la raíz:

```
flutter pub get
flutter analyze --no-fatal-infos lib
flutter test
```

Web, desde `web/`:

```
npm ci
npx tsc --noEmit
npx eslint .
npm test
```
