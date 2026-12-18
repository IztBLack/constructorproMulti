---
titulo: Mantenimiento y control de versiones
subtitulo: Documento 10 · Historial, pendientes y cómo mantener la documentación
encabezado: Documento 10 — Mantenimiento y versiones
Proyecto: ConstructorPro — sistema de gestión de obras
Versión: 1.0
Fecha: 15 de diciembre de 2026
Corte: App móvil 1.9.0 · web en producción
Elaboró: Equipo de desarrollo
---

# 1. Estado actual

| Pieza | Versión | Situación |
|---|---|---|
| App Android | 1.9.0 (compilación 27) | Publicada el 21 de octubre de 2026 |
| Base local del móvil | Esquema 16 | Incluida en la 1.9.0 |
| Web | Rama principal | En producción |
| Base de datos | Migraciones hasta 0050 | En producción |
| App iOS | Compilación automática | Solo uso propio |

## 1.1 Cambios por integrar

El APK publicado contiene código que todavía no está en la rama principal.

| Solicitud | Contenido | Situación |
|---|---|---|
| [#11](https://github.com/IztBLack/constructorproMulti/pull/11) | Formularios comunes, montos con coma y sincronización | Abierta. Ya publicada en la 1.8.0 |
| [#12](https://github.com/IztBLack/constructorproMulti/pull/12) | Listas de material en móvil y web. Incluye la anterior | Abierta. Ya publicada en la 1.9.0; falta la web |

Integrarlas en ese orden deja la rama principal igual a lo que usan los teléfonos. La [#13](https://github.com/IztBLack/constructorproMulti/pull/13) entró después de que se abrieran, así que conviene actualizar la #12 con la rama principal y repetir las pruebas.

# 2. Historial de versiones

| Versión | Fecha | Cambios principales |
|---|---|---|
| Web | 15 dic 2026 | El pase de lista abre sin señal y no pierde marcas |
| 1.9.0 | 21 oct 2026 | Listas de material: pegar nota, palomear y PDF |
| 1.8.0 | 14 oct 2026 | Formularios iguales. Montos «1,500» ya no se guardan en $0. No se duplica un movimiento al tocar dos veces. La sincronización ya no se salta registros |
| 1.7.1 | 13 oct 2026 | Diez widgets para Android |
| 1.5.2 | 12 oct 2026 | Primeros cuatro widgets y atajos del ícono |
| 1.5.1 | 11 oct 2026 | Cambio de cuenta sin mezclar datos y rediseño de Ajustes |
| 1.5.0 | 7 oct 2026 | Bitácora de obra en el móvil, con fotos y sin señal |
| 1.4.0 | 1 oct 2026 | Módulos por empresa y roles residente, compras y almacén |
| Web | 28 sep 2026 | Extras, utilidad, facturación, compras, estimaciones, programa, cumplimiento, subcontratos, seguridad, garantías y herramienta |
| 1.3.1 | 27 ago 2026 | Párrafo final igual en web y móvil |
| 1.3.0 | 20 ago 2026 | Cliente y proyecto opcionales; subtotal por sección |
| 1.2.1 | 20 ago 2026 | Reporte de errores activado |
| 1.2.0 | 20 ago 2026 | Sueldos en tabla aparte; el contador consulta la nómina |
| 1.1.0 | 17 ago 2026 | Proyección de nómina |
| 1.0.7 | 12 ago 2026 | Orden personalizado y filtros |
| 1.0.6 | 9 ago 2026 | Conflictos de jornada y reintentos |
| 1.0.2 | 5 ago 2026 | Primera versión publicada para descarga |

Las notas completas están en los [releases del repositorio](https://github.com/IztBLack/constructorproMulti/releases).

# 3. Control de migraciones

| Número | Qué hace | Producción |
|---|---|---|
| 0001–0029 | Base del sistema hasta separar los sueldos | Aplicadas |
| 0030 | Deshace la 0029. Solo emergencia | **No aplicada** |
| 0031–0034 | Notas de trato y párrafo final | Aplicadas |
| 0035–0048 | Módulos de constructora, roles y endurecimiento | Aplicadas |
| 0049 | Proyección guardada. Número reservado | Tabla aplicada; archivo en una rama |
| 0050 | Listas de material | Aplicada el 18 de octubre de 2026 |
| 0051 | Siguiente libre | – |

# 4. Pendientes

## 4.1 Correcciones

Salen del Documento 04, §10.

| Orden | Trabajo | Por qué primero |
|---|---|---|
| 1 | Historial de sueldos con fecha de vigencia (BR-01) | Afecta lo que se le paga a la gente |
| 2 | Anticipos y descuentos en la raya (BR-02) | Es una regla central desde la primera entrevista |
| 3 | Destajo para quien cobra por día (BR-03) | Se paga de menos sin aviso |
| 4 | Estado de cuenta del móvil con IVA y extras (BR-04) | Dos números para la misma obra |
| 5 | Filtro seleccionado legible (BR-06) | Cambio chico, muy visible |
| 6 | IVA del indicador de cotizaciones (BR-05 y BR-11) | Cambio chico |

> Los tres primeros cambian cómo se paga. Antes de programarlos, el dueño debe confirmar la regla: qué pasa con los anticipos que no alcanzan a descontarse y si el destajo se suma al día o lo sustituye.

## 4.2 Mejoras

| Trabajo | Estado |
|---|---|
| Requisiciones, avance y seguridad en el móvil | Por planear |
| Despiece de varilla y otras calculadoras de material | Diseñado en `docs/PLAN_LISTAS_MATERIAL.md` |
| Proyección guardada | Hecha en una rama |
| Esquema de pago en el puesto (D-05) | Por hacer |
| Selector de empresa para varias razones sociales | Si un cliente lo pide |
| Movimientos desde notificaciones del banco | Idea |
| Nombre comercial definitivo (D-07) | Elegido, en pausa hasta tener el dominio |

## 4.3 Decisiones del cliente

| ID | Pregunta | Respuesta |
|---|---|---|
| D-01 | ¿El supervisor ve la utilidad? | No |
| D-02 | ¿Qué es el residente? | Supervisor limitado a sus obras |
| D-03 | ¿Se cobran los módulos? | Sin decidir. El diseño lo permite |
| D-04 | ¿Quién valida los formatos del IMSS? | Sin decidir. La app solo recuerda y guarda |
| D-05 | ¿El puesto define semanal o mensual? | Sí, pendiente de construir |
| D-06 | ¿Con qué divisor se pasa a diario? | Año de 52 semanas: 26 días al mes con 6 por semana |
| D-07 | Nombre comercial | En pausa |

# 5. Mantenimiento

## 5.1 Tipos de cambio

| Tipo | Ejemplo | Versión |
|---|---|---|
| Corrección | Un cálculo o un texto equivocado | 1.9.**1** |
| Función nueva | Un módulo o pantalla | 1.**10**.0 |
| Cambio que rompe | Firma nueva o esquema incompatible | **2**.0.0 |

## 5.2 Pasos

1. Anota el problema o la petición.
2. Crea una rama y haz el cambio con su prueba.
3. Abre la solicitud. Deben pasar las pruebas de web y móvil.
4. Revisa, integra y publica en el orden del Documento 08, §5.
5. Agrega el renglón al historial de este documento.
6. Actualiza los documentos que cambien.

## 5.3 Dependencias

Actualiza de una en una y corre todo. `pdf`, `printing` y `archive` están limitadas a propósito (Documento 05, §11.5).

# 6. Mantener esta documentación

Los archivos que se editan son los `.md` de `docs/documentacion`. Word y PDF se generan; no los corrijas a mano, porque se pierden.

| Si cambia… | Actualiza |
|---|---|
| Una función o regla | 04 y 07 |
| La arquitectura o un cálculo | 05 |
| La base de datos | Regenera 06 |
| La forma de publicar | 08 |
| Las pruebas | 09 |
| Una versión | 10 |

```
node docs/documentacion/generar/diccionario.mjs
node docs/documentacion/generar/diagramas.mjs <carpeta con mermaid y puppeteer-core>
python docs/documentacion/generar/construir.py --pdf
```

# 7. Glosario técnico

| Término | Significado |
|---|---|
| APK | Archivo instalable de Android |
| Baja lógica | Marcar un registro como borrado sin eliminarlo |
| Disparador | Regla que la base ejecuta sola al guardar |
| Esquema | Estructura de tablas de una base |
| Migración | Archivo que cambia el esquema |
| Paridad | Que web y móvil den el mismo resultado |
| PWA | Web que se instala como app |
| Release | Versión publicada para descarga |
| RLS | Seguridad por fila: la base decide qué renglones ve cada quien |
| RPC | Función de la base que llama la aplicación |
| UUID | Identificador único que se puede crear sin conexión |
