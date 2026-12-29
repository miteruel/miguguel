# Copyright: Antonio Alcazar Ruiz 2026
# Guarda y compara las respuestas de texto de las herramientas MCP, para traducirlas sin cambiar lo que dicen
# (fase 6 de docs\PLAN_MULTILINGUE.md). Lo lanza tools\respuestas-mcp-copias.ps1, que levanta las copias aisladas.
#
# Guardar:  python tools\respuestas-mcp.py --puerto 8142 --root ej --idioma en --raiz <carpeta temporal> --salida respuestas.json
#   Llama a cada herramienta de solo lectura que no pide más que root (las mismas que elige medir-respuestas-mcp.py) y
#   a una lista fija de llamadas con argumentos, también con errores a propósito. Apunta el texto, si es error y su código.
# Comparar: python tools\respuestas-mcp.py --comparar antes.json despues.json [--mostrar 5]
#   Dice qué respuestas cambiaron, quitando antes lo que cambia solo (tiempos, fechas, códigos de error interno).
#
# Solo contra una copia aislada: se niega a usar el puerto 8080.
import argparse, json, re, sys, time, urllib.request

PERMISOS_EXCLUIDOS = {'proceso:ejecutar', 'disco:escribir', 'indice:escribir', 'base:mantenimiento',
                      'buzon:leer', 'buzon:escribir', 'red:pareja', 'gugu:sobres'}

# Llamadas con argumentos (nombre de la clave, herramienta, argumentos). {root} se sustituye.
LLAMADAS = [
    ('search_code texto', 'search_code', {'query': 'Calcular', 'root': '{root}'}),
    ('search_code símbolos', 'search_code', {'query': 'sym:T* tipo:clase', 'root': '{root}'}),
    ('search_code nada', 'search_code', {'query': 'zzzqqqnoexiste', 'root': '{root}'}),
    ('find_usages', 'find_usages', {'name': 'Calcular', 'root': '{root}'}),
    ('find_usages calificado', 'find_usages', {'name': 'TCalculadora.Calcular', 'root': '{root}'}),
    ('impact', 'impact', {'name': 'Calcular'}),
    ('impact desconocido', 'impact', {'name': 'NoExisteEsto'}),
    ('unit_dependencies', 'unit_dependencies', {'unit': 'UCicloA', 'root': '{root}'}),
    ('camino', 'camino', {'from': 'UPrincipal', 'to': 'UCicloB', 'root': '{root}'}),
    ('camino sin camino', 'camino', {'from': 'UCicloB', 'to': 'UPrincipal', 'root': '{root}'}),
    ('leer_rutina', 'leer_rutina', {'root': '{root}', 'nombre': 'TCalculadora.Calcular'}),
    ('leer_rutina desconocida', 'leer_rutina', {'root': '{root}', 'nombre': 'NoExiste'}),
    ('ficha_unidad', 'ficha_unidad', {'root': '{root}', 'unidad': 'UCalculos'}),
    ('buscar_firma', 'buscar_firma', {'root': '{root}', 'texto': 'Integer'}),
    ('riesgo_cambio', 'riesgo_cambio', {'name': 'UCalculos'}),
    ('ejemplos_de_uso', 'ejemplos_de_uso', {'name': 'Calcular'}),
    ('rastro_rutina', 'rastro_rutina', {'root': '{root}', 'name': 'Calcular'}),
    ('diagrama_llamadas', 'diagrama_llamadas', {'root': '{root}', 'name': 'TPrincipal.Ejecutar'}),
    ('verificar_afirmacion', 'verificar_afirmacion', {'root': '{root}', 'afirmacion': 'Ejecutar llama a Calcular'}),
    ('glosario', 'glosario', {}),
    ('catalogo', 'catalogo', {'tarea': 'voy a cambiar una unidad'}),
    ('ayuda_herramienta', 'ayuda_herramienta', {'nombre': 'search_code'}),
    ('perfil_de_trabajo', 'perfil_de_trabajo', {}),
    ('perfil_de_trabajo depurar', 'perfil_de_trabajo', {'nombre': 'depurar'}),
    ('resultado_pendiente', 'resultado_pendiente', {'id': 999}),
    ('estado_indice', 'estado_indice', {}),
    ('modulos_activos', 'modulos_activos', {}),
    ('controlar_trabajo', 'controlar_trabajo', {'accion': 'pausar', 'root': '{root}'}),
    ('controlar_trabajo mal', 'controlar_trabajo', {'accion': 'volar', 'root': '{root}'}),
    ('root desconocido', 'hallazgos', {'root': 'noexiste'}),
    ('sin argumento', 'find_usages', {}),
    ('herramienta desconocida', 'noexiste_herramienta', {}),
]

