'use client';

import { useCallback, useEffect, useRef, useState, useSyncExternalStore } from 'react';
import Link from 'next/link';
import { Button } from '@/components/ui';
import BarraOffline from '@/components/offline/barra-offline';
import { OPCIONES, formatoJornadas } from '@/lib/asistencia/fracciones';
import {
  cargarExtrasCampo,
  cargarPaseLista,
  claveFraccion,
  puedeAltaRapida,
  type ColaboradorPaseLista,
  type DatosPaseLista,
  type ExtrasCampo,
} from '@/lib/data/pase-lista-cliente';
import {
  guardarSnapshotDia,
  leerListaAnterior,
  leerSnapshotDiaConMotivo,
  podarSnapshotsDia,
  type MotivoSinCopia,
} from '@/lib/offline/snapshot-pase-lista';
import {
  encolarMarca,
  flush,
  iniciarAutoFlush,
  listarPendientes,
  reintentarBloqueadas,
  suscribirEstado,
  type EstadoOffline,
} from '@/lib/offline/cola-asistencia';
import { usuarioLocal } from '@/lib/offline/usuario-local';
import { hoyMxMs, partesTz, medianocheMx, sumarDiasCalendario } from '@/lib/data/tz';
import {
  asignarObraColaborador,
  crearColaboradorRapido,
  desvincularObraColaborador,
} from '@/app/admin/equipo/actions';
import type { CuadrillaSinJefe } from '@/lib/data/cambio-cuadrilla';
import { AvisoSinJefe, CambiarCuadrilla, type PersonaACambiar } from './cambiar-cuadrilla';
import { cambiarDeCuadrillaAction } from './cuadrilla-actions';

/**
 * Instante en que la persona tocó el botón.
 *
 * Es lo que decide el last-write-wins contra la app móvil, así que tiene que ser
 * el momento de la CAPTURA y no el del envío (ver `cola-asistencia.ts`). Vive
 * fuera del componente porque `Date.now()` es impuro y no debe ejecutarse
 * durante el render; aquí solo lo llaman los manejadores de eventos.
 */
function selloDeCaptura(): number {
  return Date.now();
}

/** Suma días de calendario a una medianoche de México, sin salirse de la zona. */
function sumarDias(diaMs: number, n: number): number {
  const p = partesTz(diaMs);
  const c = sumarDiasCalendario(p.year, p.month, p.day, n);
  return medianocheMx(c.y, c.m0, c.d);
}

const FMT_DIA = new Intl.DateTimeFormat('es-MX', {
  timeZone: 'America/Mexico_City',
  weekday: 'long',
  day: 'numeric',
  month: 'long',
});

/** iOS deja la app viva días enteros: "hoy" se vuelve a leer al regresar a ella,
 *  o lo capturado en la mañana se guardaría con la fecha de ayer. */
function alVolverALaApp(cb: () => void) {
  document.addEventListener('visibilitychange', cb);
  window.addEventListener('focus', cb);
  return () => {
    document.removeEventListener('visibilitychange', cb);
    window.removeEventListener('focus', cb);
  };
}

/** Agrupa por cuadrilla vigente. Cuadrillas primero (por su posición manual y
 *  luego por nombre), "sin cuadrilla" al final — mismo orden que el móvil. */
function agruparPorCuadrilla(cols: ColaboradorPaseLista[]) {
  const grupos = new Map<string | null, { nombre: string | null; orden: number; miembros: ColaboradorPaseLista[] }>();
  for (const c of cols) {
    const k = c.cuadrillaId;
    if (!grupos.has(k)) grupos.set(k, { nombre: c.cuadrillaNombre, orden: c.cuadrillaOrden ?? 0, miembros: [] });
    grupos.get(k)!.miembros.push(c);
  }
  return [...grupos.entries()].sort((a, b) => {
    if (a[0] === null) return 1;
    if (b[0] === null) return -1;
    return a[1].orden - b[1].orden || (a[1].nombre ?? '').localeCompare(b[1].nombre ?? '');
  });
}

/**
 * Superpone la cola pendiente sobre un conjunto de fracciones.
 *
 * Imprescindible: ni el servidor ni la copia local conocen lo capturado sin
 * señal (eso vive en la cola). Sin esta fusión, recargar la pantalla en obra
 * mostraría valores viejos y el capturista creería que sus marcas se perdieron.
 */
async function conPendientes(base: Record<string, number>, diaMs: number) {
  const marcas = await listarPendientes();
  const out = { ...base };
  for (const m of marcas) {
    if (m.fecha !== diaMs) continue;
    out[claveFraccion(m.obraId, m.colaboradorId)] = m.fraccion;
  }
  return out;
}

