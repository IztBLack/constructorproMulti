---
titulo: Diccionario de datos
subtitulo: Documento 06 · Base de datos completa
encabezado: Documento 06 — Diccionario de datos
Proyecto: ConstructorPro — sistema de gestión de obras
Versión: 1.0
Fecha: 15 de diciembre de 2026
Corte: Migraciones 0001 a 0050 (app móvil 1.9.0)
Elaboró: Equipo de desarrollo
Base: Documento 03 — Diseño del sistema, §5
---

# 1. Introducción

Describe todas las tablas de la base de datos en la nube: columnas, reglas, permisos, funciones y archivos. Se genera desde el esquema real: se aplican las migraciones en un PostgreSQL de prueba y se lee el resultado.

| Elemento | Cantidad |
|---|---|
| Tablas | 77 |
| Columnas | 1054 |
| Políticas de seguridad (tablas y archivos) | 450 |
| Disparadores | 136 |
| Funciones | 121 |
| Índices | 245 |
| Contenedores de archivos | 9 |

> Producción tiene además la tabla de la proyección guardada (número reservado 0049). Su código sigue en una rama sin integrar, por eso no aparece aquí.

## 1.1 Columnas comunes

Casi todas las tablas de negocio llevan estas columnas. No se repiten en cada ficha.

| Columna | Tipo | Para qué sirve |
|---|---|---|
| `id` | uuid | Identificador. Lo genera el teléfono o el navegador, para poder crear registros sin señal. |
| `empresa_id` | uuid | Empresa dueña del registro. La seguridad filtra por esta columna. |
| `created_at` | entero largo | Cuándo se creó. |
| `updated_at` | entero largo | Última modificación según el dispositivo. Decide qué cambio gana. |
| `server_updated_at` | entero largo | Hora del servidor en que se guardó. Es el marcador de la sincronización. |
| `deleted_at` | entero largo | Fecha de baja. Vacía = vigente. En la operación normal nada se borra físicamente. |

Estas tablas no llevan todas las columnas comunes:

| Tabla | Le faltan |
|---|---|
| `actividad` | `updated_at`, `server_updated_at`, `deleted_at` |
| `cliente_fiscal` | `id` |
| `codigos_vinculacion` | `id`, `created_at`, `updated_at`, `server_updated_at`, `deleted_at` |
| `colaborador_datos_imss` | `id` |
| `colaborador_sueldo` | `id` |
| `cuadrilla_miembro` | `id` |
| `empresa_config` | `id` |
| `empresa_fiscal` | `id` |
| `empresa_margen` | `id` |
| `empresas` | `empresa_id`, `updated_at`, `server_updated_at`, `deleted_at` |
| `intentos_canje` | `id`, `empresa_id`, `created_at`, `updated_at`, `server_updated_at`, `deleted_at` |
| `obra_caja_nota` | `id`, `created_at` |
| `obra_colaborador` | `id` |
| `obra_contrato` | `id` |
| `obra_margen_objetivo` | `id` |
| `usuarios_empresa` | `id`, `updated_at`, `server_updated_at`, `deleted_at` |

## 1.2 Convenciones

- **Fechas:** milisegundos desde 1970 (entero largo). Las fechas de calendario se guardan como la medianoche de la Ciudad de México.
- **Dinero:** pesos mexicanos en decimal. Los cálculos delicados se hacen en centavos enteros.
- **Archivos:** la columna guarda la ruta dentro del contenedor. El archivo se abre con un enlace temporal.
- **Oblig.:** «Sí» significa que la base no acepta el registro sin ese dato. Si tiene valor inicial, se llena solo.

# 2. Tablas por grupo

## 2.1 Empresa, usuarios y acceso

### empresas

Cada negocio que usa el sistema. Todo lo demás cuelga de aquí.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `nombre` | texto | Sí | Nombre |
| `plan` | texto | Sí | Plan contratado. Inicial: free |

### empresa_config

Ajustes de la empresa: IVA, PDF, módulos, perfil de registro y orden de listas. Una fila por empresa.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `iva_porcentaje` | decimal | Sí | Tasa de IVA en %. Inicial: 16 |
| `pdf_config` | json | No | Apariencia de los PDF |
| `ui_orden` | json | Sí | Orden elegido en cada lista |
| `pdf_textos` | json | Sí | Párrafo final por tipo de documento |
| `modulos` | lista de texto | Sí | Módulos prendidos |
| `perfil` | json | No | Respuestas del cuestionario de registro |

**Llave:** empresa_id.

### usuarios_empresa

Qué persona pertenece a qué empresa y con qué rol.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `user_id` | uuid | Sí | Cuenta de usuario. → `users` |
| `rol` | texto | Sí | Rol. Valores: admin, supervisor, colaborador, cliente, contador, residente, compras, almacen. Inicial: colaborador |

**Llave:** user_id, empresa_id. **Disparadores propios:** `exigir_admin_en_empresa`, `usuario_obra_cerrar_al_salir`.

### usuario_obra

Obras asignadas a un residente o a un colaborador, con historial.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `user_id` | uuid | Sí | Cuenta de usuario |
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `asignado_por` | uuid | No | Quién hizo la asignación |
| `desde` | entero largo | Sí | Desde cuándo |
| `hasta` | entero largo | No | Hasta cuándo. Vacía = vigente |

**Disparadores propios:** `usuario_obra_reglas`.

### codigos_vinculacion

Códigos de invitación para personal, socios y clientes.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `code` | texto | Sí | Código de invitación |
| `created_by` | uuid | Sí | Quién lo generó. → `users` |
| `expires_at` | entero largo | Sí | Vencimiento |
| `used_at` | entero largo | No | Cuándo se usó |
| `used_by` | uuid | No | Quién lo usó. → `users` |
| `rol` | texto | Sí | Rol. Valores: admin, supervisor, colaborador, cliente, contador, residente, compras, almacen. Inicial: colaborador |
| `cliente_id` | uuid | No | Cliente registrado. → `clientes` |
| `nombre_invitado` | texto | No | Nombre del invitado |
| `tipo` | texto | Sí | Tipo. Inicial: dispositivo |
| `email_invitado` | texto | No | Correo del socio invitado |

**Llave:** code.

### intentos_canje

Contador de intentos fallidos al canjear códigos. Nadie lo lee directo.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `user_id` | uuid | Sí | Cuenta de usuario. → `users` |
| `intentos_fallidos` | entero | Sí | Intentos fallidos en la ventana. Inicial: 0 |
| `ventana_inicio` | entero largo | Sí | Inicio de la ventana de conteo |
| `bloqueado_hasta` | entero largo | No | Hasta cuándo no puede reintentar |

**Llave:** user_id.

### regla_aprobacion

Desde qué monto una operación necesita visto bueno y de quién.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `tipo` | texto | Sí | Tipo. Valores: COMPRA, ESTIMACION, EXTRA, PAGO_SUBCONTRATO |
| `monto_minimo` | decimal | Sí | Monto desde el que aplica |
| `rol_aprobador` | texto | Sí | Quién da el visto bueno. Valores: admin, contador. Inicial: admin |
| `activa` | sí/no | Sí | Si está activa. Inicial: sí |
| `notas` | texto | Sí | Notas |

### aprobacion

Solicitudes de visto bueno y su resolución.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `tipo` | texto | Sí | Tipo. Valores: COMPRA, ESTIMACION, EXTRA, PAGO_SUBCONTRATO |
| `objeto_id` | uuid | Sí | Operación que espera visto bueno |
| `obra_id` | uuid | No | Obra. → `obras` |
| `monto` | decimal | Sí | Monto en pesos |
| `rol_aprobador` | texto | Sí | Quién da el visto bueno. Valores: admin, contador |
| `estado` | texto | Sí | Estado. Valores: PENDIENTE, APROBADA, RECHAZADA. Inicial: PENDIENTE |
| `solicitado_por` | uuid | No | Quién lo pidió |
| `solicitado_nombre` | texto | Sí | Nombre de quien lo pidió |
| `solicitado_en` | entero largo | Sí | Cuándo se pidió |
| `decidido_por` | uuid | No | Quién decidió |
| `decidido_nombre` | texto | No | Nombre de quien decidió |
| `decidido_en` | entero largo | No | Cuándo se decidió |
| `motivo` | texto | No | Motivo |

### actividad

Registro de auditoría: quién creó, cambió o borró qué. No se edita ni se vacía.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `user_id` | uuid | No | Cuenta de usuario |
| `usuario_nombre` | texto | Sí | Nombre de quien lo hizo |
| `usuario_rol` | texto | No | Rol de quien lo hizo |
| `tabla` | texto | Sí | Tabla afectada |
| `registro_id` | texto | No | Registro afectado |
| `obra_id` | uuid | No | Obra |
| `accion` | texto | Sí | Qué se hizo. Valores: CREAR, EDITAR, BORRAR, RESTAURAR, ELIMINAR |
| `cambios` | lista de texto | No | Campos que cambiaron |
| `resumen` | texto | No | Texto corto de lo ocurrido |

**Disparadores propios:** `actividad_inmutable`, `actividad_sin_truncate`.

## 2.2 Obras y clientes

### clientes

Clientes de la empresa y su cuenta del portal.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `nombre` | texto | Sí | Nombre |
| `email` | texto | Sí | Correo |
| `telefono` | texto | Sí | Teléfono |
| `user_id` | uuid | No | Cuenta de usuario. → `users` |

### obras

Obras, con su cliente, ubicación, avance y estado.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `nombre` | texto | Sí | Nombre |
| `cliente` | texto | Sí | Nombre del cliente en texto libre |
| `ubicacion` | texto | Sí | Ubicación |
| `fecha_inicio` | entero largo | Sí | Fecha de inicio |
| `activa` | sí/no | Sí | Si está activa. Inicial: sí |
| `cotizacion_origen_id` | uuid | No | Cotización de la que nació la obra |
| `pdf_config_json` | texto | No | Apariencia del PDF de este registro |
| `cliente_id` | uuid | No | Cliente registrado. → `clientes` |
| `avance` | entero corto | Sí | Avance a mano, de 0 a 100. Inicial: 0 |
| `orden` | entero largo | Sí | Posición en la lista. Inicial: 0 |
| `texto_final` | texto | No | Párrafo final del PDF. Vacío = el de la empresa |

### obra_presupuesto

Partidas del presupuesto de la obra. Base del estado de cuenta, del avance y de las estimaciones.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `concepto` | texto | Sí | Concepto |
| `unidad` | texto | Sí | Unidad |
| `cantidad` | decimal | Sí | Cantidad. Inicial: 1 |
| `precio_unitario` | decimal | Sí | Precio unitario sin IVA. Inicial: 0 |
| `orden` | entero | Sí | Posición en la lista. Inicial: 0 |
| `seccion` | texto | No | Sección |
| `clave_sat` | texto | No | Clave de producto o servicio del SAT |
| `unidad_sat` | texto | No | Clave de unidad del SAT |

### obra_caja_nota

Nota de conciliación de la caja. Una por obra.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `nota` | texto | Sí | Nota |

**Llave:** obra_id.

## 2.3 Equipo, cuadrillas y asistencia

### puestos

Puestos con su salario por día de referencia.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `nombre` | texto | Sí | Nombre |
| `salario_dia_default` | decimal | Sí | Salario por día. Inicial: 0 |
| `orden` | entero largo | Sí | Posición en la lista. Inicial: 0 |

### colaboradores