# Lo que cambia de una ejecución a otra sin que cambie el texto: se quita antes de comparar.
VARIABLES = [
    # Las líneas de tiempos por operación (diagnostico, perfil) cambian de orden y de lista en cada ejecución.
    (re.compile(r'(?m)^ +\S[^\n]*: \d+ (llamadas|calls),[^\n]*\n?'), ''),
    (re.compile(r'\d{8}-\d{6}'), '<marca>'),
    (re.compile(r'\d+([.,]\d+)?\s?(ms|s|min|seg|segundos|minutos|h|KB|MB|GB|bytes|B)\b'), '<N unidad>'),
    (re.compile(r'\d{4}-\d{2}-\d{2}[ T]\d{2}:\d{2}(:\d{2})?(\.\d+)?'), '<fecha>'),
    (re.compile(r'\d{2}/\d{2}/\d{4}( \d{2}:\d{2}(:\d{2})?)?'), '<fecha>'),
    (re.compile(r'\b\d{2}:\d{2}(:\d{2})?\b'), '<hora>'),
    (re.compile(r'código [0-9A-F]{8}|code [0-9A-F]{8}'), '<código interno>'),
    (re.compile(r'\bid[= ]\d+\b'), 'id <N>'),
    # Estimaciones que dicen «menos de 1 s» o «unos 2 s» según lo que haya tardado la indexación.
    (re.compile(r'(menos de |unos |less than |about )<N unidad>'), '<N unidad>'),
]

# Respuestas cuyas líneas salen en cualquier orden cuando empatan (archivos con la misma fecha): se comparan ordenadas.
ORDEN_LIBRE = {'carnet_proyecto'}


# Idioma de las peticiones (cabecera Accept-Language): la copia arranca con Idioma=auto, como un cliente de verdad.
IDIOMA = ''


def llamar(url, metodo, params, espera=300):
    cuerpo = json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': metodo, 'params': params}).encode('utf-8')
    cabeceras = {'Content-Type': 'application/json'}
    if IDIOMA:
        cabeceras['Accept-Language'] = IDIOMA
    pet = urllib.request.Request(url, data=cuerpo, headers=cabeceras)
    with urllib.request.urlopen(pet, timeout=espera) as r:
        return json.loads(r.read().decode('utf-8'))


def listar(url):
    herramientas, cursor = [], None
    while True:
        r = llamar(url, 'tools/list', {'cursor': cursor} if cursor else {})
        herramientas += r['result']['tools']
        cursor = r['result'].get('nextCursor')
        if not cursor:
            return herramientas


def elegible(h):
    meta = h.get('_meta', {})
    anot = h.get('annotations', {})
    requeridos = set(h.get('inputSchema', {}).get('required', []))
    return (anot.get('readOnlyHint') is True and meta.get('miguguel/riesgo') == 'low'
            and not (set(meta.get('miguguel/permisos', [])) & PERMISOS_EXCLUIDOS)
            and requeridos <= {'root'})


