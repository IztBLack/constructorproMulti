---
capitulos: si
titulo: Manual de usuario
subtitulo: Documento 07 · App móvil, web de oficina y portal del cliente
encabezado: Documento 07 — Manual de usuario
Proyecto: ConstructorPro — sistema de gestión de obras
Versión: 1.1
Fecha: 15 de diciembre de 2026
Corte: App móvil 1.9.0 (Android) y web en producción
Para quién: Dueños, supervisores, residentes, contadoras, compras, almacén y clientes
---

# 1. Antes de empezar

## 1.1 Qué es ConstructorPro

ConstructorPro junta tus obras, tu gente y tu dinero en un solo lugar. Tiene tres partes que comparten la misma información:

| Parte | Para qué | Dónde |
|---|---|---|
| App móvil | Trabajar en la obra, aun sin señal | Teléfono o tableta Android |
| Web de oficina | Revisar, cotizar, comprar, facturar y configurar | Navegador, en `/admin` |
| Portal del cliente | Que tu cliente consulte su obra y te responda | Navegador, en `/cliente` |

## 1.2 Qué puede hacer cada quien

| Si eres… | Empieza por |
|---|---|
| Dueño | Capítulos 2, 3 y 11 |
| Supervisor o residente | Capítulos 4, 5 y 8 |
| Contadora | Capítulos 6 y 9 |
| Compras o almacén | Capítulo 8, secciones 8.4 a 8.6 |
| Cliente de una obra | Capítulo 10 |

Lo que ves depende de tu rol y de los módulos que tu empresa tenga prendidos. Si no encuentras algo de este manual, revisa la sección 11.2 o pregunta al administrador.

Las pantallas de este manual usan empresas, personas y montos ficticios.

## 1.3 Palabras que vas a encontrar

| Palabra | Qué significa |
|---|---|
| Raya | Lo que se le paga a tu gente cada semana. |
| Destajo | Pago por un trabajo terminado, no por día. |
| Cabo | Quien dirige la cuadrilla. |
| Partida | Un concepto del presupuesto: descripción, unidad, cantidad y precio. |
| Extra | Trabajo que el cliente pide fuera del presupuesto. |
| Estimación | Cobro por lo que se avanzó en un periodo. |
| Requisición | Pedido de material desde la obra. |
| Pipeline | Suma de tus cotizaciones que todavía no responden. |

# 2. Primeros pasos

## 2.1 Crear tu cuenta y tu empresa

![Página de inicio de ConstructorPro](img/web/inicio.png)

1. Entra a la página de ConstructorPro y toca **Crear cuenta**.
2. Escribe tu correo y una contraseña de al menos 6 caracteres.
3. Elige **Estoy creando mi empresa**.
4. Escribe el nombre de tu empresa o cómo te conocen. Es lo que verán tus clientes.
5. Di cómo trabajas y qué quieres resolver primero. No se piden RFC ni datos fiscales.
6. Revisa las partes que se activaron y toca **Crear mi empresa**.

![Paso 2: cómo trabajas hoy](img/panel/onb2.png)

![Paso 3: qué quieres resolver primero](img/panel/onb3.png)

![Paso 4: las partes que se activan](img/panel/onb4.png)

> ¿Tienes prisa? Toca **Saltar las preguntas**. Se activa lo que usa un contratista con cuadrillas y lo cambias después en Ajustes → Módulos.

![Pantalla para crear la cuenta](img/web/registro.png)

## 2.2 Entrar si te invitaron

1. Crea tu cuenta con tu correo.
2. Elige **Me invitaron**.
3. Escribe el código de 6 dígitos que te dio el administrador.

El código sirve una sola vez y vale 72 horas. Si eres socio, te llega una invitación por correo en lugar de un código.

![Escribe el código que te dieron](img/panel/codigo.png)

## 2.3 Instalar la app en Android

1. Desde el teléfono, entra a la página y toca **Descargar para Android**.
2. Abre el archivo descargado.
3. Si Android pregunta, permite instalar apps de esa fuente. Es normal, porque la app no está en la Play Store.
4. Abre la app. El tutorial te explica cada parte; puedes omitirlo.

Para actualizar, repite los mismos pasos. Se instala encima y **conserva tus datos**. No la desinstales antes.

## 2.4 Usarla en iPhone

1. Abre la página en **Safari**. Otros navegadores no pueden instalarla.
2. Toca **Compartir → Añadir a inicio**.
3. Ábrela desde el ícono y entra al **Pase de lista** una vez con señal. Desde entonces también abre sin señal.

> Captura siempre desde el mismo ícono. Lo que marques sin señal en otro navegador no aparece en la app instalada.

## 2.5 Conectar el teléfono con la nube

La app funciona sin cuenta, pero entonces tus datos están solo en ese teléfono. Para compartirlos con la oficina:

1. Ve a **Ajustes → Nube y sincronización**.
2. Inicia sesión.
3. Si tu cuenta no tiene empresa, escribe tu **código de vinculación**.

Lo que ya tenías capturado sube a tu empresa. No se pierde.

## 2.6 Tu primera semana