Personas que trabajan en las obras.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `nombre` | texto | Sí | Nombre |
| `puesto_id` | uuid | Sí | Puesto. → `puestos` |
| `tipo_pago` | texto | Sí | Por día o por destajo |
| `telefono` | texto | Sí | Teléfono |
| `contacto_nombre` | texto | Sí | Contacto de emergencia |
| `contacto_telefono` | texto | Sí | Teléfono del contacto |
| `contacto_parentesco` | texto | Sí | Parentesco del contacto |
| `activo` | sí/no | Sí | Si está activo. Inicial: sí |
| `orden` | entero largo | Sí | Posición en la lista. Inicial: 0 |

### colaborador_sueldo

Sueldo vigente de cada persona. Va aparte para que la seguridad por fila lo oculte a quien no debe verlo. Una fila por persona: no guarda historial.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `colaborador_id` | uuid | Sí | Persona. → `colaboradores` |
| `salario_personalizado` | decimal | No | Salario diario que usa la nómina |
| `periodo_pago` | texto | Sí | Cada cuánto se le paga. Valores: SEMANAL, QUINCENAL, MENSUAL. Inicial: MENSUAL |
| `salario_periodo` | decimal | No | Sueldo del periodo |
| `dias_semana` | entero | Sí | Días de trabajo por semana. Inicial: 6 |

**Llave:** colaborador_id.

### obra_colaborador

Asignación de personas a obras, con fechas.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `colaborador_id` | uuid | Sí | Persona. → `colaboradores` |
| `fecha_ingreso` | entero largo | Sí | Desde cuándo |
| `fecha_salida` | entero largo | No | Hasta cuándo. Vacía = vigente |
| `salario_dia_override` | decimal | No | Salario especial en esa obra. Reservado: la nómina no lo usa |

**Llave:** obra_id, colaborador_id.

### cuadrillas

Cuadrillas con su especialidad y su cabo.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `nombre` | texto | Sí | Nombre |
| `especialidad` | texto | Sí | Especialidad. Inicial: MIXTA |
| `jefe_colaborador_id` | uuid | No | Cabo de la cuadrilla. → `colaboradores` |
| `activa` | sí/no | Sí | Si está activa. Inicial: sí |
| `orden` | entero largo | Sí | Posición en la lista. Inicial: 0 |

### cuadrilla_miembro

Miembros de cada cuadrilla, con historial.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `cuadrilla_id` | uuid | Sí | Cuadrilla. → `cuadrillas` |
| `colaborador_id` | uuid | Sí | Persona. → `colaboradores` |
| `fecha_ingreso` | entero largo | Sí | Desde cuándo |
| `fecha_salida` | entero largo | No | Hasta cuándo. Vacía = vigente |
| `orden` | entero largo | Sí | Posición en la lista. Inicial: 0 |

**Llave:** cuadrilla_id, colaborador_id.

### asignacion_cuadrilla_obra

Obras en las que trabaja cada cuadrilla.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `cuadrilla_id` | uuid | Sí | Cuadrilla. → `cuadrillas` |
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `fecha_inicio` | entero largo | Sí | Fecha de inicio |
| `fecha_fin` | entero largo | No | Fecha de fin |
| `fase` | texto | Sí | Fase de la obra |

### asistencias

Pase de lista: fracción de jornada por persona, obra y día.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `colaborador_id` | uuid | Sí | Persona. → `colaboradores` |
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `fecha` | entero largo | Sí | Fecha |
| `fraccion` | decimal | Sí | Parte de la jornada: 0.5, 0.75 o 1. Sin registro o en 0 es falta |
| `cuadrilla_id` | uuid | No | Cuadrilla. → `cuadrillas` |

**No se repite:** colaborador_id, obra_id, fecha. **Disparadores propios:** `asistencia_max_un_dia`.

### destajos

Pagos por trabajo terminado.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `colaborador_id` | uuid | Sí | Persona. → `colaboradores` |
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `fecha` | entero largo | Sí | Fecha |
| `concepto` | texto | Sí | Concepto |
| `monto` | decimal | Sí | Monto en pesos |
| `cuadrilla_id` | uuid | No | Cuadrilla. → `cuadrillas` |

## 2.4 Cotizaciones y catálogo

### cotizaciones

Cotizaciones con su estado, IVA y descuento.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `cliente` | texto | Sí | Nombre del cliente en texto libre |
| `nombre_proyecto` | texto | Sí | Nombre del proyecto |
| `ubicacion` | texto | Sí | Ubicación |
| `fecha` | entero largo | Sí | Fecha |
| `estado` | texto | Sí | Estado. Inicial: BORRADOR |
| `iva_enabled` | sí/no | Sí | Si lleva IVA. Inicial: sí |
| `descuento` | decimal | Sí | Descuento en %. Inicial: 0 |
| `notas` | texto | Sí | Notas |
| `obra_id` | uuid | No | Obra |
| `pdf_config_json` | texto | No | Apariencia del PDF de este registro |
| `cliente_id` | uuid | No | Cliente registrado. → `clientes` |
| `aprobado_snapshot_json` | texto | No | Copia fija de lo que aceptó el cliente |
| `iva_porcentaje` | decimal | Sí | Tasa de IVA en %. Inicial: 16 |
| `orden` | entero largo | Sí | Posición en la lista. Inicial: 0 |
| `texto_final` | texto | No | Párrafo final del PDF. Vacío = el de la empresa |

### secciones

Secciones de una cotización.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `cotizacion_id` | uuid | Sí | Cotización. → `cotizaciones` |
| `nombre` | texto | Sí | Nombre |
| `orden` | entero | Sí | Posición en la lista. Inicial: 0 |

### partidas

Conceptos de cada sección.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `seccion_id` | uuid | Sí | Sección. → `secciones` |
| `clave` | texto | Sí | Clave o número de inventario |
| `descripcion` | texto | Sí | Descripción |
| `unidad` | texto | Sí | Unidad |
| `cantidad` | decimal | Sí | Cantidad |
| `precio_unitario` | decimal | Sí | Precio unitario sin IVA |
| `orden` | entero | Sí | Posición en la lista. Inicial: 0 |
| `clave_sat` | texto | No | Clave de producto o servicio del SAT |
| `unidad_sat` | texto | No | Clave de unidad del SAT |

### pagos

Pagos y abonos registrados en la cotización.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `cotizacion_id` | uuid | Sí | Cotización. → `cotizaciones` |
| `fecha` | entero largo | Sí | Fecha |
| `monto` | decimal | Sí | Monto en pesos |
| `metodo` | texto | Sí | Método de pago |
| `concepto` | texto | Sí | Concepto |
| `referencia` | texto | No | Referencia |

### archivos_cotizacion

Fotos y planos adjuntos a la cotización.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `cotizacion_id` | uuid | Sí | Cotización. → `cotizaciones` |
| `tipo` | texto | Sí | Tipo |
| `nombre` | texto | Sí | Nombre |
| `uri` | texto | Sí | Ruta del archivo |
| `fecha_agregado` | entero largo | Sí | Cuándo se agregó |

### catalogo_conceptos

Catálogo de conceptos para cotizar (239 de fábrica más los propios).

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `clave` | texto | Sí | Clave o número de inventario |
| `descripcion` | texto | Sí | Descripción |
| `unidad` | texto | Sí | Unidad |
| `precio_unitario_default` | decimal | Sí | Precio sugerido. Inicial: 0 |
| `categoria` | texto | Sí | Categoría en texto libre |
| `es_personalizado` | sí/no | Sí | Si lo agregó la empresa. Inicial: no |
| `orden` | entero largo | Sí | Posición en la lista. Inicial: 0 |
| `clave_sat` | texto | No | Clave de producto o servicio del SAT |
| `unidad_sat` | texto | No | Clave de unidad del SAT |

## 2.5 Caja y tratos

### movimientos

Entradas y salidas de dinero de cada obra.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `fecha` | entero largo | Sí | Fecha |
| `tipo` | texto | Sí | Tipo |
| `categoria` | texto | Sí | Categoría en texto libre |
| `concepto` | texto | Sí | Concepto |
| `monto` | decimal | Sí | Monto en pesos |
| `metodo_pago` | texto | Sí | Método de pago |
| `referencia` | texto | Sí | Referencia |
| `nomina_id` | uuid | No | Nómina que originó la salida |
| `cotizacion_id` | uuid | No | Cotización |
| `seccion_id` | uuid | No | Sección |
| `partida_id` | uuid | No | Partida |
| `nombre` | texto | Sí | Nombre |
| `comprobante_uri` | texto | No | Archivo del comprobante |
| `categoria_costo` | texto | No | Tipo de gasto para la utilidad. Valores: MANO_OBRA, MATERIAL, SUBCONTRATO, INDIRECTO, OTRO |

**Disparadores propios:** `_movimiento_espejo_pago_proveedor`, `_movimiento_ligado_campo`.

### nota_obra

Nota de trato con un maestro o socio.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `destinatario` | texto | Sí | A nombre de quién va |
| `colaborador_id` | uuid | No | Persona. → `colaboradores` |
| `titulo` | texto | Sí | Título |
| `fecha` | entero largo | Sí | Fecha |
| `estado` | texto | Sí | Estado. Valores: ABIERTA, LIQUIDADA. Inicial: ABIERTA |
| `total_override` | decimal | No | Total fijado a mano |
| `saldo_override` | decimal | No | Saldo fijado a mano |
| `notas` | texto | Sí | Notas |
| `orden` | entero largo | Sí | Posición en la lista. Inicial: 0 |
| `texto_final` | texto | No | Párrafo final del PDF. Vacío = el de la empresa |
| `mostrar_para` | sí/no | Sí | Si el PDF imprime «Para» en blanco. Inicial: sí |

### nota_obra_renglon

Renglones de la nota: concepto, deducción, pago o texto.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `nota_id` | uuid | Sí | Nota de trato. → `nota_obra` |
| `tipo` | texto | Sí | Tipo. Valores: CONCEPTO, DEDUCCION, PAGO, TEXTO. Inicial: CONCEPTO |
| `etiqueta` | texto | Sí | Texto del renglón |
| `monto` | decimal | No | Monto en pesos |
| `monto_base` | decimal | No | Importe antes del porcentaje |
| `porcentaje` | decimal | No | Porcentaje |
| `texto` | texto | Sí | Texto |
| `fecha` | entero largo | No | Fecha |
| `orden` | entero largo | Sí | Posición en la lista. Inicial: 0 |
| `mostrar_porcentaje` | sí/no | Sí | Si el PDF enseña la cuenta. Inicial: no |

## 2.6 Extras y utilidad

### orden_cambio

Extras que pide el cliente. Al enviarse quedan congelados.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `folio` | entero | Sí | Folio. Inicial: 0 |
| `titulo` | texto | Sí | Título |
| `motivo` | texto | Sí | Motivo |
| `fecha` | entero largo | Sí | Fecha |
| `estado` | texto | Sí | Estado. Valores: BORRADOR, ENVIADA, APROBADA, RECHAZADA, CANCELADA. Inicial: BORRADOR |
| `foto_uri` | texto | No | Foto del extra |
| `texto_final` | texto | No | Párrafo final del PDF. Vacío = el de la empresa |
| `snapshot_json` | json | No | Copia fija de lo enviado |
| `total_enviado` | decimal | No | Total congelado al enviar |
| `enviado_at` | entero largo | No | Cuándo se envió |
| `enviado_por` | uuid | No | Quién envió |
| `respondido_at` | entero largo | No | Cuándo se respondió |
| `respondido_por` | uuid | No | Quién respondió |
| `respondido_nombre` | texto | No | Nombre de quien respondió |
| `motivo_rechazo` | texto | No | Por qué se rechazó |
| `cancelado_at` | entero largo | No | Cuándo se canceló |
| `cancelado_por` | uuid | No | Quién canceló |

**No se repite:** obra_id, folio. **Disparadores propios:** `_evidencia_no_se_borra`, `_orden_cambio_folio`, `_orden_cambio_guarda`.

