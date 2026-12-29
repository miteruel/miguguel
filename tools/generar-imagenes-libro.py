# -*- coding: utf-8 -*-
"""Genera una ilustracion SVG por capitulo del libro en docs/libro/imagenes/.
Uso: python tools/generar-imagenes-libro.py
Son diagramas sencillos (cajas, flechas, capas) con el mismo estilo; no llevan datos reales salvo los del capitulo 29."""
import os
import textwrap
from xml.sax.saxutils import escape

RAIZ = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'docs', 'libro', 'imagenes')
ANCHO = 800

TINTA = '#1f2937'
SUAVE = '#6b7280'
FONDO = '#ffffff'
BORDE = '#d1d5db'
ACENTO = '#0f766e'
ACENTO_F = '#ccfbf1'
AVISO = '#b45309'
AVISO_F = '#fef3c7'
MALO = '#b91c1c'
MALO_F = '#fee2e2'
GRIS_F = '#f3f4f6'
AZUL = '#1d4ed8'
AZUL_F = '#dbeafe'

ESTILOS = {
    'n': (GRIS_F, BORDE, TINTA),
    'a': (ACENTO_F, ACENTO, TINTA),
    'w': (AVISO_F, AVISO, TINTA),
    'm': (MALO_F, MALO, TINTA),
    'b': (AZUL_F, AZUL, TINTA),
    'g': ('#ffffff', BORDE, SUAVE),
}


