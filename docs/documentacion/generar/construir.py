"""Convierte los .md de docs/documentacion en Word (y PDF, con --pdf).

Uso:  python docs/documentacion/generar/construir.py [--pdf] [05 07 ...]
Requiere: python-docx. Para --pdf, Microsoft Word instalado (Windows).
Los bloques ```mermaid se toman ya dibujados de img/diagramas/ (ver diagramas.mjs).
"""
import copy, hashlib, re, subprocess, sys
from pathlib import Path
from xml.sax.saxutils import escape
from docx import Document
from docx.oxml import parse_xml
from docx.oxml.ns import nsdecls, qn
from docx.shared import Cm, Emu

AQUI = Path(__file__).resolve().parent
RAIZ = AQUI.parent
SALIDA = RAIZ / 'entregables'
NS = nsdecls('w')
ANCHO = 9360  # twips útiles en carta con márgenes de 2.54 cm


def corridas(txt, tam=None, negrita=False, color=None):
    """Markdown en línea (**negrita**, *cursiva*, `código`, [texto](url)) a <w:r>."""
    txt = re.sub(r'\[([^\]]+)\]\(([^)]+)\)', lambda m: m[1] if m[2].startswith(('#', '.')) or m[1] == m[2] else f'{m[1]} ({m[2]})', txt)
    out = []
    for p in re.split(r'(`[^`]+`|\*\*.+?\*\*|(?<![\w*])\*[^*\s][^*]*\*(?![\w*]))', txt):
        if not p:
            continue
        b, i, c = negrita, False, False
        if p[0] == '`' and p[-1] == '`' and len(p) > 2:
            p, c = p[1:-1], True
        elif p.startswith('**') and p.endswith('**') and len(p) > 4:
            p, b = p[2:-2].replace('`', ''), True
        elif p[0] == '*' and p[-1] == '*' and len(p) > 2:
            p, i = p[1:-1], True
        pr = ''
        if c:
            pr += '<w:rFonts w:ascii="Consolas" w:hAnsi="Consolas" w:cs="Consolas"/>'
        if b:
            pr += '<w:b/><w:bCs/>'
        if i:
            pr += '<w:i/><w:iCs/>'
        if color:
            pr += f'<w:color w:val="{color}"/>'
        t = tam - 1 if (c and tam) else (20 if c else tam)
        if t:
            pr += f'<w:sz w:val="{t}"/><w:szCs w:val="{t}"/>'
        for k, parte in enumerate(re.split(r'<br\s*/?>', p)):
            if k:
                out.append('<w:r><w:br/></w:r>')
            if parte:
                out.append(f'<w:r><w:rPr>{pr}</w:rPr><w:t xml:space="preserve">{escape(parte)}</w:t></w:r>')
    return ''.join(out)


def parrafo(txt, ppr='', **k):
    return f'<w:p {NS}><w:pPr>{ppr}</w:pPr>{corridas(txt, **k)}</w:p>'