### orden_cambio_renglon

Conceptos de cada extra.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `orden_cambio_id` | uuid | Sí | Extra. → `orden_cambio` |
| `concepto` | texto | Sí | Concepto |
| `unidad` | texto | Sí | Unidad |
| `cantidad` | decimal | Sí | Cantidad. Inicial: 1 |
| `precio_unitario` | decimal | Sí | Precio unitario sin IVA. Inicial: 0 |
| `orden` | entero largo | Sí | Posición en la lista. Inicial: 0 |

**Disparadores propios:** `_orden_cambio_renglon_guarda`.

### empresa_margen

Margen objetivo de la empresa.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `margen_objetivo` | decimal | Sí | Margen esperado en %. Inicial: 15 |

**Llave:** empresa_id.

### obra_margen_objetivo

Margen objetivo propio de una obra.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `margen_objetivo` | decimal | Sí | Margen esperado en % |

**Llave:** obra_id.

## 2.7 Datos para facturar

### empresa_fiscal

Datos fiscales de la empresa (emisor).

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `rfc` | texto | No | RFC |
| `razon_social` | texto | No | Razón social |
| `regimen` | texto | No | Régimen fiscal |
| `cp_fiscal` | texto | No | Código postal fiscal |

**Llave:** empresa_id.

### cliente_fiscal

Datos fiscales del cliente (receptor).

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `cliente_id` | uuid | Sí | Cliente registrado. → `clientes` |
| `rfc` | texto | No | RFC |
| `razon_social` | texto | No | Razón social |
| `regimen` | texto | No | Régimen fiscal |
| `cp_fiscal` | texto | No | Código postal fiscal |
| `uso_cfdi` | texto | No | Uso del CFDI |
| `correo_factura` | texto | No | Correo para la factura |
| `constancia_path` | texto | No | Constancia de situación fiscal |
| `fiscales_confirmados_at` | entero largo | No | Cuándo los confirmó el cliente |
| `fiscales_confirmados_por` | uuid | No | Quién los confirmó |

**Llave:** cliente_id. **Disparadores propios:** `_cliente_fiscal_confirmacion`.

### cobro_fiscal

Estado de facturación de cada cobro y sus archivos.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `pago_id` | uuid | No | Pago de cotización |
| `movimiento_id` | uuid | No | Movimiento de caja |
| `estado` | texto | Sí | Estado. Valores: por_facturar, facturado, no_requiere. Inicial: por_facturar |
| `metodo_pago` | texto | No | Método de pago. Valores: PUE, PPD |
| `forma_pago` | texto | No | Forma de pago |
| `uso_cfdi` | texto | No | Uso del CFDI |
| `iva_modo` | texto | No | Si el cobro ya trae el IVA. Valores: incluido, aparte, sin_iva |
| `ret_isr_pct` | decimal | No | Retención de ISR en % |
| `ret_iva_pct` | decimal | No | Retención de IVA en % |
| `uuid` | texto | No | Folio fiscal |
| `fecha_factura` | entero largo | No | Fecha de la factura |
| `total_factura` | decimal | No | Total de la factura |
| `xml_path` | texto | No | XML de la factura |
| `pdf_path` | texto | No | PDF de la factura |
| `parcialidad` | entero | No | Número de parcialidad |
| `complemento_uuid` | texto | No | Folio fiscal del complemento |
| `complemento_fecha` | entero largo | No | Fecha del complemento de pago |
| `complemento_xml_path` | texto | No | XML del complemento |
| `notas` | texto | Sí | Notas |
| `estimacion_id` | uuid | No | Estimación. → `estimaciones` |

## 2.8 Compras y material

### proveedores

Proveedores y sus días de crédito.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `nombre` | texto | Sí | Nombre |
| `rfc` | texto | No | RFC |
| `contacto` | texto | Sí | Persona de contacto |
| `telefono` | texto | Sí | Teléfono |
| `correo` | texto | Sí | Correo |
| `dias_credito` | entero | Sí | Días de crédito. Inicial: 0 |
| `notas` | texto | Sí | Notas |

### materiales

Catálogo de materiales con su último precio.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `nombre` | texto | Sí | Nombre |
| `unidad` | texto | Sí | Unidad. Inicial: pza |
| `ultimo_precio` | decimal | No | Último precio sin IVA |
| `proveedor_id` | uuid | No | Proveedor. → `proveedores` |
| `clave_sat` | texto | No | Clave de producto o servicio del SAT |
| `unidad_sat` | texto | No | Clave de unidad del SAT |
| `notas` | texto | Sí | Notas |

### requisiciones

Pedidos de material hechos desde la obra.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `folio` | entero | Sí | Folio. Inicial: 0 |
| `estado` | texto | Sí | Estado. Valores: PENDIENTE, APROBADA, RECHAZADA, COMPRADA, PARCIAL. Inicial: PENDIENTE |
| `para_cuando` | entero largo | No | Para cuándo se necesita |
| `notas` | texto | Sí | Notas |
| `pedido_por` | uuid | No | Quién pidió |
| `pedido_por_nombre` | texto | Sí | Nombre de quien pidió |
| `decidido_por` | uuid | No | Quién decidió |
| `decidido_at` | entero largo | No | Cuándo se decidió |
| `motivo_rechazo` | texto | No | Por qué se rechazó |

**No se repite:** empresa_id, folio. **Disparadores propios:** `_requisicion_folio`, `_requisicion_guarda`.

### requisicion_renglon

Materiales de cada requisición.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `requisicion_id` | uuid | Sí | Requisición. → `requisiciones` |
| `material_id` | uuid | No | Material. → `materiales` |
| `descripcion` | texto | Sí | Descripción |
| `unidad` | texto | Sí | Unidad |
| `cantidad` | decimal | Sí | Cantidad |
| `notas` | texto | Sí | Notas |
| `orden` | entero largo | Sí | Posición en la lista. Inicial: 0 |

**Disparadores propios:** `_requisicion_renglon_guarda`.

### ordenes_compra

Órdenes de compra y la factura del proveedor.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `proveedor_id` | uuid | Sí | Proveedor. → `proveedores` |
| `folio` | entero | Sí | Folio. Inicial: 0 |
| `fecha` | entero largo | Sí | Fecha |
| `estado` | texto | Sí | Estado. Valores: BORRADOR, EMITIDA, PARCIAL, RECIBIDA, CANCELADA. Inicial: BORRADOR |
| `iva_pct` | decimal | Sí | Tasa de IVA en %. Inicial: 16 |
| `condiciones` | texto | Sí | Condiciones de la compra |
| `dias_credito` | entero | Sí | Días de crédito. Inicial: 0 |
| `fecha_entrega` | entero largo | No | Para cuándo se necesita |
| `notas` | texto | Sí | Notas |
| `texto_final` | texto | No | Párrafo final del PDF. Vacío = el de la empresa |
| `subtotal` | decimal | No | Subtotal |
| `iva` | decimal | No | Importe del IVA |
| `total` | decimal | No | Total |
| `emitida_at` | entero largo | No | Cuándo se emitió |
| `emitida_por` | uuid | No | Quién la emitió |
| `cancelada_at` | entero largo | No | Cuándo se canceló |
| `cancelada_por` | uuid | No | Quién canceló |
| `factura_uuid` | texto | No | Folio fiscal |
| `factura_rfc` | texto | No | RFC del proveedor en la factura |
| `factura_total` | decimal | No | Total de la factura |
| `factura_iva` | decimal | No | IVA de la factura |
| `factura_fecha` | entero largo | No | Fecha de la factura |
| `factura_xml_path` | texto | No | XML de la factura |
| `factura_pdf_path` | texto | No | PDF de la factura |
| `factura_resumen` | json | No | Conceptos leídos del XML |

**No se repite:** empresa_id, folio. **Disparadores propios:** `_oc_recalcular_req`, `_evidencia_no_se_borra`, `_orden_compra_folio`, `_orden_compra_guarda`.

### orden_compra_renglon

Materiales de cada orden.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `orden_compra_id` | uuid | Sí | Orden de compra. → `ordenes_compra` |
| `requisicion_renglon_id` | uuid | No | Renglón de la requisición. → `requisicion_renglon` |
| `material_id` | uuid | No | Material. → `materiales` |
| `descripcion` | texto | Sí | Descripción |
| `unidad` | texto | Sí | Unidad |
| `cantidad` | decimal | Sí | Cantidad |
| `precio_unitario` | decimal | Sí | Precio unitario sin IVA. Inicial: 0 |
| `orden` | entero largo | Sí | Posición en la lista. Inicial: 0 |

**Disparadores propios:** `_oc_renglon_recalcular_req`, `_orden_compra_renglon_guarda`.

### recepciones

Entregas recibidas en obra, con su remisión.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `orden_compra_id` | uuid | Sí | Orden de compra. → `ordenes_compra` |
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `fecha` | entero largo | Sí | Fecha |
| `remision_uri` | texto | No | Foto de la remisión |
| `notas` | texto | Sí | Notas |
| `recibido_por` | uuid | No | Quién recibió |
| `recibido_por_nombre` | texto | Sí | Nombre de quien recibió |

**Disparadores propios:** `_evidencia_no_se_borra`, `_recepcion_recalcular`, `_recepcion_sellos`.

### recepcion_renglon

Cantidades recibidas por renglón.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `recepcion_id` | uuid | Sí | Recepción. → `recepciones` |
| `orden_compra_renglon_id` | uuid | Sí | Renglón de la orden. → `orden_compra_renglon` |
| `cantidad_recibida` | decimal | Sí | Cantidad que llegó |
| `notas` | texto | Sí | Notas |

**Disparadores propios:** `_recepcion_renglon_guarda`, `_recepcion_renglon_recalcular`.

### material_movimiento

Consumos, traspasos y ajustes de existencias.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `material_id` | uuid | Sí | Material. → `materiales` |
| `tipo` | texto | Sí | Tipo. Valores: CONSUMO, TRASPASO, AJUSTE |
| `cantidad` | decimal | Sí | Cantidad |
| `obra_destino_id` | uuid | No | Obra que recibe el traspaso. → `obras` |
| `fecha` | entero largo | Sí | Fecha |
| `notas` | texto | Sí | Notas |
| `registrado_por` | uuid | No | Quién registró |

**Disparadores propios:** `_material_movimiento_sellos`.

### pagos_proveedor

Pagos de órdenes de compra. Cada uno crea su salida de caja.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `orden_compra_id` | uuid | Sí | Orden de compra. → `ordenes_compra` |
| `proveedor_id` | uuid | Sí | Proveedor. → `proveedores` |
| `monto` | decimal | Sí | Monto en pesos |
| `fecha` | entero largo | Sí | Fecha |
| `metodo_pago` | texto | Sí | Método de pago. Inicial: TRANSFERENCIA |
| `referencia` | texto | Sí | Referencia |
| `notas` | texto | Sí | Notas |
| `movimiento_id` | uuid | Sí | Movimiento de caja |
| `pagado_por` | uuid | No | Quién registró el pago |

## 2.9 Avance y estimaciones

### obra_contrato

Condiciones del contrato: anticipo, amortización, fondo de garantía e IVA.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `anticipo_monto` | numeric(14,2) | Sí | Anticipo recibido. Inicial: 0 |
| `anticipo_movimiento_id` | uuid | No | Entrada de caja del anticipo. → `movimientos` |
| `amortizacion_pct` | numeric(7,4) | Sí | % del bruto que se descuenta del anticipo. Inicial: 0 |
| `fondo_garantia_pct` | numeric(7,4) | Sí | % de fondo de garantía. Inicial: 0 |
| `iva_pct` | numeric(7,4) | Sí | Tasa de IVA en %. Inicial: 0 |
| `notas` | texto | Sí | Notas |

