# Copyright: Antonio Alcazar Ruiz 2026
"""Textos traducibles de MiGuguel: los saca del código a los catálogos de idioma\\ y dice cuánto falta.

El español es la base: la clave de cada texto es el propio texto en español. Se extraen:
  - los .pas de src\\: el primer argumento de Tr('...') y TrF('...', [...]), si es un literal (o literales unidos con +),
    y el de TrClave('...'), que marca un texto que se guarda en español y se traduce al mostrarlo;
  - las plantillas\\*.html: las marcas {{t:texto}};
  - los estaticos\\*.js (sin htmx.min.js): el primer argumento de tr('...') y trf('...', ...), un solo literal con
    comilla simple, leído con la misma expresión que usa el servidor para GET /idioma.js.

Uso (desde la raíz del proyecto):
  python tools\\extraer-textos.py                  añade a cada idioma\\<código>.json las claves nuevas (vacías:
                                                   salen en español hasta que se traduzcan) y avisa de las que
                                                   ya no usa nadie
  python tools\\extraer-textos.py --limpiar        además quita las que ya no usa nadie
  python tools\\extraer-textos.py --comprobar      no escribe nada; sale con 1 si a un catálogo le falta una clave
                                                   del código o si un Tr no lleva un literal (comprobar-todo.ps1)
  python tools\\extraer-textos.py --inventario [--salida inventario.csv] [--carpeta src\\Web]
                                                   textos de los .pas que aún no pasan por Tr/TrF, por capa y por
                                                   unidad, y los textos de las plantillas sin marca. Es una pista
                                                   (heurística), no un veredicto.
  python tools\\extraer-textos.py --nuevo-idioma fr --nombre Français
                                                   crea idioma\\fr.json con todas las claves vacías
"""
import csv
import json
import os
import re
import sys

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CARPETA_IDIOMA = os.path.join(RAIZ, 'idioma')
CARPETA_SRC = os.path.join(RAIZ, 'src')
CARPETA_PLANTILLAS = os.path.join(RAIZ, 'plantillas')
CARPETA_ESTATICOS = os.path.join(RAIZ, 'estaticos')
MARCA = re.compile(r'\{\{t:(.*?)\}\}')


def leer(ruta):
    with open(ruta, encoding='utf-8-sig', errors='replace') as f:
        return f.read()


def archivos(carpeta, extension):
    for base, _, nombres in os.walk(carpeta):
        for nombre in sorted(nombres):
            if nombre.lower().endswith(extension):
                yield os.path.join(base, nombre)


# ---------------------------------------------------------------- Pascal

def tokens_pascal(texto):
    """Recorre un .pas y devuelve (tipo, valor, posición, línea) de cadenas, identificadores y símbolos, sin comentarios."""
    i, n, linea = 0, len(texto), 1
    while i < n:
        c = texto[i]
        if c == '\n':
            linea += 1
            i += 1
        elif c in ' \t\r':
            i += 1
        elif texto.startswith('//', i):
            fin = texto.find('\n', i)
            i = n if fin < 0 else fin
        elif c == '{':
            fin = texto.find('}', i)
            fin = n if fin < 0 else fin + 1
            linea += texto.count('\n', i, fin)
            i = fin
        elif texto.startswith('(*', i):
            fin = texto.find('*)', i)
            fin = n if fin < 0 else fin + 2
            linea += texto.count('\n', i, fin)
            i = fin
        elif c == "'":
            j, partes = i + 1, []
            while j < n:
                if texto[j] == "'":
                    if j + 1 < n and texto[j + 1] == "'":
                        partes.append("'")
                        j += 2
                        continue
                    break
                if texto[j] == '\n':  # cadena sin cerrar: se corta en la línea
                    break
                partes.append(texto[j])
                j += 1
            yield ('cadena', ''.join(partes), i, linea)
            i = j + 1
        elif c == '#':
            m = re.match(r'#(\$[0-9A-Fa-f]+|\d+)', texto[i:])
            if m:
                v = m.group(1)
                yield ('cadena', chr(int(v[1:], 16) if v.startswith('$') else int(v)), i, linea)
                i += len(m.group(0))
            else:
                yield ('simbolo', c, i, linea)
                i += 1
        elif c.isalpha() or c == '_':
            m = re.match(r'[A-Za-z_][A-Za-z0-9_]*', texto[i:])
            yield ('ident', m.group(0), i, linea)
            i += len(m.group(0))
        else:
            yield ('simbolo', c, i, linea)
            i += 1


