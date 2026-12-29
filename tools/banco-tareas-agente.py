# Copyright: Antonio Alcazar Ruiz 2026
"""Banco de tareas de agente (A6 de la hoja de ruta): ¿ayuda el MCP de MiGuguel a un agente de verdad?

Lanza Claude Code sin interfaz (claude -p) con cada tarea de evaluacion\\tareas-agente.json en dos modos y compara
aciertos, turnos, tokens, coste y tiempo:
  - sin: solo Read, Grep y Glob; ningún servidor MCP.
  - con: lo mismo más las herramientas de MiGuguel, servidas por una copia aislada (--puerto; nunca el 8080) que tenga
    indexado este repositorio con el nombre --trabajo.
  - esenciales: como «con», pero el servidor anuncia solo las esenciales (/mcp?herramientas=esenciales); el resto se
    alcanza con catalogo, ayuda_herramienta y usar.
  - hooks: como «esenciales», más los hooks del proyecto que hablan al agente (hook-contexto, hook-grep y
    hook-sugerencias), apuntados a la copia. Los que escriben (bitácora, diario, reindexar) no se cargan: van al 8080.
En los demás modos: sin los hooks ni los ajustes del proyecto (--setting-sources user: el hook de arranque daría
contexto de MiGuguel también al modo «sin»), sin Bash ni edición, sin leer MiGuguel.ini y sin guardar la sesión. El
directorio de trabajo es este repositorio, así que CLAUDE.md y AGENTS.md cuentan igual en todos.

  python -I tools\\banco-tareas-agente.py --puerto 8101 --trabajo repo [--tareas confianza,muerta] [--modos sin,con]
         [--repeticiones 1] [--modelo sonnet] [--salida evaluacion\\resultados] [--banco tareas-agente-2.json]
         [--presupuesto 2.5] [--simular]

--banco elige el archivo de tareas de evaluacion\\ (por defecto la primera tanda, tareas-agente.json). Una tarea con
«carpeta» pregunta por código de fuera del repositorio: el agente la recibe con --add-dir (en todos los modos, para
medir Grep contra el índice y no los permisos) y, en los modos con MCP, se le dice su trabajo («trabajo» de la tarea).

Cuesta dinero de verdad (cada sesión son llamadas al modelo): el resumen dice el coste de cada una. --presupuesto deja
de lanzar sesiones al llegar a ese total en USD (la que lo cruza termina, así que puede pasarse en una sesión), y
--simular solo dice cuántas sesiones lanzaría. De cada sesión se guardan las herramientas que llamó el agente y las
veces que cada hook le dijo algo («sesiones con MiGuguel» no cuenta las llamadas que hacen los propios hooks). Puntuación: la
línea «RESPUESTA:» del final debe contener todas las expresiones de «esperado» y ninguna de «no_esperado».
"""
import argparse, datetime, json, os, re, shutil, subprocess, sys, tempfile, time

RAIZ = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
INSTRUCCION = ('\n\nResponde en español. Investiga el código del directorio actual con las herramientas que tengas. '
               'No modifiques nada. Termina con una sola línea que empiece por «RESPUESTA:» y diga la respuesta concreta.')
NEGADAS = ['Bash', 'Edit', 'Write', 'NotebookEdit', 'WebFetch', 'WebSearch', 'Task', 'Agent',
           'Read(./MiGuguel.ini)', 'Read(MiGuguel.ini)', 'Read(**/MiGuguel.ini)']


def configuracion_mcp(puerto, carpeta, esenciales=False):
    ruta = os.path.join(carpeta, 'mcp-banco%s.json' % ('-esenciales' if esenciales else ''))
    url = 'http://127.0.0.1:%d/mcp' % puerto + ('?herramientas=esenciales' if esenciales else '')
    with open(ruta, 'w', encoding='utf-8') as f:
        json.dump({'mcpServers': {'miguguel': {'type': 'http', 'url': url}}}, f)
    return ruta


def configuracion_hooks(puerto, trabajo, carpeta):
    def hook(nombre, segundos, *parametros):
        ruta = os.path.join(RAIZ, 'tools', nombre).replace('\\', '/')
        orden = 'powershell -NoProfile -ExecutionPolicy Bypass -File "%s"' % ruta
        return [{'type': 'command', 'command': ' '.join([orden, *parametros]), 'timeout': segundos}]

    url = '-Url "http://127.0.0.1:%d/mcp"' % puerto
    hooks = {'SessionStart': [{'hooks': hook('hook-contexto.ps1', 30, url, '-Trabajo "%s"' % trabajo)}],
             'PostToolUse': [{'matcher': 'Read|Edit', 'hooks': hook('hook-sugerencias.ps1', 15)},
                             {'matcher': 'Grep', 'hooks': hook('hook-grep.ps1', 15, url)}]}
    ruta = os.path.join(carpeta, 'ajustes-hooks.json')
    with open(ruta, 'w', encoding='utf-8') as f:
        json.dump({'hooks': hooks}, f)
    return ruta


