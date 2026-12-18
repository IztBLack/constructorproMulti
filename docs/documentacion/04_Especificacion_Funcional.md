---
titulo: Especificación funcional completa
subtitulo: Documento 04 · Todo lo que hace el sistema construido
encabezado: Documento 04 — Especificación funcional
Proyecto: ConstructorPro — sistema de gestión de obras
Versión: 1.0
Fecha: 15 de diciembre de 2026
Corte: App móvil 1.9.0 · web en producción · migraciones 0001 a 0050
Elaboró: Equipo de desarrollo
Revisa y aprueba: Cliente (dueño de la empresa contratista)
Base: Documentos 01 (visión), 02 (requisitos) y 03 (diseño)
---

# 1. Introducción

## 1.1 Propósito

Describe, sin resumir, todo lo que hace ConstructorPro tal como quedó construido. Los Documentos 01, 02 y 03 se escribieron antes de programar y trataron la Etapa 3 con un solo requisito por módulo. Aquí cada módulo se detalla completo y se indica qué se cumplió, qué cambió y qué falta.

## 1.2 Cómo leer los estados

| Marca | Significado |
|---|---|
| Hecho | Funciona y está publicado. |
| Parcial | Funciona, pero no cumple todo lo que pedía el Documento 02. La diferencia se explica. |
| Pendiente | No está construido. |
| M / W / P | Disponible en la app móvil / en la web de oficina / en el portal del cliente. |
| W* | Construido y probado, pero todavía sin integrar a la web de producción. |

## 1.3 Definiciones

Las del Documento 02, §1.3, más estas:

| Término | Definición |
|---|---|
| Requisición | Pedido de material que se hace desde la obra. |
| Orden de compra | Pedido formal a un proveedor. |
| Recepción | Registro de lo que llegó a la obra, con su remisión. |
| Amortización | Parte del anticipo que se descuenta de cada estimación. |
| Fondo de garantía | Porcentaje que el cliente retiene hasta el cierre de la obra. |
| Número generador | Medida de campo que respalda una cantidad estimada. |
| Visto bueno | Aprobación que se pide cuando una operación pasa de cierto monto. |
| Asignación de planta | Herramienta que se queda a cargo de una obra o persona, sin fecha de regreso. |
| Copia fija | Foto de un documento en el momento de enviarlo. No cambia después. |
| ICSOE / SISUB | Informes cuatrimestrales ante el IMSS y el Infonavit. |

# 2. Actores y roles

| Rol | Quién es | Dónde trabaja | Qué hace |
|---|---|---|---|
| Administrador | Dueño o socio | Web y móvil | Todo, incluidos usuarios, módulos y aprobaciones. |
| Supervisor | Cabo o encargado general | Móvil y web | Lleva todas las obras y edita cotizaciones. No ve la utilidad ni los datos fiscales. |
| Residente de obra | Encargado de ciertas obras | Móvil y web | Lo mismo que el supervisor en campo, solo en sus obras asignadas. No ve cotizaciones ni clientes. |
| Contador | Contadora externa o interna | Web | Maneja la caja y los datos fiscales. Lee casi todo lo demás. |
| Compras | Encargado de compras | Web | Proveedores, materiales, requisiciones y órdenes. No paga. |
| Almacén | Encargado de almacén | Web | Recibe material, lleva existencias y traspasos. No ve precios en pantalla. |
| Colaborador | Trabajador de confianza en campo | Móvil | Captura asistencia, destajos y gastos. No ve sueldos. |
| Cliente | Dueño de la obra | Portal | Consulta su obra, responde cotizaciones, extras y estimaciones, y reporta garantías. |
| Sin cuenta | Contratista que usa la app sola | Móvil | Todo lo del móvil, con los datos solo en ese teléfono. |

# 3. Catálogo de módulos

Cada empresa prende lo que usa. Apagar un módulo lo oculta para todos y conserva sus datos. *Obras y clientes* siempre está prendido.

| Módulo | Qué resuelve | Necesita | Móvil | Web | De inicio |
|---|---|---|---|---|---|
| Obras y clientes | Base de todo | – | Sí | Sí | Sí |
| Cotizaciones y presupuesto | Cotizar y llevar el presupuesto | – | Sí | Sí | Sí |
| Caja de la obra | Entradas, salidas, comprobantes y estado de cuenta | – | Sí | Sí | Sí |
| Equipo, asistencia y raya | Gente, pase de lista y pago semanal | – | Sí | Sí | Sí |
| Cuadrillas y destajo | Equipos con cabo y destajo repartido | Equipo | Sí | Sí | Sí |
| Proyección de la raya | Cuánto se va a pagar la próxima semana | Equipo | Sí | Sí | Sí |
| Tratos con maestros y socios | Acuerdos de palabra | – | Sí | Sí | Sí |
| Portal del cliente | Acceso del cliente a su obra | – | No aplica | Sí | Sí |
| Extras y cambios | Trabajos fuera de presupuesto | Cotizaciones | No | Sí | No |
| Ganancia por obra | Utilidad y semáforo | Cotizaciones | No | Sí | No |
| Datos para facturar | Hoja por cobro y paquete del contador | Cotizaciones | No | Sí | No |
| Avance y estimaciones | Cobro por avance | Cotizaciones | No | Sí | No |
| Compras y material | Pedir, comprar, recibir y pagar | – | No | Sí | No |
| Bitácora con fotos | Evidencia diaria | – | Sí | Sí | No |
| Programa de obra | Fechas por partida | – | No | Sí | No |
| Seguridad en obra | Revisión diaria, protección e incidentes | – | No | Sí | No |
| Herramienta y maquinaria | Inventario y préstamos | – | No | Sí | No |
| Contratos de subcontrato | Contrato con retención | Tratos | No | Sí | No |
| Garantías | Reportes después de la entrega | – | No | Sí | No |
| IMSS, SIROC y REPSE | Recordatorios y expedientes | – | No | Sí | No |
| Listas de material | Piezas por plano con casilla | – | Sí | W* | No |

El móvil marca como «Disponibles en la web» los módulos prendidos que todavía no tiene. Varios de ellos sí se asoman en los widgets de Android (§5.17).

# 4. Reglas de negocio

## 4.1 Reglas del Documento 02 y su cumplimiento