**Llave:** obra_id.

### obra_retencion

Otras retenciones que se aplican a cada estimación.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `concepto` | texto | Sí | Concepto |
| `tipo` | texto | Sí | Tipo. Valores: PORCENTAJE, MONTO. Inicial: PORCENTAJE |
| `valor` | numeric(14,4) | Sí | Porcentaje o monto |
| `orden` | entero | Sí | Posición en la lista. Inicial: 0 |

### avance_partida

Lo ejecutado por partida, capturado en campo.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `presupuesto_id` | uuid | No | Partida del presupuesto. → `obra_presupuesto` |
| `orden_cambio_renglon_id` | uuid | No | Renglón del extra. → `orden_cambio_renglon` |
| `fecha` | entero largo | Sí | Fecha |
| `cantidad` | numeric(14,4) | Sí | Cantidad |
| `nota` | texto | Sí | Nota |
| `capturo_id` | uuid | No | Usuario que capturó |
| `capturo_nombre` | texto | Sí | Nombre de quien capturó |

**Disparadores propios:** `_avance_partida_no_borrar`, `_avance_partida_guarda`.

### estimaciones

Cobros por avance con sus deducciones calculadas.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `folio` | entero | Sí | Folio. Inicial: 0 |
| `periodo_inicio` | entero largo | Sí | Inicio del periodo |
| `periodo_fin` | entero largo | Sí | Fin del periodo |
| `estado` | texto | Sí | Estado. Valores: BORRADOR, ENVIADA, AUTORIZADA, RECHAZADA, COBRADA. Inicial: BORRADOR |
| `es_finiquito` | sí/no | Sí | Si es la última estimación. Inicial: no |
| `notas` | texto | Sí | Notas |
| `texto_final` | texto | No | Párrafo final del PDF. Vacío = el de la empresa |
| `importe_bruto` | numeric(14,2) | Sí | Importe de lo ejecutado. Inicial: 0 |
| `amortizacion` | numeric(14,2) | Sí | Parte del anticipo descontada. Inicial: 0 |
| `subtotal` | numeric(14,2) | Sí | Subtotal. Inicial: 0 |
| `iva_pct` | numeric(7,4) | Sí | Tasa de IVA en %. Inicial: 0 |
| `iva` | numeric(14,2) | Sí | Importe del IVA. Inicial: 0 |
| `total` | numeric(14,2) | Sí | Total. Inicial: 0 |
| `fondo_garantia_pct` | numeric(7,4) | Sí | % de fondo de garantía. Inicial: 0 |
| `fondo_garantia` | numeric(14,2) | Sí | Importe retenido como garantía. Inicial: 0 |
| `retenciones` | json | Sí | Retenciones aplicadas. Inicial: [] |
| `retenciones_total` | numeric(14,2) | Sí | Suma de retenciones. Inicial: 0 |
| `neto` | numeric(14,2) | Sí | Lo que paga el cliente. Inicial: 0 |
| `snapshot_json` | json | No | Copia fija de lo enviado |
| `enviado_at` | entero largo | No | Cuándo se envió |
| `enviado_por` | uuid | No | Quién envió |
| `respondido_at` | entero largo | No | Cuándo se respondió |
| `respondido_por` | uuid | No | Quién respondió |
| `respondido_nombre` | texto | No | Nombre de quien respondió |
| `respuesta_origen` | texto | No | Si respondió el portal o la oficina. Valores: PORTAL, OFICINA |
| `motivo_rechazo` | texto | No | Por qué se rechazó |
| `cobrado_at` | entero largo | No | Cuándo se marcó cobrada |
| `cobrado_por` | uuid | No | Quién la marcó cobrada |
| `movimiento_id` | uuid | No | Movimiento de caja. → `movimientos` |

**No se repite:** obra_id, folio. **Disparadores propios:** `_evidencia_no_se_borra`, `_estimacion_folio`, `_estimacion_guarda`.

### estimacion_renglon

Cantidades de cada partida en la estimación.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `estimacion_id` | uuid | Sí | Estimación. → `estimaciones` |
| `presupuesto_id` | uuid | No | Partida del presupuesto. → `obra_presupuesto` |
| `orden_cambio_renglon_id` | uuid | No | Renglón del extra. → `orden_cambio_renglon` |
| `concepto` | texto | Sí | Concepto |
| `unidad` | texto | Sí | Unidad |
| `seccion` | texto | No | Sección |
| `cantidad` | numeric(14,4) | Sí | Cantidad |
| `precio_unitario` | numeric(16,4) | Sí | Precio unitario sin IVA |
| `importe` | numeric(14,2) | No | Importe |
| `orden` | entero | Sí | Posición en la lista. Inicial: 0 |

**Disparadores propios:** `_estimacion_renglon_guarda`.

## 2.10 Bitácora y programa

### bitacora_entrada

Entradas diarias de la bitácora. Se cierran 24 horas después de llegar al servidor.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `fecha` | entero largo | Sí | Fecha |
| `tipo` | texto | Sí | Tipo. Valores: AVANCE, INCIDENCIA, INSTRUCCION, VISITA, CLIMA, OTRO. Inicial: AVANCE |
| `texto` | texto | Sí | Texto |
| `clima` | texto | Sí | Clima del día. Valores: (vacío), SOLEADO, NUBLADO, LLUVIA, TORMENTA, CALOR, FRIO, VIENTO |
| `personal_presente` | entero | No | Cuántas personas estuvieron |
| `personal_nombres` | lista de texto | Sí | Nombres de quienes estuvieron |
| `visible_cliente` | sí/no | Sí | Si el cliente la ve en su portal. Inicial: no |
| `autor_id` | uuid | No | Usuario que escribió |
| `autor_nombre` | texto | Sí | Nombre de quien escribió |
| `registrada_en` | entero largo | Sí | Hora del servidor en que se registró. Inicial: 0 |

**Disparadores propios:** `_evidencia_no_se_borra`, `bitacora_entrada_sellar`.

### bitacora_foto

Fotos de cada entrada.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `entrada_id` | uuid | Sí | Entrada de bitácora. → `bitacora_entrada` |
| `path` | texto | Sí | Ruta del archivo |
| `mime` | texto | Sí | Tipo de archivo. Valores: image/jpeg, image/png, image/webp. Inicial: image/jpeg |
| `bytes` | entero | No | Tamaño del archivo |
| `orden` | entero | Sí | Posición en la lista. Inicial: 0 |

**No se repite:** path. **Disparadores propios:** `bitacora_foto_reglas`.

### bitacora_aclaracion

Aclaraciones a una entrada. No se editan ni se borran.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `entrada_id` | uuid | Sí | Entrada de bitácora. → `bitacora_entrada` |
| `texto` | texto | Sí | Texto |
| `autor_id` | uuid | No | Usuario que escribió |
| `autor_nombre` | texto | Sí | Nombre de quien escribió |
| `registrada_en` | entero largo | Sí | Hora del servidor en que se registró. Inicial: 0 |

**Disparadores propios:** `_evidencia_no_se_borra`, `bitacora_aclaracion_sellar`.

### programa_partida

Fechas de inicio y fin por partida.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `presupuesto_id` | uuid | No | Partida del presupuesto. → `obra_presupuesto` |
| `seccion` | texto | No | Sección |
| `concepto` | texto | Sí | Concepto |
| `fecha_inicio` | entero largo | Sí | Fecha de inicio |
| `fecha_fin` | entero largo | Sí | Fecha de fin |
| `terminada` | sí/no | Sí | Si ya se terminó. Inicial: no |
| `orden` | entero | Sí | Posición en la lista. Inicial: 0 |

## 2.11 Cumplimiento y subcontratos

### obra_siroc

Registro de la obra ante el IMSS.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `fecha_inicio_obra` | entero largo | Sí | Inicio de los trabajos |
| `numero_registro` | texto | Sí | Número de registro SIROC |
| `fecha_registro` | entero largo | No | Fecha del registro |
| `estado` | texto | Sí | Estado. Valores: PENDIENTE, REGISTRADA, SUSPENDIDA, TERMINADA, NO_APLICA. Inicial: PENDIENTE |
| `fecha_terminacion` | entero largo | No | Terminación de los trabajos |
| `aviso_terminacion_at` | entero largo | No | Cuándo se presentó el aviso de terminación |
| `notas` | texto | Sí | Notas |
| `comprobante_path` | texto | No | Archivo del comprobante |

### colaborador_datos_imss

NSS, CURP y RFC de los trabajadores. Datos personales.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `colaborador_id` | uuid | Sí | Persona. → `colaboradores` |
| `nss` | texto | No | Número de seguridad social (dato personal) |
| `curp` | texto | No | CURP (dato personal) |
| `rfc` | texto | No | RFC |
| `documento_path` | texto | No | Documento adjunto |

**Llave:** colaborador_id.

### empresa_repse

Registro REPSE de la empresa.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `folio` | texto | Sí | Folio |
| `fecha_registro` | entero largo | No | Fecha del registro |
| `vigencia_hasta` | entero largo | No | Vigente hasta |
| `notas` | texto | Sí | Notas |
| `comprobante_path` | texto | No | Archivo del comprobante |

### obligacion_periodica

Entregas cuatrimestrales (ICSOE, SISUB) y otras.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `tipo` | texto | Sí | Tipo. Valores: ICSOE, SISUB, OTRA |
| `periodo` | texto | Sí | Periodo, por ejemplo 2026-C2 |
| `descripcion` | texto | Sí | Descripción |
| `fecha_limite` | entero largo | Sí | Fecha límite |
| `entregado_at` | entero largo | No | Cuándo se entregó |
| `notas` | texto | Sí | Notas |
| `comprobante_path` | texto | No | Archivo del comprobante |

### subcontratista

Subcontratistas y sus datos.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `nombre` | texto | Sí | Nombre |
| `rfc` | texto | No | RFC |
| `contacto` | texto | Sí | Persona de contacto |
| `telefono` | texto | Sí | Teléfono |
| `correo` | texto | Sí | Correo |
| `especialidad` | texto | Sí | Especialidad |
| `colaborador_id` | uuid | No | Persona. → `colaboradores` |
| `notas` | texto | Sí | Notas |

### subcontratista_documento

Expediente del subcontratista, con vencimientos.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `subcontratista_id` | uuid | Sí | Subcontratista. → `subcontratista` |
| `tipo` | texto | Sí | Tipo. Valores: REPSE, CONSTANCIA_FISCAL, OPINION_32D, IMSS_OPINION, OTRO |
| `descripcion` | texto | Sí | Descripción |
| `folio` | texto | Sí | Folio |
| `fecha_emision` | entero largo | No | Fecha de emisión |
| `vigencia_hasta` | entero largo | No | Vigente hasta |
| `path` | texto | No | Ruta del archivo |

### subcontrato

Contratos de subcontrato.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `subcontratista_id` | uuid | Sí | Subcontratista. → `subcontratista` |
| `subcontratista_nombre` | texto | Sí | Nombre del subcontratista |
| `nota_obra_id` | uuid | No | Nota de la que nació. → `nota_obra` |
| `alcance` | texto | Sí | Trabajos que incluye el contrato |
| `monto` | decimal | No | Monto en pesos |
| `retencion_pct` | decimal | Sí | % que se retiene. Inicial: 0 |
| `forma_pago` | texto | Sí | Forma de pago |
| `fecha_inicio` | entero largo | No | Fecha de inicio |
| `fecha_fin` | entero largo | No | Fecha de fin |
| `fecha_firma` | entero largo | No | Fecha de firma |
| `estado` | texto | Sí | Estado. Valores: BORRADOR, FIRMADO, TERMINADO, CANCELADO. Inicial: BORRADOR |
| `clausulas` | texto | No | Cláusulas del contrato |
| `texto_final` | texto | No | Párrafo final del PDF. Vacío = el de la empresa |
| `notas` | texto | Sí | Notas |