def respuesta(url, herramienta, argumentos, raiz=''):
    r = llamar(url, 'tools/call', {'name': herramienta, 'arguments': argumentos})
    if 'error' in r:
        return {'protocolo': r['error'].get('message', ''), 'codigo': str(r['error'].get('code', ''))}
    res = r.get('result', {})
    textos = [b.get('text', '') for b in res.get('content', []) if b.get('type') == 'text']
    if raiz:  # la carpeta temporal cambia en cada ejecución: se guarda como <tmp>
        textos = [x.replace(raiz.rstrip('\\') + '\\', '<tmp>\\').replace(raiz.rstrip('\\'), '<tmp>') for x in textos]
    return {'texto': '\n'.join(textos), 'error': bool(res.get('isError')),
            'codigo': (res.get('_meta') or {}).get('miguguel/error', '')}


def guardar(a):
    if a.puerto == 8080:
        sys.exit('No: el 8080 es el servidor del usuario. Usa una copia aislada.')
    url = 'http://127.0.0.1:%d/mcp?herramientas=todas' % a.puerto  # todas, no solo las esenciales que se anuncian por defecto
    datos = {}
    for h in sorted(listar(url), key=lambda x: x['name']):
        if elegible(h):
            datos[h['name']] = respuesta(url, h['name'], {'root': a.root}, a.raiz)
    for clave, herramienta, argumentos in LLAMADAS:
        args = {k: (v.replace('{root}', a.root) if isinstance(v, str) else v) for k, v in argumentos.items()}
        try:
            datos['· ' + clave] = respuesta(url, herramienta, args, a.raiz)
        except Exception as e:  # una llamada que rompe la conexión también es un resultado
            datos['· ' + clave] = {'excepcion': str(e)}
    with open(a.salida, 'w', encoding='utf-8') as f:
        json.dump(datos, f, ensure_ascii=False, indent=1)
    print('%d respuestas en %s' % (len(datos), a.salida))


def normalizar(texto):
    for patron, sustituto in VARIABLES:
        texto = patron.sub(sustituto, texto)
    return texto


def comparar(a):
    antes = json.load(open(a.comparar[0], encoding='utf-8'))
    despues = json.load(open(a.comparar[1], encoding='utf-8'))
    distintas = 0
    for clave in sorted(set(antes) | set(despues)):
        x, y = antes.get(clave), despues.get(clave)
        if x is None or y is None:
            print('solo en %s: %s' % ('después' if x is None else 'antes', clave))
            distintas += 1
            continue
        xn = {k: normalizar(v) if isinstance(v, str) else v for k, v in x.items()}
        yn = {k: normalizar(v) if isinstance(v, str) else v for k, v in y.items()}
        if clave in ORDEN_LIBRE:
            for n in (xn, yn):
                if isinstance(n.get('texto'), str):
                    n['texto'] = '\n'.join(sorted(n['texto'].split('\n')))
        if xn == yn:
            continue
        distintas += 1
        print('== %s' % clave)
        for k in sorted(set(xn) | set(yn)):
            if xn.get(k) != yn.get(k):
                if k == 'texto':
                    la, lb = str(xn.get(k, '')).split('\n'), str(yn.get(k, '')).split('\n')
                    mostradas = 0
                    for i in range(max(len(la), len(lb))):
                        p, q = la[i] if i < len(la) else '', lb[i] if i < len(lb) else ''
                        if p != q and mostradas < a.mostrar:
                            print('   - %s\n   + %s' % (p[:160], q[:160]))
                            mostradas += 1
                else:
                    print('   %s: %r -> %r' % (k, xn.get(k), yn.get(k)))
    print('%d de %d respuestas distintas' % (distintas, len(set(antes) | set(despues))))
    return distintas


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--puerto', type=int, default=8142)
    p.add_argument('--root', default='ej')
    p.add_argument('--idioma', default='', help='Accept-Language de las peticiones (es, en...)')
    p.add_argument('--raiz', default='', help='carpeta temporal de las copias y del ejemplo, que se guarda como <tmp>')
    p.add_argument('--salida')
    p.add_argument('--comparar', nargs=2)
    p.add_argument('--mostrar', type=int, default=3)
    a = p.parse_args()
    global IDIOMA
    IDIOMA = a.idioma
    if a.comparar:
        sys.exit(1 if comparar(a) else 0)
    if not a.salida:
        sys.exit('Falta --salida o --comparar.')
    guardar(a)


main()