| ID | Regla | Cómo quedó |
|---|---|---|
| RN-01 | La semana va de lunes 00:00 a domingo 23:59, hora del centro de México. | Hecho. |
| RN-02 | La jornada se registra en 1, ¾, ½ o falta. | Hecho en las pantallas. La base no limita el valor de la fracción por sí sola. |
| RN-03 | Una persona no pasa de una jornada por día entre todas las obras. | Hecho. Lo impiden el móvil, la web y la base. |
| RN-04 | El sueldo de un día es el vigente ese día. | **No se cumple.** Solo se guarda el sueldo actual (BR-01). |
| RN-05 | Raya = días por sueldo + destajos − anticipos − descuentos. | **Parcial.** La raya real no resta anticipos ni descuentos (BR-02), y el destajo solo cuenta para quien cobra por destajo (BR-03). |
| RN-06 | Un sueldo mensual se pasa a diario con el divisor que se defina. | Hecho. Se calcula sobre 52 semanas al año (RN-16). |
| RN-07 | La bolsa de destajo se reparte en porcentajes que suman 100 y el reparto es exacto. | Hecho. El último miembro absorbe la diferencia de centavos. |
| RN-08 | Saldo = entradas − salidas. | Hecho. |
| RN-09 | Subtotal, descuento, IVA y total del presupuesto. | Hecho. |
| RN-10 | El sistema sugiere y el dueño decide en las notas de trato. | Hecho. |
| RN-11 | Lo emitido no cambia. | **Parcial.** Se cumple en extras, estimaciones y órdenes de compra, que guardan copia fija. No en la raya de semanas pasadas (BR-01). |
| RN-12 | El cliente nunca ve salidas de dinero. | Hecho. Lo garantiza la base. |
| RN-13 | Apagar un módulo no borra ni bloquea datos. | Hecho. |
| RN-14 | Nada se borra físicamente en la operación. | Hecho. El borrado físico de obras, presupuesto y personas queda solo para el administrador. |
| RN-15 | La utilidad la ven solo el dueño y la contadora. | Hecho. La decisión D-01 quedó en «no» para el supervisor. |

## 4.2 Reglas agregadas durante la construcción

| ID | Regla |
|---|---|
| RN-16 | Salario diario = sueldo del periodo ÷ días del periodo. Con 6 días por semana: semanal ÷ 6, quincenal ÷ 13, mensual ÷ 26. Con 5 o 7 días se ajusta en proporción. |
| RN-17 | Si una persona no tiene sueldo propio, cuenta el de su puesto. Sin puesto ni sueldo, la raya la cuenta en $0 y se avisa. |
| RN-18 | La tasa de IVA se congela en cada cotización al crearla. Cambiar el IVA por defecto no altera las anteriores. |
| RN-19 | Si el contratista cambia una cotización ya aceptada, el cliente ve qué cambió y debe aprobarlo de nuevo. |
| RN-20 | Un extra se congela al enviarse. Para corregirlo se cancela y se hace otro a partir de él. |
| RN-21 | Solo los extras aprobados se suman a lo que debe el cliente, en renglón aparte. |
| RN-22 | Pendiente por cobrar = costo total − cobrado sin IVA. El IVA cobrado se muestra por separado porque no es ingreso de la empresa. |
| RN-23 | Una estimación no puede pasar de lo contratado por partida. Lo hecho de más se cobra con un extra. |
| RN-24 | La amortización nunca pasa del anticipo pendiente ni deja el neto en negativo. En el finiquito se descuenta todo lo que falte. |
| RN-25 | El pago de una orden de compra crea sola la salida de caja como material. No se captura dos veces. |
| RN-26 | Una entrada de bitácora se cierra 24 horas después de llegar al servidor. Después solo admite aclaraciones. |
| RN-27 | Las aclaraciones de la bitácora no se editan ni se borran. |
| RN-28 | La obra se registra en el SIROC dentro de los 5 días hábiles siguientes al inicio. El aviso de terminación tiene el mismo plazo. |
| RN-29 | El REPSE dura 3 años y la renovación se abre 3 meses antes. |
| RN-30 | ICSOE y SISUB se entregan a más tardar el 17 de enero, mayo y septiembre; si es inhábil, el siguiente día hábil. |
| RN-31 | Los datos de salud de un incidente los ve solo el administrador. |
| RN-32 | Una herramienta tiene un solo préstamo abierto a la vez. Un préstamo cerrado no se modifica. |
| RN-33 | Siempre debe quedar al menos un administrador en la empresa. |
| RN-34 | El sistema no factura, no calcula cuotas ni impuestos de nómina y no se conecta al SAT, IMSS, STPS ni Infonavit. Nunca pide e.firma ni contraseñas. |
| RN-35 | En las listas de material se captura lo que marca el plano. Si falta una medida, se avisa; no se supone. |
| RN-36 | Los widgets del teléfono nunca muestran dinero. |

# 5. Requisitos funcionales por módulo

Los identificadores del Documento 02 se conservan. Los nuevos siguen la numeración de su módulo.

## 5.1 Cuenta, empresa y acceso (ACC)

| ID | Requisito | Dónde | Estado |
|---|---|---|---|
| RF-ACC-01 | Usar la app sin cuenta, como instalación de un solo dueño. | M | Hecho |
| RF-ACC-02 | Registrarse con correo y contraseña. La empresa solo pide su nombre. | M W | Hecho. En el móvil se crea la cuenta; la empresa se crea en la web. |
| RF-ACC-03 | Invitar al personal con un código de 6 dígitos que vale 72 horas y sirve una vez. | W | Hecho |
| RF-ACC-04 | Recuperar la contraseña por correo. | W | Hecho |
| RF-ACC-05 | Cambiar de cuenta en el teléfono, avisando si hay cambios sin subir. | M | Hecho |
| RF-ACC-06 | Vincular a una empresa una app que se usaba sin cuenta, sin perder lo capturado. | M | Hecho |
| RF-ACC-07 | Invitar a un socio por correo. Entra como administrador. | W | Hecho |
| RF-ACC-08 | Dar acceso a un cliente con un código de 6 dígitos que vale 10 minutos. | W | Hecho |
| RF-ACC-09 | Bloquear el canje 15 minutos tras 8 intentos fallidos en 15 minutos. | M W | Hecho |
| RF-ACC-10 | Cambiar el rol de una persona, asignarle obras o quitarle el acceso sin borrar lo que capturó. | W | Hecho |
| RF-ACC-11 | Cambiar nombre a mostrar, correo y contraseña. | W | Hecho |
| RF-ACC-12 | Consultar el registro de actividad por persona, tipo y fechas. | W | Hecho |
| RF-ACC-13 | Rehacer la copia del teléfono con los datos de la nube. | M | Hecho |

## 5.2 Módulos y registro (MOD)

| ID | Requisito | Dónde | Estado |
|---|---|---|---|
| RF-MOD-01 | El administrador prende y apaga módulos. Las dependencias se activan solas. | W | Hecho |
| RF-MOD-02 | Cuestionario al registrarse que sugiere módulos. Se puede saltar. | W | Hecho |
| RF-MOD-03 | Un módulo apagado muestra su aviso y, al administrador, el botón para activarlo. | W | Hecho |
| RF-MOD-04 | El móvil oculta los módulos que no tiene y los lista como «Disponibles en la web». | M | Hecho |
| RF-MOD-05 | Avisar qué otros módulos se apagan al apagar uno, y confirmar. | W | Hecho |
| RF-MOD-06 | Tarjeta «Siguiente paso» según el tipo de empresa. | W | Hecho |
| RF-MOD-07 | Sugerir Compras cuando ya hay más de tres gastos de material. Se puede descartar para siempre. | W | Hecho |

## 5.3 Obras y clientes (OBR)