| Día | Qué hacer |
|---|---|
| 1 | Crea los puestos con su salario por día. Da de alta a tu gente. |
| 1 | Crea tu primera obra y asígnale personas. |
| 2 | Pasa lista desde el teléfono. |
| 3 | Registra los gastos y pagos de la obra en Caja. |
| 5 | Revisa la raya y saca el PDF. |
| 6 | Registra la raya en caja e invita a tu contadora. |

# 3. Conoce las pantallas

## 3.1 En el teléfono

![Obras](img/movil/02_obras.png)
![Inicio](img/movil/05_inicio.png)
![Ajustes](img/movil/06_ajustes.png)

| Pestaña | Qué tiene |
|---|---|
| Obras | Lista de obras. Al tocar una ves Equipo, Asistencia, Nómina y Caja. |
| Cotizar | Tus cotizaciones. |
| Equipo | Tu gente y tus cuadrillas. |
| Inicio | Resumen de dinero y accesos rápidos a Pase de lista, Proyección y Catálogo. |
| Ajustes | Cuenta, empresa, respaldo y ayuda. |

En el detalle de la obra, el menú **⋮ Más acciones** tiene Bitácora, Notas, Listas de material, Importar movimientos y Proyectar la nómina.

## 3.2 En la computadora

El menú superior agrupa todo en **Obras, Gente, Dinero y Operación**. En pantallas pequeñas se abre con el botón **Menú**.

![Panel de oficina: indicadores y saldo de cada obra](img/panel/inicio.png)

![Finanzas del mes: lo que entró, lo que salió y en qué](img/panel/finanzas.png)

- **Ctrl + K** busca una obra, una persona o una sección desde cualquier pantalla.
- El ícono **ⓘ** junto a un título explica ese apartado.
- El **Recorrido guiado** te enseña sobre tus pantallas reales sin guardar nada. Hay tres alcances: Esencial, Operación diaria y Completo.

## 3.3 Señales que conviene reconocer

| Señal | Qué significa |
|---|---|
| Guardado en el teléfono · se sube después | Ya está a salvo. Falta que haya señal. |
| Por subir / Subido | Estado de cada registro. |
| No se subió | La nube no lo aceptó. Toca para ver por qué. |
| En conflicto | La persona ya tiene jornada ese día en otra obra. |
| Nube tachada | Sin conexión o sin cuenta. |

## 3.4 Ordenar las listas

Toca el botón de orden y elige por nombre, por fecha o tu propio orden. Si tocas la misma opción otra vez, se invierte. Con tu propio orden puedes arrastrar las filas.

# 4. Obras y clientes

## 4.1 Crear una obra

![Nueva obra](img/movil/20_nueva_obra.png)

1. En **Obras**, toca **Nueva obra**.
2. Escribe el nombre. Es lo único obligatorio.
3. Agrega cliente y ubicación, si los tienes.
4. Toca **Crear obra**.

En la web también puedes poner la fecha de inicio, ligar la obra a un cliente del portal y anotar el avance.

![Nueva obra en la web](img/panel/nueva_obra.png)

![Lista de obras en la web](img/panel/obras.png)

## 4.2 Encontrar, archivar o eliminar

- Busca por nombre, cliente o ubicación. No importan los acentos.
- **Archivar** la quita de la lista sin perder nada. Úsalo cuando termine.
- **Eliminar** la borra con su historial relacionado. No se puede deshacer desde la app.

## 4.3 El presupuesto de la obra

Si la obra nació de una cotización, ya viene lleno. Si no, en la web abre la obra, busca **Presupuesto por partidas** y agrega cada concepto con unidad, cantidad y precio sin IVA.

![Detalle de la obra con sus pestañas](img/panel/obra.png)

![Presupuesto por partidas](img/panel/presupuesto.png)

De este presupuesto salen el estado de cuenta, el avance y las estimaciones.

## 4.4 Traer una obra desde Excel

En la web: **Obras → Importar de Excel**. Elige el archivo `.xlsx` (máximo 10 MB), revisa la vista previa y confirma. Se crea la obra con sus partidas y movimientos.

## 4.5 Clientes

1. En la web, abre **Clientes → + Nuevo cliente**.
2. Escribe nombre, correo y teléfono.
3. En la obra, toca **Editar** y elige al cliente en **Cliente vinculado**.

Para darle acceso al portal, abre su ficha y toca **Generar código de acceso**. El código de 6 dígitos vale **10 minutos**, así que genéralo cuando tu cliente esté listo para escribirlo.

![Clientes y su acceso al portal](img/panel/clientes.png)

![Código de acceso para el cliente](img/panel/codigo_cliente.png)

# 5. Tu gente y la raya

## 5.1 Puestos

![Puestos y salarios](img/movil/18_puestos.png)
![Equipo](img/movil/04_equipo.png)
![Nuevo colaborador](img/movil/22_nuevo_colaborador.png)

Ve a **Ajustes → Puestos y salarios** y agrega cada puesto con su salario por día. Es el sueldo que se usa si la persona no tiene uno propio.