### subcontrato_renglon

Conceptos del contrato.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `subcontrato_id` | uuid | Sí | Contrato. → `subcontrato` |
| `concepto` | texto | Sí | Concepto |
| `unidad` | texto | Sí | Unidad |
| `cantidad` | decimal | No | Cantidad |
| `precio_unitario` | decimal | No | Precio unitario sin IVA |
| `importe` | decimal | Sí | Importe. Inicial: 0 |
| `orden` | entero largo | Sí | Posición en la lista. Inicial: 0 |

### subcontrato_pago

Pagos al subcontratista con su retención.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `subcontrato_id` | uuid | Sí | Contrato. → `subcontrato` |
| `fecha` | entero largo | Sí | Fecha |
| `monto` | decimal | Sí | Monto en pesos |
| `retencion` | decimal | Sí | Importe retenido. Inicial: 0 |
| `metodo_pago` | texto | Sí | Método de pago |
| `referencia` | texto | Sí | Referencia |
| `notas` | texto | Sí | Notas |
| `movimiento_id` | uuid | No | Movimiento de caja. → `movimientos` |

## 2.12 Seguridad, garantías y herramienta

### seguridad_checklist

Revisión diaria de seguridad de la obra.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `fecha` | entero largo | Sí | Fecha |
| `puntos` | json | Sí | Puntos revisados y su resultado. Inicial: [] |
| `observaciones` | texto | Sí | Observaciones |
| `firmo_nombre` | texto | Sí | Quién firmó la revisión |
| `revisado_por` | uuid | No | Quién revisó |
| `registrada_en` | entero largo | Sí | Hora del servidor en que se registró. Inicial: 0 |

**Disparadores propios:** `seguridad_checklist_sellar`.

### epp_entrega

Entregas de equipo de protección.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `colaborador_id` | uuid | Sí | Persona. → `colaboradores` |
| `obra_id` | uuid | No | Obra. → `obras` |
| `articulo` | texto | Sí | Equipo entregado |
| `cantidad` | entero | Sí | Cantidad. Inicial: 1 |
| `fecha` | entero largo | Sí | Fecha |
| `entrego_nombre` | texto | Sí | Quién entregó |
| `notas` | texto | Sí | Notas |
| `evidencia_path` | texto | No | Firma o foto de la entrega |
| `evidencia_tipo` | texto | No | Tipo de evidencia. Valores: FIRMA, FOTO |
| `registrado_por` | uuid | No | Quién registró |

**Disparadores propios:** `_evidencia_no_se_borra`, `epp_entrega_sellar`.

### incidente

Accidentes, casi accidentes y condiciones inseguras.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `fecha` | entero largo | Sí | Fecha |
| `tipo` | texto | Sí | Tipo. Valores: CASI_ACCIDENTE, ACCIDENTE, CONDICION_INSEGURA |
| `descripcion` | texto | Sí | Descripción |
| `acciones` | texto | Sí | Qué se hizo para que no se repita |
| `colaborador_id` | uuid | No | Persona. → `colaboradores` |
| `dias_incapacidad` | entero | No | Días de incapacidad |
| `aviso_imss_hecho` | sí/no | Sí | Si ya se dio el aviso. Inicial: no |
| `aviso_imss_fecha` | entero largo | No | Fecha del aviso al IMSS |
| `comprobante_path` | texto | No | Archivo del comprobante |
| `registrado_por` | uuid | No | Quién registró |
| `registrado_nombre` | texto | Sí | Nombre de quien registró |
| `registrada_en` | entero largo | Sí | Hora del servidor en que se registró. Inicial: 0 |
| `salud_borrada_at` | entero largo | No | Cuándo se borraron los datos de salud |
| `salud_borrada_por` | uuid | No | Quién los borró |

**Disparadores propios:** `_evidencia_no_se_borra`, `incidente_sellar`.

### incidente_salud

Datos de salud del incidente. Solo los ve el administrador.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `incidente_id` | uuid | Sí | Incidente. → `incidente` |
| `tipo_lesion` | texto | Sí | Tipo de lesión (dato sensible). Valores: GOLPE, HERIDA, TORCEDURA, FRACTURA, QUEMADURA, OJOS, ELECTRICA, INTOXICACION, OTRA. Inicial: OTRA |
| `parte_cuerpo` | texto | Sí | Parte del cuerpo (dato sensible). Valores: CABEZA, OJOS_CARA, CUELLO, ESPALDA, TRONCO, BRAZO_MANO, PIERNA_PIE, VARIAS, OTRA. Inicial: OTRA |
| `atencion` | texto | Sí | Atención médica recibida (dato sensible). Valores: NINGUNA, PRIMEROS_AUXILIOS, IMSS, PARTICULAR, HOSPITAL. Inicial: NINGUNA |
| `nota` | texto | Sí | Nota |

**No se repite:** incidente_id. **Disparadores propios:** `_incidente_salud_borrado`.

### obra_garantia

Entrega de la obra y meses de garantía.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `entrega_fecha` | entero largo | No | Fecha de entrega de la obra |
| `meses` | entero | Sí | Meses de garantía. Inicial: 12 |
| `notas` | texto | Sí | Notas |

**No se repite:** obra_id.

### garantia_reporte

Reportes de garantía del cliente o de la oficina.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `cliente_id` | uuid | No | Cliente registrado. → `clientes` |
| `origen` | texto | Sí | Quién lo reportó: cliente u oficina. Valores: CLIENTE, OFICINA. Inicial: OFICINA |
| `descripcion` | texto | Sí | Descripción |
| `ubicacion` | texto | Sí | Ubicación |
| `estado` | texto | Sí | Estado. Valores: ABIERTO, EN_REVISION, PROGRAMADO, RESUELTO, NO_PROCEDE. Inicial: ABIERTO |
| `respuesta` | texto | Sí | Respuesta al cliente |
| `programado_para` | entero largo | No | Fecha de la visita |
| `reportado_por` | uuid | No | Quién reportó |
| `reportado_nombre` | texto | Sí | Nombre de quien reportó |
| `reportado_en` | entero largo | Sí | Cuándo se reportó. Inicial: 0 |
| `cerrado_en` | entero largo | No | Cuándo se cerró |

**Disparadores propios:** `_evidencia_no_se_borra`, `garantia_reporte_sellar`.

### garantia_foto

Fotos del reporte.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `reporte_id` | uuid | Sí | Reporte de garantía. → `garantia_reporte` |
| `path` | texto | Sí | Ruta del archivo |
| `mime` | texto | Sí | Tipo de archivo. Valores: image/jpeg, image/png, image/webp. Inicial: image/jpeg |
| `bytes` | entero | No | Tamaño del archivo |
| `subida_por_cliente` | sí/no | Sí | Si la subió el cliente. Inicial: no |
| `orden` | entero | Sí | Posición en la lista. Inicial: 0 |

**No se repite:** path. **Disparadores propios:** `_evidencia_no_se_borra`, `garantia_foto_reglas`.

### herramienta

Inventario de herramienta y maquinaria.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `nombre` | texto | Sí | Nombre |
| `tipo` | texto | Sí | Tipo. Valores: HERRAMIENTA, ELECTRICA, MAQUINARIA, ANDAMIO_CIMBRA, MEDICION, SEGURIDAD, VEHICULO, OTRO. Inicial: HERRAMIENTA |
| `clave` | texto | Sí | Clave o número de inventario |
| `serie` | texto | Sí | Número de serie |
| `estado` | texto | Sí | Estado. Valores: BUENO, REPARACION, BAJA. Inicial: BUENO |
| `costo` | numeric(14,2) | No | Lo que costó |
| `notas` | texto | Sí | Notas |

### herramienta_asignacion

Préstamos y asignaciones de planta, con historial.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `herramienta_id` | uuid | Sí | Herramienta. → `herramienta` |
| `obra_id` | uuid | No | Obra. → `obras` |
| `colaborador_id` | uuid | No | Persona. → `colaboradores` |
| `desde` | entero largo | Sí | Desde cuándo |
| `devolver_antes` | entero largo | No | Fecha de regreso pactada |
| `hasta` | entero largo | No | Hasta cuándo. Vacía = vigente |
| `entrego_nombre` | texto | Sí | Quién entregó |
| `recibio_nombre` | texto | Sí | Quién recibió el regreso |
| `estado_regreso` | texto | No | Cómo regresó. Valores: BUENO, REPARACION, BAJA |
| `notas` | texto | Sí | Notas |
| `permanente` | sí/no | Sí | Si está asignada de planta. Inicial: no |

**Disparadores propios:** `herramienta_asignacion_devuelta`, `herramienta_asignacion_reglas`.

## 2.13 Listas de material

### lista_material

Listas de material por obra.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `obra_id` | uuid | Sí | Obra. → `obras` |
| `titulo` | texto | Sí | Título |
| `plano` | texto | Sí | Clave del plano |
| `fecha` | entero largo | Sí | Fecha |
| `estado` | texto | Sí | Estado. Valores: ABIERTA, CERRADA. Inicial: ABIERTA |
| `notas` | texto | Sí | Notas |
| `orden` | entero largo | Sí | Posición en la lista. Inicial: 0 |

### lista_material_renglon

Piezas y materiales de cada lista, con su casilla.

| Columna | Tipo | Oblig. | Descripción |
|---|---|---|---|
| `lista_id` | uuid | Sí | Lista. → `lista_material` |
| `seccion` | texto | Sí | Sección |
| `tipo` | texto | Sí | Tipo. Valores: PIEZA, LIBRE, VARILLA, MURO_BLOCK, CONCRETO. Inicial: PIEZA |
| `descripcion` | texto | Sí | Descripción |
| `cantidad` | decimal | Sí | Cantidad. Inicial: 0 |
| `largo` | decimal | No | Largo en metros |
| `unidad` | texto | Sí | Unidad |
| `separacion_cm` | decimal | No | Separación de estribos en cm |
| `nota` | texto | Sí | Nota |
| `marcado` | sí/no | Sí | Si ya se palomeó. Inicial: no |
| `marcado_por` | uuid | No | Quién palomeó |
| `marcado_por_nombre` | texto | Sí | Nombre de quien palomeó |
| `marcado_at` | entero largo | No | Cuándo se palomeó |
| `orden` | entero largo | Sí | Posición en la lista. Inicial: 0 |

# 3. Permisos por tabla y rol

Sale de las políticas de la base, que son la seguridad real. **L** = lee · **C** = crea · **E** = edita (incluye la baja lógica) · **B** = borra físicamente · **–** = no tiene acceso.

> El residente solo alcanza sus obras asignadas. El cliente, solo lo suyo: de `movimientos` únicamente ve las entradas y de `cotizaciones` no ve los borradores. El colaborador solo escribe bitácora en obras que tenga asignadas. Cuando una operación pasa por una función protegida (pagar una orden, emitirla, resolver un visto bueno), la tabla puede aparecer como de solo lectura aunque el rol sí pueda hacer la operación.