| ID | Requisito | Dónde | Estado |
|---|---|---|---|
| RF-OBR-01 | Alta y edición de obra: nombre, cliente, ubicación y fecha de inicio. | M W | Parcial. El estado es activa o archivada; no existen «pausada» ni «terminada». |
| RF-OBR-02 | Presupuesto por secciones y partidas, capturado o tomado de una cotización. | M W | Hecho. La captura directa está en la web; el móvil lo recibe de la cotización o de un archivo. |
| RF-OBR-03 | Cambiar de una obra a otra sin volver a la lista. | M W | Hecho |
| RF-OBR-04 | Alta de clientes con correo y teléfono. | W | Hecho. En el móvil el cliente es texto libre. |
| RF-OBR-05 | Buscar sin importar acentos, filtrar por activas o archivadas y ordenar (nombre, fecha u orden propio). | M W | Hecho |
| RF-OBR-06 | Archivar y reactivar una obra. | M W | Hecho |
| RF-OBR-07 | Vista rápida de la obra desde la lista. | W | Hecho |
| RF-OBR-08 | Importar una obra completa desde una plantilla de Excel. | W | Hecho |
| RF-OBR-09 | Buscar obras, personas y secciones con Ctrl + K. | W | Hecho |
| RF-OBR-10 | Registrar el avance a mano (0 a 100 %) y la tasa de IVA de la obra. | W | Hecho |

## 5.4 Equipo y cuadrillas (EQP)

| ID | Requisito | Dónde | Estado |
|---|---|---|---|
| RF-EQP-01 | Colaboradores con puesto, teléfono, contacto de emergencia y estado. | M W | Hecho |
| RF-EQP-02 | Puestos con salario por día. | M W | Parcial. El puesto no guarda si se paga por semana o por mes (decisión D-05). |
| RF-EQP-03 | Sueldo con fecha de vigencia e historial. | M W | Parcial. Hay sueldo por persona y periodo, sin vigencia ni historial (BR-01). |
| RF-EQP-04 | Asignar a una o varias obras y desvincular sin perder historial. | M W | Hecho |
| RF-EQP-05 | Ordenar las listas por nombre, puesto, fecha o a mano. | M W | Hecho |
| RF-EQP-06 | Cuadrillas con especialidad, cabo, miembros y obras, con historial. | M W | Hecho |
| RF-EQP-07 | Mandar a toda la cuadrilla a una obra de una vez. | W | Hecho |
| RF-EQP-08 | Avisar de personas sin puesto ni sueldo. | M W | Hecho |
| RF-EQP-09 | Ver el historial de obras de una persona. | M W | Hecho |

## 5.5 Asistencia (ASI)

| ID | Requisito | Dónde | Estado |
|---|---|---|---|
| RF-ASI-01 | Pase de lista del día para todas las obras activas, agrupado por cuadrilla. | M W | Hecho |
| RF-ASI-02 | Marcar falta, medio, tres cuartos o completo. | M W | Hecho |
| RF-ASI-03 | Marcar a todos completos, con deshacer. | M W | Hecho. El deshacer del marcado masivo está en el móvil. |
| RF-ASI-04 | Impedir y explicar más de una jornada por día. | M W | Hecho |
| RF-ASI-05 | Vista semanal por obra. | M W | Hecho |
| RF-ASI-06 | Mostrar si cada registro está guardado o ya subió. | M W | Hecho |
| RF-ASI-07 | Alta rápida de una persona desde el pase de lista. | M W | Hecho |
| RF-ASI-08 | Mover a una persona a otra obra o quitarla, desde la misma pantalla. | M W | Hecho |
| RF-ASI-09 | Pasar lista sin señal. | M W | Hecho. En la web requiere haber abierto la pantalla antes con señal. |

## 5.6 Nómina, destajo y proyección (NOM)

| ID | Requisito | Dónde | Estado |
|---|---|---|---|
| RF-NOM-01 | Calcular la raya semanal por obra y persona, con detalle. | M W | Hecho |
| RF-NOM-02 | Registrar destajos individuales. | M W | Hecho |
| RF-NOM-03 | Registrar anticipos y descuentos. | M W | Parcial. Solo existen dentro de la proyección (BR-02). |
| RF-NOM-04 | Registrar la raya como salida de caja. | M W | Hecho |
| RF-NOM-05 | PDF de la raya. | M W | Hecho |
| RF-NOM-06 | Bolsa de destajo por cuadrilla. | M W | Hecho |
| RF-NOM-07 | Proyección con días, destajos, anticipos, descuentos, salarios y préstamos entre obras. | M W | Hecho. El escenario no se guarda. |
| RF-NOM-08 | Recordatorio semanal del día de raya. | M | Hecho |
| RF-NOM-09 | Simular la semana completa ignorando lo capturado. | M W | Hecho |
| RF-NOM-10 | PDF de la proyección con marca de agua. | M W | Hecho |

## 5.7 Caja (CAJ)

| ID | Requisito | Dónde | Estado |
|---|---|---|---|
| RF-CAJ-01 | Entradas y salidas con fecha, monto, concepto, nombre y método. | M W | Hecho. El móvil registra con la fecha del día. |
| RF-CAJ-02 | Adjuntar comprobante (foto o PDF). | M W | Hecho. Subirlo requiere señal. |
| RF-CAJ-03 | Ligar un gasto a una partida. | M | Hecho |
| RF-CAJ-04 | Mostrar saldo, costo, recibido y pendiente. | M W | Hecho, con una diferencia entre plataformas en obras con IVA (BR-04). |
| RF-CAJ-05 | Importar estado de cuenta con vista previa y duplicados. | M W | Hecho. Excel y CSV en ambas; PDF solo en la web. |
| RF-CAJ-06 | PDF de caja y de estado de cuenta. | M W | Hecho |
| RF-CAJ-07 | Clasificar la salida: mano de obra, material, subcontrato, indirecto u otro. | W | Hecho |
| RF-CAJ-08 | Resumen de pagado por persona y recibido por tipo. | M W | Hecho |
| RF-CAJ-09 | Nota de conciliación. | M W | Hecho |
| RF-CAJ-10 | Exportar el estado de cuenta a Excel. | W | Hecho |
| RF-CAJ-11 | Filtrar movimientos por texto, fechas, tipo y canal. | W | Hecho |
| RF-CAJ-12 | Separar el IVA cobrado según la tasa de la obra. | W | Hecho |

## 5.8 Cotizaciones y catálogo (COT)

| ID | Requisito | Dónde | Estado |
|---|---|---|---|
| RF-COT-01 | Secciones y partidas con clave, concepto, unidad, cantidad y precio. | M W | Hecho |
| RF-COT-02 | Catálogo con autocompletado y 239 conceptos de fábrica. | M W | Hecho |
| RF-COT-03 | Clave automática de partida. | M W | Hecho |
| RF-COT-04 | Importar partidas desde texto pegado. | M W | Hecho |
| RF-COT-05 | Ajustar precios por porcentaje o hasta un precio final. | M W | Hecho. El ajuste a precio final está en la web. |
| RF-COT-06 | IVA y descuento. | M W | Hecho |
| RF-COT-07 | Estados, duplicar, vincular y convertir en obra. | M W | Hecho |
| RF-COT-08 | Adjuntar fotos y planos. | M W | Hecho |
| RF-COT-09 | Registrar pagos del cliente. | M W | Hecho |
| RF-COT-10 | PDF de la cotización. | M W | Hecho |
| RF-COT-11 | Pedir de nuevo la aprobación si cambia una cotización aceptada. | W P | Hecho |
| RF-COT-12 | Cliente y nombre de proyecto opcionales. | M W | Hecho |
| RF-COT-13 | Editar el párrafo final de cada documento. | M W | Hecho |

