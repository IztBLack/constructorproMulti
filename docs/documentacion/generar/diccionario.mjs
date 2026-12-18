// Genera ../06_Diccionario_de_Datos.md a partir de esquema.json (foto del esquema migrado).
// Para refrescar esquema.json: copiar volcar-esquema.test.ts.txt a web/src/db/zz-dump.test.ts y correr
//   SALIDA=<ruta>/esquema.json npx vitest run src/db/zz-dump.test.ts   (desde web/; después borrar la copia)
import { readFileSync, writeFileSync } from 'node:fs';
import { COL, CONTENEDORES, FUN, GRUPOS } from './descripciones.mjs';

const aqui = new URL('.', import.meta.url);
const d = JSON.parse(readFileSync(new URL('esquema.json', aqui)));
const ROLES = ['admin', 'supervisor', 'residente', 'contador', 'compras', 'almacen', 'colaborador', 'cliente'];
const COMUNES = new Set(['id', 'empresa_id', 'created_at', 'updated_at', 'server_updated_at', 'deleted_at']);
const TIPO = { 'double precision': 'decimal', bigint: 'entero largo', integer: 'entero', smallint: 'entero corto', boolean: 'sí/no', text: 'texto', uuid: 'uuid', jsonb: 'json', 'text[]': 'lista de texto', numeric: 'decimal' };
const esc = (s) => String(s ?? '').replace(/\|/g, '\\|').replace(/\s+/g, ' ').trim();

const fks = {}, pks = {}, uni = {}, perm = {};
for (const r of d.restricciones) {
  const f = /^FOREIGN KEY \(([^)]+)\) REFERENCES (?:\w+\.)?(\w+)\((\w+)\)/.exec(r.def);
  if (f) (fks[r.t] ??= {})[f[1]] = f[2];
  if (r.ty === 'p') pks[r.t] = r.def.replace('PRIMARY KEY ', '');
  if (r.ty === 'u') (uni[r.t] ??= []).push(r.def.replace('UNIQUE ', ''));
}
const LETRA = { SELECT: 'L', INSERT: 'C', UPDATE: 'E', DELETE: 'B' };
for (const p of d.politicas.filter((p) => p.s === 'public')) {
  const x = `${p.qual ?? ''} ${p.wc ?? ''}`;
  const rs = new Set();
  // En codigos_vinculacion hay arreglos con los roles que se pueden INVITAR, no con quién escribe.
  const arreglos = p.t === 'codigos_vinculacion' ? x.matchAll(/auth_tiene_rol\([^[]*ARRAY\[([^\]]*)\]/g) : x.matchAll(/ARRAY\[([^\]]*)\]/g);
  for (const a of arreglos) for (const q of a[1].matchAll(/'(\w+)'/g)) if (ROLES.includes(q[1])) rs.add(q[1]);
  if (/auth_residente_obra/.test(x)) rs.add('residente');
  for (const a of x.matchAll(/auth_obra_asignada\([^)]*?'(\w+)'/g)) rs.add(a[1]);
  if (/auth_cliente_empresa_ids/.test(x) || p.n === 'clientes_self') rs.add('cliente');
  if (p.n === 'empresas_select') ROLES.forEach((r) => rs.add(r));
  for (const r of rs) for (const c of p.cmd === 'ALL' ? Object.keys(LETRA) : [p.cmd]) ((perm[p.t] ??= {})[r] ??= new Set()).add(LETRA[c]);
}
const letras = (t, r) => ['L', 'C', 'E', 'B'].filter((c) => perm[t]?.[r]?.has(c)).join('') || '–';
const valores = (t, c) => {
  for (const r of d.restricciones.filter((r) => r.t === t && r.ty === 'c')) {
    const m = new RegExp(`\\b${c} = ANY \\(ARRAY\\[([^\\]]+)\\]`).exec(r.def);
    if (m && !/ AND /.test(r.def)) return [...m[1].matchAll(/'([^']*)'/g)].map((x) => x[1] || '(vacío)').join(', ');
  }
  return '';
};

const L = [];
const p = (...x) => L.push(...x);
const falla = (m) => { console.error(m); process.exit(1); };

p('---', 'titulo: Diccionario de datos', 'subtitulo: Documento 06 · Base de datos completa', 'encabezado: Documento 06 — Diccionario de datos',
  'Proyecto: ConstructorPro — sistema de gestión de obras', 'Versión: 1.0', 'Fecha: 15 de diciembre de 2026', 'Corte: Migraciones 0001 a 0050 (app móvil 1.9.0)', 'Elaboró: Equipo de desarrollo', 'Base: Documento 03 — Diseño del sistema, §5', '---', '');
