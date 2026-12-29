# -*- coding: utf-8 -*-
# Copyright: Antonio Alcazar Ruiz 2026
"""Genera el PDF de un número de Lupa, la revista de MiGuguel, desde docs/revista/numero-<n>/index.html.
Uso:  python tools/generar-revista.py [numero]        (0 por defecto)
Antes de imprimir mide cada página en Edge: si algo se sale de la hoja o falta una imagen, lo dice y acaba con 1.
Necesita Microsoft Edge. Salida: docs/revista/Lupa-numero-<n>.pdf, que va en el repositorio."""
import html
import json
import os
import re
import subprocess
import sys
import tempfile

RAIZ = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'docs', 'revista'))
EDGE = r'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe'

MEDIR = """<script>window.addEventListener('load', async () => {
 await document.fonts.ready; const fallos = [];
 document.querySelectorAll('.pagina').forEach((p, i) => {
  const c = p.getBoundingClientRect(), pie = p.querySelector('.pie');
  const fin = pie ? pie.getBoundingClientRect().top - 4 : c.bottom + 1;
  p.querySelectorAll('p,h1,h2,h3,li,td,figure,figcaption,.especie,.caja').forEach(e => {
   const r = e.getBoundingClientRect();
   if (e.closest('.pie,.libre')) return;
   if (r.bottom > fin || r.right > c.right + 1 || r.left < c.left - 1)
    fallos.push('Página ' + (i + 1) + ': se sale «' + e.textContent.trim().slice(0, 50) + '» (' + Math.round(r.bottom - fin) + ' px)');
  });
 });
 document.querySelectorAll('img').forEach(i => { if (!i.naturalWidth) fallos.push('Falta la imagen ' + i.getAttribute('src')); });
 const s = document.createElement('pre'); s.id = 'medida'; s.textContent = JSON.stringify(fallos); document.body.append(s);
});</script>"""


def edge(perfil, *opciones):
    return subprocess.run([EDGE, '--headless', '--disable-gpu', '--allow-file-access-from-files', '--virtual-time-budget=8000',
                           f'--user-data-dir={perfil}', *opciones], check=True, stdout=subprocess.PIPE,
                          stderr=subprocess.DEVNULL, timeout=120).stdout.decode('utf-8', 'replace')


def main():
    numero = sys.argv[1] if len(sys.argv) > 1 else '0'
    if not numero.isdigit():
        sys.exit('El número tiene que ser una cifra.')
    carpeta = os.path.join(RAIZ, f'numero-{numero}')
    origen = os.path.join(carpeta, 'index.html')
    medida = os.path.join(carpeta, '~medida.html')
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as perfil:
        try:
            with open(origen, encoding='utf-8') as f, open(medida, 'w', encoding='utf-8') as g:
                g.write(f.read().replace('</body>', MEDIR + '</body>'))
            dom = edge(perfil, '--window-size=1000,1400', '--dump-dom', 'file:///' + medida.replace('\\', '/'))
        finally:
            if os.path.exists(medida):
                os.remove(medida)
        hallado = re.search(r'<pre id="medida">(.*?)</pre>', dom, re.S)
        if not hallado:
            sys.exit('No se han podido medir las páginas.')
        fallos = json.loads(html.unescape(hallado.group(1)))
        pdf = os.path.join(RAIZ, f'Lupa-numero-{numero}.pdf')
        if os.path.exists(pdf):
            os.remove(pdf)
        edge(perfil, '--no-pdf-header-footer', f'--print-to-pdf={pdf}', 'file:///' + origen.replace('\\', '/'))
    datos = open(pdf, 'rb').read()
    print(f'{pdf}: {len(re.findall(rb"/Type *[/]Page[^s]", datos))} páginas, {len(datos) / 1048576:.1f} MB')
    for fallo in fallos:
        print(fallo)
    sys.exit(1 if fallos else 0)


if __name__ == '__main__':
    main()