## 5.9 Tratos con maestros y socios (NOT)

| ID | Requisito | Dónde | Estado |
|---|---|---|---|
| RF-NOT-01 | Nota por obra con renglones de concepto, deducción, pago o texto. | M W | Hecho |
| RF-NOT-02 | Total y saldo sugeridos que se pueden fijar a mano. | M W | Hecho. Se fijan en la web; el móvil los muestra y los respeta. |
| RF-NOT-03 | Estado abierta o liquidada y PDF. | M W | Hecho |
| RF-NOT-04 | Armar la nota pegando el mensaje de WhatsApp. | W | Hecho |
| RF-NOT-05 | Buscar el destinatario en el equipo o escribir cualquier nombre. | M W | Hecho |
| RF-NOT-06 | Elegir si el PDF enseña el porcentaje de cada deducción. | M W | Hecho |

## 5.10 Portal del cliente (POR)

| ID | Requisito | Dónde | Estado |
|---|---|---|---|
| RF-POR-01 | Ver cotizaciones y aceptarlas o rechazarlas. | P | Hecho |
| RF-POR-02 | Ver el estado de cuenta: total, pagado y pendiente, sin salidas. | P | Hecho |
| RF-POR-03 | Ver el avance de la obra. | P | Hecho |
| RF-POR-04 | Comparar los cambios de una cotización aceptada y aprobarlos. | P | Hecho |
| RF-POR-05 | Aprobar o rechazar extras, con motivo. | P | Hecho |
| RF-POR-06 | Autorizar o rechazar estimaciones, con motivo. | P | Hecho |
| RF-POR-07 | Ver las entradas de bitácora publicadas, con fotos. | P | Hecho |
| RF-POR-08 | Reportar un problema de garantía con fotos y seguir su avance. | P | Hecho |
| RF-POR-09 | Capturar sus propios datos para factura. | P | Hecho |
| RF-POR-10 | Descargar PDF de cotización y estado de cuenta. | P | Hecho |

## 5.11 Resumen, reportes y documentos (REP)

| ID | Requisito | Dónde | Estado |
|---|---|---|---|
| RF-REP-01 | Tablero con contadores, cotizaciones por cerrar, flujo, gasto y saldo por obra. | M W | Hecho |
| RF-REP-02 | PDF globales de flujo, raya, presupuestos y asistencia. | M | Hecho |
| RF-REP-03 | Personalizar PDF: logo, color, marca de agua, firmas, contacto y párrafo final. | M W | Hecho. Logo y firma en imagen son de cada teléfono. |
| RF-REP-04 | Respaldar e importar toda la información. | M | Hecho |
| RF-REP-05 | Párrafo final en tres niveles: documento, empresa y predeterminado. | M W | Hecho |

## 5.12 Sincronización (SIN)

| ID | Requisito | Dónde | Estado |
|---|---|---|---|
| RF-SIN-01 | Subir y bajar cambios sin intervención. | M | Hecho |
| RF-SIN-02 | Mostrar pendientes y la última subida completa. | M | Hecho |
| RF-SIN-03 | Pantalla de conflictos con las dos versiones. | M | Hecho, para jornadas duplicadas. |
| RF-SIN-04 | Explicar los rechazos en lenguaje de obra, con detalle para soporte. | M | Hecho |
| RF-SIN-05 | Conservar el texto de una entrada de bitácora rechazada y ofrecerlo como aclaración. | M | Hecho |

## 5.13 Extras y utilidad (EXT, UTL)

| ID | Requisito | Dónde | Estado |
|---|---|---|---|
| RF-EXT-01 | Crear un extra con motivo, fecha, foto y conceptos. | W | Hecho |
| RF-EXT-02 | Enviarlo al cliente, congelado y con folio. | W | Hecho |
| RF-EXT-03 | Que el cliente lo apruebe o rechace con motivo. | P | Hecho |
| RF-EXT-04 | Sumar lo aprobado al estado de cuenta en renglón aparte. | W P | Hecho |
| RF-EXT-05 | Cancelar y crear uno nuevo a partir de otro. | W | Hecho |
| RF-EXT-06 | PDF del extra. | W | Hecho |
| RF-UTL-01 | Utilidad de la obra: contratado contra costo real por categoría. | W | Hecho |
| RF-UTL-02 | Proyectar cómo terminará la obra según el avance. | W | Hecho |
| RF-UTL-03 | Semáforo contra el margen objetivo de la empresa o de la obra. | W | Hecho |
| RF-UTL-04 | Comparar todas las obras, primero las que necesitan atención. | W | Hecho |
| RF-UTL-05 | Utilidad por partida. | – | Pendiente |

## 5.14 Datos para facturar (FIS)

| ID | Requisito | Dónde | Estado |
|---|---|---|---|
| RF-FIS-01 | Datos fiscales de la empresa y del cliente, con formato validado. | W P | Hecho |
| RF-FIS-02 | Hoja por cobro en el orden que pide el SAT, con botones para copiar y PDF. | W | Hecho |
| RF-FIS-03 | Sugerir claves del SAT, sujetas a confirmación del contador. | W | Hecho |
| RF-FIS-04 | Leer el XML timbrado y llenar folio, fecha y total. | W | Hecho |
| RF-FIS-05 | Marcar cobros que no requieren factura y regresarlos a pendientes. | W | Hecho |
| RF-FIS-06 | Listar complementos de pago pendientes. | W | Hecho |
| RF-FIS-07 | Paquete mensual para el contador: Excel de 6 hojas y archivos en ZIP. | W | Hecho |
| RF-FIS-08 | Exportar al formato de carga de un sistema de facturación. | – | Pendiente, se hará si un usuario lo pide. |

## 5.15 Avance, estimaciones y compras (EST, COM)

| ID | Requisito | Dónde | Estado |
|---|---|---|---|
| RF-EST-01 | Registrar avance por partida: lo hecho, el acumulado o el porcentaje, con nota de medición. | W | Hecho |
| RF-EST-02 | Condiciones del contrato: anticipo, amortización, fondo, IVA y otras retenciones. | W | Hecho |
| RF-EST-03 | Proponer la estimación con lo hecho que no se ha cobrado. | W | Hecho |
| RF-EST-04 | Calcular amortización, IVA, fondo, retenciones y neto. | W | Hecho |
| RF-EST-05 | Enviar y que el cliente autorice, o registrar una autorización recibida por fuera. | W P | Hecho |
| RF-EST-06 | Marcar cobrada y ligarla a una entrada de caja nueva o existente. | W | Hecho |
| RF-EST-07 | PDF con números generadores. | W | Hecho |
| RF-EST-08 | Comparar avance físico contra financiero. | W P | Hecho |
| RF-COM-01 | Catálogo de materiales y proveedores con días de crédito. | W | Hecho |
| RF-COM-02 | Requisición desde la obra. | W | Hecho. Aún no desde el móvil. |
| RF-COM-03 | Aprobar o rechazar con motivo. | W | Hecho |
| RF-COM-04 | Armar órdenes agrupadas por obra y proveedor, o una compra directa. | W | Hecho |
| RF-COM-05 | Emitir, cancelar e imprimir la orden. | W | Hecho |
| RF-COM-06 | Registrar entregas con foto de la remisión y calcular faltantes. | W | Hecho |
| RF-COM-07 | Pagar y crear la salida de caja automáticamente. | W | Hecho |
| RF-COM-08 | Ligar la factura del proveedor leyendo su XML. | W | Hecho |
| RF-COM-09 | Existencias por obra: consumos, traspasos y ajustes por conteo. | W | Hecho |
| RF-COM-10 | Saldo por pagar a proveedores con vencidos. | W | Hecho |

