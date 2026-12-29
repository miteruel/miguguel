# -*- coding: utf-8 -*-
"""Genera el PDF del libro de MiGuguel desde los Markdown de docs/libro/.
Uso:  python tools/generar-libro.py [a4|a5]
Necesita: python con el paquete mistune, y Microsoft Edge (imprime a PDF sin ventana).
Salida: docs/libro/salida/MiGuguel-libro-<formato>.pdf (y el .html intermedio). La carpeta salida/ no se versiona."""
import glob
import os
import re
import subprocess
import sys

import mistune

RAIZ = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'docs', 'libro'))
SALIDA = os.path.join(RAIZ, 'salida')
EDGE = r'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe'

PARTES = [
    (1, 'Por qué existe MiGuguel', 1, 3),
    (2, 'Encontrar', 4, 7),
    (3, 'Entender', 8, 11),
    (4, 'Cambiar con seguridad', 12, 15),
    (5, 'Mantener limpio', 16, 20),
    (6, 'Seguir a tus agentes', 21, 25),
    (7, 'Trabajar en equipo', 26, 28),
    (8, 'Por dentro y por fuera', 29, 33),
    ('Epílogo', 'El director eres tú', 34, 34),
]

CSS = """
@page { size: %(papel)s; margin: %(margen)s; @bottom-center { content: counter(page); font: 9pt Georgia, serif; color: #6b7280; } }
@page :first { @bottom-center { content: none; } }
* { box-sizing: border-box; }
body { font-family: Georgia, 'Times New Roman', serif; font-size: %(cuerpo)spt; line-height: 1.45; color: #1f2937; margin: 0; }
h1, h2, h3, h4 { font-family: 'Segoe UI', Helvetica, Arial, sans-serif; color: #0f3d3a; line-height: 1.25; }
h1 { font-size: 22pt; margin: 0 0 6pt; padding-top: 0; }
h2 { font-size: 14pt; margin: 18pt 0 6pt; border-bottom: 1px solid #d1d5db; padding-bottom: 2pt; break-after: avoid; }
h3 { font-size: 11.5pt; margin: 12pt 0 4pt; break-after: avoid; }
h4 { font-size: 10.5pt; margin: 10pt 0 3pt; break-after: avoid; }
p { margin: 0 0 7pt; orphans: 3; widows: 3; }
.capitulo { break-before: page; }
.capitulo > h1 + p > em { color: #4b5563; font-size: 11.5pt; }
code { font-family: Consolas, 'Courier New', monospace; font-size: 0.86em; background: #f3f4f6; padding: 0 2pt; border-radius: 2pt; }
pre { background: #f3f4f6; border: 1px solid #e5e7eb; border-left: 3px solid #0f766e; border-radius: 3pt; padding: 6pt 8pt; margin: 6pt 0 9pt;
      white-space: pre-wrap; overflow-wrap: anywhere; font-size: 8pt; line-height: 1.32; break-inside: avoid-page; }
pre code { background: none; padding: 0; font-size: inherit; }
blockquote { margin: 7pt 0 9pt; padding: 4pt 10pt; border-left: 3px solid #b45309; background: #fffbeb; break-inside: avoid; }
blockquote p { margin: 0 0 3pt; }
table { border-collapse: collapse; width: 100%%; margin: 6pt 0 10pt; font-size: 8.8pt; break-inside: auto; }
tr { break-inside: avoid; }
th, td { border: 1px solid #d1d5db; padding: 3pt 5pt; vertical-align: top; text-align: left; }
th { background: #ecfdf5; font-family: 'Segoe UI', Arial, sans-serif; }
img { display: block; max-width: 100%%; height: auto; margin: 8pt auto 10pt; break-inside: avoid; }
hr { border: 0; border-top: 1px solid #d1d5db; margin: 12pt 0; }
ul, ol { margin: 0 0 7pt; padding-left: 18pt; }
li { margin-bottom: 2pt; }
.portada { height: 100vh; display: flex; flex-direction: column; justify-content: center; align-items: center; text-align: center; break-after: page; }
.portada h1 { font-size: 40pt; margin: 0; color: #0f766e; }
.portada .sub { font-size: 15pt; color: #4b5563; margin: 10pt 0 40pt; font-family: 'Segoe UI', Arial, sans-serif; }
.portada .pie { font-size: 10pt; color: #6b7280; }
.parte { break-before: page; height: 90vh; display: flex; flex-direction: column; justify-content: center; align-items: center; text-align: center; }
.parte .n { font-family: 'Segoe UI', Arial, sans-serif; font-size: 13pt; letter-spacing: 3pt; text-transform: uppercase; color: #6b7280; }
.parte h1 { font-size: 32pt; margin: 8pt 0 0; color: #0f766e; }
.indice { break-before: page; }
.indice h1 { font-size: 20pt; }
.indice ul { list-style: none; padding: 0; }
.indice li.p { font-family: 'Segoe UI', Arial, sans-serif; font-weight: 700; margin-top: 10pt; color: #0f766e; }
.indice li.c { padding-left: 14pt; font-size: 10pt; }
"""