def textos_pascal(ruta):
    """Claves de Tr/TrF de un .pas: lista de (texto, línea) y lista de problemas (línea, motivo)."""
    toks = list(tokens_pascal(leer(ruta)))
    claves, problemas = [], []
    for k, (tipo, valor, _, linea) in enumerate(toks):
        if tipo != 'ident' or valor not in ('Tr', 'TrF', 'TrClave'):
            continue
        if k > 0 and toks[k - 1][0] == 'simbolo' and toks[k - 1][1] == '.':
            continue  # Algo.Tr: no es la función
        if k + 1 >= len(toks) or toks[k + 1][1] != '(':
            continue  # la declaración «function Tr(const ATexto...» sí tiene paréntesis; se filtra abajo
        j, partes, esperando_cadena, ok = k + 2, [], True, True
        while j < len(toks):
            t = toks[j]
            if t[0] == 'cadena':
                partes.append(t[1])
                # Cadenas pegadas ('a'#10'b') forman una sola
                esperando_cadena = False
            elif t[0] == 'simbolo' and t[1] == '+' and not esperando_cadena:
                esperando_cadena = True
            elif t[0] == 'simbolo' and t[1] in ',)' and not esperando_cadena and partes:
                break
            else:
                ok = False
                break
            j += 1
        if k > 0 and toks[k - 1][0] == 'ident' and toks[k - 1][1].lower() == 'function':
            continue
        if ok and partes:
            claves.append((''.join(partes), linea))
        else:
            problemas.append((linea, '%s sin un texto literal: la clave tiene que poder leerse del código' % valor))
    return claves, problemas


# ---------------------------------------------------------------- JavaScript

# La misma expresión que usa el servidor para /idioma.js (TControladorIdioma.ClavesDeJs): solo el primer literal con
# comilla simple de tr('...') o trf('...'). Así el catálogo y el script del navegador ven las mismas claves.
LLAMADA_JS = re.compile(r"(?<![\w.$])trf?\(\s*'((?:[^'\\\r\n]|\\.)*)'")
INICIO_LLAMADA_JS = re.compile(r"(?<![\w.$])(trf?)\(")


def js_del_programa():
    """Los .js de estaticos\\ que cargan las páginas (sin subcarpetas ni htmx.min.js), como los lee el servidor."""
    for nombre in sorted(os.listdir(CARPETA_ESTATICOS)):
        if nombre.lower().endswith('.js') and nombre.lower() != 'htmx.min.js':
            yield os.path.join(CARPETA_ESTATICOS, nombre)


def textos_js(ruta):
    """Claves de tr/trf de un .js: lista de (texto, línea) y problemas (línea, motivo)."""
    texto = leer(ruta)
    claves, problemas = [], []
    for m in INICIO_LLAMADA_JS.finditer(texto):
        linea = texto.count('\n', 0, m.start()) + 1
        lit = LLAMADA_JS.match(texto, m.start())
        resto = texto[lit.end():].lstrip() if lit else ''
        if lit and (resto.startswith(')') or (m.group(1) == 'trf' and resto.startswith(','))):
            claves.append((re.sub(r'\\(.)', r'\1', lit.group(1)), linea))
        else:
            problemas.append((linea, '%s sin un texto literal entre comillas simples (sin + ni variables): '
                                     'el servidor no podría leer la clave' % m.group(1)))
    return claves, problemas


# ---------------------------------------------------------------- Catálogos

def claves_del_codigo():
    """{texto: [(ruta relativa, línea), ...]} y problemas [(ruta, línea, motivo)]."""
    usos, problemas = {}, []
    for ruta in archivos(CARPETA_SRC, '.pas'):
        claves, malos = textos_pascal(ruta)
        rel = os.path.relpath(ruta, RAIZ)
        for texto, linea in claves:
            usos.setdefault(texto, []).append((rel, linea))
        for linea, motivo in malos:
            problemas.append((rel, linea, motivo))
    for ruta in archivos(CARPETA_PLANTILLAS, '.html'):
        rel = os.path.relpath(ruta, RAIZ)
        for num, contenido in enumerate(leer(ruta).splitlines(), 1):
            for m in MARCA.finditer(contenido):
                usos.setdefault(m.group(1), []).append((rel, num))
    for ruta in js_del_programa():
        rel = os.path.relpath(ruta, RAIZ)
        claves, malos = textos_js(ruta)
        for texto, linea in claves:
            usos.setdefault(texto, []).append((rel, linea))
        for linea, motivo in malos:
            problemas.append((rel, linea, motivo))
    return usos, problemas