class Lienzo:
    def __init__(self, alto, titulo):
        self.alto = alto
        self.p = []
        self.titulo = titulo

    def caja(self, x, y, w, h, texto, est='n', tam=14, negrita=False, linea=17, borde_disc=False):
        f, b, t = ESTILOS[est]
        dash = ' stroke-dasharray="5 4"' if borde_disc else ''
        self.p.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="9" fill="{f}" stroke="{b}" stroke-width="1.6"{dash}/>')
        self.texto_en(x + w / 2, y + h / 2, texto, w, tam, t, negrita, linea)

    def texto_en(self, cx, cy, texto, ancho, tam=14, color=TINTA, negrita=False, linea=17, ancla='middle'):
        carac = max(4, int((ancho - 12) / (tam * 0.55)))
        lineas = []
        for parte in texto.split('\n'):
            lineas.extend(textwrap.wrap(parte, carac) or [''])
        y0 = cy - (len(lineas) - 1) * linea / 2 + tam * 0.35
        for i, l in enumerate(lineas):
            peso = ' font-weight="700"' if negrita else ''
            self.p.append(f'<text x="{cx}" y="{y0 + i * linea:.1f}" text-anchor="{ancla}" font-size="{tam}" fill="{color}"{peso}>{escape(l)}</text>')

    def etiqueta(self, x, y, texto, tam=13, color=SUAVE, ancla='middle', negrita=False):
        peso = ' font-weight="700"' if negrita else ''
        self.p.append(f'<text x="{x}" y="{y}" text-anchor="{ancla}" font-size="{tam}" fill="{color}"{peso}>{escape(texto)}</text>')

    def flecha(self, x1, y1, x2, y2, color=SUAVE, doble=False, disc=False):
        d = ' stroke-dasharray="5 4"' if disc else ''
        ini = ' marker-start="url(#pt)"' if doble else ''
        self.p.append(f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{color}" stroke-width="2"{d} marker-end="url(#pt)"{ini}/>')

    def linea(self, x1, y1, x2, y2, color=BORDE, ancho=1.6):
        self.p.append(f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{color}" stroke-width="{ancho}"/>')

    def circulo(self, cx, cy, r, est='n', relleno=True):
        f, b, _ = ESTILOS[est]
        self.p.append(f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{f if relleno else "none"}" stroke="{b}" stroke-width="1.6"/>')

    def svg(self):
        cab = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {ANCHO} {self.alto}" width="{ANCHO}" height="{self.alto}" '
               f'font-family="Segoe UI, Helvetica, Arial, sans-serif" role="img" aria-label="{escape(self.titulo)}">'
               f'<title>{escape(self.titulo)}</title>'
               f'<defs><marker id="pt" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="7" markerHeight="7" orient="auto-start-reverse">'
               f'<path d="M0 0 L10 5 L0 10 z" fill="{SUAVE}"/></marker></defs>'
               f'<rect x="1" y="1" width="{ANCHO - 2}" height="{self.alto - 2}" rx="14" fill="{FONDO}" stroke="{BORDE}" stroke-width="1.6"/>')
        return cab + ''.join(self.p) + '</svg>'


def flujo(l, pasos, y, w=150, h=64, hueco=40, estilos=None, x0=None):
    n = len(pasos)
    total = n * w + (n - 1) * hueco
    x = x0 if x0 is not None else (ANCHO - total) / 2
    for i, t in enumerate(pasos):
        est = estilos[i] if estilos else 'a'
        l.caja(x, y, w, h, t, est, negrita=True)
        if i < n - 1:
            l.flecha(x + w + 4, y + h / 2, x + w + hueco - 4, y + h / 2)
        x += w + hueco


def capas(l, nombres, y0, x=150, w=500, h=44, hueco=10, estilos=None):
    for i, t in enumerate(nombres):
        est = estilos[i] if estilos else 'n'
        l.caja(x, y0 + i * (h + hueco), w, h, t, est, negrita=True)


# ---------------------------------------------------------------- capitulos
def c01():
    l = Lienzo(280, 'Sin MiGuguel, leer todo; con MiGuguel, preguntar al indice')
    l.etiqueta(200, 36, 'Sin', 16, MALO, negrita=True)
    l.etiqueta(600, 36, 'Con', 16, ACENTO, negrita=True)
    l.caja(40, 60, 150, 56, 'miles de archivos', 'm')
    l.flecha(195, 88, 255, 88, MALO)
    l.caja(260, 60, 130, 56, 'leer todo,\nuna y otra vez', 'm')
    l.etiqueta(215, 150, 'lento, y la IA se llena de ruido', 13, MALO)
    l.caja(410, 60, 110, 56, 'archivos', 'n')
    l.flecha(525, 88, 560, 88, ACENTO)
    l.caja(565, 60, 100, 56, 'índice', 'a', negrita=True)
    l.flecha(670, 88, 700, 88, ACENTO)
    l.caja(705, 60, 80, 56, 'ruta:\nlínea', 'a')
    l.etiqueta(600, 150, 'se prepara una vez; luego, se pregunta', 13, ACENTO)
    l.linea(400, 30, 400, 250)
    l.caja(120, 185, 560, 62, '«¿Dónde se calcula el IVA?»   →   Pedidos.pas:97', 'g', tam=15)
    return l


def c02():
    l = Lienzo(190, 'Arrancar, indexar, buscar, abrir')
    flujo(l, ['1. Arrancar', '2. Indexar', '3. Buscar', '4. Abrir'], 40, w=150, h=70)
    l.etiqueta(400, 150, 'diez minutos: el resto del libro son variaciones sobre estas cuatro palabras', 14)
    return l


def c03():
    l = Lienzo(330, 'Un unico archivo SQLite con todo el indice')
    l.caja(300, 125, 200, 80, 'un archivo\nSQLite', 'a', 17, True)
    cajas = [('líneas (FTS5)', 60, 40), ('nombres (trigramas)', 300, 20), ('símbolos', 560, 40),
             ('referencias', 60, 240), ('dependencias', 300, 260), ('vectores', 560, 240)]
    for t, x, y in cajas:
        l.caja(x, y, 180, 46, t, 'n')
        cx = x + 90
        cy = y + (46 if y < 100 else 0)
        l.flecha(cx, cy, 400 if abs(cx - 400) < 150 else (330 if cx < 400 else 470), 125 if y < 100 else 205, ACENTO)
    return l


def c04():
    l = Lienzo(260, 'Indice invertido: de la palabra a los sitios donde aparece')
    l.etiqueta(130, 34, 'palabra', 14, SUAVE, negrita=True)
    l.etiqueta(660, 34, 'dónde aparece', 14, SUAVE, negrita=True)
    pal = ['redondear', 'pedido', 'total']
    sit = [['Pedidos.pas:97', 'Redondeo.pas:12'], ['Pedidos.pas:26', 'Clientes.pas:40'], ['Pedidos.pas:84', 'Descuentos.pas:15']]
    for i, p in enumerate(pal):
        y = 50 + i * 66
        l.caja(40, y, 180, 48, p, 'a', 15, True)
        l.flecha(225, y + 24, 430, y + 24, ACENTO)
        for j, s in enumerate(sit[i]):
            l.caja(440 + j * 175, y, 165, 48, s, 'n', 13)
    return l


def c05():
    l = Lienzo(260, 'Un identificador: declaracion, usos y firma')
    l.caja(310, 100, 180, 64, 'Redondear', 'a', 18, True)
    l.caja(40, 30, 200, 56, 'declaración (interface)', 'n')
    l.caja(40, 176, 200, 56, 'definición (implementation)', 'n')
    l.caja(560, 30, 200, 56, 'usos: quién la llama', 'w')
    l.caja(560, 176, 200, 56, 'firma: qué espera', 'b')
    l.flecha(245, 62, 305, 118, SUAVE)
    l.flecha(245, 204, 305, 148, SUAVE)
    l.flecha(495, 118, 555, 62, SUAVE)
    l.flecha(495, 148, 555, 204, SUAVE)
    return l


def c06():
    l = Lienzo(300, 'Buscar por significado: cercania en un mapa de vectores')
    import random
    r = random.Random(7)
    grupos = [(170, 110, 'a'), (330, 200, 'w'), (240, 215, 'b')]
    for cx, cy, e in grupos:
        for _ in range(9):
            l.circulo(cx + r.randint(-48, 48), cy + r.randint(-36, 36), 5, e)
    for _ in range(14):
        l.circulo(r.randint(40, 450), r.randint(30, 270), 4, 'n')
    l.circulo(165, 110, 62, 'a', relleno=False)
    l.flecha(165, 33, 165, 46, ACENTO)
    l.etiqueta(165, 28, 'la pregunta: «cobrar con descuento»', 13, ACENTO, negrita=True)
    l.caja(520, 40, 240, 60, 'cada trozo de código es un punto', 'n')
    l.caja(520, 120, 240, 60, 'lo parecido queda cerca', 'a')
    l.caja(520, 200, 240, 60, 'el modelo manda: otro modelo, otro mapa', 'w')
    return l


def c07():
    l = Lienzo(230, 'Explorar: de la carpeta a la rutina')
    flujo(l, ['carpeta\nresumen_carpeta', 'unidad\nficha_unidad', 'rutina\nleer_rutina'], 40, w=200, h=80, hueco=50)
    l.etiqueta(400, 170, 'cada paso acerca la lupa; glosario y catálogo ayudan con las palabras', 13)
    return l


def c08():
    l = Lienzo(220, 'Orientarse en un proyecto nuevo')
    flujo(l, ['la foto\nproyecto_resumen', 'el recorrido\nrecorrido', 'la entrada\npuntos_entrada'], 40, w=200, h=80, hueco=50)
    l.etiqueta(400, 170, 'de lo general a por dónde empezar a leer', 13)
    return l


def c09():
    l = Lienzo(330, 'Capas y un ciclo de dependencias')
    l.caja(280, 20, 240, 50, 'Tienda.dpr', 'g')
    l.caja(110, 120, 200, 56, 'Clientes', 'm', 16, True)
    l.caja(490, 120, 200, 56, 'Pedidos', 'm', 16, True)
    l.flecha(315, 135, 485, 135, MALO)
    l.flecha(485, 162, 315, 162, MALO)
    l.etiqueta(400, 118, 'ciclo', 13, MALO, negrita=True)
    l.caja(110, 250, 200, 50, 'Producto', 'n')
    l.caja(490, 250, 200, 50, 'Redondeo', 'n')
    l.flecha(400, 72, 220, 118, SUAVE)
    l.flecha(400, 72, 590, 118, SUAVE)
    l.flecha(210, 180, 210, 245, SUAVE)
    l.flecha(590, 180, 590, 245, SUAVE)
    return l


def c10():
    l = Lienzo(280, 'Arbol de herencia')
    l.caja(310, 20, 180, 48, 'TProducto', 'a', 16, True)
    l.caja(160, 120, 200, 48, 'TProductoFisico', 'a', 15, True)
    l.caja(440, 120, 200, 48, 'TProductoDigital', 'a', 15, True)
    l.caja(160, 215, 200, 48, 'TProductoFragil', 'a', 15, True)
    l.linea(400, 68, 260, 120, SUAVE, 2)
    l.linea(400, 68, 540, 120, SUAVE, 2)
    l.linea(260, 168, 260, 215, SUAVE, 2)
    l.etiqueta(640, 240, 'de arriba abajo: quién hereda de quién', 13)
    return l


def c11():
    l = Lienzo(230, 'Del codigo al dato')
    flujo(l, ['Delphi\nLConsulta.Open(…)', 'SQL\nSELECT … FROM pedidos', 'tabla\npedidos'], 30, w=210, h=80, hueco=45)
    l.caja(240, 140, 320, 60, 'y los CSV: columnas agrupadas por estructura', 'g')
    return l


def c12():
    l = Lienzo(320, 'El radio de la explosion de un cambio')
    cx, cy = 400, 165
    for r, e in ((140, 'n'), (95, 'w'), (52, 'm')):
        l.circulo(cx, cy, r, e)
    l.etiqueta(cx, cy + 5, 'Pedidos', 15, TINTA, negrita=True)
    l.etiqueta(cx, cy - 66, 'quien la usa', 12)
    l.etiqueta(cx, cy - 112, 'quien usa a quien la usa', 12)
    l.caja(40, 40, 190, 60, 'antes_de_cambiar', 'a', 15, True)
    l.caja(570, 40, 190, 60, 'riesgo: bajo, medio, alto', 'w')
    l.caja(40, 215, 190, 60, 'cambios_juntos', 'b')
    l.caja(570, 215, 190, 60, 'capsula_ticket', 'b')
    return l


def c13():
    l = Lienzo(260, 'Red de seguridad: unidades con y sin prueba')
    nombres = [('Redondeo', 'a'), ('Descuentos', 'a'), ('Pedidos', 'a'), ('Datos', 'm'), ('Clientes', 'm'), ('Producto', 'm')]
    for i, (n, e) in enumerate(nombres):
        x = 40 + i * 122
        l.caja(x, 60, 108, 54, n, e, 14, True)
        l.etiqueta(x + 54, 140, 'con prueba' if e == 'a' else 'sin prueba', 12, ACENTO if e == 'a' else MALO)
    l.etiqueta(400, 205, 'sin_prueba · cobertura_tests · esqueleto_tests', 14)
    l.etiqueta(400, 232, 'la prueba que no puede fallar no prueba nada', 13, SUAVE)
    return l


def c14():
    l = Lienzo(280, 'El ciclo despues de tocar')
    flujo(l, ['editar', 'reindexar', 'comprobar_\ncambio', 'puerta_de_\ncommit'], 40, w=140, h=70, hueco=45)
    l.caja(220, 155, 360, 64, 'aridad_llamadas · explicar_error · frescura', 'g')
    l.flecha(400, 115, 400, 150, SUAVE, disc=True)
    return l


def c15():
    l = Lienzo(240, 'La memoria del proyecto')
    l.linea(60, 120, 740, 120, SUAVE, 3)
    pts = [(120, 'decisión\n«redondeo a 2»'), (290, 'nota\nen el código'), (470, 'cuaderno\nde sesión'), (650, 'resumen\nsemanal')]
    for i, (x, t) in enumerate(pts):
        l.circulo(x, 120, 9, 'a')
        y = 40 if i % 2 == 0 else 150
        l.caja(x - 70, y, 140, 56, t, 'a' if i % 2 == 0 else 'b', 13)
        l.linea(x, 96 if i % 2 == 0 else 129, x, 96 if i % 2 == 0 else 150, BORDE)
    l.etiqueta(400, 228, 'el porqué sobrevive al día en que lo decidiste', 13)
    return l


def c16():
    l = Lienzo(290, 'Codigo dificil: la escalera de la sangria')
    for i in range(6):
        x = 50 + i * 38
        l.caja(x, 30 + i * 38, 360 - i * 38, 30, 'begin … if … for … while …' if i < 5 else 'la lógica de verdad', 'w' if i < 4 else 'm', 12)
    l.caja(480, 40, 270, 52, 'anidamiento · codigo_dificil', 'a')
    l.caja(480, 108, 270, 52, 'excepciones_vacias · except end', 'm')
    l.caja(480, 176, 270, 52, 'unidades_dios · bloques_comentados', 'w')
    return l


def c17():
    l = Lienzo(240, 'Lo duplicado: candidato, no condena')
    l.caja(70, 50, 200, 80, 'src\\Formato.pas', 'n', 15, True)
    l.caja(530, 50, 200, 80, 'legado\\Formato.pas', 'n', 15, True)
    l.flecha(275, 90, 525, 90, AVISO, doble=True)
    l.etiqueta(400, 76, 'copia', 13, AVISO, negrita=True)
    l.etiqueta(400, 175, 'dos veces: tolera · tres: refactoriza · copia exacta que cambia a la vez: unifica', 13)
    l.etiqueta(400, 205, 'una abstracción equivocada cuesta más que la duplicación', 13, SUAVE)
    return l


def c18():
    l = Lienzo(280, 'Codigo muerto: archivar, no borrar')
    l.caja(40, 40, 170, 56, 'muertas_confianza', 'a', 14, True)
    l.flecha(215, 68, 265, 68)
    l.caja(270, 40, 170, 56, 'find_usages\n(¿de verdad nadie?)', 'w')
    l.flecha(445, 68, 495, 68)
    l.caja(500, 40, 130, 56, 'archivar', 'b', 14, True)
    l.caja(650, 40, 120, 56, '_Archivados\\', 'b')
    l.flecha(635, 68, 645, 68)
    l.caja(500, 150, 270, 56, 'desarchivar (ultima=true)', 'a')
    l.flecha(700, 100, 700, 145, ACENTO, disc=True)
    l.etiqueta(240, 200, 'confianza alta · media · baja', 13)
    return l


def c19():
    l = Lienzo(300, 'Reglas que se comprueban solas')
    pasos = ['pruebas', 'compilar\n2 perfiles', 'BOM', 'rutas web', 'docs MCP', 'ciclos', 'manuales']
    for i, p in enumerate(pasos):
        x = 28 + i * 107
        l.caja(x, 60, 96, 62, p, 'a', 12, True)
    l.caja(160, 170, 480, 62, 'comprobar-todo.ps1  →  dcu\\comprobar-todo.ok', 'g', 15)
    l.etiqueta(400, 266, 'la regla no es «mantén los manuales al día»: es «el commit no pasa si no lo están»', 13)
    return l


def c20():
    l = Lienzo(270, 'Auditoria completa: doce comprobaciones, un informe')
    for i in range(12):
        x = 30 + (i % 6) * 70
        y = 40 + (i // 6) * 54
        l.caja(x, y, 62, 44, str(i + 1), 'a' if i not in (7,) else 'w', 15, True)
    l.flecha(455, 100, 520, 100)
    l.caja(525, 55, 240, 90, 'informe en Markdown\ndatos\\auditorias\\', 'b', 15, True)
    l.etiqueta(250, 160, 'la 8 es aridad_llamadas: encontró el defecto de la demostración', 12, AVISO)
    l.etiqueta(400, 200, '¿es real? · ¿es barato? · ¿reduce riesgo? · ¿está donde toco?', 14)
    l.etiqueta(400, 230, 'cuatro preguntas para priorizar', 13)
    return l


def c21():
    l = Lienzo(300, 'El MCP es una puerta; el hook, un testigo')
    l.caja(40, 110, 170, 80, 'agente\n(Claude Code, Codex)', 'n', 15, True)
    l.caja(590, 110, 170, 80, 'MiGuguel', 'a', 17, True)
    l.flecha(215, 130, 585, 130, ACENTO, doble=True)
    l.etiqueta(400, 118, 'MCP: pregunta, si quiere', 14, ACENTO, negrita=True)
    l.flecha(215, 172, 585, 172, AVISO)
    l.etiqueta(400, 194, 'hook: se apunta siempre', 14, AVISO, negrita=True)
    l.caja(590, 225, 170, 50, 'tú lo lees', 'w', 15, True)
    l.flecha(675, 192, 675, 222, AVISO)
    l.etiqueta(400, 60, 'dos caminos en sentidos contrarios', 14)
    return l


def c22():
    l = Lienzo(310, 'Lo que el agente declara y lo que el hook observa')
    l.caja(50, 40, 270, 80, 'DECLARADO\n«las pruebas pasan»', 'b', 15, True)
    l.caja(480, 40, 270, 80, 'OBSERVADO\nprobar.cmd: falló', 'w', 15, True)
    l.flecha(185, 124, 330, 175, SUAVE)
    l.flecha(615, 124, 470, 175, SUAVE)
    l.caja(290, 178, 220, 50, 'contradicha', 'm', 17, True)
    l.etiqueta(400, 262, 'respaldada: se vio acabar bien · sin respaldo: no se vio nada', 14)
    l.etiqueta(400, 288, '«sin respaldo» no es «mentira»', 13, AVISO)
    return l


def c23():
    l = Lienzo(320, 'Una rutina que cabe en el día')
    for i, (rotulo, pagina, estilo) in enumerate([
            ('al empezar', '/atencion', 'a'), ('al terminar el agente', '/encargos', 'n'),
            ('si algo no cuadra', '/bitacora', 'w'), ('al acabar', '/mi-dia', 'b')]):
        x = 30 + i * 190
        l.etiqueta(x + 80, 70, rotulo, 13)
        l.caja(x, 85, 160, 64, pagina, estilo, 16, True)
        if i < 3:
            l.flecha(x + 163, 117, x + 187, 117)
    l.caja(130, 200, 540, 60, 'solo entra lo que pide algo de ti hoy', 'n', 16, True)
    l.etiqueta(400, 292, 'una alarma que siempre suena deja de oírse', 13)
    return l


def c24():
    l = Lienzo(280, 'De una línea a la frase con la que se pidió')
    for i, (texto, estilo) in enumerate([
            ('línea 42\nSleep(200)', 'n'), ('commit', 'b'), ('encargo', 'a'), ('lo que pediste', 'w')]):
        x = 30 + i * 190
        l.caja(x, 80, 160, 70, texto, estilo, 15, True)
        if i < 3:
            l.flecha(x + 163, 115, x + 187, 115)
    l.etiqueta(400, 195, '«que deje de fallar a veces al arrancar»', 15, TINTA)
    l.etiqueta(400, 240, 'si hay varios candidatos, salen todos: no se elige por ti', 13)
    return l


def c25():
    l = Lienzo(300, 'El freno actúa antes; el registro, después')
    l.caja(30, 100, 150, 60, 'el agente\nlanza algo', 'n', 14, True)
    l.flecha(185, 130, 245, 130)
    l.caja(250, 95, 140, 70, 'FRENO', 'm', 18, True)
    l.flecha(395, 130, 455, 130)
    l.caja(460, 100, 130, 60, 'se ejecuta', 'n', 14, True)
    l.flecha(595, 130, 635, 130)
    l.caja(640, 100, 130, 60, 'REGISTRO', 'a', 15, True)
    l.flecha(320, 170, 320, 210, MALO)
    l.caja(110, 214, 420, 50, 'git push · reset --hard · clean: lo decides tú', 'w', 13)
    l.etiqueta(400, 60, 'frenar solo lo que no tiene vuelta atrás', 14)
    return l


def c26():
    l = Lienzo(310, 'Dos sesiones, un buzon y un cartel')
    l.caja(40, 40, 190, 64, 'claude-tienda', 'a', 15, True)
    l.caja(570, 40, 190, 64, 'codex-tienda', 'b', 15, True)
    l.caja(290, 130, 220, 64, 'buzón\n(datos, no órdenes)', 'w', 14, True)
    l.flecha(150, 108, 300, 135, SUAVE, doble=True)
    l.flecha(660, 108, 505, 135, SUAVE, doble=True)
    l.caja(290, 225, 220, 56, 'Pedidos.pas  · reclamado por codex-tienda', 'm', 13)
    l.flecha(650, 108, 505, 235, AVISO, disc=True)
    return l


def c27():
    l = Lienzo(300, 'Otros ordenadores: preguntar es gratis, escribir lo decide el otro')
    l.caja(40, 70, 220, 100, 'este ordenador\nMiGuguel A', 'a', 16, True)
    l.caja(540, 70, 220, 100, 'ordenador de al lado\nMiGuguel B', 'b', 16, True)
    l.flecha(265, 100, 535, 100, ACENTO)
    l.etiqueta(400, 90, 'preguntar (solo lectura)', 13, ACENTO)
    l.flecha(265, 145, 535, 145, AVISO)
    l.etiqueta(400, 168, 'tarea_pedir', 13, AVISO)
    l.caja(540, 205, 220, 56, 'B aprueba en /tareas', 'w', 14, True)
    l.flecha(650, 175, 650, 200, AVISO)
    l.etiqueta(150, 215, 'red local · sin cifrar', 13, MALO)
    return l


def c28():
    l = Lienzo(260, 'Consulta por lotes con procedencia')
    l.caja(30, 40, 150, 60, 'prompt\n(prompts\\*.txt)', 'a')
    l.caja(30, 120, 150, 60, 'hasta 30\narchivos .pas', 'n')
    l.flecha(185, 100, 250, 100)
    l.caja(255, 70, 140, 60, 'modelo\n(Ollama / MakerAI)', 'b')
    l.flecha(400, 100, 465, 100)
    l.caja(470, 30, 150, 44, 'respuesta .md', 'a')
    l.caja(470, 85, 150, 44, 'estado.txt', 'n')
    l.caja(470, 140, 150, 44, 'procedencia.txt', 'w', 14, True)
    l.flecha(625, 162, 665, 162, AVISO)
    l.caja(670, 135, 110, 56, 'consulta_\nvigencia', 'w', 13)
    l.etiqueta(400, 235, '¿sigue valiendo? compara los hashes de ayer con los archivos de hoy', 13)
    return l


def c29():
    l = Lienzo(380, 'Las capas de MiGuguel')
    capas(l, ['Web  (servidor, rutas, MCP, páginas)', 'Búsqueda · Semántica', 'Indexador', 'Parsers · Adaptadores · Estructuras',
              'Datos  (SQLite, repositorios)', 'Núcleo  (configuración, utilidades)'], 20, x=120, w=560, h=48, hueco=8,
          estilos=['a', 'b', 'b', 'n', 'w', 'n'])
    l.etiqueta(55, 176, 'solo', 12, SUAVE)
    l.etiqueta(55, 192, 'conoce', 12, SUAVE)
    l.etiqueta(55, 208, 'hacia', 12, SUAVE)
    l.etiqueta(55, 224, 'abajo', 12, SUAVE)
    l.flecha(95, 40, 95, 340, SUAVE)
    return l


def c30():
    l = Lienzo(240, 'Rojo, verde y puerta de commit')
    l.caja(40, 50, 180, 70, '1. la prueba\nFALLA sin el arreglo', 'm', 14, True)
    l.flecha(225, 85, 285, 85)
    l.caja(290, 50, 180, 70, '2. arreglas', 'n', 14, True)
    l.flecha(475, 85, 535, 85)
    l.caja(540, 50, 220, 70, '3. la prueba PASA\ny pasa comprobar-todo', 'a', 14, True)
    l.etiqueta(400, 175, 'una prueba que no puede fallar no es una prueba', 14)
    l.etiqueta(400, 205, 'y nunca contra el servidor del usuario: copia aislada, otro puerto, otra base', 13)
    return l


def c31():
    l = Lienzo(300, 'Tres sitios para una ruta web')
    l.caja(290, 20, 220, 56, '1. enum  rwNombre', 'a', 15, True)
    l.caja(70, 190, 270, 56, '2. Definir(\'GET\', \'/camino\')', 'a', 14, True)
    l.caja(460, 190, 270, 56, '3. despacho en el case', 'a', 15, True)
    l.flecha(330, 80, 230, 185, ACENTO)
    l.flecha(470, 80, 570, 185, ACENTO)
    l.caja(310, 120, 180, 56, 'falta uno → 404\nsin error', 'm', 13)
    l.etiqueta(400, 280, 'comprobar-rutas.ps1 lo detecta', 13, ACENTO)
    return l


def c32():
    l = Lienzo(350, 'TuGuguel: solo el cierre de dependencias. GuGu-LLM: sobres firmados')
    import random
    r = random.Random(3)
    pts = [(80 + (i % 7) * 52, 40 + (i // 7) * 46) for i in range(28)]
    elegidos = {0, 1, 8, 9, 15, 16, 22}
    for i, (x, y) in enumerate(pts):
        l.circulo(x, y + 20, 11, 'a' if i in elegidos else 'g')
    l.caja(480, 50, 270, 62, 'más de 250 unidades en total', 'n')
    l.caja(480, 125, 270, 62, 'consola base: 7 unidades\nweb mínima: 3', 'a', 14, True)
    l.caja(480, 200, 270, 62, 'lee los uses del disco,\nno del índice', 'w', 13)
    l.caja(480, 275, 270, 62, 'GuGu-LLM nivel 1:\nsobres firmados, no cifrados', 'b', 13)
    return l


def c33():
    l = Lienzo(330, 'Herramientas mas usadas')
    datos = [('unit_dependencies', 498), ('leer_archivo', 405), ('estado_indice', 155), ('search_code', 94),
             ('reindexar_trabajo', 41), ('leer_buzon', 39), ('tarea_estado_pareja', 39)]
    for i, (n, v) in enumerate(datos):
        y = 30 + i * 38
        ancho = max(4, v / 498 * 420)
        l.etiqueta(250, y + 19, n, 13, TINTA, ancla='end')
        l.caja(262, y, ancho, 28, '', 'a' if i == 0 else 'n')
        l.etiqueta(262 + ancho + 8, y + 19, str(v), 13, SUAVE, ancla='start')
    l.etiqueta(400, 315, 'y 46 herramientas, ninguna llamada desde que se mide', 13, MALO)
    return l


def c34():
    l = Lienzo(330, 'El programador dirige: evidencias y propuestas, decision propia')
    l.caja(40, 40, 210, 70, 'evidencias\x0a(herramientas de MiGuguel)', 'b', 14, True)
    l.caja(40, 190, 210, 70, 'propuestas\x0a(el modelo, la IA)', 'w', 14, True)
    l.caja(300, 90, 200, 150, 'TÚ\x0acriterio, contexto,\x0aresponsabilidad', 'a', 17, True)
    l.caja(550, 105, 210, 56, 'decisión', 'a', 15, True)
    l.caja(550, 175, 210, 56, 'responsabilidad:\x0ala tuya', 'm', 14, True)
    l.flecha(255, 75, 295, 130, SUAVE)
    l.flecha(255, 225, 295, 200, SUAVE)
    l.flecha(505, 130, 545, 133, ACENTO)
    l.etiqueta(145, 125, 'datos, no veredictos', 12, SUAVE)
    l.etiqueta(145, 275, 'rápido, útil, falible', 12, SUAVE)
    l.etiqueta(400, 312, 'las herramientas no sustituyen ni a la IA ni al programador', 13, SUAVE)
    return l


def apendice():
    return None


CAPITULOS = {n: globals()[f'c{n:02d}'] for n in range(1, 35)}


def main():
    os.makedirs(RAIZ, exist_ok=True)
    for n, f in CAPITULOS.items():
        l = f()
        with open(os.path.join(RAIZ, f'cap{n:02d}.svg'), 'w', encoding='utf-8', newline='\n') as o:
            # Sin la declaracion, Edge lee el SVG de un archivo como Windows-1252 y los acentos salen rotos.
            o.write('<?xml version="1.0" encoding="UTF-8"?>\x0a' + l.svg())
    print(len(CAPITULOS), 'imagenes en', os.path.normpath(RAIZ))


if __name__ == '__main__':
    main()
