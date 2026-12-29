# Copyright: Antonio Alcazar Ruiz 2026
# Convertidor semiautomático de textos a Tr/TrF (fase 6 de docs\PLAN_MULTILINGUE.md). Busca en un .pas las series de
# concatenación con frases ('Hay ' + IntToStr(N) + ' unidades.') y Format('...', [...]) fuera de Tr, y las convierte en
# una sola llamada con la frase entera: TrF('Hay %d unidades.', [N]). No decide por ti: lo que no sabe convertir lo apunta
# como MANUAL o SUELTA y hay que mirarlo a mano. Revisa siempre el diff antes de compilar.
#
# Uso:
#   python tools\convertir-textos.py <pas> [<pas> ...] [--salida <carpeta>] [--saltar 120,340] [--informe]
#     Sin --salida reescribe los archivos (conserva BOM y CRLF); con --salida deja allí las copias y no toca el árbol.
#     --saltar: líneas (de la primera unidad, o de todas si solo hay una) que no se tocan.
#     --informe: solo dice lo que haría.
#
# Reglas:
#   - Una serie se convierte si sus literales juntos tienen al menos dos palabras. Una palabra suelta es dato: SUELTA.
#   - IntToStr(x) pasa a %d con x; cualquier otro operando, a %s con la expresión (en Delphi string + Integer no compila,
#     así que todo lo demás es texto). Un % del literal pasa a %%.
#   - sLineBreak parte la serie: cada trozo es una frase propia.
#   - Los espacios del principio y del final se quedan fuera: ' ' + Tr('...').
#   - En V := V + ..., el V de la derecha se queda fuera.
#   - No toca: comparaciones (=, <>, case), argumentos de funciones de texto o de SQL (Pos, SameText, Contains,
#     PrimerValor, Columna, Escalar, SQL.Text...), FormatDateTime, el registro (Registrar, Log), literales con SQL,
#     identificadores, rutas, ni los comentarios.
#   - MANUAL: constantes (const), argumentos de IfThen, Append encadenados y literales que se pasan a algo desconocido
#     con forma de clave.
#   - Si cambia algo y la unidad no usa MiGuguel.Nucleo.Idioma, la añade al uses de implementation (salvo dentro de un
#     {$IFDEF}: entonces avisa).
import argparse, os, re, sys

BOM = b'\xef\xbb\xbf'
LETRAS = 'A-Za-zÁÉÍÓÚÜÑáéíóúüñ'
PALABRA = re.compile('[' + LETRAS + ']{2,}')
SQL = re.compile(r'^\s*(SELECT|INSERT|UPDATE|DELETE|WITH|CREATE|DROP|ALTER|PRAGMA)\b|\bFROM\s+\w|\bWHERE\b|\bJOIN\b')
NO_TOCAR = {'pos', 'posex', 'sametext', 'samestr', 'containstext', 'containsstr', 'startstext', 'startsstr',
            'endstext', 'endsstr', 'contains', 'startswith', 'endswith', 'indexof', 'indexstr', 'indextext',
            'matchstr', 'matchtext', 'replace', 'stringreplace', 'replacestr', 'replacetext', 'split', 'trim',
            'primervalor', 'columna', 'escalar', 'filas', 'ejecutar', 'execsql', 'open', 'formatdatetime',
            'registrar', 'log', 'anotar', 'escribirlog', 'paramstr', 'getenvironmentvariable', 'findfield',
            'fieldbyname', 'parambyname', 'getvalue', 'trygetvalue', 'addpair', 'values', 'tregex', 'ismatch',
            'match', 'matches', 'create', 'readstring', 'readinteger', 'readbool', 'writestring', 'tr', 'trf',
            'extractfilename', 'changefileext', 'combine', 'includetrailingpathdelimiter', 'quotedstr',
            'lowercase', 'uppercase', 'strtoint', 'strtointdef', 'tfile', 'tdirectory', 'tpath', 'fileexists',
            'directoryexists', 'containskey', 'add' }
RESERVADAS = {'and', 'or', 'not', 'div', 'mod', 'then', 'else', 'do', 'of', 'begin', 'end', 'if', 'while', 'until',
              'repeat', 'for', 'to', 'downto', 'case', 'with', 'try', 'except', 'finally', 'raise', 'in', 'is',
              'as', 'var', 'const', 'type', 'procedure', 'function', 'constructor', 'destructor', 'property',
              'implementation', 'interface', 'uses', 'initialization', 'finalization', 'resourcestring',
              'class', 'record', 'object', 'inherited', 'nil', 'exit', 'on', 'out', 'at', 'goto', 'label'}