## 5.16 Operación de obra (BIT, PRO, SEG, HER, POS, LIS)

| ID | Requisito | Dónde | Estado |
|---|---|---|---|
| RF-BIT-01 | Entrada con fecha, tipo, clima, texto, personal y fotos. | M W | Hecho. Hasta 10 fotos por entrada. |
| RF-BIT-02 | Cierre a las 24 horas y aclaraciones. | M W | Hecho |
| RF-BIT-03 | Traer el personal del pase de lista. | M W | Hecho |
| RF-BIT-04 | Publicar u ocultar cada entrada al cliente. | M W | Hecho. En el móvil requiere señal. |
| RF-BIT-05 | Capturar sin señal. | M | Hecho |
| RF-BIT-06 | PDF por periodo, completo o para el cliente. | W | Hecho |
| RF-PRO-01 | Fechas de inicio y fin por partida, sección o concepto libre. | W | Hecho |
| RF-PRO-02 | Vista de barras y aviso de atrasos. | W | Hecho |
| RF-PRO-03 | Mostrar el avance real de cada partida. | W | Hecho |
| RF-SEG-01 | Revisión diaria con 23 puntos basados en la NOM-031-STPS-2011. | W | Hecho |
| RF-SEG-02 | Entrega de equipo de protección con firma o foto. | W | Hecho |
| RF-SEG-03 | Registro de accidentes, casi accidentes y condiciones inseguras. | W | Hecho |
| RF-SEG-04 | Datos de salud separados, solo para el administrador. | W | Hecho |
| RF-SEG-05 | Recordar el aviso ST-7 y guardar su comprobante. | W | Hecho |
| RF-HER-01 | Inventario con tipo, estado, serie y costo. | W | Hecho |
| RF-HER-02 | Préstamo con fecha de regreso y asignación de planta. | W | Hecho |
| RF-HER-03 | Registrar el regreso y su estado, con historial. | W | Hecho |
| RF-HER-04 | Semáforo de lo que no ha regresado. | W | Hecho |
| RF-POS-01 | Fecha de entrega y meses de garantía por obra. | W | Hecho |
| RF-POS-02 | Reporte del cliente o de la oficina, hasta 8 fotos. | W P | Hecho |
| RF-POS-03 | Seguimiento con estados, visita y respuesta al cliente. | W | Hecho |
| RF-LIS-01 | Lista por obra con plano, secciones, piezas y material suelto. | M W* | Hecho |
| RF-LIS-02 | Armar la lista pegando la nota de WhatsApp. | M W* | Hecho |
| RF-LIS-03 | Palomear en obra, con quién y cuándo. | M W* | Hecho |
| RF-LIS-04 | Sumar piezas, metros y estribos. | M W* | Hecho |
| RF-LIS-05 | PDF con lo palomeado o en blanco. | M W* | Hecho |
| RF-LIS-06 | Despiece de varilla, muros y concreto. | – | Pendiente (fases 2 a 4) |

## 5.17 Cumplimiento, subcontratos y organización (CUM, SUB, ORG, WID)

| ID | Requisito | Dónde | Estado |
|---|---|---|---|
| RF-CUM-01 | SIROC por obra con plazo en días hábiles y acuse. | W | Hecho |
| RF-CUM-02 | REPSE de la empresa con vigencia. | W | Hecho |
| RF-CUM-03 | ICSOE y SISUB con fecha límite y acuse. | W | Hecho |
| RF-CUM-04 | Expediente de subcontratistas con vencimientos. | W | Hecho |
| RF-CUM-05 | NSS, CURP y RFC de los trabajadores, solo para administrador y contador. | W | Hecho |
| RF-CUM-06 | Raya de un periodo en Excel para el contador. | W | Hecho |
| RF-SUB-01 | Contrato nuevo o a partir de una nota de trato. | W | Hecho |
| RF-SUB-02 | Conceptos, forma de pago, cláusulas editables y PDF. | W | Hecho |
| RF-SUB-03 | Pagos con retención y salida de caja. | W | Hecho |
| RF-ORG-01 | Roles residente, compras y almacén. | W M | Hecho. Compras y almacén entran al móvil en solo lectura. |
| RF-ORG-02 | Visto bueno desde cierto monto. | W | Hecho |
| RF-ORG-03 | Varias razones sociales en una cuenta. | – | Pendiente, sin demanda todavía. |
| RF-WID-01 | Diez widgets y atajos del ícono en Android. | M | Hecho |
| RF-AYU-01 | Ayuda ⓘ junto a cada apartado y recorrido guiado en tres alcances. | W | Hecho |
| RF-AYU-02 | Tutorial de inicio. | M | Hecho |

# 6. Requisitos no funcionales

| ID | Requisito | Evidencia | Estado |
|---|---|---|---|
| RNF-01 | Toda función de campo opera sin red. | Base local en el móvil; cola de marcas en la web. | Hecho en lo disponible en el móvil. Faltan requisición y avance. |
| RNF-02 | Pase de lista de 40 personas en menos de 2 s y raya en menos de 1 s. | – | Sin medición formal (PA-14). |
| RNF-03 | Aislamiento entre empresas en el servidor. | 450 políticas y pruebas por rol. | Hecho |
| RNF-04 | El móvil y la web dan el mismo número. | Pruebas espejo en Dart y TypeScript. | Parcial (BR-04 y BR-05). |
| RNF-05 | Lenguaje de obra, sin errores técnicos crudos. | Catálogo de rechazos explicados. | Hecho |
| RNF-06 | Contraste AA y toques de 48 dp. | 80 pruebas de contraste en el móvil. | Parcial (BR-06). |
| RNF-07 | Español de México, pesos y hora de México. | Formato es_MX. | Hecho |
| RNF-08 | Cálculos de dinero con pruebas. | Documento 09. | Hecho |
| RNF-09 | Un solo código para Android e iOS. | Flutter. | Hecho. La app de iOS es para uso propio; los clientes usan la web instalable. |
| RNF-10 | Errores de producción reportados. | Sentry en web y móvil. | Hecho |
| RNF-11 | Registro de quién cambió qué. | Tabla `actividad`. | Hecho |
| RNF-12 | Aviso de privacidad. | Página publicada como borrador, sin indexar. | Parcial. Faltan datos legales del responsable. |

# 7. Estados y transiciones

## 7.1 Cotización