def anchos(filas):
    """Reparte el ancho para que la tabla ocupe el menor número de renglones."""
    n = len(filas[0])
    car = 92 if n <= 5 else 82 if n <= 7 else 78  # twips por carácter según el tamaño de letra
    txt = [[re.sub(r'[`*]', '', c) for c in f] for f in filas]
    # Una ruta en `código` puede partirse; una palabra normal, no.
    palabra = lambda c: max((len(w) * (1.15 if '`' in f[c] else 1) for f in filas for w in re.split(r'[\s/·_.]+', re.sub(r'[`*]', '', f[c]))), default=1)
    w = [min(2700, 270 + car * 1.08 * min(palabra(c), 26)) for c in range(n)]
    if sum(w) > ANCHO:
        w = [x * ANCHO / sum(w) for x in w]
    renglones = lambda c, an: [max(1, -(-len(f[c]) * car * 1.05 // max(1, an - 180))) for f in txt]
    alto = [renglones(c, w[c]) for c in range(n)]
    paso = 120
    while sum(w) + paso <= ANCHO:
        mejor, gana = None, -1
        for c in range(n):
            for k in (1, 3, 8):  # mirar más lejos evita atorarse cuando un paso no alcanza a quitar un renglón
                if sum(w) + paso * k > ANCHO:
                    continue
                nuevo = renglones(c, w[c] + paso * k)
                g = sum(max(alto[j][i] for j in range(n)) - max(nuevo[i] if j == c else alto[j][i] for j in range(n)) for i in range(len(txt))) / k
                if g > gana + 1e-9:
                    mejor, gana = c, g
        if mejor is None or gana <= 0:
            break
        w[mejor] += paso
        alto[mejor] = renglones(mejor, w[mejor])
    sobra = ANCHO - sum(w)
    w = [int(x + sobra * x / sum(w)) for x in w]
    w[-1] += ANCHO - sum(w)
    return w


def tabla(filas, encabezado=True):
    n = len(filas[0])
    filas = [(f + [''] * n)[:n] for f in filas]
    w = anchos(filas)
    tam = 18 if n <= 5 else 16 if n <= 7 else 15
    borde = ''.join(f'<w:{l} w:val="single" w:sz="4" w:space="0" w:color="BFBFBF"/>' for l in ('top', 'left', 'bottom', 'right'))
    x = [f'<w:tbl {NS}><w:tblPr><w:tblW w:w="{ANCHO}" w:type="dxa"/><w:tblLayout w:type="fixed"/></w:tblPr><w:tblGrid>',
         ''.join(f'<w:gridCol w:w="{a}"/>' for a in w), '</w:tblGrid>']
    for i, f in enumerate(filas):
        enc = encabezado and i == 0
        x.append('<w:tr><w:trPr><w:cantSplit/>' + ('<w:tblHeader/>' if enc else '') + '</w:trPr>')
        for j, c in enumerate(f):
            sombra = '<w:shd w:val="clear" w:color="auto" w:fill="DCE6F1"/>' if enc else ''
            x.append(f'<w:tc><w:tcPr><w:tcW w:w="{w[j]}" w:type="dxa"/><w:tcBorders>{borde}</w:tcBorders>{sombra}'
                     '<w:tcMar><w:top w:w="50" w:type="dxa"/><w:left w:w="90" w:type="dxa"/><w:bottom w:w="50" w:type="dxa"/><w:right w:w="90" w:type="dxa"/></w:tcMar></w:tcPr>'
                     f'<w:p><w:pPr><w:spacing w:before="0" w:after="0"/></w:pPr>{corridas(c, tam=tam, negrita=enc or (not encabezado and j == 0))}</w:p></w:tc>')
        x.append('</w:tr>')
    x.append('</w:tbl>')
    return ''.join(x)


def celdas(linea):
    s = linea.strip().strip('|').replace('\\|', '\x00')
    return [c.strip().replace('\x00', '|') for c in s.split('|')]


class Doc:
    def __init__(self, md):
        txt = md.read_text(encoding='utf-8')
        _, cab, self.cuerpo = txt.split('---\n', 2)
        self.meta = dict(l.split(': ', 1) for l in cab.strip().splitlines())
        self.d = Document(AQUI / 'plantilla.docx')
        self.body = self.d.element.body
        self.sect = self.body.sectPr
        self.capitulos = self.meta.pop('capitulos', '') == 'si'  # cada capítulo en página nueva
        self._numeracion()
        for n, sangria in ((1, 0), (2, 220)):  # índice compacto
            est = self.d.styles
            if f'toc {n}' not in [x.name for x in est]:
                est.add_style(f'toc {n}', 1)
            f = est[f'toc {n}'].paragraph_format
            f.space_before, f.space_after, f.line_spacing = 0, 0, 1.0
            f.left_indent = Emu(sangria * 635)

    def _numeracion(self):
        num = self.d.part.numbering_part.element
        self.num = num
        def abstracto(i, fmt, textos):
            niveles = ''.join(
                f'<w:lvl w:ilvl="{k}"><w:start w:val="1"/><w:numFmt w:val="{fmt[k]}"/><w:lvlText w:val="{t}"/><w:lvlJc w:val="left"/>'
                f'<w:pPr><w:ind w:left="{500 + 400 * k}" w:hanging="320"/></w:pPr></w:lvl>' for k, t in enumerate(textos))
            e = parse_xml(f'<w:abstractNum {NS} w:abstractNumId="{i}"><w:multiLevelType w:val="multilevel"/>{niveles}</w:abstractNum>')
            primero = num.find(qn('w:num'))
            primero.addprevious(e) if primero is not None else num.append(e)
        abstracto(900, ['bullet'] * 3, ['•', '–', '·'])
        abstracto(901, ['decimal', 'lowerLetter', 'lowerRoman'], ['%1.', '%2)', '%3.'])
        num.append(parse_xml(f'<w:num {NS} w:numId="900"><w:abstractNumId w:val="900"/></w:num>'))
        self.sig = 901

    def lista_nueva(self, inicio=1):
        self.num.append(parse_xml(f'<w:num {NS} w:numId="{self.sig}"><w:abstractNumId w:val="901"/>'
                                  f'<w:lvlOverride w:ilvl="0"><w:startOverride w:val="{inicio}"/></w:lvlOverride></w:num>'))
        self.sig += 1
        return self.sig - 1

    def poner(self, xml):
        self.sect.addprevious(parse_xml(xml))

    def portada(self):
        m = self.meta
        self.poner(f'<w:p {NS}><w:pPr><w:spacing w:before="1600" w:after="120"/></w:pPr><w:r><w:rPr><w:b/><w:color w:val="2E6DA4"/><w:spacing w:val="40"/><w:sz w:val="28"/></w:rPr><w:t>CONSTRUCTORPRO</w:t></w:r></w:p>')
        self.poner(parrafo(m['titulo'], '<w:spacing w:after="120"/>', tam=52, negrita=True, color='1F3A5F'))
        self.poner(parrafo(m['subtitulo'], '<w:pBdr><w:bottom w:val="single" w:sz="12" w:space="8" w:color="2E6DA4"/></w:pBdr><w:spacing w:after="600"/>', tam=26, color='595959'))
        filas = [[k, v] for k, v in self.meta.items() if k not in ('titulo', 'subtitulo', 'encabezado')]
        self.poner(tabla(filas, encabezado=False))
        self.poner(f'<w:p {NS}><w:r><w:br w:type="page"/></w:r></w:p>')
        self.poner(parrafo('Contenido', '<w:spacing w:after="160"/>', tam=30, negrita=True, color='1F3A5F'))
        self.poner(f'<w:p {NS}><w:r><w:fldChar w:fldCharType="begin" w:dirty="true"/></w:r><w:r><w:instrText xml:space="preserve"> TOC \\o "1-2" \\h \\z \\u </w:instrText></w:r>'
                   '<w:r><w:fldChar w:fldCharType="separate"/></w:r><w:r><w:t>Actualiza el índice con F9.</w:t></w:r><w:r><w:fldChar w:fldCharType="end"/></w:r></w:p>')
        

    def imagen(self, ruta, pie, ancho_cm=None):
        p = self.d.add_paragraph()
        r = p.add_run()
        pic = r.add_picture(str(ruta))
        lim_w, lim_h = Cm(ancho_cm or 16.2), Cm(17.5)
        f = min(lim_w / pic.width, lim_h / pic.height, 0.31 if 'diagramas' in str(ruta) else 9 if ancho_cm else 1)
        pic.width, pic.height = Emu(int(pic.width * f)), Emu(int(pic.height * f))
        pic._inline.docPr.set('descr', pie or ruta.stem)
        p.paragraph_format.alignment = 1
        p.paragraph_format.keep_with_next = bool(pie)
        self.sect.addprevious(p._p)
        if pie:
            self.poner(parrafo(pie, '<w:spacing w:after="200"/><w:jc w:val="center"/>', tam=17, color='595959'))

    def galeria(self, imgs):
        """Varias capturas lado a lado, con su pie."""
        n = len(imgs)
        t = self.d.add_table(rows=2, cols=n)
        for i, (pie, ruta) in enumerate(imgs):
            c = t.cell(0, i).paragraphs[0]
            c.alignment = 1
            pic = c.add_run().add_picture(str(RAIZ / ruta), width=Cm(min(5.2, 16 / n)))
            pic._inline.docPr.set('descr', pie)
            c.paragraph_format.keep_with_next = True
            k = t.cell(1, i).paragraphs[0]
            k._p.getparent().replace(k._p, parse_xml(parrafo(pie, '<w:jc w:val="center"/>', tam=17, color='595959')))
        self.sect.addprevious(t._tbl)
        self.poner(f'<w:p {NS}/>')

    def construir(self):
        for e in list(self.body):
            if e is not self.sect:
                self.body.remove(e)
        p = self.d.sections[0].header.paragraphs[0]
        for r in p.runs[1:]:
            r._r.getparent().remove(r._r)
        p.runs[0].text = 'ConstructorPro · ' + self.meta['encabezado']
        self.portada()
        L = self.cuerpo.split('\n')
        i, buf, num, primer_h1 = 0, [], None, True

        def vaciar():
            if buf:
                self.poner(parrafo(' '.join(buf), '<w:spacing w:after="140"/>'))
                buf.clear()

        while i < len(L):
            l = L[i]
            if not l.strip():
                vaciar()
                sig = next((x for x in L[i:] if x.strip()), '')
                if not re.match(r'\s*\d+\. |\s{2,}', sig):
                    num = None
                i += 1
            elif l.startswith('```'):
                vaciar()
                leng, j = l[3:].strip(), i + 1
                while not L[j].startswith('```'):
                    j += 1
                cod = L[i + 1:j]
                if leng.startswith('mermaid'):
                    h = hashlib.sha1('\n'.join(cod).encode()).hexdigest()[:12]
                    pie = ''
                    if j + 1 < len(L) and L[j + 1].startswith('*Figura'):
                        pie = L[j + 1].strip('*')
                        j += 1
                    self.imagen(RAIZ / 'img/diagramas' / f'{h}.png', pie)
                else:
                    for k, c in enumerate(cod):
                        fin = '120' if k == len(cod) - 1 else '0'
                        self.poner(f'<w:p {NS}><w:pPr><w:keepLines/><w:shd w:val="clear" w:color="auto" w:fill="F3F5F8"/><w:spacing w:before="0" w:after="{fin}" w:line="240" w:lineRule="auto"/></w:pPr>'
                                   f'<w:r><w:rPr><w:rFonts w:ascii="Consolas" w:hAnsi="Consolas" w:cs="Consolas"/><w:sz w:val="16"/></w:rPr><w:t xml:space="preserve">{escape(c) or " "}</w:t></w:r></w:p>')
                i = j + 1
            elif m := re.match(r'(#{1,4}) (.+)', l):
                vaciar()
                num = None
                n = len(m[1])
                salto = '<w:pageBreakBefore/>' if n == 1 and (primer_h1 or self.capitulos) else ''
                if n == 1:
                    primer_h1 = False
                if n <= 3:
                    sid = {1: 'Ttulo1', 2: 'Ttulo2', 3: 'Ttulo3'}[n]
                    self.poner(f'<w:p {NS}><w:pPr><w:pStyle w:val="{sid}"/>{salto}</w:pPr><w:r><w:t xml:space="preserve">{escape(re.sub("[`*]", "", m[2]))}</w:t></w:r></w:p>')
                else:
                    self.poner(parrafo(m[2], '<w:keepNext/><w:spacing w:before="160" w:after="60"/>', negrita=True, color='404040'))
                i += 1
            elif l.startswith('|'):
                vaciar()
                filas = []
                while i < len(L) and L[i].startswith('|'):
                    if not re.match(r'^\|[\s:|-]+\|$', L[i]):
                        filas.append(celdas(L[i]))
                    i += 1
                self.poner(tabla(filas))
                self.poner(f'<w:p {NS}><w:pPr><w:spacing w:before="0" w:after="0" w:line="160" w:lineRule="exact"/></w:pPr></w:p>')
            elif l.startswith('!['):
                vaciar()
                g = []
                while i < len(L) and (m := re.match(r'!\[([^\]]*)\]\(([^)]+)\)', L[i])):
                    g.append((m[1], m[2]))
                    i += 1
                if len(g) == 1 and 'diagramas' not in g[0][1] and 'movil' not in g[0][1]:
                    self.imagen(RAIZ / g[0][1], g[0][0], 13.2 if 'panel' in g[0][1] else None)
                else:
                    for k in range(0, len(g), 3):
                        self.galeria(g[k:k + 3])
            elif l.startswith('> '):
                vaciar()
                q = []
                while i < len(L) and L[i].startswith('>'):
                    q.append(L[i][1:].strip())
                    i += 1
                self.poner(parrafo(' '.join(q), '<w:keepLines/><w:pBdr><w:left w:val="single" w:sz="24" w:space="8" w:color="2E6DA4"/></w:pBdr><w:shd w:val="clear" w:color="auto" w:fill="EEF4FA"/><w:spacing w:before="80" w:after="160"/><w:ind w:left="200"/>', tam=20))
            elif m := re.match(r'(\s*)([-*]|\d+\.) (.+)', l):
                vaciar()
                nivel = min(2, len(m[1]) // 2)
                txt = m[3]
                while i + 1 < len(L) and re.match(r'\s{2,}\S', L[i + 1]) and not re.match(r'\s*([-*]|\d+\.) ', L[i + 1]):
                    i += 1
                    txt += ' ' + L[i].strip()
                if m[2] in '-*':
                    nid = 900
                else:
                    if num is None or (nivel == 0 and m[2] == '1.'):
                        num = self.lista_nueva(int(m[2][:-1]))
                    nid = num
                self.poner(parrafo(txt, f'<w:numPr><w:ilvl w:val="{nivel}"/><w:numId w:val="{nid}"/></w:numPr><w:spacing w:before="0" w:after="60"/>'))
                i += 1
            else:
                buf.append(l.strip())
                i += 1
        vaciar()


def a_pdf(docs):
    ps = ["$ErrorActionPreference='Stop'", '$w=New-Object -ComObject Word.Application', '$w.Visible=$false', '$w.DisplayAlerts=0', 'try {']
    for d in docs:
        ps += [f"$d=$w.Documents.Open('{d}')", 'foreach($t in $d.TablesOfContents){$t.Update()}', '$d.Fields.Update()|Out-Null', '$d.Save()',
               f"$d.ExportAsFixedFormat('{d.with_suffix('.pdf')}',17,$false,0,0,1,1,0,$true,$true,1)", "Write-Output ($d.Name+': '+$d.ComputeStatistics(2)+' paginas')", '$d.Close($false)']
    ps += ['} finally { $w.Quit() }']
    g = SALIDA / '_pdf.ps1'
    g.write_text('\n'.join(ps), encoding='utf-8-sig')
    subprocess.run(['powershell', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', str(g)], check=True)
    g.unlink()


if __name__ == '__main__':
    quiero = [a for a in sys.argv[1:] if not a.startswith('-')]
    SALIDA.mkdir(exist_ok=True)
    hechos = []
    for md in sorted(RAIZ.glob('[0-9][0-9]_*.md')):
        if quiero and md.name[:2] not in quiero:
            continue
        d = Doc(md)
        d.construir()
        s = SALIDA / f'ConstructorPro_{md.stem}.docx'
        d.d.core_properties.title = d.meta['titulo']
        d.d.core_properties.author = 'ConstructorPro'
        d.d.save(s)
        hechos.append(s)
        print('ok', s.name)
    if '--pdf' in sys.argv:
        a_pdf(hechos)