class Tok:
    __slots__ = ('tipo', 'texto', 'ini', 'fin', 'linea')

    def __init__(self, tipo, texto, ini, fin, linea):
        self.tipo, self.texto, self.ini, self.fin, self.linea = tipo, texto, ini, fin, linea

    def low(self):
        return self.texto.lower()


def tokenizar(s):
    toks = []
    i, n, linea = 0, len(s), 1
    while i < n:
        c = s[i]
        if c == '\n':
            linea += 1; i += 1; continue
        if c in ' \t\r':
            i += 1; continue
        if s.startswith('//', i):
            j = s.find('\n', i); j = n if j < 0 else j
            i = j; continue
        if c == '{':
            j = s.find('}', i); j = n if j < 0 else j + 1
            if s.startswith('{$', i):
                toks.append(Tok('dir', s[i:j], i, j, linea))
            linea += s.count('\n', i, j); i = j; continue
        if s.startswith('(*', i):
            j = s.find('*)', i); j = n if j < 0 else j + 2
            linea += s.count('\n', i, j); i = j; continue
        if c == "'" or c == '#':
            # Literal (con '' y #13 pegados).
            j = i
            while j < n and (s[j] == "'" or s[j] == '#'):
                if s[j] == "'":
                    j += 1
                    while j < n:
                        if s[j] == "'":
                            if j + 1 < n and s[j + 1] == "'":
                                j += 2; continue
                            j += 1; break
                        j += 1
                else:
                    j += 1
                    while j < n and (s[j].isalnum() or s[j] == '$'):
                        j += 1
            toks.append(Tok('lit', s[i:j], i, j, linea)); i = j; continue
        if c.isalpha() or c == '_' or c == '&':
            j = i + 1
            while j < n and (s[j].isalnum() or s[j] == '_'):
                j += 1
            toks.append(Tok('id', s[i:j], i, j, linea)); i = j; continue
        if c.isdigit() or c == '$':
            j = i + 1
            while j < n and (s[j].isalnum() or s[j] == '.') and not s.startswith('..', j):
                j += 1
            toks.append(Tok('num', s[i:j], i, j, linea)); i = j; continue
        for op in (':=', '<>', '<=', '>=', '..'):
            if s.startswith(op, i):
                toks.append(Tok('sim', op, i, i + 2, linea)); i += 2; break
        else:
            toks.append(Tok('sim', c, i, i + 1, linea)); i += 1
    return toks


def valor_literal(t):
    """Texto de un literal Pascal ('a''b'#13) o None si lleva caracteres #."""
    s, out, i = t, [], 0
    while i < len(s):
        if s[i] == "'":
            j = i + 1
            while True:
                k = s.find("'", j)
                if k + 1 < len(s) and s[k + 1] == "'":
                    out.append(s[j:k] + "'"); j = k + 2; continue
                out.append(s[j:k]); i = k + 1; break
        else:
            return None
    return ''.join(out)


def emparejar(toks):
    pila, par = [], {}
    for i, t in enumerate(toks):
        if t.tipo == 'sim' and t.texto in '([':
            pila.append(i)
        elif t.tipo == 'sim' and t.texto in ')]':
            if pila:
                j = pila.pop(); par[i] = j; par[j] = i
    return par


def inicio_operando(toks, par, k):
    """Primer token del operando que termina en k (incluido)."""
    i = k
    while True:
        t = toks[i]
        if t.tipo == 'sim' and t.texto in ')]' and i in par:
            i = par[i]
            if i > 0 and toks[i - 1].tipo == 'id' and toks[i - 1].low() not in RESERVADAS:
                i -= 1
            elif i > 0 and toks[i - 1].tipo == 'sim' and toks[i - 1].texto in ')]':
                i -= 1; continue
            else:
                pass
        if i > 0 and toks[i - 1].tipo == 'sim' and toks[i - 1].texto == '.':
            i -= 2; continue
        if i > 0 and toks[i].tipo == 'sim' and toks[i].texto == '[' :
            i -= 1; continue
        return i


def fin_operando(toks, par, k):
    """Último token del operando que empieza en k."""
    i = k
    if toks[i].tipo == 'sim' and toks[i].texto in '([' and i in par:
        i = par[i]
    while i + 1 < len(toks):
        s = toks[i + 1]
        if s.tipo == 'sim' and s.texto in '([' and (i + 1) in par:
            i = par[i + 1]; continue
        if s.tipo == 'sim' and s.texto == '.' and i + 2 < len(toks):
            i += 2; continue
        if s.tipo == 'sim' and s.texto == '^':
            i += 1; continue
        break
    return i