def catalogos():
    if not os.path.isdir(CARPETA_IDIOMA):
        return []
    return [os.path.join(CARPETA_IDIOMA, n) for n in sorted(os.listdir(CARPETA_IDIOMA))
            if re.fullmatch(r'[a-z]{2,3}\.json', n) and n != 'es.json']


def leer_catalogo(ruta):
    datos = json.loads(leer(ruta))
    datos.setdefault('textos', {})
    return datos


def escribir_catalogo(ruta, datos):
    datos['textos'] = dict(sorted(datos['textos'].items(), key=lambda kv: kv[0].lower()))
    with open(ruta, 'w', encoding='utf-8', newline='\n') as f:
        json.dump(datos, f, ensure_ascii=False, indent=2)
        f.write('\n')


def actualizar(comprobar, limpiar):
    usos, problemas = claves_del_codigo()
    fallo = False
    for rel, linea, motivo in problemas:
        print('  %s:%d: %s' % (rel, linea, motivo))
        fallo = True
    lista = catalogos()
    if not lista:
        print('No hay ningún catálogo en idioma\\ (crea uno con --nuevo-idioma).')
        return 1 if comprobar else 0
    for ruta in lista:
        datos = leer_catalogo(ruta)
        textos = datos['textos']
        nuevas = [k for k in usos if k not in textos]
        huerfanas = [k for k in textos if k not in usos]
        sin_traducir = sum(1 for k in usos if not textos.get(k))
        nombre = os.path.basename(ruta)
        print('%s: %d claves en el código, %d sin traducir, %d nuevas, %d que ya no usa nadie' %
              (nombre, len(usos), sin_traducir, len(nuevas), len(huerfanas)))
        if comprobar:
            for k in nuevas[:20]:
                rel, linea = usos[k][0]
                print('  falta en %s: «%s» (%s:%d)' % (nombre, k, rel, linea))
            if nuevas:
                print('  Ejecuta: python tools\\extraer-textos.py')
                fallo = True
            for k in huerfanas[:10]:
                print('  aviso: «%s» ya no se usa (python tools\\extraer-textos.py --limpiar)' % k)
            continue
        for k in nuevas:
            textos[k] = ''
        if limpiar:
            for k in huerfanas:
                del textos[k]
        escribir_catalogo(ruta, datos)
    return 1 if fallo else 0


def nuevo_idioma(codigo, nombre):
    if not re.fullmatch(r'[a-z]{2,3}', codigo) or codigo == 'es':
        print('El código debe tener dos o tres letras minúsculas y no ser es (el español es la base).')
        return 1
    ruta = os.path.join(CARPETA_IDIOMA, codigo + '.json')
    if os.path.exists(ruta):
        print('Ya existe %s.' % ruta)
        return 1
    os.makedirs(CARPETA_IDIOMA, exist_ok=True)
    usos, _ = claves_del_codigo()
    escribir_catalogo(ruta, {'idioma': codigo, 'nombre': nombre or codigo, 'textos': {k: '' for k in usos}})
    print('Creado %s con %d claves vacías.' % (ruta, len(usos)))
    return 0


# ---------------------------------------------------------------- Inventario

SQL = re.compile(r'^\s*(SELECT|INSERT|UPDATE|DELETE|CREATE|DROP|ALTER|PRAGMA|WITH|REPLACE|BEGIN|COMMIT|VACUUM)\b'
                 r'|\b(FROM|WHERE|JOIN|GROUP BY|ORDER BY|VALUES|LIMIT)\b')  # en mayúsculas, como se escriben aquí