```mermaid
stateDiagram-v2
  direction LR
  [*] --> Borrador
  Borrador --> Enviada: enviar
  Enviada --> Borrador: revertir
  Enviada --> Aceptada: acepta el cliente o la oficina
  Enviada --> Rechazada
  Rechazada --> Borrador: reabrir
  Aceptada --> Convertida: convertir en obra
  Convertida --> [*]
```
*Figura 1. Estados de una cotización*

## 7.2 Extra

```mermaid
stateDiagram-v2
  direction LR
  [*] --> Borrador
  Borrador --> Enviada: enviar (se congela)
  Enviada --> Aprobada: aprueba el cliente
  Enviada --> Rechazada: rechaza con motivo
  Borrador --> Cancelada
  Enviada --> Cancelada
  Aprobada --> [*]: suma a lo que debe
```
*Figura 2. Estados de un extra*

## 7.3 Estimación

```mermaid
stateDiagram-v2
  direction LR
  [*] --> Borrador
  Borrador --> Enviada: enviar (se congela)
  Enviada --> Autorizada: portal u oficina
  Enviada --> Rechazada
  Autorizada --> Cobrada: se liga a caja
  Cobrada --> [*]
```
*Figura 3. Estados de una estimación*

## 7.4 Compra

```mermaid
flowchart LR
  A[Requisición pendiente] -->|aprobar| B[Aprobada]
  A -->|rechazar| X[Rechazada]
  B -->|armar orden| C[Orden en borrador]
  C -->|emitir| D[Emitida]
  D -->|llega una parte| E[Parcial]
  D -->|llega todo| F[Recibida]
  E --> F
  D -->|pagar| G[Salida de caja: material]
  F -->|pagar| G
```
*Figura 4. De la requisición al pago*

## 7.5 Otros estados

| Registro | Estados |
|---|---|
| Nota de trato | Abierta, Liquidada |
| Subcontrato | Borrador, Firmado, Terminado, Cancelado |
| SIROC | Pendiente, Registrada, Suspendida, Terminada, No aplica |
| Reporte de garantía | Recibido, En revisión, Visita programada, Resuelto, No procede |
| Garantía de la obra | Sin fecha de entrega, Vigente, Por vencer (30 días), Vencida |
| Herramienta | Buena, En reparación, De baja |
| Cobro fiscal | Por facturar, Facturado, No requiere |
| Visto bueno | Pendiente, Aprobada, Rechazada |
| Lista de material | Abierta, Cerrada |
| Registro sin subir (móvil) | Pendiente, Sincronizado, Error, Conflicto, Omitido |

# 8. Casos de uso

```mermaid
flowchart LR
  D([Administrador]) --> U1[Configurar empresa y usuarios]
  D --> U2[Cotizar y convertir en obra]
  D --> U3[Aprobar compras y vistos buenos]
  S([Supervisor / residente]) --> U4[Pasar lista]
  S --> U5[Registrar gasto, avance y bitácora]
  S --> U6[Pedir y recibir material]
  D --> U7[Calcular y registrar la raya]
  C([Contador]) --> U8[Pagar proveedores y facturar]
  C --> U9[Preparar paquete mensual]
  K([Cliente]) --> U10[Responder cotización, extra y estimación]
  K --> U11[Consultar cuenta y reportar garantía]
```
*Figura 5. Casos de uso principales por actor*

## CU-01 Registrar la empresa

| Elemento | Descripción |
|---|---|
| Actor | Dueño |
| Precondición | Cuenta creada con correo y contraseña |
| Flujo principal | 1. Elige «Estoy creando mi empresa». 2. Escribe el nombre. 3. Responde cómo trabaja y si factura. 4. Elige qué quiere resolver. 5. Revisa los módulos sugeridos. 6. Entra al panel. |
| Alternos | Saltar las preguntas: se activan los módulos de un contratista con cuadrillas. |
| Resultado | Empresa creada, usuario administrador y catálogo cargado |
| Reglas | RN-13, RN-33 |

## CU-02 Invitar a una persona

| Elemento | Descripción |
|---|---|
| Actor | Administrador |
| Flujo principal | 1. Ajustes → Usuarios → Invitar persona. 2. Nombre y rol. 3. Se genera un código de 6 dígitos. 4. Lo dicta. 5. La persona crea su cuenta y lo escribe. |
| Alternos | Socio: se invita por correo. Cliente: el código se genera en su ficha y vale 10 minutos. Código vencido: se genera otro. |
| Errores | Ocho intentos fallidos en 15 minutos bloquean el canje otros 15. |
| Resultado | La persona entra con su rol |

## CU-03 Pasar lista

| Elemento | Descripción |
|---|---|
| Actor | Supervisor, residente, administrador o colaborador |
| Precondición | Obra activa con personas asignadas que cobran por día |
| Flujo principal | 1. Abre el pase de lista. 2. Elige el día. 3. Marca a cada persona o a todos. 4. Cada marca se guarda en el dispositivo. 5. Se sube al haber señal. |
| Alternos | Persona nueva: se da de alta con el nombre. Persona prestada: se mueve de obra. |
| Errores | Si ya tiene jornada ese día en otra obra, se impide y se explica. Si el choque viene de otro teléfono, pasa a conflictos. |
| Reglas | RN-02, RN-03 |

## CU-04 Resolver un conflicto de jornada

| Elemento | Descripción |
|---|---|
| Actor | Quien pasó lista |
| Flujo principal | 1. Abre «Conflictos por resolver». 2. Compara lo de la nube con lo del teléfono. 3. Elige subir, eliminar o dejar solo en el teléfono. |
| Alternos | Decidir después. |
| Resultado | Una sola jornada por persona y día en la nube |

## CU-05 Calcular y registrar la raya

| Elemento | Descripción |
|---|---|
| Actor | Administrador o supervisor; el contador consulta |
| Flujo principal | 1. Abre la obra y la pestaña Nómina. 2. Elige la semana. 3. Revisa días, destajos y total. 4. Saca el PDF. 5. Registra la raya en caja. |
| Alternos | Agregar un destajo. Corregir una asistencia y volver. |
| Excepción | Persona en $0: le falta puesto o sueldo. |
| Reglas | RN-01, RN-05, RN-16, RN-17 |

## CU-06 Repartir un destajo de cuadrilla

| Elemento | Descripción |
|---|---|
| Actor | Administrador o supervisor |
| Flujo principal | 1. Abre la cuadrilla. 2. Elige obra, concepto y total. 3. Reparte en partes iguales o por porcentaje. 4. Guarda cuando suma 100. |
| Resultado | Un destajo por miembro; la suma es igual a la bolsa |
| Reglas | RN-07 |

## CU-07 Proyectar la raya

| Elemento | Descripción |
|---|---|
| Actor | Administrador, supervisor o contador (solo lectura) |
| Flujo principal | 1. Abre Proyección. 2. Elige la semana. 3. Llena los días. 4. Agrega destajos, anticipos o descuentos. 5. Comparte el PDF. |
| Resultado | Estimado de efectivo. No modifica la asistencia ni la nómina |

## CU-08 Registrar un movimiento de caja

