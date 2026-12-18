// Dibuja los bloques ```mermaid de los .md a PNG (img/diagramas/<hash>.png).
// Uso: node diagramas.mjs <carpeta con node_modules de mermaid y puppeteer-core>
import { readFileSync, readdirSync, mkdirSync, existsSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const raiz = join(dirname(fileURLToPath(import.meta.url)), '..');
const mods = process.argv[2] ?? raiz;
const req = createRequire(join(mods, 'x.js'));
const puppeteer = (await import(pathToFileURL(req.resolve('puppeteer-core')).href)).default;
const chrome = process.env.CHROME_PATH ?? 'C:/Program Files/Google/Chrome/Application/chrome.exe';
const dir = join(raiz, 'img/diagramas');
mkdirSync(dir, { recursive: true });

const nav = await puppeteer.launch({ executablePath: chrome, headless: true });
const pag = await nav.newPage();
await pag.setViewport({ width: 1500, height: 1200, deviceScaleFactor: 2 });
await pag.setContent('<body style="margin:0;background:#fff"><div id="d" style="display:inline-block;padding:6px"></div></body>');
await pag.addScriptTag({ path: join(mods, 'node_modules/mermaid/dist/mermaid.min.js') });
await pag.evaluate(() => window.mermaid.initialize({ startOnLoad: false, theme: 'base', fontFamily: 'Segoe UI, Arial',
  themeVariables: { primaryColor: '#DCE6F1', primaryBorderColor: '#2E6DA4', primaryTextColor: '#1F3A5F', lineColor: '#595959', fontSize: '15px' },
  flowchart: { useMaxWidth: false }, sequence: { useMaxWidth: false }, er: { useMaxWidth: false }, state: { useMaxWidth: false } }));
let fallas = 0;
for (const f of readdirSync(raiz).filter((x) => /^\d\d_.*\.md$/.test(x))) {
  const t = readFileSync(join(raiz, f), 'utf8').replace(/\r/g, '');
  for (const m of t.matchAll(/```mermaid\n([\s\S]*?)\n```/g)) {
    const h = createHash('sha1').update(m[1]).digest('hex').slice(0, 12);
    const s = join(dir, `${h}.png`);
    if (existsSync(s)) continue;
    const err = await pag.evaluate(async (c, id) => {
      try { document.getElementById('d').innerHTML = (await window.mermaid.render('g' + id, c)).svg; return null; } catch (e) { return String(e); }
    }, m[1], h);
    if (err) { fallas++; console.log('FALLA', f, m[1].slice(0, 60), err.slice(0, 300)); continue; }
    writeFileSync(s, await (await pag.$('#d')).screenshot());
    console.log('ok', f, h);
  }
}
await nav.close();
process.exit(fallas ? 1 : 0);