## 5.2 Dar de alta a una persona

1. En **Equipo**, toca **Nuevo**.
2. Escribe su nombre y elige su puesto.
3. Elige el tipo de pago: **Por día** o **Por destajo**.
4. Si gana distinto al puesto, elige si le pagas por semana, quincena o mes, cuántos días trabaja y cuánto. La app calcula su salario diario.
5. Agrega teléfono y contacto de emergencia.
6. Asígnala a una obra, o déjalo para después.

> **Cuidado al cambiar un sueldo.** La app guarda solo el sueldo actual. Si lo subes, la raya de semanas pasadas se muestra con el nuevo. Antes de cambiarlo, saca el PDF de la semana y regístrala en caja: lo registrado en caja ya no cambia.

Si alguien sale en **$0** en la raya, le falta puesto o sueldo. La app te avisa cuántas personas están incompletas.

![Equipo en la web, con filtro por obra](img/panel/equipo.png)

![Alta de una persona: el salario diario se calcula solo](img/panel/colaborador.png)

## 5.3 Asignar, mover y dar de baja

- Una persona puede estar en varias obras a la vez. Toca **Asignar** en su tarjeta.
- Para quitarla de una obra, desvincúlala. Su historial se conserva.
- Si ya no trabaja contigo, márcala **inactiva** en lugar de eliminarla.

## 5.4 Cuadrillas

![Cuadrilla](img/movil/23_cuadrilla.png)
![Pase de lista](img/movil/07_pase_lista.png)
![Asistencia de la obra](img/movil/09_obra_asistencia.png)

1. En **Equipo**, abre **Cuadrillas** y toca **Nueva**.
2. Escribe el nombre y elige la especialidad.
3. Agrega a los miembros y marca a uno **como cabo**.
4. Prende las obras donde trabaja.

En la web, **Mandar equipo** asigna a todos los miembros a una obra de una sola vez.

![Cuadrillas con su cabo y sus obras](img/panel/cuadrillas.png)

![Miembros y obras de una cuadrilla](img/panel/cuadrilla.png)

## 5.5 Pasar lista

1. Abre **Pase de lista** desde Inicio, desde el widget o desde el menú de la web.
2. Revisa la fecha. Con las flechas cambias de día.
3. Marca a cada quien: **Falta, ½, ¾ o Completo**. O toca **Todos completo** y ajusta las excepciones.
4. Listo. No hay botón de guardar: cada toque se guarda solo.

| Necesitas… | Haz esto |
|---|---|
| Anotar a alguien nuevo | **Agregar persona** y escribe su nombre. Completa sus datos después. |
| Mandar a alguien a otra obra | Menú de la persona → **Mover a otra obra** |
| Quitarlo de la obra | Menú → **Quitar de esta obra**. Puedes deshacer. |
| Corregir otro día | Cambia la fecha y vuelve a marcar |
| Ver la semana completa | Abre la obra → **Asistencia → Semana** |

Nadie puede sumar más de un día entre todas las obras. Si estuvo medio día en una, solo le queda medio para otra. Quien cobra por destajo no lleva asistencia.

![Pase de lista en la web, agrupado por cuadrilla](img/panel/campo.png)

![Asistencia de la semana: toca una casilla para cambiarla](img/panel/asistencia.png)

## 5.6 Destajos

**De una persona:** abre la obra → **Nómina**, toca a la persona y elige **Agregar destajo**. Escribe concepto y monto.

**De una cuadrilla:**

1. Abre la cuadrilla y toca **Destajo por cuadrilla**.
2. Elige la obra y escribe el concepto y el total.
3. Reparte en **partes iguales** o por porcentaje.
4. Guarda cuando el reparto sume 100 %.

Cada miembro recibe su parte. La suma siempre da el total exacto.

![Destajo repartido en partes iguales](img/panel/destajo.png)

> Los destajos se suman a la raya de quien está dado de alta **por destajo**. Si alguien cobra por día, su parte queda registrada pero no se suma a su total: págala aparte o agrégala a mano.

## 5.7 La raya de la semana

![Nómina de la obra](img/movil/10_obra_nomina.png)
![Proyección](img/movil/15_proyeccion.png)

1. Abre la obra → **Nómina**.
2. Elige la semana. Va de lunes a domingo.
3. Revisa días, salario y total de cada persona. Toca a alguien para ver el detalle.
4. Saca el PDF con el botón de exportar.
5. Toca **Registrar nómina en caja** para anotar el pago como salida de la obra.

> **Anticipos y descuentos:** la raya no los resta. Réstalos a mano o usa la Proyección para ver cuánto queda.

> Registra cada semana una sola vez. La web avisa si ya la registraste; la app móvil no.

![Nómina de la semana en la web](img/panel/nomina.png)

## 5.8 Proyectar la raya

Sirve para saber cuánto efectivo vas a necesitar. Es una cuenta de prueba: no cambia el pase de lista ni la nómina, y **no se guarda al salir**.