export default function PaseLista() {
  // "Hoy" se lee como estado externo del navegador. No puede calcularse durante
  // el render (la página se prerenderiza estática: quedaría congelada la fecha
  // del build) ni con `useEffect` + `setState` (render en cascada). El snapshot
  // del servidor es 0 → pinta "Cargando…" hasta hidratar en el cliente.
  const hoy = useSyncExternalStore(
    alVolverALaApp,
    () => hoyMxMs(),
    () => 0,
  );
  const [diaElegido, setDiaElegido] = useState<number | null>(null);
  const dia = diaElegido ?? (hoy || null);

  const [datos, setDatos] = useState<DatosPaseLista | null>(null);
  const [fracciones, setFracciones] = useState<Record<string, number>>({});
  const [pendientes, setPendientes] = useState<Set<string>>(new Set());
  const [conError, setConError] = useState<Set<string>>(new Set());
  const [estado, setEstado] = useState<EstadoOffline | null>(null);
  const [desdeRespaldo, setDesdeRespaldo] = useState(false);
  /** Día del que se tomó la lista de gente cuando el día en pantalla no tiene copia. */
  const [listaDeDia, setListaDeDia] = useState<number | null>(null);
  const [errorGuardar, setErrorGuardar] = useState(false);
  const superadasVistas = useRef<number | null>(null);
  /** Marcas hechas en esta pantalla, para no perderlas de vista si se envían
   *  mientras una recarga ya venía en camino con los datos de antes. */
  const marcadas = useRef<{ clave: string; dia: number; valor: number; en: number }[]>([]);
  const [cargando, setCargando] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [confirmando, setConfirmando] = useState<string | null>(null);
  const [motivoSinCopia, setMotivoSinCopia] = useState<MotivoSinCopia | null>(null);

  // "Mover a otra obra" desde el pase (paridad móvil). `recargar` fuerza recargar
  // el día tras mover, para que la persona reaparezca bajo la obra nueva.
  const [recargar, setRecargar] = useState(0);
  const [moviendoKey, setMoviendoKey] = useState<string | null>(null);

  // Extras del alta rápida. Se piden UNA vez y solo sirven en línea; si fallan,
  // `rol` queda en null y la pantalla no ofrece el alta (ver cargarExtrasCampo).
  const [extras, setExtras] = useState<ExtrasCampo>({
    rol: null,
    puestos: [],
    equipo: [],
    cuadrillasPorObra: {},
  });
  const [cambiando, setCambiando] = useState<PersonaACambiar | null>(null);
  const [sinJefe, setSinJefe] = useState<CuadrillaSinJefe[]>([]);
  const [aviso, setAviso] = useState<string | null>(null);
  const [cuadrillaDestino, setCuadrillaDestino] = useState('');
  const [altaEnObra, setAltaEnObra] = useState<string | null>(null);
  const [deshacer, setDeshacer] = useState<
    { colaboradorId: string; obraId: string; nombre: string } | null
  >(null);
  const [filtroEquipo, setFiltroEquipo] = useState('');
  const [nuevoNombre, setNuevoNombre] = useState('');
  const [altaPend, setAltaPend] = useState(false);
  const [altaError, setAltaError] = useState<string | null>(null);
  const [obraDestino, setObraDestino] = useState('');
  const [movPend, setMovPend] = useState(false);
  const [movError, setMovError] = useState<string | null>(null);

  /// Trae a alguien del equipo a esta obra. `asignarObraColaborador` cierra sus
  /// asignaciones anteriores por defecto, así que "agregar a otra obra" es en
  /// realidad MOVER — que es lo que se espera al usarlo desde el pase de lista.
  async function traerAObra(colaboradorId: string, obraId: string) {
    setAltaPend(true);
    setAltaError(null);
    try {
      const r = await asignarObraColaborador(colaboradorId, obraId);
      if (!r.ok) {
        setAltaError(r.error ?? 'No se pudo agregar.');
        return;
      }
      setAltaEnObra(null);
      setFiltroEquipo('');
      setRecargar((n) => n + 1);
    } catch {
      setAltaError('No se pudo agregar (¿sin conexión?).');
    } finally {
      setAltaPend(false);
    }
  }

  /// Alta con SOLO el nombre. El resto queda pendiente y la persona se marca
  /// como incompleta; el aviso de abajo es el que empuja a completarla.
  async function crearYAgregar(obraId: string) {
    const nombre = nuevoNombre.trim();
    if (!nombre) return;
    setAltaPend(true);
    setAltaError(null);
    try {
      const r = await crearColaboradorRapido(nombre, obraId);
      if (!r.ok) {
        setAltaError(r.error ?? 'No se pudo crear.');
        return;
      }
      setNuevoNombre('');
      setAltaEnObra(null);
      setRecargar((n) => n + 1);
    } catch {
      setAltaError('No se pudo crear (¿sin conexión?).');
    } finally {
      setAltaPend(false);
    }
  }

  /// Quitar NO es eliminar: cierra la asignación (`fecha_salida`) y conserva el
  /// historial y la asistencia ya registrada. La baja real vive en Equipo.
  /// Sin confirmación previa, con DESHACER: quitar es reversible —cierra la
  /// asignación y conserva historial y asistencia—, así que confirmar costaría
  /// un paso en el 100% de los casos para proteger de un error barato. El
  /// diálogo se reserva para lo que no se puede deshacer, que vive en Equipo.
  async function quitarDeObra(colaboradorId: string, obraId: string, nombre: string) {
    try {
      const r = await desvincularObraColaborador(colaboradorId, obraId);
      if (!r.ok) {
        setMovError(r.error ?? 'No se pudo quitar.');
        return;
      }
      setDeshacer({ colaboradorId, obraId, nombre });
      setRecargar((n) => n + 1);
    } catch {
      setMovError('No se pudo quitar (¿sin conexión?).');
    }
  }

  /// Revive la asignación. `asignarObraColaborador` reutiliza la misma relación
  /// en vez de duplicarla, así que deshacer deja todo como estaba.
  async function deshacerQuitar() {
    if (!deshacer) return;
    const { colaboradorId, obraId } = deshacer;
    setDeshacer(null);
    try {
      await asignarObraColaborador(colaboradorId, obraId);
      setRecargar((n) => n + 1);
    } catch {
      setMovError('No se pudo deshacer (¿sin conexión?).');
    }
  }

  /// Con cuadrilla elegida en la obra destino, deja la anterior; sin elegir,
  /// conserva la suya (misma regla del móvil).
  async function mover(persona: ColaboradorPaseLista, destinoId: string) {
    if (!destinoId || dia === null) return;
    setMovPend(true);
    setMovError(null);
    try {
      const r = await asignarObraColaborador(persona.id, destinoId);
      if (!r.ok) {
        setMovError(r.error ?? 'No se pudo mover.');
        return;
      }
      if (cuadrillaDestino && cuadrillaDestino !== persona.cuadrillaId) {
        // Ya se movió de obra: si esto falla se dice aparte, no «no se pudo mover».
        const c = await cambiarDeCuadrillaAction({
          colaboradorId: persona.id,
          obraId: destinoId,
          origenId: persona.cuadrillaId,
          destinoId: cuadrillaDestino,
          diaMs: dia,
          diasPrevios: 'se-quedan',
        }).catch(() => null);
        if (c?.ok) setSinJefe(c.sinJefe);
        else {
          setAviso(
            `${persona.nombre} ya está en la otra obra, pero no se pudo cambiar de cuadrilla. Inténtalo desde esa obra.`,
          );
        }
      }
      setMoviendoKey(null);
      setObraDestino('');
      setCuadrillaDestino('');
      setRecargar((n) => n + 1);
    } catch {
      setMovError('No se pudo mover (¿sin conexión?).');
    } finally {
      setMovPend(false);
    }
  }

  /** Estado por celda, reconstruido desde la cola (solo el día en pantalla). */
  const refrescarPendientes = useCallback(async () => {
    if (dia === null) return;
    const marcas = await listarPendientes();
    const pend = new Set<string>();
    const err = new Set<string>();
    for (const m of marcas) {
      if (m.fecha !== dia) continue;
      const k = claveFraccion(m.obraId, m.colaboradorId);
      pend.add(k);
      if (m.ultimoError) err.add(k);
    }
    setPendientes(pend);
    setConError(err);
  }, [dia]);

  // Extras del "+": solo sirven en línea y no entran en el snapshot offline.
  useEffect(() => {
    let vivo = true;
    void cargarExtrasCampo().then((e) => {
      if (vivo) setExtras(e);
    });
    return () => {
      vivo = false;
    };
  }, [recargar]);

  useEffect(() => {
    const pararAutoFlush = iniciarAutoFlush();
    const desuscribir = suscribirEstado((e) => {
      setEstado(e);
      // El servidor conservó un valor más nuevo que el de aquí: se recarga para
      // no seguir enseñando el que perdió.
      if (superadasVistas.current !== null && e.superadas > superadasVistas.current) {
        setRecargar((n) => n + 1);
      }
      superadasVistas.current = e.superadas;
      void refrescarPendientes();
    });
    return () => {
      pararAutoFlush();
      desuscribir();
    };
  }, [refrescarPendientes]);

  // Con la copia en pantalla, al volver la señal (o al volver a la app: en iOS el
  // evento `online` no siempre llega) se pide lo del servidor sin que nadie
  // tenga que cerrar y abrir.
  useEffect(() => {
    if (!desdeRespaldo) return;
    const reintentar = () => {
      if (document.visibilityState === 'visible' && navigator.onLine) setRecargar((n) => n + 1);
    };
    window.addEventListener('online', reintentar);
    document.addEventListener('visibilitychange', reintentar);
    return () => {
      window.removeEventListener('online', reintentar);
      document.removeEventListener('visibilitychange', reintentar);
    };
  }, [desdeRespaldo]);

  // Carga del día: primero la copia local (instantánea y funciona sin señal),
  // luego el servidor si hay red. Ese orden es lo que permite abrir la app en
  // frío dentro de la obra y empezar a capturar de inmediato.
  useEffect(() => {
    if (dia === null) return;
    let cancelado = false;

    void (async () => {
      setCargando(true);
      setError(null);

      const { datos: copiaDelDia, motivo } = await leerSnapshotDiaConMotivo(dia);
      // Sin copia de hoy se usa la lista de gente del último día guardado. En
      // días pasados NO: se verían "sin marcar" días que ya están capturados.
      const anterior =
        !copiaDelDia && motivo === 'sin-copia' && dia >= hoy ? await leerListaAnterior(dia) : null;
      const copia = copiaDelDia ?? anterior?.datos ?? null;
      if (cancelado) return;
      setListaDeDia(anterior?.deDia ?? null);
      setMotivoSinCopia(copia ? null : (motivo ?? null));
      if (copia) {
        setDatos(copia);
        setFracciones(await conPendientes(copia.fracciones, dia));
        setDesdeRespaldo(true);
        setCargando(false);
      } else {
        // Fuera la lista del día anterior: marcar sobre ella guardaría en este
        // día lo que se está viendo de otro.
        setDatos(null);
        setFracciones({});
      }

      try {
        // Sin señal no se intenta: con el token vencido tarda 30 s en rendirse.
        if (!navigator.onLine) throw new Error('Sin conexión.');
        const inicio = Date.now();
        const alEmpezar = await conPendientes({}, dia);
        const frescos = await cargarPaseLista(dia);
        Object.assign(frescos.fracciones, alEmpezar);
        for (const m of marcadas.current) {
          if (m.dia === dia && m.en >= inicio) frescos.fracciones[m.clave] = m.valor;
        }
        if (cancelado) return;
        setDatos(frescos);
        // Lo encolado gana sobre lo que traiga el servidor: son marcas que aún
        // no llegaron allá.
        setFracciones(await conPendientes(frescos.fracciones, dia));
        setDesdeRespaldo(false);
        setListaDeDia(null);
        setError(null);
        await guardarSnapshotDia(frescos);
        void podarSnapshotsDia();
      } catch {
        // "Inicia sesión" solo si de verdad ya no hay sesión guardada. Sin señal
        // y con el token vencido también falla la carga, y ahí no se puede entrar.
        const sinSesion = (await usuarioLocal()) === null;
        if (cancelado) return;
        if (sinSesion) setError('sesion');
        // Sin señal no es un error: abajo se explica por qué no hay copia.
        else if (!copia && navigator.onLine) {
          setError('No se pudo cargar el pase de lista y no hay copia guardada en este dispositivo.');
        }
      } finally {
        if (!cancelado) setCargando(false);
      }
    })();

    return () => {
      cancelado = true;
    };
  }, [dia, hoy, recargar]);

  async function marcar(obraId: string, colaboradorId: string, valor: number) {
    if (dia === null || !datos) return;
    const k = claveFraccion(obraId, colaboradorId);
    const previo = fracciones[k] ?? 0;
    if (previo === valor) return;

    setFracciones((p) => ({ ...p, [k]: valor }));
    setPendientes((p) => new Set(p).add(k));

    const en = selloDeCaptura();
    try {
      await encolarMarca({
        obraId,
        colaboradorId,
        fecha: dia,
        fraccion: valor,
        empresaId: datos.empresaId,
        updatedAt: en,
      });
      marcadas.current.push({ clave: k, dia, valor, en });
      setErrorGuardar(false);
    } catch {
      // No quedó guardada en ningún lado: se deshace lo pintado.
      setFracciones((p) => ({ ...p, [k]: previo }));
      void refrescarPendientes();
      setErrorGuardar(true);
      return;
    }
    void flush();
  }

  function marcarTodos(obraId: string, miembros: ColaboradorPaseLista[]) {
    for (const c of miembros) {
      if ((fracciones[claveFraccion(obraId, c.id)] ?? 0) !== 1) {
        void marcar(obraId, c.id, 1);
      }
    }
    setConfirmando(null);
  }

  if (dia === null) {
    return <p className="text-sm text-neutral-500">Cargando…</p>;
  }

  if (error === 'sesion') {
    return (
      <div className="rounded-xl border border-neutral-200 bg-white p-6 text-center">
        <p className="font-medium text-neutral-900">Necesitas iniciar sesión</p>
        <p className="mt-1 text-sm text-neutral-500">
          Esta pantalla usa tu cuenta para saber de qué obras pasar lista.
        </p>
        <Link href="/login" className="mt-4 inline-block text-sm font-medium underline">
          Iniciar sesión
        </Link>
      </div>
    );
  }

  const obras = datos?.obras ?? [];

  return (
    <div className="space-y-4">
      {/* Selector de día */}
      <div data-guia="campo-dia" className="flex items-center justify-between gap-2 rounded-xl border border-neutral-200 bg-white px-2 py-2">
        <Button
          variant="ghost"
          size="sm"
          onClick={() => setDiaElegido(sumarDias(dia, -1))}
          aria-label="Día anterior"
        >
          ←
        </Button>
        <div className="text-center">
          <p className="text-sm font-medium text-neutral-900 first-letter:uppercase">
            {FMT_DIA.format(new Date(dia))}
          </p>
          {dia !== hoy && (
            <button
              type="button"
              onClick={() => setDiaElegido(hoy)}
              className="cursor-pointer text-xs text-neutral-500 underline"
            >
              Ir a hoy
            </button>
          )}
        </div>
        <Button
          variant="ghost"
          size="sm"
          onClick={() => setDiaElegido(sumarDias(dia, 1))}
          aria-label="Día siguiente"
        >
          →
        </Button>
      </div>

      {estado && <BarraOffline estado={estado} onReintentar={() => void reintentarBloqueadas()} />}

      {desdeRespaldo && (
        <p className="rounded-lg border border-amber-200 bg-amber-50 px-3 py-2 text-sm text-amber-800">
          {listaDeDia !== null
            ? `Lista de gente del ${FMT_DIA.format(new Date(listaDeDia))}. Si alguien ya marcó este día en otro teléfono, se verá al recuperar la señal. Lo que marques se guarda aquí y se envía después.`
            : 'Mostrando la copia guardada en este dispositivo. Lo que marques se envía al recuperar la señal.'}
        </p>
      )}

      {errorGuardar && (
        <p role="alert" className="rounded-lg border border-red-200 bg-red-50 px-3 py-2 text-sm text-red-700">
          La última marca no se guardó: este dispositivo no dejó escribir. Libera espacio o sal
          del modo privado y vuelve a marcarla.
        </p>
      )}

      {error && error !== 'sesion' && (
        <p className="rounded-lg border border-red-200 bg-red-50 px-3 py-2 text-sm text-red-700">{error}</p>
      )}

      {cargando && obras.length === 0 && <p className="text-sm text-neutral-500">Cargando…</p>}

      {/* Sin datos hay que decir POR QUÉ. Una pantalla vacía en obra, sin señal,
          es indistinguible de "no tienes gente asignada" y no da qué hacer. */}
      {!cargando && obras.length === 0 && !error && (
        <div className="rounded-xl border border-neutral-200 bg-white p-6 text-center">
          {motivoSinCopia && motivoSinCopia !== 'sin-copia' ? (
            <>
              <p className="font-medium text-neutral-900">
                {motivoSinCopia === 'otra-empresa'
                  ? 'La copia de este dispositivo es de otra empresa'
                  : 'No se pudo validar tu sesión sin conexión'}
              </p>
              <p className="mt-1 text-sm text-neutral-500">
                {motivoSinCopia === 'otra-empresa'
                  ? 'Se descartó por seguridad. Conéctate para cargar la tuya.'
                  : 'Tus marcas guardadas siguen a salvo. Conéctate una vez y vuelve a abrir esta pantalla.'}
              </p>
            </>
          ) : motivoSinCopia === 'sin-copia' ? (
            <>
              <p className="font-medium text-neutral-900">
                No hay copia de este día en el dispositivo
              </p>
              <p className="mt-1 text-sm text-neutral-500">
                Abre esta pantalla con señal al menos una vez para poder usarla sin
                conexión.
              </p>
            </>
          ) : (
            <>
              <p className="font-medium text-neutral-900">
                No hay obras activas con personal por día.
              </p>
              <p className="mt-1 text-sm text-neutral-500">
                Activa una obra y asígnale colaboradores para pasar lista.
              </p>
            </>
          )}
        </div>
      )}

      {aviso && (
        <div
          role="status"
          className="flex items-center justify-between gap-3 rounded-lg border border-neutral-200 bg-white px-3 py-1 text-sm text-neutral-900"
        >
          <span>{aviso}</span>
          <button
            type="button"
            aria-label="Cerrar aviso"
            onClick={() => setAviso(null)}
            className="min-h-11 cursor-pointer px-2 text-neutral-500 hover:text-neutral-900"
          >
            ✕
          </button>
        </div>
      )}

      {cambiando && (
        <CambiarCuadrilla
          persona={cambiando}
          cuadrillas={extras.cuadrillasPorObra[cambiando.obraId] ?? []}
          diaMs={dia}
          onCerrar={() => setCambiando(null)}
          onFallo={() => setRecargar((n) => n + 1)}
          onHecho={(destino, quedaron) => {
            setAviso(`${cambiando.nombre} ahora está en ${destino}.`);
            setCambiando(null);
            setSinJefe(quedaron);
            setRecargar((n) => n + 1);
          }}
        />
      )}

      {sinJefe.length > 0 && (
        <AvisoSinJefe
          key={sinJefe[0].id}
          cuadrilla={sinJefe[0]}
          onCerrar={() => setSinJefe((l) => l.slice(1))}
          onNombrado={(nombre) => {
            setAviso(`${nombre} es ahora jefe de ${sinJefe[0].nombre}.`);
            setSinJefe((l) => l.slice(1));
          }}
        />
      )}

      {deshacer && (
        <div
          role="status"
          className="fixed inset-x-3 bottom-3 z-40 flex items-center justify-between gap-3 rounded-xl bg-neutral-900 px-4 py-3 text-sm text-white shadow-lg motion-safe:animate-[aterrizar_.25s_ease-out]"
        >
          <span className="min-w-0 truncate">{deshacer.nombre} ya no está en esta obra.</span>
          <div className="flex shrink-0 items-center gap-2">
            <button
              type="button"
              onClick={() => void deshacerQuitar()}
              className="min-h-11 font-semibold underline underline-offset-2"
            >
              Deshacer
            </button>
            <button
              type="button"
              aria-label="Cerrar aviso"
              onClick={() => setDeshacer(null)}
              className="min-h-11 px-2 text-white/70 hover:text-white"
            >
              ✕
            </button>
          </div>
        </div>
      )}

      {obras.map((obra) => {
        const sinMarcar = obra.colaboradores.filter(
          (c) => (fracciones[claveFraccion(obra.id, c.id)] ?? 0) === 0,
        ).length;
        const totalObra = obra.colaboradores.reduce(
          (acc, c) => acc + (fracciones[claveFraccion(obra.id, c.id)] ?? 0),
          0,
        );

        return (
          <details key={obra.id} open className="rounded-xl border border-neutral-200 bg-white">
            <summary className="cursor-pointer list-none px-4 py-3">
              <div className="flex items-center justify-between gap-3">
                <div>
                  <p className="font-medium text-neutral-900">{obra.nombre}</p>
                  <p className="text-xs text-neutral-500">
                    {obra.colaboradores.length} por día · {formatoJornadas(totalObra)} jornadas
                    {sinMarcar > 0 && ` · ${sinMarcar} sin marcar`}
                  </p>
                </div>

                {/* El "+" solo aparece para quien puede escribir: `colaboradores`
                    y `colaborador_sueldo` únicamente aceptan alta de admin y
                    supervisor (0014 y 0027). Enseñárselo a un usuario de campo
                    sería ofrecerle una acción que el servidor va a rechazar. */}
                {puedeAltaRapida(extras.rol) && (
                  <button
                    type="button"
                    aria-label={`Agregar personas a ${obra.nombre}`}
                    aria-expanded={altaEnObra === obra.id}
                    onClick={(e) => {
                      // El encabezado es un <summary>: sin esto, el clic también
                      // pliega la obra entera.
                      e.preventDefault();
                      e.stopPropagation();
                      setAltaEnObra(altaEnObra === obra.id ? null : obra.id);
                      setFiltroEquipo('');
                      setNuevoNombre('');
                      setAltaError(null);
                    }}
                    className="inline-flex h-11 w-11 shrink-0 items-center justify-center rounded-lg border border-neutral-300 text-xl leading-none text-neutral-700 transition hover:bg-neutral-100"
                  >
                    +
                  </button>
                )}
              </div>
            </summary>

            {altaEnObra === obra.id && (
              <div className="border-t border-neutral-200 bg-neutral-50 px-4 py-3">
                {/* Crear va PRIMERO: cuando alguien abre esto en la obra suele
                    ser porque llegó una persona que no está en la lista. */}
                <div className="flex flex-wrap items-center gap-2">
                  <input
                    value={nuevoNombre}
                    onChange={(e) => setNuevoNombre(e.target.value)}
                    placeholder="Nombre de alguien nuevo"
                    className="min-w-0 flex-1 rounded-lg border border-neutral-300 px-3 py-2 text-base text-neutral-900"
                  />
                  <Button
                    size="sm"
                    disabled={altaPend || !nuevoNombre.trim()}
                    onClick={() => void crearYAgregar(obra.id)}
                  >
                    {altaPend ? '…' : 'Crear y agregar'}
                  </Button>
                </div>
                <p className="mt-1 text-xs text-neutral-500">
                  Se crea solo con el nombre. El puesto y el sueldo quedan pendientes.
                </p>

                <div className="mt-3 border-t border-neutral-200 pt-3">
                  <input
                    value={filtroEquipo}
                    onChange={(e) => setFiltroEquipo(e.target.value)}
                    placeholder="…o busca a alguien del equipo"
                    className="w-full rounded-lg border border-neutral-300 px-3 py-2 text-base text-neutral-900"
                  />
                  <ul className="mt-2 max-h-56 divide-y divide-neutral-200 overflow-y-auto rounded-lg border border-neutral-200 bg-white">
                    {extras.equipo
                      .filter(
                        (c) =>
                          !obra.colaboradores.some((x) => x.id === c.id) &&
                          c.nombre.toLowerCase().includes(filtroEquipo.trim().toLowerCase()),
                      )
                      .map((c) => (
                        <li key={c.id}>
                          <button
                            type="button"
                            disabled={altaPend}
                            onClick={() => void traerAObra(c.id, obra.id)}
                            className="flex min-h-11 w-full items-center justify-between gap-3 px-3 py-2 text-left text-sm hover:bg-neutral-50"
                          >
                            <span className="min-w-0">
                              <span className="block truncate text-neutral-900">{c.nombre}</span>
                              {/* Se dice de dónde viene: agregarlo aquí lo DA DE
                                  BAJA de su obra actual, y eso no debe pasar a
                                  ciegas. */}
                              {c.obraActual && (
                                <span className="block truncate text-xs text-amber-700">
                                  Hoy está en {c.obraActual} · se moverá
                                </span>
                              )}
                            </span>
                            {c.incompleto && (
                              <span className="shrink-0 rounded-full bg-amber-100 px-2 py-0.5 text-xs text-amber-800">
                                Sin datos
                              </span>
                            )}
                          </button>
                        </li>
                      ))}
                    {extras.equipo.length === 0 && (
                      <li className="px-3 py-3 text-sm text-neutral-500">
                        No se pudo cargar el equipo (¿sin conexión?).
                      </li>
                    )}
                  </ul>
                </div>

                {altaError && <p className="mt-2 text-xs text-red-600">{altaError}</p>}
              </div>
            )}

            <div className="space-y-3 border-t border-neutral-100 px-3 py-3">
              {agruparPorCuadrilla(obra.colaboradores).map(([cuadrillaId, grupo]) => {
                const claveGrupo = `${obra.id}|${cuadrillaId ?? '-'}`;
                const faltan = grupo.miembros.filter(
                  (c) => (fracciones[claveFraccion(obra.id, c.id)] ?? 0) !== 1,
                ).length;

                return (
                  <div key={claveGrupo} className="space-y-2">
                    <div className="flex items-center justify-between gap-2">
                      <p className="text-xs font-medium uppercase tracking-wide text-neutral-500">
                        {grupo.nombre ?? 'Sin cuadrilla'}
                      </p>
                      {confirmando === claveGrupo ? (
                        <span className="flex items-center gap-2">
                          <Button variant="secondary" size="sm" onClick={() => setConfirmando(null)}>
                            Cancelar
                          </Button>
                          <Button size="sm" onClick={() => marcarTodos(obra.id, grupo.miembros)}>
                            Confirmar
                          </Button>
                        </span>
                      ) : (
                        <Button
                          variant="secondary"
                          size="sm"
                          disabled={faltan === 0}
                          onClick={() => setConfirmando(claveGrupo)}
                        >
                          Todos ✓
                        </Button>
                      )}
                    </div>

                    {confirmando === claveGrupo && (
                      <p className="rounded-lg border border-amber-200 bg-amber-50 px-3 py-2 text-xs text-amber-800">
                        Se marcará día completo a {grupo.miembros.length} persona(s). Los que
                        tengan ½ o ¾ se sobrescriben.
                      </p>
                    )}

                    <ul className="space-y-2">
                      {grupo.miembros.map((c) => {
                        const k = claveFraccion(obra.id, c.id);
                        const actual = fracciones[k] ?? 0;
                        const fallo = conError.has(k);
                        return (
                          <li
                            key={c.id}
                            className={`rounded-lg border p-2.5 ${
                              fallo ? 'border-red-300' : 'border-neutral-200'
                            }`}
                          >
                            <div className="mb-2 flex items-center justify-between gap-2">
                              <span className="text-sm font-medium text-neutral-900">{c.nombre}</span>
                              {fallo ? (
                                <span className="text-xs font-medium text-red-600">No se guardó</span>
                              ) : pendientes.has(k) ? (
                                <span className="text-xs text-neutral-400">● por enviar</span>
                              ) : null}
                            </div>
                            <div
                              className="grid grid-cols-4 gap-1.5"
                              role="group"
                              aria-label={`Pase de lista de ${c.nombre}`}
                            >
                              {OPCIONES.map((o) => {
                                const elegido = o.valor === actual;
                                return (
                                  <button
                                    key={o.valor}
                                    type="button"
                                    aria-pressed={elegido}
                                    aria-label={o.etiqueta}
                                    onClick={() => void marcar(obra.id, c.id, o.valor)}
                                    className={`flex min-h-12 cursor-pointer flex-col items-center justify-center rounded-lg border text-sm transition ${
                                      elegido
                                        ? 'border-neutral-900 bg-neutral-900 text-white'
                                        : 'border-neutral-200 text-neutral-500 hover:border-neutral-400 hover:bg-neutral-50'
                                    }`}
                                  >
                                    <span className="text-base font-semibold leading-none">
                                      {o.simbolo}
                                    </span>
                                    <span
                                      className={`mt-0.5 text-[10px] leading-none ${
                                        elegido ? 'text-neutral-300' : 'text-neutral-400'
                                      }`}
                                    >
                                      {o.etiqueta}
                                    </span>
                                  </button>
                                );
                              })}
                            </div>

                            {(obras.length > 1 || puedeAltaRapida(extras.rol)) &&
                              (moviendoKey === k ? (
                                <div className="mt-2 space-y-1">
                                  <div className="flex flex-wrap items-center gap-2">
                                    <select
                                      value={obraDestino}
                                      onChange={(e) => {
                                        setObraDestino(e.target.value);
                                        setCuadrillaDestino('');
                                      }}
                                      aria-label={`Obra a la que se mueve ${c.nombre}`}
                                      disabled={movPend}
                                      className="min-w-0 flex-1 rounded-lg border border-neutral-300 px-2 py-1.5 text-base text-neutral-900"
                                    >
                                      <option value="">Mover a…</option>
                                      {obras
                                        .filter((o) => o.id !== obra.id)
                                        .map((o) => (
                                          <option key={o.id} value={o.id}>
                                            {o.nombre}
                                          </option>
                                        ))}
                                    </select>
                                    {puedeAltaRapida(extras.rol) &&
                                      (extras.cuadrillasPorObra[obraDestino] ?? []).length > 0 && (
                                        <select
                                          value={cuadrillaDestino}
                                          onChange={(e) => setCuadrillaDestino(e.target.value)}
                                          disabled={movPend}
                                          aria-label={`Cuadrilla de ${c.nombre} en la otra obra`}
                                          className="min-w-0 flex-1 rounded-lg border border-neutral-300 px-2 py-1.5 text-base text-neutral-900"
                                        >
                                          <option value="">Conserva su cuadrilla</option>
                                          {extras.cuadrillasPorObra[obraDestino]
                                            .filter((q) => q.id !== c.cuadrillaId)
                                            .map((q) => (
                                              <option key={q.id} value={q.id}>
                                                {q.nombre}
                                              </option>
                                            ))}
                                        </select>
                                      )}
                                    <Button
                                      size="sm"
                                      disabled={movPend || !obraDestino}
                                      onClick={() => void mover(c, obraDestino)}
                                    >
                                      {movPend ? '…' : 'Mover'}
                                    </Button>
                                    <Button
                                      size="sm"
                                      variant="ghost"
                                      disabled={movPend}
                                      onClick={() => {
                                        setMoviendoKey(null);
                                        setObraDestino('');
                                        setMovError(null);
                                      }}
                                    >
                                      Cancelar
                                    </Button>
                                  </div>
                                  {movError && <p className="text-xs text-red-600">{movError}</p>}
                                </div>
                              ) : (
                                <div className="mt-2 flex flex-wrap items-center gap-4">
                                  {obras.length > 1 && (
                                    <button
                                      type="button"
                                      onClick={() => {
                                        setMoviendoKey(k);
                                        setObraDestino('');
                                        setCuadrillaDestino('');
                                        setMovError(null);
                                      }}
                                      className="text-xs text-neutral-500 underline underline-offset-2 hover:text-neutral-900"
                                    >
                                      Mover a otra obra
                                    </button>
                                  )}
                                  {puedeAltaRapida(extras.rol) && (
                                    <button
                                      type="button"
                                      onClick={() => {
                                        setAviso(null);
                                        setCambiando({
                                          id: c.id,
                                          nombre: c.nombre,
                                          obraId: obra.id,
                                          origen: c.cuadrillaId
                                            ? {
                                                id: c.cuadrillaId,
                                                // Viene como «nombre · especialidad».
                                                nombre: (c.cuadrillaNombre ?? 'su cuadrilla').split(' · ')[0],
                                              }
                                            : null,
                                        });
                                      }}
                                      className="text-xs text-neutral-500 underline underline-offset-2 hover:text-neutral-900"
                                    >
                                      Cambiar de cuadrilla
                                    </button>
                                  )}
                                  {/* Quitar NO elimina a la persona: cierra su
                                      asignación y conserva historial y
                                      asistencia. La baja real vive en Equipo. */}
                                  {obras.length > 1 && (
                                    <button
                                      type="button"
                                      onClick={() => void quitarDeObra(c.id, obra.id, c.nombre)}
                                      className="text-xs text-neutral-500 underline underline-offset-2 hover:text-red-700"
                                    >
                                      Quitar de esta obra
                                    </button>
                                  )}
                                </div>
                              ))}
                          </li>
                        );
                      })}
                    </ul>
                  </div>
                );
              })}
            </div>
          </details>
        );
      })}
    </div>
  );
}
