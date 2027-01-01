'use client';

import { Ayuda } from '@/components/guia/ayuda';
import { useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { useRouter } from 'next/navigation';
import { Badge, Button, Input, Menu, Modal } from '@/components/ui';
import { formatCurrency } from '@/lib/data/format';
import {
  ETIQUETA_AJUSTE,
  calcularProyeccion,
  escenarioVacio,
  fechaDelDia,
  indiceDiaSemana,
  cuadrillaEfectiva,
  obraBaseEfectiva,
  conPlazas,
  conSueldo,
  plazasComoColaboradores,
  participantesDeObra,
  sinNadie,
  sinParticipante,
  type AjusteProyeccion,
  type DestinoAjuste,
  type ProyeccionEstado,
  type SueldoProyectado,
} from '@/lib/data/proyeccion-nomina';
import type { Asistencia, Colaborador, Destajo, Puesto } from '@/lib/data/types';
import { medianocheMx, partesTz, sumarDiasCalendario } from '@/lib/data/tz';
import { abrirProyeccion, guardarProyeccion, listarProyecciones } from './actions';
import { ProyeccionesGuardadas } from './proyecciones-guardadas';
import { nombrePropuesto, type ProyeccionResumen } from '@/lib/data/proyeccion-guardada';
import { FOCO } from './estilos';
import { serializarEscenario } from '@/lib/data/proyeccion-contrato';
import { ModalRedondeo } from './modal-redondeo';
import { ModalAgregarMasivo } from './modal-agregar-masivo';
import { fueRedondeado, resumenCorto, vistaRedondeada } from '@/lib/data/redondeo';
import { FichaPersona } from './ficha-persona';
import { GestorParticipantes } from './gestor-participantes';
import { ModalAjuste } from './modal-ajuste';
import { VistaPdfProyeccion, pedirDocumento } from './vista-pdf';

const DIAS = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];

type Agrupar = 'cuadrilla' | 'obra' | 'ninguno';

interface Props {
  lunesMs: number;
  hoyIndice: number | null;
  /// Medianoche de HOY en México, calculada en el servidor. Sirve para «Ir a la
  /// semana actual» sin leer el reloj del navegador, que puede estar en otra zona.
  hoyMs: number;
  colaboradores: Colaborador[];
  puestos: Puesto[];
  asistencias: Asistencia[];
  destajos: Destajo[];
  obraPorColaborador: Record<string, string>;
  cuadrillaPorColaborador: Record<string, string>;
  nombreObra: Record<string, string>;
  nombreCuadrilla: Record<string, string>;
  /// ¿El rol puede GUARDAR escenarios? El contador entra a mirar y no arma.
  puedeEditar: boolean;
  /// `?abrir=<id>&modo=ver|editar`: la proyección que hay que cargar al entrar.
  /// Llega por la URL porque abrir una de OTRA semana obliga a navegar, y el
  /// estado en memoria no sobrevive a la navegación.
  abrirAlEntrar: { id: string; soloLectura: boolean } | null;
}