| Tabla | Admin. | Superv. | Resid. | Contad. | Compras | Almac. | Colab. | Cliente |
|---|---|---|---|---|---|---|---|---|
| `empresas` | LE | L | L | L | L | L | L | L |
| `empresa_config` | LCE | L | L | L | L | L | L | – |
| `usuarios_empresa` | L | L | – | – | – | – | L | – |
| `usuario_obra` | LCEB | – | – | – | – | – | – | – |
| `codigos_vinculacion` | CE | CE | – | – | – | – | – | – |
| `intentos_canje` | – | – | – | – | – | – | – | – |
| `regla_aprobacion` | LCE | L | L | L | L | – | – | – |
| `aprobacion` | L | – | – | – | – | – | – | – |
| `actividad` | L | – | – | – | – | – | – | – |
| `clientes` | LCEB | LCEB | – | L | – | – | – | L |
| `obras` | LCEB | LCE | LE | L | L | L | L | L |
| `obra_presupuesto` | LCEB | LCE | LCE | L | – | – | L | L |
| `obra_caja_nota` | LCE | LCE | LCE | LCE | – | – | L | – |
| `puestos` | LCEB | LCEB | L | L | – | – | L | – |
| `colaboradores` | LCEB | LCE | L | L | – | – | L | – |
| `colaborador_sueldo` | LCEB | LCEB | L | L | – | – | – | – |
| `obra_colaborador` | LCEB | LCEB | LCEB | L | – | – | LCEB | – |
| `cuadrillas` | LCEB | LCEB | L | L | – | – | L | – |
| `cuadrilla_miembro` | LCEB | LCEB | L | L | – | – | L | – |
| `asignacion_cuadrilla_obra` | LCEB | LCEB | LCEB | L | – | – | L | – |
| `asistencias` | LCEB | LCEB | LCEB | L | – | – | LCEB | – |
| `destajos` | LCEB | LCEB | LCEB | L | – | – | LCEB | – |
| `cotizaciones` | LCEB | LCEB | – | L | – | – | L | L |
| `secciones` | LCEB | LCEB | – | L | – | – | L | L |
| `partidas` | LCEB | LCEB | – | L | – | – | L | L |
| `pagos` | LCEB | LCEB | – | LCEB | – | – | L | L |
| `archivos_cotizacion` | LCEB | LCEB | – | L | – | – | L | – |
| `catalogo_conceptos` | LCEB | LCEB | L | L | – | – | L | – |
| `movimientos` | LCEB | LCEB | LCEB | LCEB | – | – | LCE | L |
| `nota_obra` | LCE | LCE | LCE | L | – | – | – | – |
| `nota_obra_renglon` | LCE | LCE | LCE | L | – | – | – | – |
| `orden_cambio` | LCE | LCE | LCE | L | – | – | – | L |
| `orden_cambio_renglon` | LCE | LCE | LCE | L | – | – | – | – |
| `empresa_margen` | LCE | – | – | L | – | – | – | – |
| `obra_margen_objetivo` | LCE | – | – | L | – | – | – | – |
| `empresa_fiscal` | LCEB | – | – | LCEB | – | – | – | – |
| `cliente_fiscal` | LCEB | – | – | LCEB | – | – | – | – |
| `cobro_fiscal` | LCEB | – | – | LCEB | – | – | – | – |
| `proveedores` | LCE | L | L | LCE | LCE | L | – | – |
| `materiales` | LCE | L | L | L | LCE | L | – | – |
| `requisiciones` | LCE | LCE | LCE | L | LCE | L | – | – |
| `requisicion_renglon` | LCE | LCE | LCE | L | LCE | L | – | – |
| `ordenes_compra` | LCE | L | L | L | LCE | L | – | – |
| `orden_compra_renglon` | LCE | L | L | L | LCE | L | – | – |
| `recepciones` | LCE | LCE | LCE | L | LCE | LCE | – | – |
| `recepcion_renglon` | LC | LC | LC | L | LC | LC | – | – |
| `material_movimiento` | LCE | LCE | LCE | L | L | LCE | – | – |
| `pagos_proveedor` | L | – | – | L | – | – | – | – |
| `obra_contrato` | LCE | L | L | L | – | – | – | – |
| `obra_retencion` | LCE | L | L | L | – | – | – | – |
| `avance_partida` | LCE | LCE | LCE | L | – | – | – | – |
| `estimaciones` | LCE | L | L | L | – | – | – | L |
| `estimacion_renglon` | LCE | L | L | L | – | – | – | – |
| `bitacora_entrada` | LCE | LCE | LCE | L | – | – | LC | L |
| `bitacora_foto` | LCE | LCE | LCE | L | – | – | LC | L |
| `bitacora_aclaracion` | LC | LC | LC | L | – | – | L | L |
| `programa_partida` | LCE | LCE | LCE | L | – | – | – | – |
| `obra_siroc` | LCE | – | – | LCE | – | – | – | – |
| `colaborador_datos_imss` | LCEB | – | – | LCEB | – | – | – | – |
| `empresa_repse` | LCE | – | – | LCE | – | – | – | – |
| `obligacion_periodica` | LCE | – | – | LCE | – | – | – | – |
| `subcontratista` | LCE | – | – | LCE | – | – | – | – |
| `subcontratista_documento` | LCE | – | – | LCE | – | – | – | – |
| `subcontrato` | LCE | L | L | LCE | – | – | – | – |
| `subcontrato_renglon` | LCE | L | L | LCE | – | – | – | – |
| `subcontrato_pago` | LCE | L | L | LCE | – | – | – | – |
| `seguridad_checklist` | LCE | LCE | LCE | – | – | – | – | – |
| `epp_entrega` | LCE | LCE | LCE | – | – | – | – | – |
| `incidente` | LCE | LCE | LCE | L | – | – | – | – |
| `incidente_salud` | LCEB | – | – | – | – | – | – | – |
| `obra_garantia` | LCE | L | L | L | – | – | – | L |
| `garantia_reporte` | LCE | LCE | LCE | L | – | – | – | L |
| `garantia_foto` | LCE | LCE | LCE | L | – | – | – | LC |
| `herramienta` | LCE | LCE | L | L | – | – | – | – |
| `herramienta_asignacion` | LCE | LCE | LE | L | – | – | – | – |
| `lista_material` | LCE | LCE | LCE | L | L | L | – | – |
| `lista_material_renglon` | LCE | LCE | LCE | L | L | L | – | – |

# 4. Funciones del servidor

## 4.1 Funciones que se pueden llamar

La web y el móvil las invocan como RPC. **Protegida** significa que corre con permisos propios y valida todo antes de escribir.

| Función | Parámetros | Qué hace | Protegida |
|---|---|---|---|
| `activar_modulos` | p_modulos | Prende o apaga módulos y resuelve dependencias. Solo administrador. | Sí |
| `anular_pago_proveedor` | p_id | Anula un pago de orden de compra y su salida de caja. | Sí |
| `auth_cliente_empresa_ids` | – | Empresas donde el usuario es cliente. | Sí |
| `auth_empresa_ids` | – | Empresas a las que pertenece el usuario. | Sí |
| `auth_obra_asignada` | p_empresa, p_obra, p_rol | Si el usuario tiene asignada la obra con cierto rol. | Sí |
| `auth_residente_obra` | p_empresa, p_obra | Si el usuario es residente de esa obra. | Sí |
| `auth_tiene_obra` | p_obra | Si el usuario tiene asignada la obra. | Sí |
| `auth_tiene_rol` | p_empresa, p_roles | Si el usuario tiene alguno de los roles indicados en la empresa. | Sí |
| `avance_obra_portal` | p_obra_id | Avance de la obra que ve el cliente. | Sí |
| `bitacora_abierta` | p_registrada | Si la entrada sigue dentro de las 24 horas. | No |
| `bitacora_ahora_ms` | – | Hora del servidor. | No |
| `cambiar_rol_usuario` | p_user_id, p_rol | Cambia el rol de una persona. Solo administrador. | Sí |
| `cancelar_orden_cambio` | p_id | Cancela un extra. | Sí |
| `cancelar_orden_compra` | p_id | Cancela una orden de compra. | Sí |
| `canjear_codigo_vinculacion` | p_code | Canjea un código y une la cuenta a la empresa, con tope de intentos. | Sí |
| `canjear_invitacion_por_correo` | – | Acepta la invitación de socio enviada al correo. | Sí |
| `cliente_aprobar_cambios` | p_cotizacion_id | El cliente aprueba cambios a una cotización ya aceptada. | Sí |
| `cliente_responder_cotizacion` | p_cotizacion_id, p_aceptar | El cliente acepta o rechaza una cotización. | Sí |
| `compras_ahora_ms` | – | Hora del servidor. | No |
| `compras_uuid` | p | Convierte texto a identificador o nulo. | No |
| `confirmar_mis_datos_fiscales` | p_cliente_id, p_rfc, p_razon_social, p_regimen, p_cp_fiscal, p_uso_cfdi, p_correo_factura, p_constancia_path | El cliente captura o confirma sus datos fiscales. | Sí |
| `crear_empresa` | p_nombre, p_modulos, p_perfil | Crea la empresa, hace administrador a quien la crea y carga el catálogo. | Sí |
| `cumplimiento_ruta_ok` | p_path, p_empresa | Valida la ruta de un archivo de cumplimiento. | No |
| `decidir_aprobacion` | p_id, p_aprobar, p_motivo | Resuelve una solicitud de visto bueno. | Sí |
| `emitir_orden_compra` | p_id | Emite la orden: congela totales y la numera. | Sí |
| `enviar_estimacion` | p_id | Envía la estimación: valida y guarda su copia fija. | Sí |
| `enviar_orden_cambio` | p_id | Envía el extra: guarda su copia fija. | Sí |
| `f7_ahora_ms` | – | Hora del servidor. | No |
| `fiscal_regimenes` | – | Claves de régimen fiscal válidas. | No |
| `fiscal_rfc_valido` | p | Valida el formato del RFC. | No |
| `fiscal_usos_cfdi` | – | Claves de uso del CFDI válidas. | No |
| `guardar_claves_sat` | p_tabla, p_id, p_clave, p_unidad | Guarda las claves del SAT de un concepto. | Sí |
| `invitar_socio` | p_nombre, p_email | Invita a un administrador por correo. | Sí |
| `invitar_usuario` | p_nombre, p_rol | Genera un código de 6 dígitos para personal. Vale 72 horas. | Sí |
| `iva_obras` | p_obra_ids | Tasa de IVA con que cobra cada obra. | Sí |
| `ligar_factura_orden_compra` | p_oc, p_uuid, p_rfc, p_total, p_iva, p_fecha, p_xml_path, p_pdf_path, p_resumen | Liga la factura del proveedor a su orden. | Sí |
| `listar_usuarios_empresa` | – | Lista de personas con acceso. | Sí |
| `marcar_estimacion_cobrada` | p_id, p_movimiento_id | Marca la estimación como cobrada y la liga a caja. | Sí |
| `mis_datos_fiscales` | – | Datos fiscales del cliente que consulta. | Sí |
| `modulos_catalogo` | – | Claves de los módulos que existen. | No |
| `modulos_dependencias` | – | Qué módulo necesita a cuál. | No |
| `modulos_resolver` | p_modulos | Completa una lista de módulos con sus dependencias. | No |
| `movimiento_ligado` | p_id | Si un movimiento está ligado a dinero de la oficina. | Sí |
| `pagar_orden_compra` | p_id, p_oc, p_monto, p_fecha, p_metodo, p_referencia, p_notas | Registra un pago a proveedor y crea la salida de caja. | Sí |
| `postventa_disponible` | p_obra_id | Si la empresa tiene prendidas las garantías. | Sí |
| `registrar_respuesta_estimacion` | p_id, p_autorizar, p_quien, p_motivo | La oficina registra una autorización recibida por fuera. | Sí |
| `reportar_garantia` | p_id, p_obra_id, p_descripcion, p_ubicacion | El cliente reporta un problema. | Sí |
| `responder_estimacion` | p_id, p_autorizar, p_motivo | El cliente autoriza o rechaza una estimación. | Sí |
| `responder_orden_cambio` | p_id, p_aprobar, p_motivo | El cliente aprueba o rechaza un extra. | Sí |
| `revocar_acceso_usuario` | p_user_id | Quita el acceso a una persona sin borrar lo que capturó. | Sí |
| `seguridad_puntos_validos` | p | Valida los puntos de la revisión diaria. | No |
| `solicitar_aprobacion` | p_tipo, p_objeto | Pide visto bueno para una operación. | Sí |
| `storage_objetos_en_carpeta` | p_bucket, p_prefijo | Cuenta archivos en una carpeta, para aplicar límites. | Sí |
| `uuid_o_null` | p | Convierte texto a identificador o nulo. | No |