1. Abre **Proyección** y elige la semana.
2. Llena los días con **Rellenos**: lunes a sábado, según los días de cada quien, sin sábado o con domingo.
3. Toca una casilla para poner o quitar un día.
4. Toca a una persona para agregar un destajo, un anticipo o un descuento, o para cambiar su salario solo en esta cuenta.
5. Comparte el PDF.

Arriba ves lo que ya está en firme y lo que es estimado.

![Proyección: lo capturado y lo estimado](img/panel/proyeccion.png)

## 5.9 Recordatorio del día de raya

En **Ajustes → Recordatorio de nómina**, préndelo y elige día y hora.

# 6. El dinero de la obra

## 6.1 Registrar entradas y salidas

![Caja de la obra](img/movil/11_obra_caja.png)
![Nueva salida](img/movil/21_nueva_salida.png)

1. Abre la obra → **Caja**.
2. Toca **Entrada** si recibes dinero o **Salida** si pagas.
3. Escribe el concepto, a quién o de quién, el monto y el método.
4. Guarda.

Puedes escribir «1,500» o «$1,500»; se entiende igual.

En la web, además, di **en qué se gastó** (mano de obra, material, subcontrato, indirecto u otro). Con eso sale bien la utilidad de la obra.

![Registrar una salida y clasificarla](img/panel/mov_form.png)

![Movimientos de la obra, con filtros](img/panel/movs.png)

## 6.2 Guardar el comprobante

Toca el movimiento y elige cámara, galería o PDF. Necesitas señal para subirlo. En la web el máximo es 10 MB.

## 6.3 Leer el estado de cuenta

| Dato | Qué es |
|---|---|
| Costo total | Presupuesto más extras aprobados, sin IVA |
| Recibido | Lo que te han pagado |
| IVA cobrado | La parte que no es tuya y se entrega al SAT |
| Pendiente | Lo que falta por cobrar |
| Pagado por persona | Cuánto lleva cada maestro o proveedor |

> Si la obra cobra con IVA o tiene extras, toma el **pendiente de la web**. El móvil todavía no separa el IVA ni suma los extras.

![Estado de cuenta: partidas, extras, cobrado e IVA aparte](img/panel/estado.png)

## 6.4 Importar movimientos del banco

1. En la obra, elige **Importar movimientos**.
2. Selecciona el archivo `.xlsx` o `.csv`. En la web también `.pdf`.
3. Revisa la vista previa. Los que ya existen salen como **Duplicado** y no se agregan.
4. Confirma.

## 6.5 Nota de conciliación

Es un apunte libre para explicar una diferencia. Es de uso interno y sale al pie del Excel de la obra.

## 6.6 Tratos con maestros y socios

![Nota de trato](img/movil/24_nota.png)

Para acuerdos de palabra con gente que no usa el sistema:

1. En la obra abre **Notas** y toca **Nueva nota**.
2. Elige a nombre de quién va.
3. Agrega renglones: **concepto** suma, **deducción** resta, **pago** abona y **apunte** solo informa.
4. La app calcula total y saldo. Si acordaron otro número, en la web puedes **fijarlo a mano**.
5. Saca el PDF para compartirlo.

En la web, **Pegar mensaje** llena la nota sola a partir del WhatsApp donde te pasaron la cuenta. Revisa siempre lo que entendió.

![Nota armada a partir de un mensaje](img/panel/pegar.png)

![Edición de la nota](img/panel/nota.png)

# 7. Cotizaciones

## 7.1 Hacer una cotización

![Cotizaciones](img/movil/03_cotizaciones.png)
![Presupuesto](img/movil/12_cotizacion.png)
![Catálogo](img/movil/16_catalogo.png)

1. En **Cotizar**, toca **Nueva**. Cliente y proyecto son opcionales.
2. Agrega una **Sección**, por ejemplo Cimentación.
3. Dentro, agrega partidas: búscalas en el catálogo o captúralas a mano.
4. Revisa el IVA y el descuento.
5. Saca el PDF.

| Atajo | Para qué |
|---|---|
| Importar texto | Pega una partida por línea: «Muro de block 85 m2 $201.34» |
| Generar clave | Crea la clave de la partida |
| Ajuste de precios | Sube o baja todo en un porcentaje. En la web también hasta un precio final. |
| Duplicar | Parte de una cotización anterior |

![Datos generales de la cotización en la web](img/panel/cot_nueva.png)

![Buscar un concepto en el catálogo](img/panel/seccion.png)

![La partida se llena sola; solo escribes la cantidad](img/panel/partida.png)

## 7.2 Los estados

| Estado | Qué significa | Qué sigue |
|---|---|---|
| Borrador | La estás armando | Enviar al cliente |
| Enviada | Esperas respuesta | Marcar aceptada o rechazada, o que responda en el portal |
| Aceptada | Dijo que sí | Convertir en obra |
| Rechazada | Dijo que no | Reabrir como borrador |
| Convertida | Ya es obra | – |

Si cambias una cotización ya aceptada, tu cliente verá qué cambió y tendrá que aprobarlo otra vez.

![Cotizaciones por estado](img/panel/cotizaciones.png)

![Cotización convertida en obra](img/panel/cotizacion.png)