FORMATOS = {
    'a4': dict(papel='A4', margen='20mm 18mm 22mm 18mm', cuerpo='10.5'),
    'a5': dict(papel='A5', margen='16mm 14mm 18mm 14mm', cuerpo='9.5'),
}


def archivos():
    caps = sorted(glob.glob(os.path.join(RAIZ, '[0-9][0-9]-*.md')))
    apen = sorted(glob.glob(os.path.join(RAIZ, '[A-F]-*.md')))
    return caps, apen


def titulo_de(texto):
    return re.match(r'#\s+(.+)', texto).group(1).strip()


def main():
    formato = (sys.argv[1] if len(sys.argv) > 1 else 'a4').lower()
    f = FORMATOS[formato]
    md = mistune.create_markdown(escape=False, plugins=['table', 'strikethrough'])
    caps, apen = archivos()
    cuerpo, indice = [], []

    def anadir(ruta, clase='capitulo'):
        t = open(ruta, encoding='utf-8-sig').read()
        titulo = titulo_de(t)
        indice.append(('c', titulo.replace('`', '')))
        cuerpo.append(f'<section class="{clase}">{md(t)}</section>')

    for num, nombre, d, h in PARTES:
        etiqueta = f'Parte {num}' if isinstance(num, int) else num
        indice.append(('p', f'{etiqueta}. {nombre}'))
        cuerpo.append(f'<section class="parte"><div class="n">{etiqueta}</div><h1>{nombre}</h1></section>')
        for ruta in caps:
            n = int(os.path.basename(ruta)[:2])
            if d <= n <= h:
                anadir(ruta)
    indice.append(('p', 'Apéndices'))
    cuerpo.append('<section class="parte"><div class="n">Apéndices</div><h1>Para tener a mano</h1></section>')
    for ruta in apen:
        anadir(ruta)

    li = ''.join(f'<li class="{k}">{t}</li>' for k, t in indice)
    portada = ('<section class="portada"><h1>MiGuguel</h1>'
               '<div class="sub">El libro: para qué sirve cada herramienta, y cuándo no usarla</div>'
               '<div class="pie">Copyright: Antonio Alcazar Ruiz 2026</div></section>')
    toc = f'<section class="indice"><h1>Índice</h1><ul>{li}</ul></section>'
    base = 'file:///' + RAIZ.replace('\\', '/') + '/'
    html = (f'<!doctype html><html lang="es"><head><meta charset="utf-8"><base href="{base}">'
            f'<title>MiGuguel: el libro</title><style>{CSS % f}</style></head><body>'
            f'{portada}{toc}{"".join(cuerpo)}</body></html>')

    os.makedirs(SALIDA, exist_ok=True)
    ruta_html = os.path.join(SALIDA, f'MiGuguel-libro-{formato}.html')
    ruta_pdf = os.path.join(SALIDA, f'MiGuguel-libro-{formato}.pdf')
    with open(ruta_html, 'w', encoding='utf-8') as o:
        o.write(html)
    if os.path.exists(ruta_pdf):
        os.remove(ruta_pdf)
    subprocess.run([EDGE, '--headless', '--disable-gpu', '--no-pdf-header-footer', '--allow-file-access-from-files',
                    f'--print-to-pdf={ruta_pdf}', 'file:///' + ruta_html.replace('\\', '/')],
                   check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=600)
    datos = open(ruta_pdf, 'rb').read()
    paginas = len(re.findall(rb'/Type\s*/Page[^s]', datos))
    print(f'{ruta_pdf}: {paginas} paginas, {len(datos) / 1024 / 1024:.1f} MB')


if __name__ == '__main__':
    main()