def funcion_que_envuelve(toks, par, a):
    """Nombre (en minúsculas) de la llamada cuyo argumento empieza en a, o ''; y si es su primer argumento."""
    i, primero = a - 1, True
    prof = 0
    while i >= 0:
        t = toks[i]
        if t.tipo == 'sim' and t.texto in ')]':
            i = par.get(i, i) - 1; continue
        if t.tipo == 'sim' and t.texto == ',':
            primero = False
        if t.tipo == 'sim' and t.texto == '(':
            if i > 0 and toks[i - 1].tipo == 'id':
                return toks[i - 1].low(), primero, i - 1
            return '', primero, -1
        if t.tipo == 'sim' and t.texto == '[':
            return '[', primero, -1
        if t.tipo == 'sim' and t.texto in (';', ':='):
            return '', primero, -1
        if t.tipo == 'id' and t.low() in ('begin', 'then', 'else', 'do', 'of'):
            return '', primero, -1
        i -= 1
    return '', primero, -1


def en_const(toks, i):
    """True si el token i está en una sección const/resourcestring (no dentro de una rutina)."""
    j = i
    while j >= 0:
        t = toks[j]
        if t.tipo == 'id':
            l = t.low()
            if l in ('const', 'resourcestring'):
                return True
            if l in ('begin', 'var', 'type', 'procedure', 'function', 'implementation', 'interface',
                     'constructor', 'destructor'):
                return False
        j -= 1
    return False


def es_dato(texto):
    t = texto.strip()
    if not t:
        return True
    if SQL.search(texto):
        return True
    # Sin espacios no es una frase: un identificador, una opción (--name-status), una clave o una ruta.
    if not re.search(r'\s', t):
        return True
    return False


def etiqueta(texto):
    """Una palabra que es texto aunque vaya sola: un título de Markdown («## Capas») o una etiqueta junto a un dato
    («- Unidades: »)."""
    t = texto.strip()
    return bool(re.match(r'^#+ ', t) or re.match(r'^(- )?[' + LETRAS + r']{2,}:', t))


def escapar(texto):
    return "'" + texto.replace("'", "''") + "'"