export function TablaProyeccion(props: Props) {
  const {
    lunesMs,
    hoyIndice,
    hoyMs,
    colaboradores,
    puestos,
    asistencias,
    destajos,
    obraPorColaborador,
    cuadrillaPorColaborador,
    nombreObra,
    nombreCuadrilla,
    puedeEditar,
    abrirAlEntrar,
  } = props;

  const router = useRouter();
  const [obraFiltro, setObraFiltro] = useState('');
  const [agrupar, setAgrupar] = useState<Agrupar>('cuadrilla');
  const [fichaAbierta, setFichaAbierta] = useState<string | null>(null);
  const [gestorAbierto, setGestorAbierto] = useState(false);
  const [confirmarSemana, setConfirmarSemana] = useState<number | null>(null);
  const [confirmarReinicio, setConfirmarReinicio] = useState(false);
  const [confirmarVaciar, setConfirmarVaciar] = useState(false);
  const [generandoPdf, setGenerandoPdf] = useState(false);
  const [errorPdf, setErrorPdf] = useState<string | null>(null);
  const [vistaPdf, setVistaPdf] = useState<{ html: string; escenario: string } | null>(null);
  const [ajusteAbierto, setAjusteAbierto] = useState<{
    destino: DestinoAjuste;
    destinoId: string;
    titulo: string;
    existente?: AjusteProyeccion;
  } | null>(null);

  // ── Escenario ────────────────────────────────────────────────────────────
  const estadoInicial = useMemo<ProyeccionEstado>(() => {
    const activos = colaboradores.filter((c) => obraPorColaborador[c.id]);
    const destajoCapturado: Record<string, number> = {};
    for (const d of destajos) {
      destajoCapturado[d.colaborador_id] = (destajoCapturado[d.colaborador_id] ?? 0) + d.monto;
    }
    return {
      ...escenarioVacio(lunesMs),
      participantes: activos.map((c) => c.id),
      // Cada quien arranca con los días que de verdad trabaja, no con «todos
      // L–S»: así el número de la primera pantalla ya es defendible.
      diasProyectados: Object.fromEntries(
        activos.map((c) => [
          c.id,
          Array.from({ length: Math.min(Math.max(c.dias_semana ?? 6, 1), 7) }, (_, i) => i),
        ]),
      ),
      destajoEstimado: destajoCapturado,
    };
  }, [colaboradores, obraPorColaborador, destajos, lunesMs]);

  /// La proyección guardada que está abierta, si hay alguna.
  const [sesion, setSesion] = useState<{
    id: string;
    nombre: string;
    soloLectura: boolean;
  } | null>(null);
  const [guardadasAbierto, setGuardadasAbierto] = useState(false);
  const [redondeoAbierto, setRedondeoAbierto] = useState(false);
  const [masivoAbierto, setMasivoAbierto] = useState(false);
  const [errorSesion, setErrorSesion] = useState<string | null>(null);

  const soloLectura = sesion?.soloLectura ?? false;

  const [estado, setEstadoCrudo] = useState<ProyeccionEstado>(estadoInicial);
  /// Lo último que NO se perdería: la siembra, o lo que se abrió o se guardó.
  const [aSalvo, setASalvo] = useState<ProyeccionEstado>(estadoInicial);
  const [guardando, setGuardando] = useState(false);
  const [nombreNuevo, setNombreNuevo] = useState<string | null>(null);

  /// **EL CANDADO DE SOLO LECTURA VIVE AQUÍ**, no en cada botón.
  ///
  /// Hay catorce puntos que mutan el escenario, y el que se olvidara sería una
  /// edición silenciosa sobre una cuenta que alguien ya dio por buena. Con el
  /// candado en el único setter, una mutación nueva nace protegida sin que nadie
  /// tenga que acordarse. La UI además apaga los controles, pero eso es cortesía.
  /// Mismo razonamiento que el notifier del móvil.
  const setEstado: typeof setEstadoCrudo = (accion) => {
    if (soloLectura) return;
    setEstadoCrudo(accion);
  };

  /// Dónde trabaja cada quien, ya con lo que el escenario haya asignado encima
  /// (para quien no tenía obra en el sistema). Todo lo demás parte de aquí.
  const obraDe = useMemo(
    () => obraBaseEfectiva(estado, obraPorColaborador),
    [estado, obraPorColaborador],
  );

  const cuadrillaDe = useMemo(
    () => cuadrillaEfectiva(estado, cuadrillaPorColaborador),
    [estado, cuadrillaPorColaborador],
  );

  /// ¿El usuario ya invirtió trabajo aquí? Decide si se le pregunta antes de
  /// tirarlo. Comparar el estado completo es suficiente y no necesita banderas
  /// que alguien olvide poner al agregar una mutación nueva.
  const tocado = useMemo(
    () => JSON.stringify(estado) !== JSON.stringify(aSalvo),
    [estado, aSalvo],
  );

  const participantesVisibles = useMemo(
    () => participantesDeObra(estado, obraDe, obraFiltro || null),
    [estado, obraFiltro, obraDe],
  );

  /// El catálogo MÁS las plazas disfrazadas de colaborador. El calculador solo
  /// arma renglones de los participantes que encuentra aquí, así que una plaza
  /// que no se cuele en esta lista simplemente no existiría para el total.
  const colaboradoresConPlazas = useMemo(
    () => [...colaboradores, ...plazasComoColaboradores(estado)],
    [colaboradores, estado],
  );

  const resultado = useMemo(
    () =>
      calcularProyeccion({
        estado: { ...estado, participantes: participantesVisibles },
        colaboradores: colaboradoresConPlazas,
        puestos,
        asistenciasReales: asistencias,
        destajosReales: destajos,
        cuadrillaPorColaborador: cuadrillaDe,
        obraPorColaborador: obraDe,
        obraFiltro: obraFiltro || null,
      }),
    [
      estado,
      participantesVisibles,
      colaboradoresConPlazas,
      puestos,
      asistencias,
      destajos,
      cuadrillaDe,
      obraDe,
      obraFiltro,
    ],
  );

  /// El resultado visto a traves del redondeo. `resultado` sigue siendo el
  /// exacto: esto solo decide QUE numero se enseña en cada lugar, y guarda los
  /// dos para poder poner el original debajo del redondeado.
  const vista = useMemo(
    () => vistaRedondeada(resultado, estado.redondeo),
    [resultado, estado.redondeo],
  );

  // ── Delta: decir QUÉ cambió, no solo cambiar el número ───────────────────
  const totalPrevio = useRef(resultado.total);
  const [delta, setDelta] = useState<number | null>(null);

  useEffect(() => {
    const diferencia = resultado.total - totalPrevio.current;
    totalPrevio.current = resultado.total;
    if (Math.abs(diferencia) < 0.005) return;
    setDelta(diferencia);
    const t = setTimeout(() => setDelta(null), 2600);
    return () => clearTimeout(t);
  }, [resultado.total]);

  const diasBloqueados = useMemo(() => {
    const mapa: Record<string, Set<number>> = {};
    if (estado.simularCompleta) return mapa;
    for (const a of asistencias) {
      const d = indiceDiaSemana(lunesMs, a.fecha);
      if (d === null) continue;
      (mapa[a.colaborador_id] ??= new Set()).add(d);
    }
    return mapa;
  }, [asistencias, lunesMs, estado.simularCompleta]);

  // ── Mutaciones ───────────────────────────────────────────────────────────
  function alternarDia(colaboradorId: string, dia: number) {
    if (diasBloqueados[colaboradorId]?.has(dia)) return;
    setEstado((e) => {
      const actuales = new Set(e.diasProyectados[colaboradorId] ?? []);
      if (actuales.has(dia)) actuales.delete(dia);
      else actuales.add(dia);
      return {
        ...e,
        diasProyectados: { ...e.diasProyectados, [colaboradorId]: [...actuales].sort() },
      };
    });
  }

  /// ¿Está la columna entera prendida? Sirve para que el encabezado ANUNCIE lo
  /// que va a hacer en vez de que haya que tocarlo para averiguarlo.
  function columnaLlena(dia: number): boolean {
    const movibles = resultado.renglones.filter((r) => !r.esDestajista);
    return (
      movibles.length > 0 &&
      movibles.every((r) => r.celdas[dia].fraccion > 0)
    );
  }

  function alternarColumna(dia: number) {
    const movibles = resultado.renglones
      .filter((r) => !r.esDestajista && !diasBloqueados[r.colaborador.id]?.has(dia))
      .map((r) => r.colaborador.id);

    // Un control que no puede hacer nada tiene que decirlo, no quedarse callado.
    if (movibles.length === 0) {
      setAvisoColumna(`Todos ya tienen el ${DIAS[dia].toLowerCase()} en el pase de lista.`);
      return;
    }
    const todosPrendidos = movibles.every((id) =>
      (estado.diasProyectados[id] ?? []).includes(dia),
    );
    setEstado((e) => {
      const mapa = { ...e.diasProyectados };
      for (const id of movibles) {
        const actuales = new Set(mapa[id] ?? []);
        if (todosPrendidos) actuales.delete(dia);
        else actuales.add(dia);
        mapa[id] = [...actuales].sort();
      }
      return { ...e, diasProyectados: mapa };
    });
  }

  const [avisoColumna, setAvisoColumna] = useState<string | null>(null);
  useEffect(() => {
    if (!avisoColumna) return;
    const t = setTimeout(() => setAvisoColumna(null), 3000);
    return () => clearTimeout(t);
  }, [avisoColumna]);

  function quitar(colaboradorId: string) {
    setEstado((e) => sinParticipante(e, colaboradorId));
  }

  /// Mete a alguien al escenario. `obraAsignada` solo se usa para quien no
  /// tiene obra en el sistema: sin ella sus días no pertenecerían a ninguna y no
  /// sumarían a la raya de nadie.
  function agregar(colaboradorId: string, obraAsignada: string | null) {
    const c = colaboradores.find((x) => x.id === colaboradorId);
    if (!c) return;
    const hoy = hoyIndice ?? 0;
    const hasta = Math.min(Math.max(c.dias_semana ?? 6, 1), 7);
    setEstado((e) => ({
      ...e,
      participantes: [...e.participantes, c.id],
      // Quien entra a media semana arranca proyectado de hoy en adelante: no
      // tiene sentido proponerle días que ya pasaron sin que estuviera.
      diasProyectados: {
        ...e.diasProyectados,
        [c.id]: Array.from({ length: Math.max(hasta - hoy, 0) }, (_, i) => hoy + i),
      },
      obraBase: obraAsignada ? { ...e.obraBase, [c.id]: obraAsignada } : e.obraBase,
    }));
  }

  /// Presta (o devuelve) un día de una persona a otra obra.
  ///
  /// Mover un día lo marca además como asistido: si dices «el jueves se va a
  /// Alfaro» es porque va a trabajar allá, y tener que prenderlo aparte sería un
  /// paso que nadie entiende para qué es.
  function moverDia(colaboradorId: string, dia: number, obraDestino: string | null) {
    setEstado((e) => {
      const deLaPersona = { ...(e.obraPorDia[colaboradorId] ?? {}) };
      if (obraDestino === null) delete deLaPersona[dia];
      else deLaPersona[dia] = obraDestino;

      const obraPorDia = { ...e.obraPorDia };
      if (Object.keys(deLaPersona).length === 0) delete obraPorDia[colaboradorId];
      else obraPorDia[colaboradorId] = deLaPersona;

      const dias = new Set(e.diasProyectados[colaboradorId] ?? []);
      if (obraDestino !== null) dias.add(dia);

      return {
        ...e,
        obraPorDia,
        diasProyectados: {
          ...e.diasProyectados,
          [colaboradorId]: [...dias].sort((a, b) => a - b),
        },
      };
    });
  }

  function setDestajo(colaboradorId: string, valor: number) {
    setEstado((e) => ({
      ...e,
      destajoEstimado: { ...e.destajoEstimado, [colaboradorId]: valor },
    }));
  }

  /// Alta Y edición: empareja por id, igual que el móvil.
  function guardarAjuste(a: AjusteProyeccion) {
    setEstado((e) => {
      const i = e.ajustes.findIndex((x) => x.id === a.id);
      const lista = [...e.ajustes];
      if (i >= 0) lista[i] = a;
      else lista.push(a);
      return { ...e, ajustes: lista };
    });
    setAjusteAbierto(null);
  }

  function borrarAjuste(id: string) {
    setEstado((e) => ({ ...e, ajustes: e.ajustes.filter((a) => a.id !== id) }));
  }

  function rellenar(
    modo: 'lunesASabado' | 'segunSuContrato' | 'sinSabado' | 'conDomingo' | 'limpiar',
  ) {
    setEstado((e) => {
      const mapa = { ...e.diasProyectados };
      for (const r of resultado.renglones) {
        if (r.esDestajista) continue;
        const id = r.colaborador.id;
        const bloqueados = diasBloqueados[id] ?? new Set<number>();
        const actuales = new Set(mapa[id] ?? []);
        if (modo === 'lunesASabado') {
          for (let d = 0; d < 6; d++) if (!bloqueados.has(d)) actuales.add(d);
        } else if (modo === 'segunSuContrato') {
          // Cada quien según sus `dias_semana`: el que cobra 5 días vuelve a 5 y
          // el de 7 a 7. Es el relleno que devuelve el escenario a su estado
          // defendible sin tener que reiniciarlo entero.
          const n = Math.min(Math.max(r.colaborador.dias_semana ?? 6, 1), 7);
          for (let d = 0; d < 7; d++) {
            if (bloqueados.has(d)) continue;
            if (d < n) actuales.add(d);
            else actuales.delete(d);
          }
        } else if (modo === 'sinSabado') {
          if (!bloqueados.has(5)) actuales.delete(5);
        } else if (modo === 'conDomingo') {
          if (!bloqueados.has(6)) actuales.add(6);
        } else {
          for (const d of [...actuales]) if (!bloqueados.has(d)) actuales.delete(d);
        }
        mapa[id] = [...actuales].sort((a, b) => a - b);
      }
      return { ...e, diasProyectados: mapa };
    });
  }

  /// Aplica el carrito de la hoja masiva en UN solo cambio de estado.
  ///
  /// Uno y no N: si cada persona y cada plaza fuera su propio `setEstado`, el
  /// «Deshacer» de quien se arrepiente tendría que tocarse siete veces para
  /// revertir «cuatro maestros y tres ayudantes».
  function agregarEnMasa(params: {
    personas: string[];
    plazas: { puestoId: string; apodo: string; cuantas: number; sueldo: SueldoProyectado }[];
    obraId: string | null;
  }) {
    setEstado((e) => {
      let siguiente = e;

      for (const id of params.personas) {
        const c = colaboradores.find((x) => x.id === id);
        const dias = Array.from(
          { length: Math.min(Math.max(c?.dias_semana ?? 6, 1), 7) },
          (_, i) => i,
        );
        siguiente = {
          ...siguiente,
          participantes: [...siguiente.participantes, id],
          diasProyectados: { ...siguiente.diasProyectados, [id]: dias },
          obraBase: params.obraId
            ? { ...siguiente.obraBase, [id]: params.obraId }
            : siguiente.obraBase,
        };
      }

      for (const r of params.plazas) {
        siguiente = conPlazas(siguiente, {
          puestoId: r.puestoId,
          puestoNombre: puestos.find((p) => p.id === r.puestoId)?.nombre ?? 'Plaza',
          apodo: r.apodo,
          cuantas: r.cuantas,
          sueldo: r.sueldo,
          obraId: params.obraId,
          // Los de SU sueldo, no lunes a sábado para todos: el diario ya sale de
          // dividir entre esos días (espejo de `conPlazas` del móvil).
          dias: Array.from({ length: r.sueldo.diasSemana }, (_, i) => i),
        }).estado;
      }

      return siguiente;
    });
    setMasivoAbierto(false);
  }

  // ── Abrir una proyección guardada ────────────────────────────────────────

  /// Carga el escenario de una fila en la pantalla.
  ///
  /// `setEstadoCrudo` y no `setEstado`: cargar NO es mutar. Abrir una proyección
  /// para consultar tiene que poder escribir el escenario una vez, o el candado
  /// impediría justo la operación que lo enciende.
  async function cargar(id: string, soloLecturaPedida: boolean) {
    setErrorSesion(null);
    const r = await abrirProyeccion(id);
    if (!r.proyeccion) {
      setErrorSesion(r.error ?? 'No se pudo abrir.');
      return;
    }
    setEstadoCrudo(r.proyeccion.estado);
    setASalvo(r.proyeccion.estado);
    setObraFiltro(r.proyeccion.obraFiltro);
    setSesion({
      id: r.proyeccion.id,
      nombre: r.proyeccion.nombre,
      // Quien no puede editar abre siempre para consultar, aunque pida editar:
      // el servidor lo rechazaría igual y es mejor decirlo antes.
      soloLectura: soloLecturaPedida || !puedeEditar,
    });
    setGuardadasAbierto(false);
  }

  /// Se ejecuta una sola vez, cuando la URL trae `?abrir=`.
  const yaAbrio = useRef(false);
  useEffect(() => {
    if (!abrirAlEntrar || yaAbrio.current) return;
    yaAbrio.current = true;
    void cargar(abrirAlEntrar.id, abrirAlEntrar.soloLectura);
    // `cargar` depende de props estables durante la vida del componente y el
    // guard de `yaAbrio` garantiza una sola pasada.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [abrirAlEntrar]);

  /// Abrir desde la lista. Si la proyección es de OTRA semana hay que navegar,
  /// porque la semana vive en la URL y los datos capturados se leen en el
  /// servidor. El id viaja en la URL para que al volver a montar se cargue sola;
  /// intentar conservarlo en memoria no funcionaría: la navegación la tira.
  function abrirDesdeLista(resumen: ProyeccionResumen, soloLecturaPedida: boolean) {
    if (resumen.lunesMs !== lunesMs) {
      const modo = soloLecturaPedida ? 'ver' : 'editar';
      router.push(
        `/admin/proyeccion?semana=${resumen.lunesMs}&abrir=${resumen.id}&modo=${modo}`,
      );
      return;
    }
    void cargar(resumen.id, soloLecturaPedida);
  }

  /// Tira el escenario y vuelve a la siembra. Pregunta, porque se lleva por
  /// delante los días, los salarios, los préstamos y los ajustes.
  function reiniciar() {
    // `setEstadoCrudo`: empezar de nuevo SALE de la proyección abierta, así que
    // el candado no aplica — no se está editando la guardada, se está soltando.
    setEstadoCrudo(estadoInicial);
    setASalvo(estadoInicial);
    setSesion(null);
    setConfirmarReinicio(false);
  }

  /// Saca a todos, o solo al equipo si se quieren conservar las plazas.
  function vaciar(dejarPlazas: boolean) {
    setEstado((e) => sinNadie(e, dejarPlazas));
    setConfirmarVaciar(false);
  }

  /// Empieza sin nadie y SUELTA la guardada, para que «Guardar» no la reemplace.
  function empezarVacia() {
    const vacia = { ...sinNadie(estadoInicial), redondeo: estado.redondeo };
    setEstadoCrudo(vacia);
    setASalvo(vacia);
    setSesion(null);
    setConfirmarVaciar(false);
  }

  const hayPlazas = estado.participantes.some((id) => estado.plazas[id]);
  const hayEquipo = estado.participantes.some((id) => !estado.plazas[id]);

  /// Vuelve a la semana en curso. Hace el mismo daño que un chevrón, así que
  /// pasa por la misma confirmación.
  function irASemanaActual() {
    const p = partesTz(hoyMs);
    const lunes = sumarDiasCalendario(p.year, p.month, p.day, -(p.weekday - 1));
    const ms = medianocheMx(lunes.y, lunes.m0, lunes.d);
    if (ms === lunesMs) return;
    if (tocado) setConfirmarSemana(ms);
    else router.push(`/admin/proyeccion?semana=${ms}`);
  }

  /// Guarda sobre la proyección abierta o, si no hay, con el nombre que se dio.
  async function guardar(nombre: string, id?: string) {
    setGuardando(true);
    setErrorSesion(null);
    const guardado = estado;
    try {
      const r = await guardarProyeccion({
        id,
        nombre,
        estado: guardado,
        obraFiltro,
        totalSnapshot: resultado.total,
        personasSnapshot: guardado.participantes.length,
      });
      if (r.error || !r.id) {
        setErrorSesion(r.error ?? 'No se pudo guardar.');
        return;
      }
      setSesion({ id: r.id, nombre, soloLectura: false });
      setASalvo(guardado);
    } catch {
      setErrorSesion('No se pudo guardar. Revisa tu conexión e inténtalo de nuevo.');
    } finally {
      setNombreNuevo(null);
      setGuardando(false);
    }
  }

  async function alPulsarGuardar() {
    if (sesion) return guardar(sesion.nombre, sesion.id);
    setGuardando(true);
    // Solo sirve para no proponer un nombre repetido: si falla, se propone igual.
    const r = await listarProyecciones().catch(() => null);
    setNombreNuevo(nombrePropuesto(estado.lunesMs, (r?.filas ?? []).map((f) => f.nombre)));
    setGuardando(false);
  }

  /// Enseña la hoja antes de bajarla. El escenario va SERIALIZADO, con el mismo
  /// formato que la columna guardada: el servidor lo lee con
  /// `deserializarEscenario` y RECALCULA.
  async function verPdf() {
    setGenerandoPdf(true);
    setErrorPdf(null);
    const escenario = JSON.stringify({
      estado: serializarEscenario(estado),
      obraFiltro: obraFiltro || null,
    });
    const r = await pedirDocumento(escenario);
    const html = (await r.respuesta?.json().catch(() => null))?.html;
    if (typeof html === 'string') setVistaPdf({ html, escenario });
    else setErrorPdf(r.error ?? 'No se pudo generar el PDF.');
    setGenerandoPdf(false);
  }

  function irASemana(dir: number) {
    const p = partesTz(lunesMs);
    const destino = sumarDiasCalendario(p.year, p.month, p.day, dir * 7);
    const ms = medianocheMx(destino.y, destino.m0, destino.d);
    // El escenario vive en memoria: cambiar de semana lo borra. Si hay trabajo
    // invertido, se pregunta — el mismo daño que «Reiniciar», que sí preguntaba.
    if (tocado) setConfirmarSemana(ms);
    else router.push(`/admin/proyeccion?semana=${ms}`);
  }

  // ── Agrupación ───────────────────────────────────────────────────────────
  const grupos = useMemo(() => {
    if (agrupar === 'ninguno') return [{ nombre: null, clave: '', items: resultado.renglones }];
    const orden: string[] = [];
    const mapa = new Map<string, typeof resultado.renglones>();
    for (const r of resultado.renglones) {
      const clave =
        agrupar === 'obra' ? obraDe[r.colaborador.id] ?? '' : r.cuadrillaId ?? '';
      if (!mapa.has(clave)) {
        mapa.set(clave, []);
        orden.push(clave);
      }
      mapa.get(clave)!.push(r);
    }
    return orden.map((clave) => ({
      clave,
      nombre:
        agrupar === 'obra'
          ? nombreObra[clave] ?? 'Sin obra'
          : nombreCuadrilla[clave] ?? 'Sin cuadrilla',
      items: mapa.get(clave)!,
    }));
  }, [agrupar, resultado, obraDe, nombreObra, nombreCuadrilla]);

  const rangoTexto = useMemo(() => {
    const l = partesTz(lunesMs);
    const d = partesTz(fechaDelDia(lunesMs, 6));
    // `partesTz` da el mes 0-based (como Date): sin el +1 la semana del
    // 28 sep – 4 oct se leía "28/8 al 4/9".
    return `${l.day}/${l.month + 1} al ${d.day}/${d.month + 1}`;
  }, [lunesMs]);

  const renglonAbierto = resultado.renglones.find((r) => r.colaborador.id === fichaAbierta);

  return (
    <div className="space-y-4">
      <TarjetaEscenario
        resultado={resultado}
        vista={vista}
        delta={delta}
        rangoTexto={rangoTexto}
        obraNombre={obraFiltro ? nombreObra[obraFiltro] ?? '' : ''}
        tocado={tocado && !soloLectura}
        simularCompleta={estado.simularCompleta}
        onSimularCompleta={(v) => setEstado((e) => ({ ...e, simularCompleta: v }))}
        onSemana={irASemana}
        accion={
          puedeEditar &&
          !soloLectura && (
            <Button
              size="sm"
              onClick={alPulsarGuardar}
              disabled={guardando || (sesion !== null && !tocado) || resultado.renglones.length === 0}
            >
              {guardando ? 'Guardando…' : 'Guardar'}
            </Button>
          )
        }
      />

      {/* Controles */}
      <div className="flex flex-wrap items-center gap-2">
        <select
          value={obraFiltro}
          onChange={(e) => setObraFiltro(e.target.value)}
          className="min-h-11 rounded-lg border border-neutral-300 px-2 text-sm outline-none focus-visible:ring-2 focus-visible:ring-neutral-900 focus-visible:ring-offset-2"
          aria-label="Filtrar por obra"
        >
          <option value="">Todas las obras</option>
          {Object.entries(nombreObra).map(([id, nombre]) => (
            <option key={id} value={id}>
              {nombre}
            </option>
          ))}
        </select>

        <Menu
          etiqueta="Agregar"
          disabled={soloLectura}
          opciones={[
            {
              titulo: 'Agregar varios',
              detalle: 'Personas del equipo o plazas por contratar',
              onSelect: () => setMasivoAbierto(true),
            },
            {
              titulo: `Participantes · ${estado.participantes.length}`,
              detalle: 'Mete o saca gente solo de esta cuenta',
              onSelect: () => setGestorAbierto(true),
            },
          ]}
        />
        <Ayuda clave="proyeccion.participantes" />

        <span data-guia="proyeccion-rellenar" className="inline-flex items-center">
          <Menu
            etiqueta="Llenar días"
            disabled={soloLectura}
            opciones={[
              {
                titulo: 'Semana completa',
                detalle: 'Lunes a sábado para todos',
                onSelect: () => rellenar('lunesASabado'),
              },
              {
                titulo: 'Según sus días',
                detalle: 'Los que trabaja cada quien por semana',
                onSelect: () => rellenar('segunSuContrato'),
              },
              {
                titulo: 'Sin sábado',
                detalle: 'Les quita el sábado a todos',
                onSelect: () => rellenar('sinSabado'),
              },
              {
                titulo: 'Con domingo',
                detalle: 'Les agrega el domingo a todos',
                onSelect: () => rellenar('conDomingo'),
              },
              {
                titulo: 'Limpiar',
                detalle: 'Quita los días estimados',
                onSelect: () => rellenar('limpiar'),
              },
            ]}
          />
          <Ayuda clave="proyeccion.rellenar" />
        </span>

        <Button
          variant="secondary"
          size="sm"
          onClick={verPdf}
          disabled={generandoPdf || resultado.renglones.length === 0}
          data-guia="proyeccion-pdf"
        >
          {generandoPdf ? 'Preparando…' : 'PDF'}
        </Button>

        <Menu
          etiqueta={<span aria-hidden="true">⋮</span>}
          ariaLabel="Más opciones"
          opciones={[
            {
              titulo: 'Proyecciones guardadas',
              detalle: 'Abre, copia o renombra las que ya tienes',
              onSelect: () => setGuardadasAbierto(true),
            },
            {
              titulo: resumenCorto(estado.redondeo),
              detalle: 'Cómo se redondean las cifras',
              onSelect: () => setRedondeoAbierto(true),
            },
            { titulo: 'Ir a la semana actual', onSelect: irASemanaActual },
            {
              grupo: 'Agrupar por',
              titulo: 'Cuadrilla',
              activa: agrupar === 'cuadrilla',
              onSelect: () => setAgrupar('cuadrilla'),
            },
            { titulo: 'Obra', activa: agrupar === 'obra', onSelect: () => setAgrupar('obra') },
            {
              titulo: 'Sin agrupar',
              activa: agrupar === 'ninguno',
              onSelect: () => setAgrupar('ninguno'),
            },
            {
              grupo: 'Empezar otra vez',
              titulo: sesion ? 'Empezar de nuevo' : 'Reiniciar la proyección',
              detalle: 'Regresa a los días de contrato de cada quien',
              disabled: !tocado && !sesion && estado === estadoInicial,
              onSelect: () => setConfirmarReinicio(true),
            },
            {
              titulo: 'Vaciar…',
              detalle: 'Saca a todos de esta cuenta',
              onSelect: () => setConfirmarVaciar(true),
            },
          ]}
        />
      </div>

      {/* Qué proyección se está viendo, y si se puede tocar. Va arriba de la
          tabla porque el candado explica por qué los controles no responden:
          sin este renglón, «no me deja palomear» parece una falla. */}
      {sesion && (
        <div
          className={`flex flex-wrap items-center gap-2 rounded-lg border px-3 py-2 text-sm ${
            soloLectura
              ? 'border-amber-200 bg-amber-50 text-amber-900'
              : 'border-neutral-200 bg-neutral-50 text-neutral-700'
          }`}
        >
          <span>
            {soloLectura ? 'Consultando' : 'Editando'} <strong>«{sesion.nombre}»</strong>
            {soloLectura && ' · abierta solo para mirar, no se puede modificar'}
          </span>
          {soloLectura && puedeEditar && (
            <button
              type="button"
              onClick={() => setSesion({ ...sesion, soloLectura: false })}
              className={`rounded border border-amber-300 px-2 py-0.5 text-xs ${FOCO}`}
            >
              Editarla
            </button>
          )}
          <button
            type="button"
            onClick={() => setSesion(null)}
            className={`ml-auto rounded border border-neutral-300 px-2 py-0.5 text-xs ${FOCO}`}
          >
            Cerrar
          </button>
        </div>
      )}

      {errorSesion && (
        <p className="rounded-lg border border-red-200 bg-red-50 px-3 py-2 text-sm text-red-700">
          {errorSesion}
        </p>
      )}

      {avisoColumna && (
        <p role="status" className="rounded-lg bg-amber-50 px-3 py-2 text-sm text-amber-800">
          {avisoColumna}
        </p>
      )}

      {errorPdf && (
        <p role="alert" className="flex items-center gap-3 rounded-lg bg-red-50 px-3 py-2 text-sm text-red-800">
          <span className="flex-1">{errorPdf}</span>
          <button type="button" onClick={() => setErrorPdf(null)} className="min-h-9 rounded px-1 underline outline-none focus-visible:ring-2 focus-visible:ring-neutral-900 focus-visible:ring-offset-2">
            Cerrar
          </button>
        </p>
      )}

      {/* La tabla */}
      <div data-guia="proyeccion-tabla" className="overflow-x-auto rounded-lg border border-neutral-200">
        <table className="w-full min-w-[780px] border-collapse text-sm">
          <thead>
            <tr className="bg-neutral-50">
              <th className="sticky left-0 z-10 bg-neutral-50 px-3 py-2 text-left text-xs font-semibold uppercase tracking-wide text-neutral-500">
                Colaborador
              </th>
              <th className="px-2 py-2 text-right text-xs font-semibold uppercase tracking-wide text-neutral-500">
                $/día
              </th>
              {DIAS.map((d, i) => {
                const llena = columnaLlena(i);
                return (
                  <th key={d} className="px-1 py-1.5 text-center">
                    <button
                      type="button"
                      onClick={() => alternarColumna(i)}
                      aria-pressed={llena}
                      title={
                        llena
                          ? `Apagar el ${d.toLowerCase()} para todos`
                          : `Prender el ${d.toLowerCase()} para todos`
                      }
                      className={`w-full rounded-lg border px-1 py-1 text-xs font-semibold outline-none focus-visible:ring-2 focus-visible:ring-neutral-900 focus-visible:ring-offset-2 ${
                        llena
                          ? 'border-blue-700 bg-blue-700 text-white'
                          : 'border-neutral-200 bg-white text-neutral-700 hover:border-indigo-500 hover:text-blue-800'
                      } ${i === hoyIndice ? 'ring-1 ring-indigo-500' : ''}`}
                    >
                      {d}
                      <span
                        className={`block text-[10px] font-normal ${
                          llena ? 'text-blue-100' : 'text-neutral-500'
                        }`}
                      >
                        {partesTz(fechaDelDia(lunesMs, i)).day}
                      </span>
                    </button>
                  </th>
                );
              })}
              <th className="px-2 py-2 text-right text-xs font-semibold uppercase tracking-wide text-neutral-500">
                Días
              </th>
              <th className="px-3 py-2 text-right text-xs font-semibold uppercase tracking-wide text-neutral-500">
                Subtotal
              </th>
            </tr>
          </thead>

          <tbody>
            {grupos.map((g) => (
              <GrupoFilas
                key={g.clave || 'todos'}
                nombre={g.nombre}
                items={g.items}
                vista={vista}
                agrupar={agrupar}
                nombreObra={nombreObra}
                onAlternarDia={alternarDia}
                onAbrirFicha={setFichaAbierta}
                onAjusteCuadrilla={(id, nombre) =>
                  setAjusteAbierto({ destino: 'CUADRILLA', destinoId: id, titulo: nombre })
                }
              />
            ))}

            {resultado.lineasCuadrilla
              .filter((l) => !l.repartido)
              .map((l) => (
                <tr key={l.ajuste.id} className="border-t border-neutral-200">
                  <td className="sticky left-0 z-10 bg-white px-3 py-2">
                    <button
                      type="button"
                      onClick={() =>
                        setAjusteAbierto({
                          destino: 'CUADRILLA',
                          destinoId: l.cuadrillaId,
                          titulo: nombreCuadrilla[l.cuadrillaId] ?? 'Cuadrilla',
                          existente: l.ajuste,
                        })
                      }
                      className="text-left"
                    >
                      <span className="block text-sm font-medium text-purple-700 underline decoration-purple-700/40 underline-offset-2">
                        {ETIQUETA_AJUSTE[l.ajuste.tipo]} ·{' '}
                        {nombreCuadrilla[l.cuadrillaId] ?? 'Cuadrilla'}
                      </span>
                      <span className="block text-xs text-neutral-500">
                        {l.ajuste.nota || 'a la cuadrilla'}
                      </span>
                    </button>
                  </td>
                  <td colSpan={9} />
                  <td
                    className={`px-3 py-2 text-right font-semibold tabular-nums ${
                      l.montoConSigno < 0 ? 'text-red-700' : 'text-green-700'
                    }`}
                  >
                    {formatCurrency(l.montoConSigno)}
                  </td>
                </tr>
              ))}
          </tbody>

          <tfoot>
            <tr className="border-t-2 border-neutral-300 bg-neutral-50">
              <td className="sticky left-0 z-10 bg-neutral-50 px-3 py-2 text-xs font-semibold uppercase tracking-wide text-neutral-500">
                Total por día
              </td>
              <td />
              {resultado.totalPorDia.map((_, i) => (
                <td key={i} className="px-1 py-2 text-center">
                  <span className="block text-xs font-bold tabular-nums text-neutral-900">
                    {resultado.personasPorDia[i] === 0
                      ? '—'
                      : compacto(vista.costoDia(i).mostrado)}
                  </span>
                  <span className="block text-[10px] text-neutral-500">
                    {resultado.personasPorDia[i] === 0 ? '' : `${resultado.personasPorDia[i]}p`}
                  </span>
                </td>
              ))}
              <td className="px-2 py-2 text-right text-sm tabular-nums text-neutral-700">
                {sinCeros(resultado.diasHombre)}
              </td>
              <td className="px-3 py-2 text-right text-base font-bold tabular-nums text-neutral-900">
                {formatCurrency(vista.total.mostrado)}
                {/* El exacto NO desaparece: se queda debajo, chiquito. Guardar
                    solo la cifra redondeada y perder la buena es el error
                    clasico de esto. */}
                {fueRedondeado(vista.total) && (
                  <span className="block text-[10px] font-normal text-neutral-500">
                    exacto {formatCurrency(vista.total.exacto)}
                  </span>
                )}
              </td>
            </tr>
          </tfoot>
        </table>
      </div>

      {vista.activo && (
        <p className="text-xs text-neutral-500">
          {vista.leyenda}
          {!vista.totalCuadra && (
            <span className="ml-1 text-amber-700">
              El total se redondea por encima de rayas ya redondeadas, así que no
              es exactamente su suma.
            </span>
          )}
        </p>
      )}

      <p className="text-xs text-neutral-500">
        La proyección trae a todos los colaboradores asignados a una obra activa.
        En <strong>Agregar → Participantes</strong> puedes sacar o meter gente solo para esta
        cuenta — incluidos los que todavía no están asignados a ninguna obra.
      </p>

      {/* ── Capas ────────────────────────────────────────────────────────── */}
      {renglonAbierto && (
        <FichaPersona
          renglon={renglonAbierto}
          obraNombre={nombreObra[obraDe[renglonAbierto.colaborador.id] ?? ''] ?? ''}
          cuadrillaNombre={
            renglonAbierto.cuadrillaId ? nombreCuadrilla[renglonAbierto.cuadrillaId] ?? null : null
          }
          ajustes={estado.ajustes.filter(
            (a) => a.destino === 'COLABORADOR' && a.destinoId === renglonAbierto.colaborador.id,
          )}
          tieneSalarioPropio={
            estado.salarioOverride[renglonAbierto.colaborador.id] !== undefined
          }
          simularCompleta={estado.simularCompleta}
          obraBaseId={obraDe[renglonAbierto.colaborador.id] ?? ''}
          obras={Object.entries(nombreObra).map(([id, nombre]) => ({ id, nombre }))}
          prestamos={estado.obraPorDia[renglonAbierto.colaborador.id] ?? {}}
          onMoverDia={(d, obra) => moverDia(renglonAbierto.colaborador.id, d, obra)}
          onAlternarDia={(d) => alternarDia(renglonAbierto.colaborador.id, d)}
          sueldo={estado.sueldoOverride[renglonAbierto.colaborador.id] ?? null}
          onSueldo={(sueldo) =>
            setEstado((e) => conSueldo(e, renglonAbierto.colaborador.id, sueldo))
          }
          onDestajo={(v) => setDestajo(renglonAbierto.colaborador.id, v)}
          onSimularCompleta={(v) => setEstado((e) => ({ ...e, simularCompleta: v }))}
          onNuevoAjuste={() =>
            setAjusteAbierto({
              destino: 'COLABORADOR',
              destinoId: renglonAbierto.colaborador.id,
              titulo: renglonAbierto.colaborador.nombre,
            })
          }
          onEditarAjuste={(a) =>
            setAjusteAbierto({
              destino: 'COLABORADOR',
              destinoId: renglonAbierto.colaborador.id,
              titulo: renglonAbierto.colaborador.nombre,
              existente: a,
            })
          }
          onQuitarPersona={() => {
            quitar(renglonAbierto.colaborador.id);
            setFichaAbierta(null);
          }}
          onCerrar={() => setFichaAbierta(null)}
        />
      )}

      {masivoAbierto && (
        <ModalAgregarMasivo
          colaboradores={colaboradores}
          puestos={puestos}
          participantes={estado.participantes}
          obras={Object.entries(nombreObra).map(([id, nombre]) => ({ id, nombre }))}
          obraSugerida={obraFiltro || null}
          onAplicar={agregarEnMasa}
          onCerrar={() => setMasivoAbierto(false)}
        />
      )}

      {redondeoAbierto && (
        <ModalRedondeo
          config={estado.redondeo}
          resultado={resultado}
          soloLectura={soloLectura}
          onGuardar={(redondeo) => {
            setEstado((e) => ({ ...e, redondeo }));
            setRedondeoAbierto(false);
          }}
          onCerrar={() => setRedondeoAbierto(false)}
        />
      )}

      {guardadasAbierto && (
        <ProyeccionesGuardadas
          estado={estado}
          obraFiltro={obraFiltro}
          totalActual={resultado.total}
          personasActuales={estado.participantes.length}
          sesionId={sesion?.id ?? null}
          sesionNombre={sesion?.nombre ?? null}
          soloLectura={soloLectura}
          puedeEditar={puedeEditar}
          onAbrir={abrirDesdeLista}
          onSesion={(id, nombre) =>
            setSesion(
              id && nombre !== null
                ? { id, nombre, soloLectura: false }
                : null,
            )
          }
          onGuardado={() => setASalvo(estado)}
          onCerrar={() => setGuardadasAbierto(false)}
        />
      )}

      {gestorAbierto && (
        <GestorParticipantes
          colaboradores={colaboradores}
          participantes={estado.participantes}
          obraDe={obraDe}
          obras={Object.entries(nombreObra).map(([id, nombre]) => ({ id, nombre }))}
          obraSugerida={obraFiltro || null}
          onAgregar={agregar}
          onQuitar={quitar}
          onCerrar={() => setGestorAbierto(false)}
        />
      )}

      {ajusteAbierto && (
        <ModalAjuste
          titulo={ajusteAbierto.titulo}
          destino={ajusteAbierto.destino}
          destinoId={ajusteAbierto.destinoId}
          existente={ajusteAbierto.existente}
          onGuardar={guardarAjuste}
          onQuitar={borrarAjuste}
          onCerrar={() => setAjusteAbierto(null)}
        />
      )}

      {vistaPdf && <VistaPdfProyeccion {...vistaPdf} onCerrar={() => setVistaPdf(null)} />}

      {nombreNuevo !== null && (
        <Modal
          open
          onClose={() => setNombreNuevo(null)}
          title="Guardar la proyección"
          size="sm"
          footer={
            <>
              <Button variant="secondary" onClick={() => setNombreNuevo(null)}>
                Cancelar
              </Button>
              <Button
                disabled={guardando || !nombreNuevo.trim()}
                onClick={() => guardar(nombreNuevo.trim())}
              >
                Guardar
              </Button>
            </>
          }
        >
          <label className="block text-sm text-neutral-700">
            Nombre
            <Input
              className="mt-1"
              value={nombreNuevo}
              onChange={(e) => setNombreNuevo(e.target.value)}
            />
          </label>
        </Modal>
      )}

      {confirmarReinicio && (
        <Modal
          open
          onClose={() => setConfirmarReinicio(false)}
          title="¿Reiniciar la proyección?"
          size="sm"
          footer={
            <>
              <Button variant="secondary" onClick={() => setConfirmarReinicio(false)}>
                Cancelar
              </Button>
              <Button onClick={reiniciar}>Reiniciar</Button>
            </>
          }
        >
          <p className="text-sm text-neutral-700">
            Vuelve al escenario con el que abrió: cada quien con sus días de contrato. Se
            pierden los días que moviste, los salarios, los préstamos entre obras y los
            ajustes.
          </p>
        </Modal>
      )}

      {confirmarVaciar && (
        <Modal
          open
          onClose={() => setConfirmarVaciar(false)}
          title="Vaciar la proyección"
          size="sm"
        >
          <div className="space-y-3">
            <p className="text-sm text-neutral-700">
              Nadie se da de baja: solo salen de esta cuenta, con sus días, sueldos y ajustes.
              No se puede deshacer.
            </p>
            {!soloLectura && hayPlazas && hayEquipo && (
              <Button variant="secondary" className="w-full" onClick={() => vaciar(true)}>
                Quitar al equipo y dejar las plazas
              </Button>
            )}
            {!soloLectura && (hayPlazas || hayEquipo) && (
              <Button variant="secondary" className="w-full" onClick={() => vaciar(false)}>
                Quitar a todos
              </Button>
            )}
            <Button variant="secondary" className="w-full" onClick={empezarVacia}>
              Nueva proyección vacía
            </Button>
          </div>
        </Modal>
      )}

      {confirmarSemana !== null && (
        <Modal
          open
          onClose={() => setConfirmarSemana(null)}
          title="¿Cambiar de semana?"
          size="sm"
          footer={
            <>
              <Button variant="secondary" onClick={() => setConfirmarSemana(null)}>
                Quedarme aquí
              </Button>
              <Button onClick={() => router.push(`/admin/proyeccion?semana=${confirmarSemana}`)}>
                Ir de todos modos
              </Button>
            </>
          }
        >
          <p className="text-sm text-neutral-700">
            Se pierden los cambios que no has guardado: los días, los salarios y los ajustes.
            Si los quieres conservar, quédate y toca «Guardar».
          </p>
        </Modal>
      )}
    </div>
  );
}

// ═══════════════════════════════════════════════════════════════════════════

/// Una sola tarjeta con lo que hay que entender en cinco segundos: qué es esto,
/// cuánto da, y por qué unas celdas se ven distinto.
///
/// Antes eran tres bandas apiladas (aviso + totales + controles) que se comían
/// la pantalla antes del primer renglón, y la leyenda no existía en ningún lado.
function TarjetaEscenario(props: {
  resultado: ReturnType<typeof calcularProyeccion>;
  vista: ReturnType<typeof vistaRedondeada>;
  delta: number | null;
  rangoTexto: string;
  /// Nombre de la obra que se está viendo, o vacío si son todas.
  obraNombre: string;
  tocado: boolean;
  simularCompleta: boolean;
  onSimularCompleta: (v: boolean) => void;
  onSemana: (dir: number) => void;
  /// El botón de guardar, junto a la semana.
  accion: ReactNode;
}) {
  const { resultado: r, vista, delta, simularCompleta } = props;
  const [leyendaAbierta, setLeyendaAbierta] = useState(false);

  return (
    <section data-guia="proyeccion-escenario" className="rounded-xl border border-neutral-200 bg-white p-4 sm:p-5">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <span
          className={`inline-flex items-center gap-1.5 rounded-full px-2.5 py-1 text-xs font-semibold ${
            simularCompleta ? 'bg-amber-100 text-amber-800' : 'bg-blue-100 text-blue-800'
          }`}
        >
          {simularCompleta ? 'Hipótesis' : 'Escenario'}
          <span className="font-normal">· no toca el pase de lista</span>
          <Ayuda clave="proyeccion.escenario" className="-my-1" />
        </span>

        <div className="flex flex-wrap items-center gap-1">
          {props.tocado && <Badge tone="amber">Sin guardar</Badge>}
          <Button variant="secondary" size="sm" aria-label="Semana anterior" onClick={() => props.onSemana(-1)}>
            ‹
          </Button>
          <span className="px-1 text-sm font-medium text-neutral-700">
            {props.rangoTexto}
          </span>
          <Button variant="secondary" size="sm" aria-label="Semana siguiente" onClick={() => props.onSemana(1)}>
            ›
          </Button>
          {props.accion}
        </div>
      </div>

      <div className="mt-3 flex flex-wrap items-baseline gap-x-3 gap-y-1">
        <span className="text-xs font-semibold uppercase tracking-wider text-neutral-500">
          {/* Con filtro, el total NO es el global: es el de esa obra, con los
              días prestados que llegaron y sin los que se fueron. Decirlo evita
              leer una cifra parcial como si fuera la de toda la empresa. */}
          {props.obraNombre ? `Raya de ${props.obraNombre}` : 'Raya proyectada'}{' '}
          <Ayuda clave="proyeccion.raya" className="normal-case" />
        </span>
        <span className="text-3xl font-bold tabular-nums text-neutral-900">
          {formatCurrency(vista.total.mostrado)}
        </span>
        {fueRedondeado(vista.total) && (
          <span className="text-xs text-neutral-500">
            exacto {formatCurrency(vista.total.exacto)}
          </span>
        )}
        {/* Decir QUÉ cambió, no solo cambiar el número. */}
        {delta !== null && (
          <span
            role="status"
            className={`rounded-full px-2 py-0.5 text-sm font-bold tabular-nums ${
              delta > 0 ? 'bg-green-100 text-green-800' : 'bg-red-100 text-red-800'
            }`}
          >
            {delta > 0 ? '+' : '−'}
            {formatCurrency(Math.abs(delta))}
          </span>
        )}
      </div>

      {/* Cuánto ya es seguro y cuánto es supuesto, con los colores de los días. */}
      <div aria-hidden="true" className="mt-3 flex h-2 gap-0.5 overflow-hidden rounded-full bg-neutral-200">
        {r.totalCapturado > 0 && (
          <div className="bg-green-700" style={{ flex: r.totalCapturado }} />
        )}
        {r.totalProyectado > 0 && (
          <div className="bg-blue-700" style={{ flex: r.totalProyectado }} />
        )}
      </div>
      <p className="mb-1 mt-1.5 flex flex-wrap justify-between gap-x-4 text-sm font-semibold tabular-nums">
        <span className="text-green-700">{formatCurrency(r.totalCapturado)} ya capturado</span>
        <span className="text-blue-700">{formatCurrency(r.totalProyectado)} estimado</span>
      </p>
      <p className="text-sm text-neutral-500">
        <span className="tabular-nums">{sinCeros(r.diasHombre)}</span> días-hombre ·{' '}
        <span className="tabular-nums">{r.personas}</span>{' '}
        {r.personas === 1 ? 'persona' : 'personas'}
        {/* El hueco se reserva SIEMPRE para que meter el primer ajuste no
            reacomode la tarjeta justo cuando se quiere leer su efecto. */}
        <span className={r.totalAjustes === 0 ? 'text-neutral-500' : 'font-medium text-neutral-700'}>
          {' · '}
          {formatCurrency(r.totalAjustes)} de ajustes
        </span>
      </p>

      {/* Leyenda: las cuatro formas reales, sin tocar nada. */}
      <div className="mt-3 border-t border-neutral-200 pt-3">
        <button
          type="button"
          onClick={() => setLeyendaAbierta((v) => !v)}
          aria-expanded={leyendaAbierta}
          className="flex w-full flex-wrap items-center gap-x-4 gap-y-1 rounded-lg text-left text-xs text-neutral-600 hover:text-neutral-900 outline-none focus-visible:ring-2 focus-visible:ring-neutral-900 focus-visible:ring-offset-2"
        >
          <Muestra clase="bg-green-100 text-green-800 border border-green-200" simbolo="✓" texto="capturado" />
          <Muestra clase="bg-red-100 text-red-800 border border-red-200" simbolo="–" texto="faltó" />
          <Muestra clase="border-2 border-dashed border-indigo-500 text-blue-800" simbolo="✓" texto="estimado" />
          <Muestra clase="border border-dashed border-neutral-500 text-neutral-500" simbolo="+" texto="no cuenta" />
          <span className="ml-auto underline">{leyendaAbierta ? 'Ocultar' : '¿Qué significan?'}</span>
        </button>

        {leyendaAbierta && (
          <div className="mt-2 space-y-2 text-sm text-neutral-600">
            <p>
              Las celdas <strong>verdes y rojas</strong> ya están en el pase de lista y no se
              pueden mover desde aquí. Las <strong>punteadas</strong> son tu estimación: tócalas
              para prenderlas y apagarlas. Toca el <strong>nombre</strong> de alguien para ver sus
              días, su salario y sus ajustes.
            </p>
            <label className="flex items-center gap-2">
              <input
                type="checkbox"
                checked={simularCompleta}
                onChange={(e) => props.onSimularCompleta(e.target.checked)}
              />
              <span>
                <strong>Simular semana completa</strong> — ignora lo ya capturado y deja mover
                todos los días. Sigue sin tocar el pase de lista.
              </span>
            </label>
          </div>
        )}
      </div>
    </section>
  );
}

function Muestra(props: { clase: string; simbolo: string; texto: string }) {
  return (
    <span className="inline-flex items-center gap-1.5">
      <span
        aria-hidden="true"
        className={`inline-flex h-5 w-5 items-center justify-center rounded text-[11px] font-bold ${props.clase}`}
      >
        {props.simbolo}
      </span>
      {props.texto}
    </span>
  );
}

function GrupoFilas(props: {
  nombre: string | null;
  items: ReturnType<typeof calcularProyeccion>['renglones'];
  vista: ReturnType<typeof vistaRedondeada>;
  agrupar: Agrupar;
  nombreObra: Record<string, string>;
  onAlternarDia: (id: string, dia: number) => void;
  onAbrirFicha: (id: string) => void;
  onAjusteCuadrilla: (id: string, nombre: string) => void;
}) {
  const { nombre, items, agrupar, vista } = props;
  // El subtotal suma lo que se ENSEÑA en cada renglón, no los exactos: si no,
  // no cuadraría con los renglones que tiene encima.
  const subtotal = vista.subtotalDe(items).mostrado;
  const cuadrillaId = agrupar === 'cuadrilla' ? items[0]?.cuadrillaId ?? null : null;

  return (
    <>
      {nombre && (
        <tr className="bg-neutral-50">
          <td className="sticky left-0 z-10 bg-neutral-50 px-3 py-1.5 text-xs font-semibold text-neutral-800">
            {nombre}
            <span className="ml-2 font-normal text-neutral-500">{items.length}</span>
          </td>
          <td colSpan={8} className="px-2">
            {cuadrillaId && (
              <button
                type="button"
                onClick={() => props.onAjusteCuadrilla(cuadrillaId, nombre)}
                className="min-h-9 rounded-lg px-2 text-xs text-neutral-600 underline underline-offset-2 hover:text-blue-700 outline-none focus-visible:ring-2 focus-visible:ring-neutral-900 focus-visible:ring-offset-2"
              >
                + ajuste a la cuadrilla
              </button>
            )}
          </td>
          <td />
          <td className="px-3 py-1.5 text-right text-xs font-bold tabular-nums text-neutral-900">
            {formatCurrency(subtotal)}
          </td>
        </tr>
      )}

      {items.map((r) => (
        <tr key={r.colaborador.id} className="border-t border-neutral-200 hover:bg-neutral-50/60">
          {/* El nombre es el control principal: es lo único que SIEMPRE se ve. */}
          <td className="sticky left-0 z-10 bg-white px-1 py-1">
            <button
              type="button"
              onClick={() => props.onAbrirFicha(r.colaborador.id)}
              className="flex min-h-11 w-full items-center gap-2 rounded-lg px-2 text-left hover:bg-neutral-100 outline-none focus-visible:ring-2 focus-visible:ring-neutral-900 focus-visible:ring-offset-2"
              aria-label={`Abrir la ficha de ${r.colaborador.nombre}`}
            >
              <span className="min-w-0 flex-1">
                <span className="block truncate font-medium text-neutral-900">
                  {r.colaborador.nombre}
                </span>
                <span className="block truncate text-xs text-neutral-500">
                  {r.esDestajista ? 'A destajo' : r.puestoNombre}
                  {r.ajustes !== 0 && (
                    <span className={r.ajustes < 0 ? 'text-red-700' : 'text-green-700'}>
                      {' · '}
                      {r.ajustes > 0 ? '+' : ''}
                      {formatCurrency(r.ajustes)}
                    </span>
                  )}
                </span>
              </span>
              <span aria-hidden="true" className="shrink-0 text-neutral-500">
                ›
              </span>
            </button>
          </td>

          <td className="px-2 py-2 text-right tabular-nums text-neutral-700">
            {r.esDestajista ? '—' : formatCurrency(r.salarioDia)}
          </td>

          {r.esDestajista ? (
            <td colSpan={7} className="px-3 py-2 text-sm text-purple-700">
              <span className="tabular-nums font-semibold">{formatCurrency(r.destajo)}</span>
              <span className="ml-2 text-xs text-neutral-500">
                estimado de la semana · la asistencia no lo mueve
              </span>
            </td>
          ) : (
            r.celdas.map((celda) => (
              <td key={celda.indice} className="px-1 py-1 text-center">
                <CeldaDiaBoton
                  celda={celda}
                  nombre={r.colaborador.nombre}
                  obraDestino={props.nombreObra[celda.obraId]}
                  onClick={() => props.onAlternarDia(r.colaborador.id, celda.indice)}
                />
              </td>
            ))
          )}

          <td className="px-2 py-2 text-right tabular-nums text-neutral-700">
            {r.esDestajista ? '—' : sinCeros(r.diasTotales)}
          </td>

          <td className="px-3 py-2 text-right font-semibold tabular-nums text-neutral-900">
            {formatCurrency(vista.raya(r).mostrado)}
            {fueRedondeado(vista.raya(r)) && (
              <span className="block text-[10px] font-normal text-neutral-500">
                {formatCurrency(vista.raya(r).exacto)}
              </span>
            )}
          </td>
        </tr>
      ))}
    </>
  );
}

/// Los cuatro estados se distinguen por FORMA además de por color.
///
/// La celda vacía muestra un `+` fantasma y no un punto gris: «vacío» y «toca
/// aquí» tienen que verse distinto, o nadie descubre que la tabla se edita.
function CeldaDiaBoton(props: {
  celda: ReturnType<typeof calcularProyeccion>['renglones'][number]['celdas'][number];
  nombre: string;
  obraDestino?: string;
  onClick: () => void;
}) {
  const { celda, nombre, onClick, obraDestino } = props;
  const bloqueada = celda.origen === 'REAL';

  // Un día prestado se ve pero no cuenta aquí. Se pinta en ámbar —el color de
  // «ojo con esto» en el sistema— con la inicial de la obra a la que se fue,
  // para que se entienda de un vistazo por qué esa persona trae menos días.
  if (celda.prestado) {
    return (
      <button
        type="button"
        onClick={onClick}
        disabled
        title={`Ese día se va a ${obraDestino ?? 'otra obra'}`}
        aria-label={`${nombre}, ${DIAS[celda.indice]}: prestado a ${obraDestino ?? 'otra obra'}`}
        className="inline-flex h-9 w-9 cursor-default items-center justify-center rounded-lg border border-dashed border-amber-700 bg-amber-50 text-[11px] font-bold text-amber-700"
      >
        {(obraDestino ?? '?').slice(0, 2).toUpperCase()}
      </button>
    );
  }

  let clase = 'border border-dashed border-neutral-500 text-neutral-500 hover:border-indigo-500 hover:text-blue-700';
  let simbolo = '+';
  let descripcion = 'no cuenta, toca para prenderlo';

  if (bloqueada && celda.fraccion > 0) {
    clase = 'bg-green-100 text-green-800 border border-green-200';
    simbolo = '✓';
    descripcion = 'asistió, ya capturado';
  } else if (bloqueada) {
    clase = 'bg-red-100 text-red-800 border border-red-200';
    simbolo = '–';
    descripcion = 'faltó, ya capturado';
  } else if (celda.origen === 'PROYECTADA') {
    clase = 'border-2 border-dashed border-indigo-500 bg-blue-50 text-blue-800 hover:bg-blue-100';
    simbolo = '✓';
    descripcion = 'se espera que asista';
  }

  return (
    <button
      type="button"
      onClick={onClick}
      disabled={bloqueada}
      title={bloqueada ? 'Ya está en el pase de lista' : undefined}
      aria-label={`${nombre}, ${DIAS[celda.indice]}: ${descripcion}`}
      className={`inline-flex h-9 w-9 items-center justify-center rounded-lg text-sm font-bold outline-none focus-visible:ring-2 focus-visible:ring-neutral-900 focus-visible:ring-offset-2 ${clase} ${
        bloqueada ? 'cursor-default' : ''
      }`}
    >
      {simbolo}
    </button>
  );
}

function sinCeros(v: number): string {
  return Number.isInteger(v) ? v.toFixed(0) : v.toFixed(2);
}

/// Miles abreviados: en una celda de día no cabe «$12,120».
function compacto(v: number): string {
  return Math.abs(v) >= 1000 ? `${(v / 1000).toFixed(1)}k` : v.toFixed(0);
}

/// Copia del objeto sin una clave, sin dejar variables sueltas que el linter
/// marque como no usadas.