def leer_flujo(salida):
    """De la salida stream-json: el resultado final, las herramientas llamadas y los hooks que dijeron algo."""
    resultado, llamadas, avisos = None, {}, {}
    for linea in salida.splitlines():
        try:
            e = json.loads(linea)
        except ValueError:
            continue
        if not isinstance(e, dict):
            continue
        if e.get('type') == 'result':
            resultado = e
        elif e.get('type') == 'assistant':
            contenido = (e.get('message') or {}).get('content')
            for bloque in contenido if isinstance(contenido, list) else []:
                if bloque.get('type') == 'tool_use':
                    llamadas[bloque.get('id')] = bloque.get('name')   # por id: un mensaje puede repetirse
        elif e.get('subtype') == 'hook_response' and 'additionalContext' in (e.get('stdout') or e.get('output') or ''):
            nombre = e.get('hook_name') or e.get('hook_event') or '?'
            avisos[nombre] = avisos.get(nombre, 0) + 1
    cuenta = {}
    for nombre in llamadas.values():
        cuenta[nombre] = cuenta.get(nombre, 0) + 1
    return resultado, cuenta, avisos


def ejecutar(tarea, modo, args, mcp_vacio, mcp_con, ajustes_hooks):
    # mcp_con: un archivo por modo con MCP («con»: todas las herramientas; «esenciales»: solo las esenciales).
    conmcp = modo in mcp_con
    permitidas = ['Read', 'Grep', 'Glob'] + (['mcp__miguguel'] if conmcp else [])
    carpeta = tarea.get('carpeta')
    instruccion = INSTRUCCION.replace('del directorio actual', 'de la carpeta %s' % carpeta) if carpeta else INSTRUCCION
    pregunta = tarea['pregunta'] + instruccion
    if conmcp:
        pregunta += (' Tienes el servidor MCP de MiGuguel con %s indexado como el trabajo «%s» (argumento root).' % (
            'esa carpeta' if carpeta else 'este repositorio', tarea.get('trabajo') or args.trabajo))
    cmd = [shutil.which('claude') or 'claude', '-p', pregunta, '--output-format', 'stream-json', '--verbose',
           '--include-hook-events', '--no-session-persistence',
           '--setting-sources', 'user', '--strict-mcp-config', '--mcp-config', mcp_con[modo] if conmcp else mcp_vacio,
           '--allowedTools', ','.join(permitidas), '--disallowedTools', ','.join(NEGADAS),
           '--max-turns', str(args.max_turnos)]
    if carpeta:
        cmd += ['--add-dir', carpeta]
    if modo == 'hooks':
        cmd += ['--settings', ajustes_hooks]
    if args.modelo:
        cmd += ['--model', args.modelo]
    t0 = time.time()
    proceso = subprocess.run(cmd, cwd=RAIZ, capture_output=True, text=True, encoding='utf-8', errors='replace',
                             timeout=args.segundos)
    segundos = round(time.time() - t0, 1)
    datos, llamadas, avisos = leer_flujo(proceso.stdout)
    if datos is None:
        return {'error': 'sin resultado final', 'stdout': proceso.stdout[-800:], 'stderr': proceso.stderr[-800:],
                'segundos': segundos}
    texto = datos.get('result') or ''
    lineas = [l for l in texto.splitlines() if l.strip().upper().startswith('RESPUESTA')]
    final = lineas[-1] if lineas else ''
    # «no_esperado»: usos falsos plausibles (un homónimo); nombrar uno es fallo aunque estén todos los buenos.
    acierto = bool(final) and all(re.search(e, final, re.I) for e in tarea['esperado']) and \
        not any(re.search(e, final, re.I) for e in tarea.get('no_esperado', []))
    uso = datos.get('usage') or {}
    return {
        'acierto': acierto, 'respuesta': final[:400], 'turnos': datos.get('num_turns'),
        'tokens_entrada': (uso.get('input_tokens') or 0) + (uso.get('cache_read_input_tokens') or 0) +
        (uso.get('cache_creation_input_tokens') or 0),
        'tokens_salida': uso.get('output_tokens') or 0, 'coste_usd': datos.get('total_cost_usd'),
        'segundos': segundos, 'subtipo': datos.get('subtype'), 'es_error': datos.get('is_error'),
        'herramientas': llamadas, 'avisos_hooks': avisos,
        'llamadas_miguguel': sum(n for h, n in llamadas.items() if h.startswith('mcp__miguguel')),
    }