def convertir(texto_fuente, saltar):
    s = texto_fuente
    toks = tokenizar(s)
    par = emparejar(toks)
    usados = set()
    cambios, notas = [], []
    for k, t in enumerate(toks):
        if t.tipo != 'lit' or k in usados:
            continue
        v = valor_literal(t.texto)
        if v is None or not PALABRA.search(v):
            continue
        if t.linea in saltar:
            continue
        # Ya dentro de Tr/TrF/TrClave.
        f, primero, _ = funcion_que_envuelve(toks, par, k)
        if f in ('tr', 'trf', 'trclave'):
            continue
        # Extender la serie a izquierda y derecha por los +.
        a = inicio_operando(toks, par, k)
        while a > 1 and toks[a - 1].tipo == 'sim' and toks[a - 1].texto == '+':
            a = inicio_operando(toks, par, a - 2)
        b = fin_operando(toks, par, k)
        while b + 2 < len(toks) and toks[b + 1].tipo == 'sim' and toks[b + 1].texto == '+':
            b = fin_operando(toks, par, b + 2)
        # Operandos.
        ops, i = [], a
        while i <= b:
            j = fin_operando(toks, par, i)
            ops.append((i, j))
            i = j + 2
        for (x, y) in ops:
            for z in range(x, y + 1):
                if toks[z].tipo == 'lit':
                    usados.add(z)
        literales = [valor_literal(toks[x].texto) for (x, y) in ops if x == y and toks[x].tipo == 'lit']
        junto = ''.join(l for l in literales if l)
        antes = toks[a - 1] if a > 0 else None
        despues = toks[b + 1] if b + 1 < len(toks) else None
        linea = toks[a].linea
        if any(toks[x].tipo == 'lit' and valor_literal(toks[x].texto) is None for (x, y) in ops if x == y):
            notas.append((linea, 'MANUAL', 'literal con #: ' + s[toks[a].ini:toks[b].fin][:80])); continue
        if (antes is not None and antes.tipo == 'sim' and antes.texto in ('=', '<>', '<', '>')) or \
           (despues is not None and despues.tipo == 'sim' and despues.texto in ('=', '<>', ':', '..')) or \
           (antes is not None and antes.tipo == 'id' and antes.low() in ('case', 'in')):
            continue
        f, primero, posf = funcion_que_envuelve(toks, par, a)
        if f in NO_TOCAR or f.startswith('sql'):
            continue
        con_palabras = [l for l in literales if l and PALABRA.search(l)]
        if con_palabras and all(es_dato(l) for l in con_palabras):
            continue
        if SQL.search(junto):
            continue
        if en_const(toks, a):
            notas.append((linea, 'MANUAL', 'constante: ' + junto[:80])); continue
        if f == 'ifthen':
            notas.append((linea, 'MANUAL', 'IfThen: ' + junto[:80])); continue
        if f in ('append', 'appendline') and posf >= 0:
            cierre = par.get(posf + 1, -1)
            sigue = cierre + 2 < len(toks) and toks[cierre + 1].texto == '.' and \
                toks[cierre + 2].low() in ('append', 'appendline')
            viene = posf >= 2 and toks[posf - 1].texto == '.' and toks[posf - 2].texto == ')'
            if sigue or viene:
                notas.append((linea, 'MANUAL', 'Append encadenado: ' + junto[:80])); continue
        # Format('lit', [args]) -> TrF.
        if f == 'format' and primero and len(ops) == 1 and posf >= 0:
            fin_llamada = par[posf + 1]
            if PALABRA.findall(junto).__len__() < 2:
                notas.append((linea, 'SUELTA', 'Format: ' + junto[:80])); continue
            cambios.append((toks[posf].ini, toks[posf].fin, 'TrF', linea))
            continue
        if len(PALABRA.findall(junto)) < 2 and not etiqueta(junto):
            notas.append((linea, 'SUELTA', s[toks[a].ini:toks[b].fin][:90].replace('\n', ' '))); continue
        # Acumulador: V := V + ...
        excluir = 0
        if a >= 2 and antes is not None and antes.texto == ':=':
            ii = a - 2
            lhs_ini = inicio_operando(toks, par, ii)
            lhs = s[toks[lhs_ini].ini:toks[ii].fin].replace(' ', '').lower()
            x0, y0 = ops[0]
            if s[toks[x0].ini:toks[y0].fin].replace(' ', '').lower() == lhs:
                excluir = 1
        # Partir por sLineBreak.
        grupos, actual = [], []
        for (x, y) in ops[excluir:]:
            if x == y and toks[x].tipo == 'id' and toks[x].low() == 'slinebreak':
                grupos.append(actual); grupos.append('BR'); actual = []
            else:
                actual.append((x, y))
        grupos.append(actual)
        piezas = []
        if excluir:
            x0, y0 = ops[0]
            piezas.append(s[toks[x0].ini:toks[y0].fin])
        for g in grupos:
            if g == 'BR':
                piezas.append('sLineBreak'); continue
            if not g:
                continue
            piezas.extend(pieza_de_grupo(s, toks, g))
        nuevo = ' + '.join(piezas)
        cambios.append((toks[a].ini, toks[b].fin, nuevo, linea))
    return cambios, notas


def pieza_de_grupo(s, toks, g):
    """Lista de piezas (texto Pascal) para un grupo de operandos sin sLineBreak."""
    formato, args = '', []
    for (x, y) in g:
        if x == y and toks[x].tipo == 'lit':
            formato += valor_literal(toks[x].texto).replace('%', '%%')
        else:
            expr = s[toks[x].ini:toks[y].fin]
            m = re.fullmatch(r'IntToStr\((.*)\)', expr, re.S)
            if m and toks[x].low() == 'inttostr':
                formato += '%d'; args.append(m.group(1).strip())
            else:
                formato += '%s'; args.append(expr.strip())
    if not PALABRA.search(formato.replace('%d', '').replace('%s', '')):
        # Sin texto: se deja como estaba.
        return [' + '.join(s[toks[x].ini:toks[y].fin] for (x, y) in g)]
    piezas = []
    m = re.match(r'^(\s+)', formato)
    if m:
        piezas.append(escapar(m.group(1))); formato = formato[len(m.group(1)):]
    cola = ''
    m = re.search(r'(\s+)$', formato)
    if m:
        cola = m.group(1); formato = formato[:-len(cola)]
    if args:
        piezas.append('TrF(' + escapar(formato) + ', [' + ', '.join(args) + '])')
    else:
        piezas.append('Tr(' + escapar(formato.replace('%%', '%')) + ')')
    if cola:
        piezas.append(escapar(cola))
    return piezas


def aplicar(s, cambios):
    for ini, fin, nuevo, _ in sorted(cambios, key=lambda c: -c[0]):
        if nuevo == 'TrF':
            s = s[:ini] + 'TrF' + s[fin:]
        else:
            s = s[:ini] + nuevo + s[fin:]
    return s