## 7.3 Convertir en obra

Abre la cotización aceptada y elige **Convertir en obra**. Se crea la obra con su presupuesto. Si la obra ya existía, usa **Vincular a obra**.

## 7.4 Pagos y archivos

En **Pagos** registra anticipos y abonos. En **Archivos** guarda fotos y planos.

## 7.5 Cómo se ve el documento

![Cotización en PDF, con datos de ejemplo](img/web/cotizacion.png)

## 7.6 Catálogo de conceptos

Trae 239 conceptos. Si está vacío, toca **Cargar catálogo oficial**. Puedes agregar los tuyos y cambiar precios; las cotizaciones hechas no se modifican.

# 8. Operación en la obra

Estos módulos se prenden en **Ajustes → Módulos** de la web. Salvo bitácora y listas, se usan en la web.

## 8.1 Bitácora

![Bitácora](img/movil/26_bitacora.png)
![Lista de material](img/movil/25_lista.png)

1. En la obra, abre **Bitácora → Nueva entrada**.
2. Elige el tipo (avance, incidencia, instrucción, visita, clima u otro) y el clima.
3. Cuenta qué pasó.
4. Trae al personal del pase de lista.
5. Agrega hasta 10 fotos y guarda.

**A las 24 horas la entrada se cierra**: ya no se edita ni se borra, para que sirva de evidencia. Si hay que corregir, usa **Agregar aclaración**, que tampoco se puede cambiar después.

Para que tu cliente la vea, toca **Mostrar al cliente**. En la web puedes sacar el PDF de un periodo.

![Bitácora en la web: cuánto falta para que se cierre cada entrada](img/panel/bitacora.png)

## 8.2 Listas de material

1. En la obra, abre **Listas de material → Nueva lista**.
2. Pega la nota tal como la escribes:

```
Trabes
4 10:45
2 12:25
Pasillo
2 3:55 estribo 25
```

3. Revisa cómo se entendió. «4 10:45» son 4 piezas de 10.45 m. Lo dudoso sale marcado para revisar.
4. Palomea lo que ya está. Queda quién y cuándo.
5. Saca el PDF con lo palomeado o en blanco para imprimir.

## 8.3 Programa de obra

En la pestaña **Programa**, agrega partidas con inicio y fin, o tráelas del presupuesto. La vista de barras enseña lo que está en curso. Lo que pasa de su fecha sin terminar sale **atrasado**.

![Vista de barras con la línea de hoy](img/panel/programa.png)

## 8.4 Pedir material

1. En la obra, pestaña **Material → + Pedir material**.
2. Escribe material, cantidad, unidad y para cuándo.
3. Envía. El administrador o compras lo aprueba o lo rechaza con motivo.

![Pedir material desde la obra](img/panel/pedir.png)

![Requisiciones de la obra y su estado](img/panel/material.png)

## 8.5 Comprar

1. En **Compras**, aprueba las requisiciones.
2. Toca **Armar órdenes de compra**, elige proveedor y precio sin IVA. Se crea una orden por obra y proveedor.
3. Abre cada orden, revisa y toca **Emitir orden**. Ya emitida no se edita.
4. Comparte el PDF con el proveedor.

Para comprar sin requisición usa **Compra directa**.

![Compras: por aprobar, por comprar y por pagar](img/panel/compras.png)

![Armar órdenes: una por obra y proveedor](img/panel/armar.png)

## 8.6 Recibir, pagar y llevar existencias

- **Recibir:** en la orden, **Registrar lo que llegó**. Anota cantidades y sube la foto de la remisión. El faltante se calcula solo.
- **Pagar:** en la misma orden registra el pago. **La salida de caja se crea sola**; no la captures otra vez.
- **Factura:** sube el XML del proveedor y la app llena folio, fecha y total.
- **Existencias:** en la pestaña Material de la obra registra lo que se usó, lo que mandaste a otra obra y el resultado de un conteo.

![Orden emitida, con lo que falta por llegar](img/panel/orden.png)

![Entregas, factura y pagos de la orden](img/panel/entregas.png)

## 8.7 Seguridad

- **Revisión de hoy:** recorre la obra y marca cada punto como Sí cumple, No cumple o No aplica.
- **Incidentes:** anota accidentes, casi accidentes y condiciones inseguras. Si es accidente, avisa al IMSS con el formato ST-7 y guarda el comprobante.
- **Equipo de protección:** en la ficha de la persona registra lo que le entregas, con su firma o foto.

Cuenta qué pasó, no la lesión. Los datos de salud los anota aparte el administrador y solo él los ve.

![Seguridad: días sin accidente y revisión de hoy](img/panel/seguridad.png)

## 8.8 Herramienta

1. En **Herramienta**, da de alta cada cosa con su tipo y estado.
2. Toca **Prestar o asignar**. Un **préstamo** lleva fecha de regreso; una **asignación permanente** se queda a cargo de alguien o de la obra.
3. Al volver, **Registrar regreso** y di cómo llegó.