def main():
    a = argparse.ArgumentParser()
    a.add_argument('--puerto', type=int, required=True)
    a.add_argument('--trabajo', default='repo')
    a.add_argument('--tareas', default='')
    a.add_argument('--modos', default='sin,con')
    a.add_argument('--repeticiones', type=int, default=1)
    a.add_argument('--modelo', default='')
    a.add_argument('--max-turnos', type=int, default=30)
    a.add_argument('--segundos', type=int, default=900)
    a.add_argument('--salida', default=os.path.join(RAIZ, 'evaluacion', 'resultados'))
    a.add_argument('--banco', default='tareas-agente.json')
    a.add_argument('--presupuesto', type=float, default=0, help='USD; 0 = sin tope')
    a.add_argument('--simular', action='store_true')
    args = a.parse_args()
    modos = args.modos.split(',')
    if set(modos) - {'sin', 'con', 'esenciales', 'hooks'}:
        sys.exit('Modos: sin, con, esenciales, hooks.')
    if args.puerto == 8080:
        sys.exit('El 8080 es el servidor del usuario: usa una copia aislada (tools\\copia-en-vivo.ps1).')
    banco = json.load(open(os.path.join(RAIZ, 'evaluacion', args.banco), encoding='utf-8'))['tareas']
    elegidas = [t for t in banco if not args.tareas or t['id'] in args.tareas.split(',')]
    if args.simular:
        print('%d tareas x %d modos x %d repeticiones = %d sesiones' % (
            len(elegidas), len(modos), args.repeticiones, len(elegidas) * len(modos) * args.repeticiones))
        print('Tareas: ' + ', '.join(t['id'] for t in elegidas))
        return
    carpeta = tempfile.mkdtemp(prefix='banco-agente-')
    mcp_vacio = os.path.join(carpeta, 'mcp-vacio.json')
    with open(mcp_vacio, 'w', encoding='utf-8') as f:
        json.dump({'mcpServers': {}}, f)
    mcp_con = {'con': configuracion_mcp(args.puerto, carpeta), 'esenciales': configuracion_mcp(args.puerto, carpeta, True)}
    mcp_con['hooks'] = mcp_con['esenciales']
    ajustes_hooks = configuracion_hooks(args.puerto, args.trabajo, carpeta)
    filas = []
    gastado, cortado = 0.0, False
    # La repetición va por fuera: si el presupuesto corta, los modos quedan casi igual de medidos.
    for rep in range(args.repeticiones):
        for tarea in elegidas:
            for modo in modos:
                if args.presupuesto and gastado >= args.presupuesto:
                    cortado = True
                    continue
                r = ejecutar(tarea, modo, args, mcp_vacio, mcp_con, ajustes_hooks)
                gastado += r.get('coste_usd') or 0
                r.update({'tarea': tarea['id'], 'modo': modo, 'repeticion': rep + 1})
                filas.append(r)
                print('%-22s %-10s %s turnos=%s entrada=%s salida=%s coste=%s %ss miguguel=%s hooks=%s' % (
                    tarea['id'], modo, 'OK ' if r.get('acierto') else 'MAL', r.get('turnos'), r.get('tokens_entrada'),
                    r.get('tokens_salida'), r.get('coste_usd'), r.get('segundos'),
                    r.get('llamadas_miguguel'), r.get('avisos_hooks')), flush=True)
    if cortado:
        print('Presupuesto agotado: quedan sesiones sin lanzar.')
    os.makedirs(args.salida, exist_ok=True)
    marca = datetime.datetime.now().strftime('%Y-%m-%d-%H%M')
    json.dump({'fecha': marca, 'modelo': args.modelo or '(por defecto)', 'cortado': cortado, 'filas': filas},
              open(os.path.join(args.salida, 'tareas-agente-%s.json' % marca), 'w', encoding='utf-8'),
              ensure_ascii=False, indent=1)
    md = ['| Modo | Aciertos | Turnos (media) | Tokens de entrada (media) | Tokens de salida (media) | Coste total (USD) | Segundos (media) '
          '| Sesiones con MiGuguel | Sesiones con aviso de hook-grep o sugerencias |',
          '|---|---|---|---|---|---|---|---|---|']
    for modo in modos:
        fs = [f for f in filas if f['modo'] == modo and 'error' not in f]
        if not fs:
            continue
        media = lambda k: sum((f.get(k) or 0) for f in fs) / len(fs)
        md.append('| %s | %d de %d | %.1f | %.0f | %.0f | %.2f | %.0f | %d | %d |' % (
            modo, sum(1 for f in fs if f.get('acierto')), len(fs), media('turnos'), media('tokens_entrada'),
            media('tokens_salida'), sum((f.get('coste_usd') or 0) for f in fs), media('segundos'),
            sum(1 for f in fs if f['llamadas_miguguel']),
            sum(1 for f in fs if any(not n.startswith('SessionStart') for n in f['avisos_hooks']))))
    texto = '\n'.join(md)
    open(os.path.join(args.salida, 'tareas-agente-%s.md' % marca), 'w', encoding='utf-8').write(
        '# Banco de tareas de agente, %s\n\nBanco: %s. Modelo: %s. Tareas: %s.\n\n%s\n' % (
            marca, args.banco, args.modelo or '(por defecto)', ', '.join(t['id'] for t in elegidas), texto))
    print(texto)


if __name__ == '__main__':
    main()