def partir_lineas(s, originales=frozenset(), ancho=120):
    """Parte las líneas nuevas que pasan de ancho: entre argumentos si la frase cabe entera, o en un espacio del literal
    de Tr/TrF (nunca en otro literal, como un SQL), con ' + y la sangría del estilo del proyecto."""
    out = []
    for linea in s.split('\n'):
        continuacion = False
        while linea not in originales and len(linea) > ancho and ("Tr('" in linea or "TrF('" in linea or continuacion):
            sangria = len(linea) - len(linea.lstrip())
            dentro, en_frase, i = False, False, 0
            ultimo, coma = -1, -1
            while i < len(linea) and i < ancho - 3:
                c = linea[i]
                if c == "'":
                    if dentro and i + 1 < len(linea) and linea[i + 1] == "'":
                        i += 2; continue
                    dentro = not dentro
                    if dentro:
                        en_frase = linea[:i].endswith('Tr(') or linea[:i].endswith('TrF(') or \
                            (continuacion and i == sangria)
                elif c == ' ' and dentro and en_frase and i > sangria + 20:
                    ultimo = i
                elif c == ',' and not dentro and i > sangria + 20 and linea[i + 1:i + 2] == ' ':
                    coma = i
                i += 1
            if coma > ultimo:
                out.append(linea[:coma + 1])
                linea = ' ' * (sangria + 2) + linea[coma + 2:]
                continuacion = False
                continue
            if ultimo < 0:
                break
            corte = ultimo + 1
            out.append(linea[:corte] + "' +")
            sangria_nueva = sangria if continuacion else sangria + 4
            linea = ' ' * sangria_nueva + "'" + linea[corte:]
            continuacion = True
        out.append(linea)
    return '\n'.join(out)


def anadir_uses(s):
    if re.search(r'MiGuguel\.Nucleo\.Idioma\b', s):
        return s, None
    m = re.search(r'\bimplementation\b', s, re.I)
    if not m:
        return s, 'sin implementation'
    u = re.compile(r'\buses\b(.*?);', re.S | re.I).search(s, m.end())
    if not u or re.search(r'\b(procedure|function|type|var|const)\b', s[m.end():u.start()], re.I):
        nl = '\r\n' if '\r\n' in s else '\n'
        pos = m.end()
        return s[:pos] + nl + nl + 'uses' + nl + '  MiGuguel.Nucleo.Idioma;' + s[pos:], None
    lista = u.group(1)
    if '{$' in lista:
        return s, 'el uses de implementation tiene directivas: añade MiGuguel.Nucleo.Idioma a mano'
    nl = '\r\n' if '\r\n' in s else '\n'
    fin = u.end() - 1
    return s[:fin] + ',' + nl + '  MiGuguel.Nucleo.Idioma' + s[fin:], None


def main():
    p = argparse.ArgumentParser()
    p.add_argument('archivos', nargs='+')
    p.add_argument('--salida')
    p.add_argument('--saltar', default='')
    p.add_argument('--informe', action='store_true')
    a = p.parse_args()
    sys.stdout.reconfigure(encoding='utf-8')
    saltar = {int(x) for x in a.saltar.split(',') if x.strip()}
    total = 0
    for ruta in a.archivos:
        datos = open(ruta, 'rb').read()
        bom = datos.startswith(BOM)
        texto = (datos[3:] if bom else datos).decode('utf-8')
        crlf = '\r\n' in texto
        s = texto.replace('\r\n', '\n')
        cambios, notas = convertir(s, saltar)
        print(f'== {os.path.basename(ruta)}: {len(cambios)} cambios')
        for (ini, fin, nuevo, linea) in sorted(cambios, key=lambda c: c[0]):
            print(f'   {linea}: {nuevo[:110]}')
        for (linea, tipo, txt) in sorted(notas):
            print(f'   {tipo} {linea}: {txt}')
        total += len(cambios)
        if a.informe or not cambios:
            continue
        s2 = partir_lineas(aplicar(s, cambios), frozenset(s.split('\n')))
        s2, aviso = anadir_uses(s2)
        if aviso:
            print('   AVISO uses: ' + aviso)
        if crlf:
            s2 = s2.replace('\n', '\r\n')
        destino = os.path.join(a.salida, os.path.basename(ruta)) if a.salida else ruta
        if a.salida:
            os.makedirs(a.salida, exist_ok=True)
        with open(destino, 'wb') as f:
            f.write((BOM if bom else b'') + s2.encode('utf-8'))
    print(f'Total: {total} cambios')


if __name__ == '__main__':
    main()