| Elemento | Descripción |
|---|---|
| Actor | Administrador, supervisor, residente, contador o colaborador |
| Flujo principal | 1. En la obra, Caja → Entrada o Salida. 2. Concepto, monto y método. 3. Guarda. 4. Adjunta el comprobante. |
| Alternos | Importar un estado de cuenta completo. |
| Excepción | Sin señal no se puede adjuntar el comprobante; el movimiento sí se guarda. |

## CU-09 Cotizar y convertir en obra

| Elemento | Descripción |
|---|---|
| Actor | Administrador o supervisor |
| Flujo principal | 1. Nueva cotización. 2. Secciones y partidas desde el catálogo. 3. IVA y descuento. 4. Envía. 5. El cliente responde. 6. Se convierte en obra con su presupuesto. |
| Alternos | Vincular a una obra existente. Duplicar. Importar partidas de un texto. |
| Reglas | RN-09, RN-18, RN-19 |

## CU-10 Responder una cotización (cliente)

| Elemento | Descripción |
|---|---|
| Actor | Cliente |
| Flujo principal | 1. Entra al portal. 2. Abre la cotización. 3. Acepta o rechaza y confirma. |
| Alternos | Si el contratista la cambió después, ve el antes y el ahora y aprueba los cambios. |
| Resultado | Queda la respuesta y la copia fija de lo aceptado |

## CU-11 Cobrar un extra

| Elemento | Descripción |
|---|---|
| Actor | Residente o supervisor (borrador), administrador (envío), cliente (respuesta) |
| Flujo principal | 1. Nuevo extra con motivo. 2. Conceptos y foto. 3. Enviar. 4. El cliente aprueba. 5. Se suma a su cuenta. |
| Alternos | Pasa del monto configurado: espera visto bueno. Rechazado: se corrige en uno nuevo. |
| Reglas | RN-20, RN-21 |

## CU-12 Cobrar una estimación

| Elemento | Descripción |
|---|---|
| Actor | Residente (avance), administrador (estimación), cliente (autorización), contador (cobro) |
| Precondición | Obra con presupuesto por partidas |
| Flujo principal | 1. Condiciones del contrato. 2. Avance por partida. 3. Nueva estimación con lo hecho. 4. Revisa y envía. 5. El cliente autoriza. 6. Se marca cobrada y se liga a caja. |
| Alternos | Autorización en papel: la registra la oficina. Se hizo de más: se cobra con un extra. |
| Reglas | RN-23, RN-24 |

## CU-13 Comprar material

| Elemento | Descripción |
|---|---|
| Actor | Residente o supervisor (pide y recibe), administrador o compras (aprueba y compra), contador (paga) |
| Flujo principal | 1. Requisición en la obra. 2. Aprobación. 3. Orden por proveedor. 4. Emisión. 5. Recepción con remisión. 6. Pago. |
| Alternos | Compra directa sin requisición. Entrega parcial. Cancelación. |
| Resultado | Existencias y caja al día sin captura doble |
| Reglas | RN-25 |

## CU-14 Llevar la bitácora

| Elemento | Descripción |
|---|---|
| Actor | Administrador, supervisor, residente o colaborador asignado |
| Flujo principal | 1. Nueva entrada. 2. Tipo, clima y qué pasó. 3. Personal del pase de lista. 4. Fotos. 5. Guarda. |
| Alternos | Aclarar una entrada cerrada. Publicarla al cliente. |
| Reglas | RN-26, RN-27 |

## CU-15 Dar seguimiento a una garantía

| Elemento | Descripción |
|---|---|
| Actor | Cliente y oficina |
| Flujo principal | 1. El cliente reporta con fotos. 2. La oficina revisa y programa la visita. 3. Resuelve y responde. |
| Alternos | No procede: se exige explicar por qué. Aviso por teléfono: lo registra la oficina. |

## CU-16 Preparar el mes para el contador

| Elemento | Descripción |
|---|---|
| Actor | Contador o administrador |
| Flujo principal | 1. Abre Facturación. 2. Copia la hoja de cada cobro a su sistema. 3. Sube el XML. 4. Revisa complementos. 5. Descarga el paquete del mes. |
| Reglas | RN-34 |

## CU-17 Contratar a un subcontratista

| Elemento | Descripción |
|---|---|
| Actor | Administrador o contador |
| Flujo principal | 1. Convierte la nota en contrato. 2. Completa alcance, fondo y cláusulas. 3. Imprime y firma. 4. Registra pagos con retención. 5. Guarda su expediente. |

## CU-18 Registrar un incidente

| Elemento | Descripción |
|---|---|
| Actor | Residente, supervisor o administrador |
| Flujo principal | 1. Registra qué pasó y a quién. 2. El administrador anota aparte los datos de salud. 3. Marca el aviso al IMSS y guarda el comprobante. |
| Reglas | RN-31, RN-34 |

## CU-19 Prestar herramienta

| Elemento | Descripción |
|---|---|
| Actor | Administrador o supervisor; el residente registra regresos |
| Flujo principal | 1. Elige la herramienta. 2. Obra, responsable y fecha de regreso. 3. Registra el regreso y su estado. |
| Alternos | Asignación de planta, sin fecha. |
| Reglas | RN-32 |

## CU-20 Palomear una lista de material

| Elemento | Descripción |
|---|---|
| Actor | Residente, supervisor o administrador |
| Flujo principal | 1. Nueva lista. 2. Pega la nota o agrega piezas. 3. Revisa lo que no se entendió. 4. Palomea en obra. 5. Saca el PDF. |
| Reglas | RN-35 |

# 9. Permisos por función

**E** = captura y edita · **L** = solo consulta · un asterisco = solo en sus obras · **P** = solo lo propio · **–** = no lo ve. El detalle por tabla está en el Documento 06, §3.

| Función | Admin. | Superv. | Resid. | Contad. | Compras | Almac. | Colab. | Cliente |
|---|---|---|---|---|---|---|---|---|
| Usuarios, módulos, visto bueno | E | – | – | – | – | – | – | – |
| Obras | E | E | E* | L | – | – | L | P |
| Clientes | E | E | – | L | – | – | – | P |
| Cotizaciones | E | E | – | L | – | – | L | P |
| Equipo | E | E | L* | L | – | – | L | – |
| Asistencia y destajos | E | E | E* | L | – | – | E | – |
| Sueldos y raya | E | E | L* | L | – | – | – | – |
| Caja | E | E | E* | E | – | – | E | P (entradas) |
| Notas de trato | E | E | E* | L | – | – | – | – |
| Utilidad | E | – | – | L | – | – | – | – |
| Extras | E | E (borrador) | E* (borrador) | L | – | – | – | P (responde) |
| Estimaciones | E | L | L* | L y cobra | – | – | – | P (responde) |
| Avance | E | E | E* | L | – | – | – | P (general) |
| Datos para facturar | E | – | – | E | – | – | – | P |
| Requisiciones | E | E | E* | L | E | L | – | – |
| Órdenes de compra | E | L | L* | L y paga | E | L | – | – |
| Recepciones y existencias | E | E | E* | L | E | E | – | – |
| Bitácora | E | E | E* | L | – | – | E* | P (publicado) |
| Programa | E | E | E* | L | – | – | – | – |
| Seguridad | E | E | E* | Solo incidentes | – | – | – | – |
| Datos de salud | E | – | – | – | – | – | – | – |
| Herramienta | E | E | Regresos* | L | – | – | – | – |
| Garantías | E | E | E* | L | – | – | – | P |
| Subcontratos | E | L | L* | E | – | – | – | – |
| IMSS y papeles | E | – | – | E | – | – | – | – |
| Listas de material | E | E | E* | L | L | L | – | – |