# Trozos de sentencias (definiciones de columnas, condiciones) y de CSS, en mayúsculas como se escriben aquí.
SQL_TROZO = re.compile(r'\b(INTEGER|TEXT|REAL|BLOB|NOT NULL|PRIMARY KEY|REFERENCES|UNIQUE|DEFAULT|ON DELETE|CASCADE|'
                       r'AUTOINCREMENT|IS NULL|IS NOT NULL|COLLATE|NOCASE|DISTINCT|COUNT\(|COALESCE\(|CASE WHEN|'
                       r'UNINDEXED|tokenize|THEN|ELSE|END|AND|OR|ON|AS|IN|NULL|ASC|DESC)\b')
CSS = re.compile(r'\{[^}]*:[^}]*\}|^\s*[.#][\w-]+[^{]*\{')
ETIQUETA = re.compile(r'<[^>]*>?|^[^<]*>')
PALABRA = re.compile(r'[A-Za-zÁÉÍÓÚÜÑáéíóúüñ¿¡]{2,}')
PALABRA_LARGA = re.compile(r'[A-Za-zÁÉÍÓÚÜÑáéíóúüñ]{3,}')
ACENTO = re.compile(r'[ÁÉÍÓÚÜÑáéíóúüñ¿¡]')


def parece_texto(valor):
    """¿Es un literal un texto para personas? Quita etiquetas HTML y descarta SQL, rutas y nombres técnicos."""
    if SQL.search(valor) or SQL_TROZO.search(valor) or CSS.search(valor):
        return False
    resto = ETIQUETA.sub(' ', valor)
    resto = re.sub(r'&[a-z]+;|&#\d+;', ' ', resto)
    resto = re.sub(r'%[-0-9.]*[sdfgxnmu]', ' ', resto)
    palabras = PALABRA.findall(resto)
    if not palabras:
        return False
    if ACENTO.search(resto):
        return True
    # Dos palabras seguidas con un espacio: frase. Una sola palabra en mayúscula inicial y sin punto: rótulo corto.
    if re.search(r'[A-Za-zÁÉÍÓÚáéíóúñ]{2,}[ ,:]+[A-Za-zÁÉÍÓÚáéíóúñ]{2,}', resto):
        return not re.fullmatch(r'[\w.\\/:\- ]*\.(pas|dpr|dfm|json|txt|md|ini|html|js|css|exe|dll)\s*', resto.strip())
    return False


def literales_sin_traducir(ruta):
    """Literales con pinta de texto que no son la clave de un Tr/TrF: [(línea, texto)]."""
    toks = list(tokens_pascal(leer(ruta)))
    dentro = set()
    for k, (tipo, valor, _, _) in enumerate(toks):
        if tipo == 'ident' and valor in ('Tr', 'TrF', 'TrClave') and k + 1 < len(toks) and toks[k + 1][1] == '(':
            j = k + 2
            while j < len(toks) and (toks[j][0] == 'cadena' or toks[j][1] == '+'):
                dentro.add(j)
                j += 1
    salida = []
    for k, (tipo, valor, _, linea) in enumerate(toks):
        if tipo == 'cadena' and k not in dentro and len(valor) > 1 and parece_texto(valor):
            salida.append((linea, valor))
    return salida


CADENA_JS = re.compile(r"'((?:[^'\\\n]|\\.)*)'|\"((?:[^\"\\\n]|\\.)*)\"")


def literales_js_sin_traducir(ruta):
    """Literales de un .js con pinta de texto que no son la clave de un tr/trf: [(línea, texto)]."""
    texto = leer(ruta)
    dentro = {m.start(1) - 1 for m in LLAMADA_JS.finditer(texto)}
    salida = []
    for m in CADENA_JS.finditer(texto):
        if m.start() in dentro:
            continue
        inicio_linea = texto.rfind('\n', 0, m.start()) + 1
        previo = texto[inicio_linea:m.start()].lstrip()
        if previo.startswith(('//', '*', '/*')):
            continue
        valor = m.group(1) if m.group(1) is not None else m.group(2)
        # Código, no texto: la directiva, eventos (htmx:afterSwap), CSS, consultas de medios y selectores.
        if re.fullmatch(r'use strict|[\w-]+:[\w-]+', valor) or ';' in valor or valor.startswith(('#', '.', '(', '[')) \
                or re.search(r'\w\[\w+=', valor):
            continue
        if parece_texto(valor):
            salida.append((texto.count('\n', 0, m.start()) + 1, valor))
    return salida