## 4.2 Funciones internas

Solo las usan otras funciones o las políticas.

| Función | Ejecutable con sesión |
|---|---|
| `_aprobacion_suficiente` | No |
| `_avance_estimado` | No |
| `_compras_obj_protegido` | Sí, como apoyo de las políticas |
| `_cotizacion_snapshot` | No |
| `_estimacion_snapshot` | No |
| `_estimaciones_nombre_usuario` | No |
| `_estimado_previo` | No |
| `_extra_total` | No |
| `_extras_obj_protegido` | Sí, como apoyo de las políticas |
| `_nombre_usuario_actual` | No |
| `_oc_renglon_padres_validos` | Sí, como apoyo de las políticas |
| `_orden_cambio_snapshot` | No |
| `_orden_compra_estado_calculado` | No |
| `_orden_compra_recalcular` | No |
| `_orden_compra_totales` | No |
| `_postventa_obj_protegido` | Sí, como apoyo de las políticas |
| `_registrar_canje_fallido` | No |
| `_requisicion_estado_calculado` | No |
| `_requisiciones_recalcular` | No |
| `_seguridad_obj_protegido` | Sí, como apoyo de las políticas |
| `bitacora_nombre_autor` | No |
| `compras_nombre_usuario` | No |
| `f7_nombre_usuario` | No |

## 4.3 Funciones de disparador

| Función | Tablas donde actúa |
|---|---|
| `_avance_partida_guarda` | `avance_partida` |
| `_avance_partida_no_borrar` | `avance_partida` |
| `_cliente_fiscal_confirmacion` | `cliente_fiscal` |
| `_estimacion_folio` | `estimaciones` |
| `_estimacion_guarda` | `estimaciones` |
| `_estimacion_renglon_guarda` | `estimacion_renglon` |
| `_evidencia_no_se_borra` | `bitacora_aclaracion`, `bitacora_entrada`, `epp_entrega`, `estimaciones`, `garantia_foto`, `garantia_reporte`, `incidente`, `orden_cambio`, `ordenes_compra`, `recepciones` |
| `_incidente_salud_borrado` | `incidente_salud` |
| `_material_movimiento_sellos` | `material_movimiento` |
| `_movimiento_espejo_pago_proveedor` | `movimientos` |
| `_movimiento_ligado_campo` | `movimientos` |
| `_oc_recalcular_req` | `ordenes_compra` |
| `_oc_renglon_recalcular_req` | `orden_compra_renglon` |
| `_orden_cambio_folio` | `orden_cambio` |
| `_orden_cambio_guarda` | `orden_cambio` |
| `_orden_cambio_renglon_guarda` | `orden_cambio_renglon` |
| `_orden_compra_folio` | `ordenes_compra` |
| `_orden_compra_guarda` | `ordenes_compra` |
| `_orden_compra_renglon_guarda` | `orden_compra_renglon` |
| `_recepcion_recalcular` | `recepciones` |
| `_recepcion_renglon_guarda` | `recepcion_renglon` |
| `_recepcion_renglon_recalcular` | `recepcion_renglon` |
| `_recepcion_sellos` | `recepciones` |
| `_requisicion_folio` | `requisiciones` |
| `_requisicion_guarda` | `requisiciones` |
| `_requisicion_renglon_guarda` | `requisicion_renglon` |
| `actividad_inmutable` | `actividad` |
| `actividad_sin_truncate` | `actividad` |
| `asistencia_max_un_dia` | `asistencias` |
| `bitacora_aclaracion_sellar` | `bitacora_aclaracion` |
| `bitacora_entrada_sellar` | `bitacora_entrada` |
| `bitacora_foto_reglas` | `bitacora_foto` |
| `epp_entrega_sellar` | `epp_entrega` |
| `exigir_admin_en_empresa` | `usuarios_empresa` |
| `garantia_foto_reglas` | `garantia_foto` |
| `garantia_reporte_sellar` | `garantia_reporte` |
| `herramienta_asignacion_devuelta` | `herramienta_asignacion` |
| `herramienta_asignacion_reglas` | `herramienta_asignacion` |
| `incidente_sellar` | `incidente` |
| `registrar_actividad` | 13 tablas |
| `seguridad_checklist_sellar` | `seguridad_checklist` |
| `set_server_updated_at` | 72 tablas |
| `usuario_obra_cerrar_al_salir` | `usuarios_empresa` |
| `usuario_obra_reglas` | `usuario_obra` |

# 5. Contenedores de archivos

Todos son privados. La ruta empieza con el identificador de la empresa y los archivos se abren con enlaces temporales.

| Contenedor | Máximo por archivo | Formatos | Contenido |
|---|---|---|---|
| `bitacora` | 10 MB | JPEG, PNG, WEBP | Fotos de la bitácora |
| `compras` | 10 MB | JPEG, PNG, WEBP, HEIC, PDF, XML | Remisiones y facturas de proveedor |
| `comprobantes` | 10 MB | JPEG, PNG, WEBP, PDF | Comprobantes de caja |
| `cotizaciones` | 15 MB | JPEG, PNG, WEBP, HEIC, PDF | Fotos y planos de cotizaciones |
| `cumplimiento` | 10 MB | PDF, JPEG, PNG, WEBP | Acuses y expedientes |
| `extras` | 10 MB | JPEG, PNG, WEBP, HEIC | Fotos de extras |
| `fiscal` | 5 MB | PDF, XML, JPEG, PNG, WEBP | Constancias, XML y PDF de facturas |
| `postventa` | 10 MB | JPEG, PNG, WEBP | Fotos de reportes de garantía |
| `seguridad` | 10 MB | JPEG, PNG, WEBP, PDF | Firmas, fotos de entrega y avisos |

# 6. Índices

Aceleran consultas o impiden duplicados. Se omiten los que crea la llave primaria. «Parcial» quiere decir que solo cubre parte de las filas, por ejemplo las vigentes.