Diferencias con la matriz del Documento 02:

- La contadora **sí** edita la caja. Lo decidió el dueño, porque ella ejecuta los pagos y guarda los comprobantes.
- El residente no ve cotizaciones; antes se planeó que las consultara.
- El colaborador captura asistencia, destajos y gastos; antes se planeó que solo viera lo propio.

# 10. Brechas conocidas

Diferencias entre lo que pedían los documentos base y lo que hace el sistema hoy.

| ID | Brecha | Efecto | Requisito | Prioridad sugerida |
|---|---|---|---|---|
| BR-01 | El sueldo no guarda fecha de vigencia ni historial. | Al subir un sueldo, la raya de semanas pasadas se recalcula con el nuevo. Lo ya registrado en caja no cambia. | RN-04, RN-11, RF-EQP-03, PA-04 | Alta |
| BR-02 | La raya real no resta anticipos ni descuentos. Solo existen en la proyección, que no se guarda. | El total de la raya no refleja lo que ya se adelantó. Hay que restarlo a mano. | RN-05, RF-NOM-03 | Alta |
| BR-03 | El destajo de una persona que cobra por día no se suma a su raya. | Si un miembro por día participa en una bolsa de destajo, su parte no aparece en el total. | RN-05 | Alta |
| BR-04 | El estado de cuenta del móvil no separa el IVA cobrado ni suma extras. | En obras con IVA o con extras, el pendiente no coincide con el de la web. | RNF-04 | Media |
| BR-05 | El indicador de cotizaciones pendientes del móvil usa siempre 16 % de IVA. | Con tasa de 8 % el indicador sale más alto que en la web. | RNF-04 | Baja |
| BR-06 | El filtro seleccionado en Cotizaciones y Equipo del móvil muestra texto oscuro sobre fondo oscuro. | Casi no se lee cuál filtro está activo. | RNF-06 | Media |
| BR-07 | La obra no tiene estados «pausada» ni «terminada». | Se usa archivar. | RF-OBR-01 | Baja |
| BR-08 | Requisiciones, avance y seguridad no se capturan desde el móvil. | En una obra sin señal hay que esperar a tener red. | RNF-01 | Media |
| BR-09 | La base no valida que la fracción sea ½, ¾ o 1. | Solo protege la suma por día. Las pantallas sí lo limitan. | RN-02 | Baja |
| BR-10 | Las páginas legales siguen marcadas como borrador. | No se pueden presentar como definitivas a clientes. | RNF-12 | Alta antes de vender |
| BR-11 | La web avisa que el móvil calcula 16 % fijo, pero el móvil ya respeta la tasa de cada cotización. | Texto de Ajustes desactualizado. Solo aplica a BR-05. | – | Baja |

# 11. Trazabilidad

## 11.1 De objetivos a requisitos

| Objetivo | Requisitos | Estado |
|---|---|---|
| OBJ-01 Raya en menos de 15 minutos | RF-ASI-01 a 09, RF-NOM-01 a 06 | Cumplido en función; faltan anticipos (BR-02) |
| OBJ-02 Sin pagos sin respaldo | RF-ASI-04, RF-NOM-01 | Cumplido |
| OBJ-03 Saldo al momento | RF-CAJ-01 a 12, RF-SIN-01 | Cumplido |
| OBJ-04 Cotizar en 10 minutos | RF-COT-01 a 13 | Cumplido |
| OBJ-05 El cliente consulta solo | RF-POR-01 a 10 | Cumplido |
| OBJ-06 Saber si la obra gana | RF-UTL-01 a 04 | Cumplido |
| OBJ-07 Cobrar los extras | RF-EXT-01 a 06 | Cumplido |

## 11.2 De módulos a código y datos

| Módulo | Rutas web | Código móvil | Tablas principales |
|---|---|---|---|
| Obras | `/admin/obras`, `/admin/clientes` | `presentation/obras` | `obras`, `clientes`, `obra_presupuesto` |
| Cotizaciones | `/admin/cotizaciones`, `/admin/catalogo` | `presentation/cotizaciones` | `cotizaciones`, `secciones`, `partidas`, `pagos` |
| Equipo | `/admin/equipo`, `/campo`, `/admin/obras/*/nomina` | `presentation/colaboradores`, `asistencia`, `nomina` | `colaboradores`, `colaborador_sueldo`, `asistencias`, `destajos` |
| Cuadrillas | `/admin/cuadrillas` | `presentation/cuadrillas` | `cuadrillas`, `cuadrilla_miembro` |
| Caja | `/admin/obras/*` | `presentation/obras` | `movimientos`, `obra_caja_nota` |
| Proyección | `/admin/proyeccion` | `presentation/nomina` | No guarda datos |
| Notas | `/admin/obras/*/notas` | `presentation/notas` | `nota_obra`, `nota_obra_renglon` |
| Portal | `/cliente` | – | Lee las de sus obras |
| Extras | `/admin/obras/*/extras` | – | `orden_cambio` |
| Utilidad | `/admin/rentabilidad`, `/admin/obras/*/utilidad` | – | `empresa_margen`, `obra_margen_objetivo` |
| Facturación | `/admin/facturacion` | – | `empresa_fiscal`, `cliente_fiscal`, `cobro_fiscal` |
| Estimaciones | `/admin/obras/*/avance`, `/estimaciones` | – | `avance_partida`, `estimaciones`, `obra_contrato` |
| Compras | `/admin/compras`, `/admin/obras/*/material` | – | `requisiciones`, `ordenes_compra`, `recepciones` |
| Bitácora | `/admin/obras/*/bitacora` | `presentation/bitacora` | `bitacora_entrada`, `bitacora_foto` |
| Programa | `/admin/obras/*/programa` | – | `programa_partida` |
| Seguridad | `/admin/obras/*/seguridad` | – | `seguridad_checklist`, `incidente`, `epp_entrega` |
| Herramienta | `/admin/herramienta` | – | `herramienta`, `herramienta_asignacion` |
| Subcontratos | `/admin/subcontratos` | – | `subcontrato`, `subcontrato_pago` |
| Garantías | `/admin/postventa` | – | `obra_garantia`, `garantia_reporte` |
| Cumplimiento | `/admin/cumplimiento` | – | `obra_siroc`, `empresa_repse`, `subcontratista` |
| Listas | `/admin/obras/*/listas` | `presentation/listas` | `lista_material` |

# 12. Fuera de alcance

Se mantiene lo acordado en el Documento 01, §7.2: no hay nómina fiscal, timbrado, conexión con SAT, IMSS, STPS o Infonavit, guardado de e.firma, ruta crítica, BIM ni licitaciones. Tampoco se piden datos fiscales para registrarse.