p('# 1. Introducción', '', 'Describe todas las tablas de la base de datos en la nube: columnas, reglas, permisos, funciones y archivos. Se genera desde el esquema real: se aplican las migraciones en un PostgreSQL de prueba y se lee el resultado.', '');
p('| Elemento | Cantidad |', '|---|---|', ...[['Tablas', 'tablas'], ['Columnas', 'columnas'], ['Políticas de seguridad (tablas y archivos)', 'politicas'], ['Disparadores', 'triggers'], ['Funciones', 'funciones'], ['Índices', 'indices'], ['Contenedores de archivos', 'buckets']].map(([n, k]) => `| ${n} | ${d[k].length} |`), '');
p('> Producción tiene además la tabla de la proyección guardada (número reservado 0049). Su código sigue en una rama sin integrar, por eso no aparece aquí.', '');
p('## 1.1 Columnas comunes', '', 'Casi todas las tablas de negocio llevan estas columnas. No se repiten en cada ficha.', '', '| Columna | Tipo | Para qué sirve |', '|---|---|---|',
  '| `id` | uuid | Identificador. Lo genera el teléfono o el navegador, para poder crear registros sin señal. |',
  '| `empresa_id` | uuid | Empresa dueña del registro. La seguridad filtra por esta columna. |',
  '| `created_at` | entero largo | Cuándo se creó. |',
  '| `updated_at` | entero largo | Última modificación según el dispositivo. Decide qué cambio gana. |',
  '| `server_updated_at` | entero largo | Hora del servidor en que se guardó. Es el marcador de la sincronización. |',
  '| `deleted_at` | entero largo | Fecha de baja. Vacía = vigente. En la operación normal nada se borra físicamente. |', '');