| Color | Qué significa |
|---|---|
| Verde | Todo bien |
| Amarillo | Regresa hoy o mañana, o lleva más de 30 días sin fecha |
| Rojo | Ya debió regresar |

![Inventario de herramienta](img/panel/herramienta.png)

## 8.9 Garantías

Anota cuándo entregaste cada obra y cuántos meses cubre. Tu cliente reporta desde su portal; tú cambias el estado, programas la visita y le respondes. Si no procede, tienes que explicar por qué: él lo lee tal cual.

![Reportes de garantía](img/panel/garantias.png)

# 9. Cobrar, ganar y cumplir

Estos módulos están en la web.

## 9.1 Extras

1. En la obra, **Extras → Nuevo extra**. Describe de qué es y por qué.
2. Agrega conceptos con cantidad y precio sin IVA, y una foto si ayuda.
3. Toca **Enviar al cliente**.

Desde ese momento queda congelado. Si hay que corregirlo, cancélalo y usa **Hacer uno nuevo a partir de este**. Lo aprobado se suma a lo que te debe, en renglón aparte.

![Extras de una obra en todos sus estados](img/panel/extras.png)

![Extra enviado, esperando al cliente](img/panel/extra.png)

## 9.2 Avance

En la pestaña **Avance**, anota por partida lo que se hizo. Puedes capturar lo nuevo, el acumulado o el porcentaje. En **Cómo se midió** escribe ejes o medidas: salen como número generador.

![Anotar lo que se hizo en una partida](img/panel/anotar.png)

## 9.3 Estimaciones

1. La primera vez llena las **Condiciones del contrato**: anticipo, amortización, fondo de garantía e IVA.
2. Toca **Nueva estimación**, elige el periodo y **Crear con lo hecho**.
3. Ajusta cantidades y revisa las cuentas.
4. **Enviar al cliente**. La autoriza en su portal. Si la firmó en papel, usa **Registrar autorización**.
5. Cuando pague, márcala cobrada y registra la entrada de caja ahí mismo.

En la última, marca **finiquito** para descontar lo que falte del anticipo.

![Estimaciones de la obra y sus acumulados](img/panel/estimaciones.png)

![Cuentas de la estimación antes de enviarla](img/panel/cuentas.png)

![Estimación en PDF, con datos de ejemplo](img/web/estimacion.png)

## 9.4 Utilidad

Solo la ven el administrador y la contadora. Compara lo contratado con lo gastado y calcula cómo va a terminar la obra.

| Semáforo | Qué significa |
|---|---|
| Verde | Va a dejar el margen que esperas o más |
| Amarillo | Le faltan hasta 5 puntos |
| Rojo | Le faltan más de 5 puntos, o pierde |
| Sin datos | Falta avance para calcular |

Para que sea confiable: clasifica las salidas, captura el avance y registra la raya en caja.

![Utilidad por obra: primero las que necesitan atención](img/panel/utilidad.png)

![Detalle de una obra en riesgo](img/panel/util_obra.png)

## 9.5 Datos para facturar

La app **no factura**. Te deja los datos listos:

1. Captura tus datos en **Ajustes → Datos para facturar** y los de tu cliente en su ficha, tal cual vienen en la constancia fiscal.
2. En **Facturación**, abre un cobro **Por facturar** y copia los datos a tu sistema.
3. Ya timbrada, sube el **XML**. La app llena folio, fecha y total.
4. Si un cobro no lleva factura, márcalo **No requiere factura**.
5. Cada mes descarga el **Paquete para el contador**: un ZIP con el Excel y tus archivos.

Las claves del SAT que sugiere la app son una guía. Confírmalas con tu contador.

![Facturación: paquete del mes y cobros pendientes](img/panel/facturacion.png)

![Hoja para facturar, con botones para copiar](img/panel/hoja.png)

## 9.6 Subcontratos

Crea el contrato desde **Subcontratos**, o abre una nota de trato y toca **Convertir en contrato**. Completa alcance, monto, fondo de garantía y cláusulas, e imprime el PDF. En cada pago se retiene el fondo y puedes registrar la salida de caja.

![Contratos: pagado, retenido y por pagar](img/panel/subcontratos.png)

## 9.7 IMSS y papeles

Solo para administrador y contadora. La app recuerda y guarda; **el trámite lo haces tú o tu contador** en el portal oficial.

| Apartado | Qué te avisa |
|---|---|
| SIROC | Los 5 días hábiles para registrar cada obra |
| REPSE | Vigencia de tu registro y cuándo renovar |
| ICSOE y SISUB | Entregas de enero, mayo y septiembre |
| Subcontratistas | Papeles que faltan o vencen |
| Para tu contador | Raya de un periodo en Excel |

![IMSS y papeles: plazos por obra](img/panel/imss.png)

# 10. Portal del cliente

Esta sección es para ti si contrataste una obra y tu constructora usa ConstructorPro.

![Entrar a tu cuenta](img/web/login.png)

## 10.1 Entrar por primera vez

1. Pide a tu constructora un código de acceso. Vale 10 minutos.
2. Crea tu cuenta con tu correo.
3. Escribe el código de 6 dígitos.