| Tabla | Índice | Columnas | Único |
|---|---|---|---|
| `actividad` | `idx_actividad_empresa` | empresa_id, created_at DESC | No |
| `actividad` | `idx_actividad_tabla` | empresa_id, tabla, created_at DESC | No |
| `actividad` | `idx_actividad_usuario` | empresa_id, user_id, created_at DESC | No |
| `aprobacion` | `idx_aprobacion_empresa` | empresa_id, estado, solicitado_en DESC | No |
| `aprobacion` | `idx_aprobacion_objeto` | objeto_id | No |
| `aprobacion` | `idx_aprobacion_srv` | empresa_id, server_updated_at | No |
| `aprobacion` | `uq_aprobacion_pendiente` | tipo, objeto_id (parcial) | Sí |
| `archivos_cotizacion` | `idx_archivos_cotizacion_pull` | empresa_id, server_updated_at | No |
| `asignacion_cuadrilla_obra` | `idx_asignacion_cuadrilla` | cuadrilla_id | No |
| `asignacion_cuadrilla_obra` | `idx_asignacion_cuadrilla_obra_pull` | empresa_id, server_updated_at | No |
| `asignacion_cuadrilla_obra` | `idx_asignacion_obra` | obra_id | No |
| `asistencias` | `idx_asistencias_cuadrilla` | cuadrilla_id (parcial) | No |
| `asistencias` | `idx_asistencias_pull` | empresa_id, server_updated_at | No |
| `asistencias` | `uq_asist` | colaborador_id, obra_id, fecha | Sí |
| `avance_partida` | `idx_avance_partida_extra` | orden_cambio_renglon_id (parcial) | No |
| `avance_partida` | `idx_avance_partida_obra` | obra_id, fecha | No |
| `avance_partida` | `idx_avance_partida_presupuesto` | presupuesto_id (parcial) | No |
| `avance_partida` | `idx_avance_partida_pull` | empresa_id, server_updated_at | No |
| `bitacora_aclaracion` | `idx_bitacora_aclaracion_entrada` | entrada_id, registrada_en | No |
| `bitacora_aclaracion` | `idx_bitacora_aclaracion_pull` | empresa_id, server_updated_at | No |
| `bitacora_entrada` | `idx_bitacora_entrada_obra` | obra_id, fecha DESC | No |
| `bitacora_entrada` | `idx_bitacora_entrada_pull` | empresa_id, server_updated_at | No |
| `bitacora_foto` | `bitacora_foto_path_key` | path | Sí |
| `bitacora_foto` | `idx_bitacora_foto_entrada` | entrada_id, orden | No |
| `bitacora_foto` | `idx_bitacora_foto_pull` | empresa_id, server_updated_at | No |
| `catalogo_conceptos` | `idx_catalogo_conceptos_orden` | empresa_id, orden | No |
| `catalogo_conceptos` | `idx_catalogo_conceptos_pull` | empresa_id, server_updated_at | No |
| `cliente_fiscal` | `idx_cliente_fiscal_empresa` | empresa_id | No |
| `clientes` | `idx_clientes_empresa` | empresa_id | No |
| `clientes` | `idx_clientes_user` | user_id | No |
| `cobro_fiscal` | `idx_cobro_fiscal_empresa` | empresa_id, estado | No |
| `cobro_fiscal` | `uq_cobro_fiscal_estimacion` | estimacion_id (parcial) | Sí |
| `cobro_fiscal` | `uq_cobro_fiscal_mov` | movimiento_id (parcial) | Sí |
| `cobro_fiscal` | `uq_cobro_fiscal_pago` | pago_id (parcial) | Sí |
| `cobro_fiscal` | `uq_cobro_fiscal_uuid_pue` | empresa_id, upper(uuid) (parcial) | Sí |
| `colaborador_datos_imss` | `idx_colaborador_datos_imss_pull` | empresa_id, server_updated_at | No |
| `colaborador_sueldo` | `idx_colaborador_sueldo_pull` | empresa_id, server_updated_at | No |
| `colaboradores` | `idx_colaboradores_orden` | empresa_id, orden | No |
| `colaboradores` | `idx_colaboradores_pull` | empresa_id, server_updated_at | No |
| `cotizaciones` | `idx_cotizaciones_orden` | empresa_id, orden | No |
| `cotizaciones` | `idx_cotizaciones_pull` | empresa_id, server_updated_at | No |
| `cuadrilla_miembro` | `idx_cuadrilla_miembro_colab` | colaborador_id | No |
| `cuadrilla_miembro` | `idx_cuadrilla_miembro_orden` | empresa_id, orden | No |
| `cuadrilla_miembro` | `idx_cuadrilla_miembro_pull` | empresa_id, server_updated_at | No |
| `cuadrillas` | `idx_cuadrillas_jefe` | jefe_colaborador_id | No |
| `cuadrillas` | `idx_cuadrillas_orden` | empresa_id, orden | No |
| `cuadrillas` | `idx_cuadrillas_pull` | empresa_id, server_updated_at | No |
| `destajos` | `idx_destajos_cuadrilla` | cuadrilla_id (parcial) | No |
| `destajos` | `idx_destajos_pull` | empresa_id, server_updated_at | No |
| `empresa_margen` | `idx_empresa_margen_pull` | empresa_id, server_updated_at | No |
| `empresa_repse` | `idx_empresa_repse_pull` | empresa_id, server_updated_at | No |
| `empresa_repse` | `uq_empresa_repse_empresa` | empresa_id (parcial) | Sí |
| `epp_entrega` | `idx_epp_entrega_colaborador` | colaborador_id, fecha DESC | No |
| `epp_entrega` | `idx_epp_entrega_pull` | empresa_id, server_updated_at | No |
| `estimacion_renglon` | `idx_estimacion_renglon` | estimacion_id, orden | No |
| `estimacion_renglon` | `idx_estimacion_renglon_pull` | empresa_id, server_updated_at | No |
| `estimacion_renglon` | `uq_estimacion_renglon_extra` | estimacion_id, orden_cambio_renglon_id (parcial) | Sí |
| `estimacion_renglon` | `uq_estimacion_renglon_partida` | estimacion_id, presupuesto_id (parcial) | Sí |
| `estimaciones` | `estimaciones_folio_unico` | obra_id, folio | Sí |
| `estimaciones` | `idx_estimaciones_obra` | obra_id, folio | No |
| `estimaciones` | `idx_estimaciones_pull` | empresa_id, server_updated_at | No |
| `estimaciones` | `uq_estimacion_borrador` | obra_id (parcial) | Sí |
| `estimaciones` | `uq_estimacion_movimiento` | movimiento_id (parcial) | Sí |
| `garantia_foto` | `garantia_foto_path_key` | path | Sí |
| `garantia_foto` | `idx_garantia_foto_pull` | empresa_id, server_updated_at | No |
| `garantia_foto` | `idx_garantia_foto_reporte` | reporte_id, orden | No |
| `garantia_reporte` | `idx_garantia_reporte_estado` | empresa_id, estado | No |
| `garantia_reporte` | `idx_garantia_reporte_obra` | obra_id, reportado_en DESC | No |
| `garantia_reporte` | `idx_garantia_reporte_pull` | empresa_id, server_updated_at | No |
| `herramienta` | `idx_herramienta_pull` | empresa_id, server_updated_at | No |
| `herramienta` | `uq_herramienta_clave` | empresa_id, upper(clave) (parcial) | Sí |
| `herramienta_asignacion` | `idx_herramienta_asignacion_hist` | herramienta_id, desde DESC | No |
| `herramienta_asignacion` | `idx_herramienta_asignacion_pull` | empresa_id, server_updated_at | No |
| `herramienta_asignacion` | `uq_herramienta_asignacion_abierta` | herramienta_id (parcial) | Sí |
| `incidente` | `idx_incidente_obra` | obra_id, fecha DESC | No |
| `incidente` | `idx_incidente_pull` | empresa_id, server_updated_at | No |
| `incidente_salud` | `idx_incidente_salud_pull` | empresa_id, server_updated_at | No |
| `incidente_salud` | `incidente_salud_incidente_id_key` | incidente_id | Sí |
| `lista_material` | `idx_lista_material_obra` | obra_id | No |
| `lista_material` | `idx_lista_material_orden` | empresa_id, orden | No |
| `lista_material` | `idx_lista_material_pull` | empresa_id, server_updated_at | No |
| `lista_material_renglon` | `idx_lista_material_renglon_pull` | empresa_id, server_updated_at | No |
| `lista_material_renglon` | `idx_lista_renglon_lista` | lista_id, orden | No |
| `lista_material_renglon` | `idx_lista_renglon_orden` | empresa_id, orden | No |
| `material_movimiento` | `idx_material_mov_destino` | obra_destino_id (parcial) | No |
| `material_movimiento` | `idx_material_mov_obra` | obra_id, material_id | No |
| `material_movimiento` | `idx_material_movimiento_pull` | empresa_id, server_updated_at | No |
| `materiales` | `idx_materiales_empresa` | empresa_id, nombre | No |
| `materiales` | `idx_materiales_pull` | empresa_id, server_updated_at | No |
| `movimientos` | `idx_movimientos_pull` | empresa_id, server_updated_at | No |
| `nota_obra` | `idx_nota_obra_obra` | obra_id | No |
| `nota_obra` | `idx_nota_obra_orden` | empresa_id, orden | No |
| `nota_obra` | `idx_nota_obra_pull` | empresa_id, server_updated_at | No |
| `nota_obra_renglon` | `idx_nota_obra_renglon_pull` | empresa_id, server_updated_at | No |
| `nota_obra_renglon` | `idx_nota_renglon_nota` | nota_id, orden | No |
| `nota_obra_renglon` | `idx_nota_renglon_orden` | empresa_id, orden | No |
| `obligacion_periodica` | `idx_obligacion_periodica_pull` | empresa_id, server_updated_at | No |
| `obligacion_periodica` | `uq_obligacion_periodo` | empresa_id, tipo, periodo (parcial) | Sí |
| `obra_colaborador` | `idx_obra_colaborador_pull` | empresa_id, server_updated_at | No |
| `obra_contrato` | `idx_obra_contrato_pull` | empresa_id, server_updated_at | No |
| `obra_garantia` | `idx_obra_garantia_pull` | empresa_id, server_updated_at | No |
| `obra_garantia` | `obra_garantia_obra_id_key` | obra_id | Sí |
| `obra_margen_objetivo` | `idx_obra_margen_objetivo_pull` | empresa_id, server_updated_at | No |
| `obra_presupuesto` | `idx_obra_presupuesto_obra` | obra_id | No |
| `obra_retencion` | `idx_obra_retencion_obra` | obra_id, orden | No |
| `obra_retencion` | `idx_obra_retencion_pull` | empresa_id, server_updated_at | No |
| `obra_siroc` | `idx_obra_siroc_pull` | empresa_id, server_updated_at | No |
| `obra_siroc` | `uq_obra_siroc_obra` | obra_id (parcial) | Sí |
| `obras` | `idx_obras_orden` | empresa_id, orden | No |
| `obras` | `idx_obras_pull` | empresa_id, server_updated_at | No |
| `orden_cambio` | `idx_orden_cambio_obra` | obra_id, folio | No |
| `orden_cambio` | `idx_orden_cambio_pull` | empresa_id, server_updated_at | No |
| `orden_cambio` | `orden_cambio_folio_unico` | obra_id, folio | Sí |
| `orden_cambio_renglon` | `idx_oc_renglon_orden` | orden_cambio_id, orden | No |
| `orden_cambio_renglon` | `idx_orden_cambio_renglon_pull` | empresa_id, server_updated_at | No |
| `orden_compra_renglon` | `idx_oc_renglon_oc` | orden_compra_id, orden | No |
| `orden_compra_renglon` | `idx_oc_renglon_req` | requisicion_renglon_id (parcial) | No |
| `orden_compra_renglon` | `idx_orden_compra_renglon_pull` | empresa_id, server_updated_at | No |
| `ordenes_compra` | `idx_ordenes_compra_obra` | obra_id, folio | No |
| `ordenes_compra` | `idx_ordenes_compra_proveedor` | proveedor_id | No |
| `ordenes_compra` | `idx_ordenes_compra_pull` | empresa_id, server_updated_at | No |
| `ordenes_compra` | `ordenes_compra_folio_unico` | empresa_id, folio | Sí |
| `ordenes_compra` | `uq_ordenes_compra_factura` | empresa_id, upper(factura_uuid) (parcial) | Sí |
| `pagos` | `idx_pagos_pull` | empresa_id, server_updated_at | No |
| `pagos_proveedor` | `idx_pagos_proveedor_oc` | orden_compra_id | No |
| `pagos_proveedor` | `idx_pagos_proveedor_pull` | empresa_id, server_updated_at | No |
| `pagos_proveedor` | `uq_pagos_proveedor_mov` | movimiento_id | Sí |
| `partidas` | `idx_partidas_pull` | empresa_id, server_updated_at | No |
| `programa_partida` | `idx_programa_partida_obra` | obra_id, orden | No |
| `programa_partida` | `idx_programa_partida_pull` | empresa_id, server_updated_at | No |
| `proveedores` | `idx_proveedores_pull` | empresa_id, server_updated_at | No |
| `proveedores` | `uq_proveedores_rfc` | empresa_id, upper(rfc) (parcial) | Sí |
| `puestos` | `idx_puestos_orden` | empresa_id, orden | No |
| `puestos` | `idx_puestos_pull` | empresa_id, server_updated_at | No |
| `recepcion_renglon` | `idx_recepcion_renglon_ocr` | orden_compra_renglon_id | No |
| `recepcion_renglon` | `idx_recepcion_renglon_pull` | empresa_id, server_updated_at | No |
| `recepcion_renglon` | `idx_recepcion_renglon_rec` | recepcion_id | No |
| `recepciones` | `idx_recepciones_obra` | obra_id | No |
| `recepciones` | `idx_recepciones_oc` | orden_compra_id | No |
| `recepciones` | `idx_recepciones_pull` | empresa_id, server_updated_at | No |
| `regla_aprobacion` | `idx_regla_aprobacion_srv` | empresa_id, server_updated_at | No |
| `regla_aprobacion` | `uq_regla_aprobacion_tipo` | empresa_id, tipo (parcial) | Sí |
| `requisicion_renglon` | `idx_requisicion_renglon_pull` | empresa_id, server_updated_at | No |
| `requisicion_renglon` | `idx_requisicion_renglon_req` | requisicion_id, orden | No |
| `requisiciones` | `idx_requisiciones_estado` | empresa_id, estado | No |
| `requisiciones` | `idx_requisiciones_obra` | obra_id, folio | No |
| `requisiciones` | `idx_requisiciones_pull` | empresa_id, server_updated_at | No |
| `requisiciones` | `requisiciones_folio_unico` | empresa_id, folio | Sí |
| `secciones` | `idx_secciones_pull` | empresa_id, server_updated_at | No |
| `seguridad_checklist` | `idx_seguridad_checklist_pull` | empresa_id, server_updated_at | No |
| `seguridad_checklist` | `uq_seguridad_checklist_obra_dia` | obra_id, fecha (parcial) | Sí |
| `subcontratista` | `idx_subcontratista_nombre` | empresa_id, nombre | No |
| `subcontratista` | `idx_subcontratista_pull` | empresa_id, server_updated_at | No |
| `subcontratista_documento` | `idx_subcontratista_doc` | subcontratista_id, tipo | No |
| `subcontratista_documento` | `idx_subcontratista_documento_pull` | empresa_id, server_updated_at | No |
| `subcontrato` | `idx_subcontrato_nota` | nota_obra_id | No |
| `subcontrato` | `idx_subcontrato_obra` | obra_id | No |
| `subcontrato` | `idx_subcontrato_pull` | empresa_id, server_updated_at | No |
| `subcontrato` | `idx_subcontrato_sub` | subcontratista_id | No |
| `subcontrato_pago` | `idx_subcontrato_pago` | subcontrato_id, fecha | No |
| `subcontrato_pago` | `idx_subcontrato_pago_pull` | empresa_id, server_updated_at | No |
| `subcontrato_renglon` | `idx_subcontrato_renglon` | subcontrato_id, orden | No |
| `subcontrato_renglon` | `idx_subcontrato_renglon_pull` | empresa_id, server_updated_at | No |
| `usuario_obra` | `idx_usuario_obra_obra` | obra_id | No |
| `usuario_obra` | `idx_usuario_obra_srv` | empresa_id, server_updated_at | No |
| `usuario_obra` | `idx_usuario_obra_user` | user_id, empresa_id, obra_id (parcial) | No |
| `usuario_obra` | `uq_usuario_obra_viva` | user_id, obra_id (parcial) | Sí |
| `usuarios_empresa` | `idx_usuarios_empresa_user` | user_id | No |