def texto_plantilla(contenido):
    """Trozos de texto de una plantilla fuera de etiquetas, scripts y marcas: [(línea, texto)]."""
    salida = []
    contenido = re.sub(r'<script.*?</script>|<style.*?</style>', lambda m: '\n' * m.group(0).count('\n'),
                       contenido, flags=re.S | re.I)
    for num, linea in enumerate(contenido.splitlines(), 1):
        sin = MARCA.sub(' ', linea)
        sin = re.sub(r'@\w+\s*"[^"]*"|@\w+(\([^)]*\))?(\.\w+)*|@\{|\}', ' ', sin)
        partes = [p.strip() for p in re.split(r'<[^>]*>', sin)]
        for p in partes:
            p = re.sub(r'&[a-z]+;|&#\d+;|[·›|]', ' ', p).strip()
            # Tres letras: el logo parte «MiGuguEl» en trozos de dos. La marca no se traduce.
            if PALABRA_LARGA.search(p) and p != 'MiGuguel':
                salida.append((num, p))
        # Atributos que ve una persona
        for m in re.finditer(r'\b(title|placeholder|aria-label|alt)="([^"]*)"', sin):
            if PALABRA.search(m.group(2)) and not MARCA.search(m.group(2)):
                salida.append((num, m.group(2)))
    return salida


def inventario(salida_csv, carpeta):
    base = os.path.join(RAIZ, carpeta) if carpeta else CARPETA_SRC
    filas, por_capa, por_unidad = [], {}, {}
    for ruta in archivos(base, '.pas'):
        rel = os.path.relpath(ruta, RAIZ)
        capa = rel.split(os.sep)[1] if rel.startswith('src' + os.sep) else os.path.dirname(rel)
        for linea, valor in literales_sin_traducir(ruta):
            filas.append((rel, linea, valor))
            por_capa[capa] = por_capa.get(capa, 0) + 1
            por_unidad[rel] = por_unidad.get(rel, 0) + 1
    plantillas, scripts = {}, {}
    if not carpeta:
        for ruta in js_del_programa():
            rel = os.path.relpath(ruta, RAIZ)
            for linea, valor in literales_js_sin_traducir(ruta):
                filas.append((rel, linea, valor))
                scripts[rel] = scripts.get(rel, 0) + 1
        for ruta in archivos(CARPETA_PLANTILLAS, '.html'):
            rel = os.path.relpath(ruta, RAIZ)
            for linea, valor in texto_plantilla(leer(ruta)):
                filas.append((rel, linea, valor))
                plantillas[rel] = plantillas.get(rel, 0) + 1
    usos, _ = claves_del_codigo()
    print('Textos ya extraídos (Tr, TrF, TrClave y marcas): %d' % len(usos))
    print('Textos por extraer en los .pas: %d' % sum(por_capa.values()))
    for capa, n in sorted(por_capa.items(), key=lambda kv: -kv[1]):
        print('  %-14s %6d' % (capa, n))
    print('Unidades con más textos por extraer:')
    for rel, n in sorted(por_unidad.items(), key=lambda kv: -kv[1])[:15]:
        print('  %5d  %s' % (n, rel))
    if not carpeta:
        print('Textos por marcar en las plantillas: %d (en %d plantillas)' % (sum(plantillas.values()), len(plantillas)))
        print('Textos por extraer en los JS de estaticos\\: %d (en %d archivos)' % (sum(scripts.values()), len(scripts)))
    if salida_csv:
        with open(salida_csv, 'w', encoding='utf-8-sig', newline='') as f:
            w = csv.writer(f)
            w.writerow(['archivo', 'linea', 'texto'])
            w.writerows(filas)
        print('Detalle en %s (%d filas).' % (salida_csv, len(filas)))
    return 0


def main(args):
    def valor(opcion):
        if opcion in args:
            i = args.index(opcion)
            if i + 1 < len(args):
                return args[i + 1]
        return ''
    if '--inventario' in args:
        return inventario(valor('--salida'), valor('--carpeta'))
    if '--nuevo-idioma' in args:
        return nuevo_idioma(valor('--nuevo-idioma'), valor('--nombre'))
    return actualizar('--comprobar' in args, '--limpiar' in args)


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    sys.exit(main(sys.argv[1:]))