## 10.2 Qué puedes hacer

| Sección | Qué encuentras |
|---|---|
| Resumen | Tus obras, su avance y lo que está pendiente de tu respuesta |
| Cotizaciones | Detalle y PDF. Puedes **Aceptar** o **Rechazar** |
| Obras | Costo, pagado, pendiente, historial de pagos y avance |
| Extras | Trabajos adicionales para **Aprobar** o **Rechazar** con motivo |
| Estimaciones | Cobros por avance para **Autorizar** o **Rechazar** |
| Bitácora | Lo que tu constructora publica, con fotos |
| Garantía | **Reportar un problema**, con hasta 8 fotos, y ver la respuesta |
| Ajustes | Tu cuenta y tus datos para factura |

![Resumen del portal](img/panel/portal.png)

![Tu obra: lo hecho contra lo pagado](img/panel/obra.png)

![Un extra que espera tu respuesta](img/panel/extra.png)

Al aprobar un extra o autorizar una estimación te comprometes a pagarlo. Revísalo antes de confirmar.

![Confirmación antes de aprobar un extra](img/panel/extra_conf.png)

![Estimación para autorizar o rechazar](img/panel/estim.png)

![Reportar un problema e historial de pagos](img/panel/gar.png)

Si tu constructora cambia una cotización que ya aceptaste, verás el total de antes, el de ahora y qué partidas cambiaron.

Nunca se te pedirá la e.firma ni tu contraseña del SAT.

# 11. Ajustes y administración

## 11.1 Invitar a tu equipo

Solo el administrador.

1. En la web, **Ajustes → Usuarios → Administrar usuarios → Invitar persona**.
2. Escribe el nombre y elige el rol.
3. Dile el código. Vale 72 horas y sirve una vez.

![Invitar a una persona con su rol](img/panel/invitar.png)

| Rol | Dáselo a quien… |
|---|---|
| Colaborador | Pasa lista y anota gastos, sin ver sueldos |
| Residente de obra | Lleva ciertas obras. Asígnaselas con **Obras** |
| Supervisor | Lleva todas las obras y cotiza |
| Compras | Compra material |
| Almacén | Recibe y reparte material |
| Contador | Lleva la caja, la facturación y los papeles |
| Socio | Debe poder hacer todo. Se invita por correo |

**Quitar acceso** no borra lo que la persona capturó. Puedes volver a invitarla.

## 11.2 Módulos

En **Ajustes → Módulos** prende solo lo que usas. Lo apagado se esconde para todos y **sus datos se conservan**. En el teléfono se aplica solo, en la siguiente sincronización.

![Módulos de la empresa](img/panel/modulos.png)

## 11.3 Visto bueno

Define desde qué monto un extra o una orden de compra debe esperar tu aprobación. Lo pendiente aparece en **Ajustes → Visto bueno**.

![Reglas de visto bueno](img/panel/vobo.png)

## 11.4 Tus documentos

En **Documentos** (web) o **Documentos PDF** (móvil) cambias contacto, color, pie de página, marca de agua, firmas y el párrafo final. Esa configuración es de la empresa. El logo y la imagen de la firma se ponen en cada teléfono.

Cada cotización, nota o estado de cuenta puede llevar su propio párrafo final.

![Apariencia de los documentos](img/panel/docs.png)

## 11.5 IVA por defecto

Es la tasa con la que nacen las cotizaciones nuevas: 16 % en casi todo el país y 8 % en la franja fronteriza. Las anteriores no cambian.

## 11.6 Respaldos

En el teléfono, **Ajustes → Guardar un respaldo** crea un archivo ZIP. Guárdalo fuera del teléfono. **Restaurar** reemplaza todo lo que haya en el teléfono, así que úsalo con cuidado.

Si usas la app sin cuenta, el respaldo es tu única copia. Hazlo cada semana.

## 11.7 Borrar datos del teléfono

Está en **Ajustes → Borrar datos del teléfono**. Pide escribir una palabra para confirmar. Sin cuenta conectada, lo borrado se pierde para siempre.

## 11.8 Registro de actividad

En **Ajustes → Registro de actividad** ves quién creó, cambió o borró algo, con filtros por persona y fecha.

![Registro de actividad](img/panel/actividad.png)

# 12. Trabajar sin señal

## 12.1 Qué funciona

| Función | App móvil | Web |
|---|---|---|
| Pase de lista | Sí | Sí, si la abriste antes con señal |
| Obras, equipo, nómina y caja | Sí | No |
| Cotizaciones y PDF | Sí | No |
| Notas, bitácora y listas | Sí | No |
| Subir comprobantes | No | No |
| Publicar bitácora al cliente | No | No |
| Compras, estimaciones, utilidad y facturación | No están en el móvil | No |

## 12.2 Cómo se sincroniza

Sola. Al volver la señal sube lo tuyo y baja lo de los demás. En **Ajustes → Nube y sincronización** ves cuántos cambios faltan y la última subida completa.

> Antes de cerrar sesión, cambiar de teléfono o prestarlo, revisa que diga **Todo está en la nube**.