const columnasDe = (t) => new Set(d.columnas.filter((x) => x.t === t).map((x) => x.col));
p('Estas tablas no llevan todas las columnas comunes:', '', '| Tabla | Le faltan |', '|---|---|');
for (const { t } of d.tablas) {
  const c = columnasDe(t), f = [...COMUNES].filter((k) => !c.has(k));
  if (f.length) p(`| \`${t}\` | ${f.map((k) => `\`${k}\``).join(', ')} |`);
}
p('', '## 1.2 Convenciones', '', '- **Fechas:** milisegundos desde 1970 (entero largo). Las fechas de calendario se guardan como la medianoche de la Ciudad de México.', '- **Dinero:** pesos mexicanos en decimal. Los cálculos delicados se hacen en centavos enteros.', '- **Archivos:** la columna guarda la ruta dentro del contenedor. El archivo se abre con un enlace temporal.', '- **Oblig.:** «Sí» significa que la base no acepta el registro sin ese dato. Si tiene valor inicial, se llena solo.', '');

p('# 2. Tablas por grupo', '');
const vistas = new Set(), faltan = [];
GRUPOS.forEach(([titulo, tablas], g) => {
  p(`## 2.${g + 1} ${titulo}`, '');
  for (const [t, desc] of Object.entries(tablas)) {
    vistas.add(t);
    const cols = d.columnas.filter((c) => c.t === t);
    if (!cols.length) falla('No existe ' + t);
    p(`### ${t}`, '', desc, '', '| Columna | Tipo | Oblig. | Descripción |', '|---|---|---|---|');
    for (const c of cols.filter((c) => !COMUNES.has(c.col))) {
      if (!COL[c.col]) faltan.push(`${t}.${c.col}`);
      const ref = fks[t]?.[c.col], v = valores(t, c.col);
      let def = c.def ? String(c.def).replace(/::[\w ]+(\[\])?/g, '').replace(/'/g, '') : '';
      if (/ARRAY|now\(\)|epoch|uuid|\{\}|\(/.test(def) || def.length > 18) def = '';
      p(`| \`${c.col}\` | ${TIPO[c.tipo] ?? c.tipo} | ${c.nn ? 'Sí' : 'No'} | ${esc([COL[c.col], ref && `→ \`${ref}\``, v && `Valores: ${v}`, def !== '' && `Inicial: ${def === 'true' ? 'sí' : def === 'false' ? 'no' : def}`].filter(Boolean).join('. '))} |`);
    }
    p('');
    const extra = [];
    if (pks[t] && pks[t] !== '(id)') extra.push(`**Llave:** ${pks[t].replace(/[()]/g, '')}.`);
    if (uni[t]) extra.push(`**No se repite:** ${uni[t].map((u) => u.replace(/[()]/g, '')).join('; ')}.`);
    const tr = [...new Set(d.triggers.filter((x) => x.t === t).map((x) => x.f))].filter((f) => !['set_server_updated_at', 'registrar_actividad'].includes(f));
    if (tr.length) extra.push(`**Disparadores propios:** ${tr.map((f) => `\`${f}\``).join(', ')}.`);
    if (extra.length) p(extra.join(' '), '');
  }
});
const huerf = d.tablas.map((t) => t.t).filter((t) => !vistas.has(t));
if (huerf.length || faltan.length) falla(`Sin describir: ${huerf} ${faltan}`);

p('# 3. Permisos por tabla y rol', '', 'Sale de las políticas de la base, que son la seguridad real. **L** = lee · **C** = crea · **E** = edita (incluye la baja lógica) · **B** = borra físicamente · **–** = no tiene acceso.', '',
  '> El residente solo alcanza sus obras asignadas. El cliente, solo lo suyo: de `movimientos` únicamente ve las entradas y de `cotizaciones` no ve los borradores. El colaborador solo escribe bitácora en obras que tenga asignadas. Cuando una operación pasa por una función protegida (pagar una orden, emitirla, resolver un visto bueno), la tabla puede aparecer como de solo lectura aunque el rol sí pueda hacer la operación.', '',
  '| Tabla | Admin. | Superv. | Resid. | Contad. | Compras | Almac. | Colab. | Cliente |', '|---|---|---|---|---|---|---|---|---|');
for (const [, tablas] of GRUPOS) for (const t of Object.keys(tablas)) p(`| \`${t}\` | ${ROLES.map((r) => letras(t, r)).join(' | ')} |`);

const par = (a) => (a ? a.split(/, (?=p_|VARIADIC|p )/).map((x) => x.replace(/ DEFAULT.*/, '').replace('VARIADIC ', '').split(' ')[0]).join(', ') : '–');
p('', '# 4. Funciones del servidor', '', '## 4.1 Funciones que se pueden llamar', '', 'La web y el móvil las invocan como RPC. **Protegida** significa que corre con permisos propios y valida todo antes de escribir.', '', '| Función | Parámetros | Qué hace | Protegida |', '|---|---|---|---|');
for (const f of d.funciones.filter((f) => f.rt !== 'trigger' && f.auth && !f.n.startsWith('_'))) {
  if (!FUN[f.n]) falla('Falta función ' + f.n);
  p(`| \`${f.n}\` | ${esc(par(f.args))} | ${FUN[f.n]} | ${f.sd ? 'Sí' : 'No'} |`);
}
p('', '## 4.2 Funciones internas', '', 'Solo las usan otras funciones o las políticas.', '', '| Función | Ejecutable con sesión |', '|---|---|');
for (const f of d.funciones.filter((f) => f.rt !== 'trigger' && (!f.auth || f.n.startsWith('_')))) p(`| \`${f.n}\` | ${f.auth ? 'Sí, como apoyo de las políticas' : 'No'} |`);
p('', '## 4.3 Funciones de disparador', '', '| Función | Tablas donde actúa |', '|---|---|');
const porF = {};
for (const t of d.triggers) (porF[t.f] ??= new Set()).add(t.t);
for (const [f, ts] of Object.entries(porF).sort()) p(`| \`${f}\` | ${ts.size > 12 ? `${ts.size} tablas` : [...ts].map((t) => `\`${t}\``).join(', ')} |`);

p('', '# 5. Contenedores de archivos', '', 'Todos son privados. La ruta empieza con el identificador de la empresa y los archivos se abren con enlaces temporales.', '', '| Contenedor | Máximo por archivo | Formatos | Contenido |', '|---|---|---|---|');
for (const b of d.buckets) p(`| \`${b.id}\` | ${b.file_size_limit / 1048576} MB | ${[...new Set(b.allowed_mime_types.map((m) => m.split('/')[1].toUpperCase()))].join(', ')} | ${CONTENEDORES[b.id]} |`);
p('', '# 6. Índices', '', 'Aceleran consultas o impiden duplicados. Se omiten los que crea la llave primaria. «Parcial» quiere decir que solo cubre parte de las filas, por ejemplo las vigentes.', '', '| Tabla | Índice | Columnas | Único |', '|---|---|---|---|');
for (const i of d.indices.filter((i) => !/_pkey$/.test(i.n))) {
  const m = /USING \w+ \((.*?)\)(?: INCLUDE.*)?(?: WHERE (.*))?$/.exec(i.def);
  p(`| \`${i.t}\` | \`${i.n}\` | ${esc(m?.[1])}${m?.[2] ? ' (parcial)' : ''} | ${/UNIQUE/.test(i.def) ? 'Sí' : 'No'} |`);
}
p('');
writeFileSync(new URL('../06_Diccionario_de_Datos.md', aqui), L.join('\n'));
console.log('06 generado:', L.length, 'líneas');