## 12.3 Resolver un conflicto

Aparece cuando dos personas marcaron a alguien el mismo día en obras distintas.

1. Abre **Conflictos por resolver**.
2. Compara **En la nube** con **En este teléfono**.
3. Elige:

| Botón | Qué pasa |
|---|---|
| Subir | Se queda lo de tu teléfono y se da de baja lo de la nube |
| Eliminar | Se queda lo de la nube |
| Dejar solo en este teléfono | No se sube. Ojo: la nómina de este teléfono contará dos jornadas |
| Decidir después | Queda pendiente |

## 12.4 Cambiar de cuenta en el mismo teléfono

Si hay cambios sin subir de otra cuenta, la app te detiene. Elige **Volver a esa cuenta** para subirlos, o **Descartar y continuar** si ya no los necesitas. Los datos de una empresa nunca se suben a otra.

# 13. Widgets y atajos (Android)

Mantén presionada la pantalla de inicio → **Widgets → ConstructorPro** y arrastra el que quieras.

| Widget | Qué muestra |
|---|---|
| Pase de lista de hoy | Cuántos llegaron y lo que falta por subir |
| Avisos de la oficina | Instrucciones, aclaraciones y notas nuevas |
| Acciones rápidas | Pase de lista, Bitácora, Nota y Gasto |
| Hoy en las obras | Gente por obra y cuáles no han pasado lista |
| Material de la obra | Qué pediste y si ya llegó |
| Lo que toca esta semana | Partidas atrasadas y próximas |
| Por aprobar | Cuánto espera visto bueno |
| Seguridad de hoy | Obras sin revisión |
| Garantías abiertas | Reportes de clientes |
| Herramienta en obra | Qué anda fuera y quién la trae |

Nunca muestran dinero, porque cualquiera puede ver tu pantalla. Si mantienes presionado el ícono de la app, aparecen los mismos atajos.

# 14. Solución de problemas

| Problema | Qué hacer |
|---|---|
| Olvidé mi contraseña | En la web, **¿Olvidaste tu contraseña?** Te llega un enlace. Revisa el correo no deseado. |
| El código no funciona | Puede estar vencido o ya usado. Pide otro. Tras 8 intentos fallidos, espera 15 minutos. |
| No veo un módulo | Está apagado o tu rol no lo incluye. Pregunta al administrador. |
| Dice «Disponibles en la web» | Ese módulo todavía no está en el móvil. Úsalo en la computadora. |
| Mis cambios no suben | Revisa la señal y toca **Sincronizar ahora**. Si sigue, abre el detalle: dice qué registro y por qué. |
| Un cambio sale «No se subió» | Reintentar no siempre basta. Lee la explicación; con **Copiar para soporte** mándanos el detalle. |
| En el teléfono veo algo distinto que en la web | **Volver a revisar todo con la nube**. Si continúa, **Rehacer la copia de este teléfono**, después de subir lo pendiente. |
| Alguien sale en $0 en la raya | Ponle puesto o sueldo. |
| La raya no incluye un destajo | La persona está dada de alta por día. Ver 5.6. |
| No me deja marcar a alguien | Ya tiene jornada ese día en otra obra. |
| No puedo editar una bitácora | Pasaron 24 horas. Agrega una aclaración. |
| No puedo cambiar un extra u orden | Ya se envió o emitió. Cancela y haz otro. |
| No llega el recordatorio | Da permiso de notificaciones a la app en los ajustes del teléfono. |
| Un widget dice «Abre ConstructorPro una vez» | Abre la app con internet. |
| No se instala el APK | Permite instalar de esa fuente y revisa que haya espacio. |
| La app se cerró sola | **Ajustes → Enviar registro de errores**. |

# 15. Preguntas frecuentes

**¿Necesito internet?** En el móvil no, salvo para sincronizar y subir comprobantes.

**¿Se pierde algo si se rompe el teléfono?** No, si estaba sincronizado. Entra con tu cuenta en otro y baja todo. Sin cuenta, solo lo que tengas en un respaldo.

**¿Mi cliente puede ver lo que gasto?** No. Solo ve lo que te ha pagado y lo que debe.

**¿Mis trabajadores ven cuánto ganan los demás?** No. El rol Colaborador no ve sueldos.

**¿La app calcula IMSS o ISR?** No. Prepara la información para tu contador.

**¿La app factura?** No. Deja los datos listos para que los copies.

**¿Puedo usarla si no estoy dado de alta?** Sí. No se pide RFC para registrarse.

**¿Puedo tener dos empresas?** Cada razón social se lleva con su propia cuenta de empresa. Hoy no hay un selector para cambiar entre ellas.

# 16. Buenas prácticas

- Pasa lista el mismo día, aunque no haya señal.
- Registra la raya en caja cada semana, una sola vez y antes de cambiar sueldos.
- Guarda el comprobante al momento de pagar.
- Manda los extras antes de hacerlos, no después.
- Archiva las obras terminadas.
- Da a cada persona su propia cuenta. No compartas contraseñas.
- Revisa la última subida completa antes de apagar o prestar un teléfono.
