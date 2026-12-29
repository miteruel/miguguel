# Copyright: Antonio Alcazar Ruiz 2026
# Los casos de tools\comprobar-mcp.ps1, que levanta la copia aislada y el proyecto de ejemplo. No se lanza a mano.
#
# Un caso dice qué herramienta se llama, con qué, y qué tiene que decir la respuesta (expresión regular). Lo que se espera
# sale de leer el ejemplo (tools\proyecto-ejemplo.ps1 y UDefectos en comprobar-mcp.ps1), no de copiar lo que contestó.
# Van en orden: unos usan lo que dejaron otros (el token de una sesión, el número de un hallazgo).
import argparse, json, os, re, sys, time, urllib.request

CASOS = []


def caso(herramienta, espera, /, _aviso='', _error=False, _guarda=None, _disco=None, **argumentos):
    """espera: expresión regular de la respuesta. _aviso: por qué no se prueba entera (el estado será «solo aviso»).
    _error: la respuesta tiene que venir marcada como error. _guarda: {nombre: expresión} para usar «{nombre}» en los
    argumentos siguientes. _disco: función que recibe la carpeta del ejemplo y dice si el disco quedó bien."""
    CASOS.append(dict(h=herramienta, espera=espera, aviso=_aviso, error=_error, guarda=_guarda or {}, disco=_disco,
                      args=argumentos))


def leer(ruta):
    with open(ruta, 'rb') as f:
        return f.read()


R = dict(root='ej')
CALCULOS = '{ej}\\lib\\UCalculos.pas'
SIN_MODELO = 'necesita un modelo de Ollama; la copia va sin él'
SIN_PAREJA = 'necesita otro MiGuguel emparejado'
SIN_PLUGIN = 'necesita un plugin que se compila aparte'
VACIO = 'el ejemplo no tiene datos para esto'

# --- Buscar y leer
caso('search_code', r'UCalculos\.pas[\s\S]*UPrincipal\.pas|UPrincipal\.pas[\s\S]*UCalculos\.pas', query='Calcular', **R)
caso('find_usages', r'UPrincipal\.pas\s+22:[\s\S]*TestCalculos\.pas', name='Calcular', **R)
caso('impact', r'tests que lo usan: 1', name='Calcular')
caso('unit_dependencies', r'circular directa con UCicloB', unit='UCicloA', **R)
caso('camino', r'UPrincipal → UCicloA → UCicloB', _guarda=None, **{'from': 'UPrincipal', 'to': 'UCicloB'}, **R)
caso('leer_archivo', r'function Restar\(A, B: Integer\): Integer;', ruta='lib\\UCalculos.pas', modo='interfaz', **R)
caso('leer_rutina', r'Result := A \+ B;', nombre='TCalculadora.Calcular', **R)
caso('ficha_unidad', r'Rutinas: 3 implementadas[\s\S]*System\.SysUtils', unidad='UCalculos', **R)
caso('buscar_firma', r'UCalculos\.pas:12 · SinUso', texto='AnsiString', **R)
caso('ejemplos_de_uso', r'TestCalculos\.pas:\d+ \(test\)[\s\S]*UPrincipal\.pas:22', name='Calcular')
caso('buscar_por_intencion', r'UCalculos', query='Calcular', **R)
caso('glosario', r'TCalculadora · .*UCalculos\.pas', **R)
caso('atajos_busqueda', r'no hay búsquedas con clic', _aviso=VACIO)
caso('usar', r'TCalculadora · .*UCalculos\.pas', herramienta='glosario', argumentos=R)
# --- Orientarse
caso('catalogo', r'compilar_unidad', tarea='compilar una unidad')
caso('ayuda_herramienta', r'search_code[\s\S]*query', nombre='search_code')
caso('perfil_de_trabajo', r'depurar')
caso('contexto_inicial', r'1 grupos en ciclo[\s\S]*TCalculadora', **R)
caso('modulos_activos', r'calidad: compilado, activo')
caso('estado_indice', r'ej: terminado, 11/11 archivos', **R)
caso('configuracion_trabajo', r'pas,dpr,dfm,csv', **R)
caso('siguiente_paso', r'«ej»', **R)
caso('incorporacion', r'Archivos \.pas: 8', **R)
caso('recorrido', r'Paso 1 de 5', **R)
caso('traspaso', r'Traspaso de ej', **R)
caso('resultado_pendiente', r'con id 999\b', _error=True, id=999)
# --- Estructura
caso('capas', r'Infracciones: 0', **R)
caso('mapa_capas', r'UCicloA\* UCicloB\*', **R)
caso('acoplamiento', r'UCalculos: la usan 3', **R)
caso('arbol_clases', r'TForm \(1\): TFormulario', **R)
caso('diagrama_llamadas', r'TCalculadora\.Calcular[\s\S]*Triple', name='TPrincipal.Ejecutar', **R)
caso('pantallas', r'BotonDobleClick → \(sin manejador', **R)
caso('tablas_sql', r'(?i)clientes', **R)
caso('puntos_entrada', r'SinUso', **R)
caso('unidades_fuera_de_lugar', r'No hay unidades', _aviso=VACIO, **R)
caso('unidades_dios', r'Ninguna unidad', _aviso=VACIO, **R)
caso('unidades_repetidas', r'Ninguna unidad', _aviso=VACIO, **R)
caso('proyecto_resumen', r'9 archivos|UCalculos|lib', path='{ej}\\lib')
caso('documentacion_arquitectura', r'8 unidades', **R)
caso('analizar_estructuras', r'id;nombre;ciudad', **R)
# --- Calidad
caso('reglas', r'\[R1\][^\n]*UFormulario', **R)
caso('excepciones_vacias', r'UCalculos\.pas:\d+', **R)
caso('bloques_comentados', r'UDefectos\.pas', **R)
caso('anidamiento', r'Enredar|UDefectos', **R)
caso('aridad_llamadas', r'(?i)UDefectos\.pas:\d+ · enredar: espera 1, recibe 3', **R)
caso('cadenas_heredadas', r'UCalculos\.pas:12 ', **R)
caso('mezcla_indentacion', r'UCicloA\.pas', **R)
caso('secretos', r'UDefectos\.pas', **R)
caso('documentacion_huerfana', r'TInexistenteDelTodo', **R)
caso('muertas_confianza', r'\[alta\] SinUso', **R)
caso('sin_prueba', r'UFormulario\.pas', **R)
caso('cobertura_tests', r'\d+ de \d+ \(\d+%\)', **R)
caso('codigo_dificil', r'Enredar', **R)
caso('constantes_repetidas', r'No hay números ni textos', _aviso=VACIO, **R)
caso('nombres_mejorables', r'No hay nombres genéricos', _aviso=VACIO, **R)
caso('copias_entre_proyectos', r'No hay rutinas idénticas', _aviso=VACIO)
caso('reutilizable', r'No hay carpetas parecidas', _aviso=VACIO)
caso('auditoria_completa', r'excepciones_vacias', **R)
caso('comparar_trabajos', r'Iguales: 11\.', root_a='ej', root_b='ej')
caso('verificar_afirmacion', r'SOSTENIDA', afirmacion='Ejecutar llama a Calcular', **R)
caso('verificar_afirmacion', r'Veredicto: (?!SOSTENIDA)', afirmacion='Calcular llama a Ejecutar', **R)
# --- Cambios y revisión
caso('riesgo_cambio', r'1 en tests', name='UCalculos')
caso('antes_de_cambiar', r'en tests: 1', path=CALCULOS)
caso('diff_semantico', r'cuerpo cambiado: TCalculadora\.Calcular', **R)
caso('cobertura_de_cambio', r'1 nombradas por alguna prueba', **R)
caso('preguntas_revision', r'(?s)^(?!.*«BotonClick»).+', **R)
caso('informe_revision', r'UCicloA, UCicloB', **R)
caso('puerta_de_commit', r'puerta de commit de «ej»', **R)
caso('impacto_cambios', r'UPrincipal|TestCalculos', archivos=CALCULOS, **R)
caso('plan_de_cambio', r'1\. UCalculos', tarea='Que TCalculadora.Calcular admita tres sumandos', **R)
caso('donde_va_esto', r'UCalculos', descripcion='restar dos enteros en la calculadora', **R)
caso('capsula_ticket', r'UCalculos', ticket='Calcular da mal la suma', **R)
caso('frescura', r'Estado: al día', path=CALCULOS)
caso('comprobar_cambio', r'(?i)al día', path=CALCULOS)
caso('cambios_pendientes', r'desde la última indexación de «ej»: 0 ', **R)
caso('cambios_juntos', r'Ninguna pareja', _aviso=VACIO, **R)
caso('esqueleto_tests', r'Test_Triple', unit='UCicloB')
caso('pruebas_de_unidad', r'TestCalculos\.pas', unidad='UCalculos', **R)
caso('perfiles_afectados', r'compilan en el básico: 6', unidad='UCalculos', **R)
caso('rastro_rutina', r'Calcular\(A, B: Integer\)', name='Calcular', **R)
caso('explicar_error', r'Rutina: TCalculadora\.Calcular', texto="UCalculos.pas(20) Error: E2003 Undeclared identifier: 'Foo'")
caso('tendencias', r'Fotografías de «ej»: 1', **R)
caso('resumen_semanal', r'UCalculos\.pas', **R)
caso('cuaderno_sesion', r'UCalculos\.pas', **R)
caso('carnet_proyecto', r'Unidades Pascal: 8', **R)
# --- Diagnóstico
caso('perfil', r'indexar\.archivos')
caso('por_que_lento', r'Ventana: los últimos')
caso('bloqueos', r'adquisiciones: \d+')
caso('diagnostico', r'ej: terminado')
caso('estado_de_cambios', r'Programa en marcha: MiGuguel\.exe')
caso('verificar_esquema', r'coincide con las migraciones')
caso('errores_recientes', r'No hay errores registrados')
caso('uso_herramientas', r'search_code: \d+ llamadas')
caso('auditoria_mcp', r'\[low\] ok')
caso('auditar_sesion', r'- ej: \d+ consultas')
caso('prever_indexacion', r'para 11 archivos', **R)
caso('reproducir_llamada', r'McpRegistro=0', _aviso='el registro MCP va apagado de fábrica')
caso('estado_comprobacion', r'Todavía no se ha lanzado', _aviso='no hay ninguna comprobación que mirar')
# --- Notas, decisiones, bitácora y buzón
caso('registrar_sesion', r'registrada', _guarda={'ta': r'Tu token es «([0-9a-f]+)»'}, name='claude-a', tipo='claude', proyecto='ej')
caso('registrar_sesion', r'registrada', _guarda={'tb': r'Tu token es «([0-9a-f]+)»'}, name='codex-b', tipo='codex', proyecto='ej')
caso('enviar', r'Mensaje enviado', **{'from': 'claude-a', 'token': '{ta}', 'to': 'codex-b', 'message': 'mensaje 4711'})
caso('enviar', r'.', _error=True, **{'from': 'claude-a', 'token': 'falso', 'to': 'codex-b', 'message': 'suplantado'})
caso('leer_buzon', r'(?s)^(?!.*suplantado).*mensaje 4711', name='codex-b', token='{tb}')
caso('participantes', r'claude-a · claude · ej')
caso('reclamar', r'Reclamo anotado', name='claude-a', token='{ta}', path=CALCULOS)
caso('quien_edita', r'«claude-a»', path=CALCULOS)
caso('pedir_revision', r'Revisión pedida', name='claude-a', token='{ta}', to='codex-b', mensaje='mira esto', **R)
caso('registrar_decision', r'Decisión 1 guardada', path=CALCULOS, text='decisión 4711', author='claude-a', token='{ta}')
caso('decisiones_de', r'claude-a: decisión 4711', path=CALCULOS)
caso('anotar', r'Nota 1 guardada', ruta='lib\\UCalculos.pas', texto='nota 4711', **R)
caso('notas_de_codigo', r'UCalculos\.pas: nota 4711', **R)
caso('registrar_accion', r'Acción 1 anotada', tipo='prueba', resultado='ok', resumen='acción 4711', **R)
caso('bitacora', r'acción 4711\s+contraste: sin respaldo', **R)
# --- Hallazgos
caso('analizar_hallazgos', r'8 unidades revisadas', modo='estatico', **R)
caso('hallazgos', r'UCalculos:\d+ excepcion_vacia', _guarda={'hallazgo': r'#(\d+)[^\n]*excepcion_vacia'}, **R)
caso('marcar_hallazgo', r'marcado como confirmado', id='{hallazgo}', estado='confirmado')
caso('importar_hallazgos', r'No hay ningún \.sarif', _aviso='sin informe que importar', **R)
caso('pureza_rutinas', r'no tiene rutinas clasificadas', _aviso=SIN_MODELO, **R)
# --- Las que cambian el índice o el disco
caso('controlar_trabajo', r'no está en ejecución', _error=True, _aviso='no hay ninguna indexación que pausar', accion='pausar', **R)
caso('compactar_base', r'Pasa confirmar=1')
caso('compactar_base', r'Base compactada', confirmar=1)
caso('bom_revisar', r'UAnsi\.pas', **R)
caso('bom_corregir', r'Vista previa', _disco=lambda e: not leer(e + '\\lib\\UAnsi.pas').startswith(b'\xef\xbb\xbf'),
     archivos='{ej}\\lib\\UAnsi.pas', **R)
caso('bom_corregir', r'Corregidos 1 archivo', _disco=lambda e: leer(e + '\\lib\\UAnsi.pas').startswith(b'\xef\xbb\xbf')
     and 'añadido'.encode() in leer(e + '\\lib\\UAnsi.pas'), archivos='{ej}\\lib\\UAnsi.pas', confirmar='1', **R)
# Antes, con el .pas en ANSI, y ahora, ya en UTF-8: los dos tienen que ir bien.
caso('diff_semantico', r'cuerpo cambiado: TCalculadora\.Calcular', **R)
caso('cobertura_de_cambio', r'1 nombradas por alguna prueba', **R)
caso('archivar_archivos', r'la usan', _disco=lambda e: os.path.exists(e + '\\lib\\UCicloB.pas'), _error=True,
     archivos='{ej}\\lib\\UCicloB.pas', confirmar='1', **R)
caso('archivar_archivos', r'Vista previa', _disco=lambda e: os.path.exists(e + '\\app\\UFormulario.pas'),
     archivos='{ej}\\app\\UFormulario.pas', **R)
caso('archivar_archivos', r'UFormulario', _disco=lambda e: not os.path.exists(e + '\\app\\UFormulario.pas')
     and not os.path.exists(e + '\\app\\UFormulario.dfm'), archivos='{ej}\\app\\UFormulario.pas', confirmar='1', **R)
caso('desarchivar_archivos', r'UFormulario', _disco=lambda e: os.path.exists(e + '\\app\\UFormulario.pas')
     and os.path.exists(e + '\\app\\UFormulario.dfm'), ultima='true', confirmar='1', **R)
caso('reindexar_trabajo', r'terminada', esperar='60', **R)
caso('reanalizar_codigo', r'Reindexación encolada', **R)
caso('limpiar_historial_resumenes', r'Se borrarían 0', _aviso='sin resúmenes que limpiar', **R)
caso('enlace_revision', r'caduca en 24 horas:\s+http://\S+/revision\?id=\d+&\S*firma=[0-9a-f]{64}', **R)
caso('enlace_revision', r'caduca en 100 horas:', hours=100, **R)
caso('enlace_revision', r'caduca en 168 horas:', hours=999, **R)
# --- GuGu-LLM: una sesión entera
caso('gugu_abrir_sesion', r'Sesión creada', _guarda={'ses': r'(ses_[0-9a-f]+)', 'tg': r'token de «a1»: ([0-9a-f]{32,})'}, yo='a1', con='b1')
caso('gugu_enviar_sobre', r'.', _guarda={'sobre': r'(env_\w+|sob_\w+|msg_\w+)'}, sesion='{ses}', de='a1', a='b1', token='{tg}', texto='sobre 4711')
caso('gugu_enviar_sobre', r'token', _error=True, sesion='{ses}', de='a1', a='b1', texto='sin token')
caso('gugu_recibir_sobres', r'sobre 4711', sesion='{ses}', yo='b1')
caso('gugu_sesiones', r'a1 <-> b1 · enviados 1', )
caso('gugu_auditoria', r'Cadena de auditoría íntegra')
caso('gugu_validar_sobre', r'No hay clave', _error=True, _aviso='solo se comprueba que rechaza un sobre vacío', sobre='{{}}')
caso('gugu_entregar_sobre', r'No hay ningún sobre', _error=True, _aviso=SIN_PAREJA, id='x', pareja='nadie')
caso('gugu_cerrar_sesion', r'(?i)cerrada', sesion='{ses}', yo='a1', token='{tg}')
# --- Las que lanzan procesos: vista previa
VISTA = 'solo la vista previa: ejecuta procesos'
caso('compilar_unidad', r'Vista previa', _aviso=VISTA, unidad='UCalculos', **R)
caso('comprobar_proyecto', r'Vista previa', _aviso=VISTA, **R)
caso('pruebas_de', r'TestCalculos\.TTestsCalculos', _aviso='encuentra la prueba, pero no la ejecuta', unidad='UCalculos', **R)
caso('fugas_de', r'No hay ningún \*Tests\.exe', _error=True, _aviso='el ejemplo no tiene pruebas compiladas', fixture='TestCalculos.TTestsCalculos', **R)
caso('refactor_seguro', r'No se puede renombrar', _aviso='solo que rechaza un símbolo público',
     _disco=lambda e: b'Triplicar' not in leer(e + '\\lib\\UCicloB.pas'), unidad='UCicloB', simbolo='Triple', nuevo_nombre='Triplicar', confirmar='1', **R)
caso('ejecutar_script', r'lista cerrada', _aviso='solo la lista de scripts', **R)
caso('copia_aislada', r'No hay copias', _aviso='solo la lista de copias', accion='listar')
caso('cancelar_comprobacion', r'No hay una comprobación en marcha', _error=True, _aviso='no hay nada que cancelar', id='999')
caso('docker_estado', r'(?i)docker', _aviso='depende de si hay Docker')
# --- Las que necesitan un modelo
for h, a in (('explicar_rutina', dict(name='Calcular')), ('ask_code', dict(question='¿Qué hace Calcular?')), ('mensaje_de_commit', {})):
    caso(h, r'SemanticaActiva=1', _error=True, _aviso=SIN_MODELO, **a, **R)
caso('prompts_listar', r'resumen\.unidad')
caso('resumen_carpeta', r'no tiene ultraresumen', _aviso=SIN_MODELO, **R)
caso('modelos_makerai', r'.', _aviso='depende de si hay Ollama; no se mira qué modelos', driver='ollama')
caso('consulta_vigencia', r'No hay ninguna consulta', _error=True, _aviso=SIN_MODELO, nombre='nada')
# --- Las que necesitan otro equipo, un plugin o el proyecto miguguel
caso('parejas', r'no hay parejas', _aviso=SIN_PAREJA)
caso('tareas_pendientes', r'\(ninguna\)', _aviso=SIN_PAREJA)
for h, a in (('estado_pareja', {}), ('docker_de_pareja', {}), ('repos_de_pareja', {}), ('tarea_estado_pareja', dict(id=1)),
             ('reindexar_en_pareja', R), ('recibir_repo', dict(repo='x')), ('tarea_pedir', dict(tarea='docker-version', repo='x'))):
    caso(h, r'ninguna pareja llamada «nadie»', _error=True, _aviso=SIN_PAREJA, name='nadie', **a)
for h in ('tarea_aprobar', 'tarea_cancelar', 'tarea_rechazar'):
    caso(h, r'ninguna tarea con id 999', _error=True, _aviso=SIN_PAREJA, id=999)
for h, a in (('pastree_referencias', dict(symbol='TCalculadora')), ('pastree_renombrar', dict(symbol='TCalculadora', new_name='TCalc')),
             ('pastree_impacto', dict(symbol='TCalculadora')), ('pastree_consultar', dict(herramienta='callers')),
             ('atlas_revisar', dict(regla='unused-uses'))):
    caso(h, r'está apagado', _error=True, _aviso=SIN_PLUGIN, **a, **R)
for h, a in (('tuguguel_proyectos', {}), ('tuguguel_estado', dict(nombre='x')), ('tuguguel_crear', dict(nombre='x')), ('tuguguel_compilar', dict(nombre='x'))):
    caso(h, r'No hay un trabajo «miguguel»', _error=True, _aviso='necesita el código de MiGuguel indexado', **a)
# Al final: escribe en segundo plano y deja un error anotado, porque no hay modelo.
caso('consulta_lote', r'Consulta lanzada en segundo plano', _aviso=SIN_MODELO, archivos=CALCULOS, **R)


def rpc(url, metodo, params, espera=120):
    cuerpo = json.dumps({'jsonrpc': '2.0', 'id': 1, 'method': metodo, 'params': params}).encode('utf-8')
    pet = urllib.request.Request(url, data=cuerpo, headers={'Content-Type': 'application/json'})
    with urllib.request.urlopen(pet, timeout=espera) as r:
        return json.loads(r.read().decode('utf-8'))


def llamar(url, nombre, argumentos):
    """(texto, es_error, código, milisegundos). Lanza una excepción si el servidor no contesta."""
    inicio = time.time()
    r = rpc(url, 'tools/call', {'name': nombre, 'arguments': argumentos})
    ms = int((time.time() - inicio) * 1000)
    if 'error' in r:
        return r['error'].get('message', ''), True, 'protocolo', ms
    r = r['result']
    texto = '\n'.join(b.get('text', '') for b in r.get('content', []) if b.get('type') == 'text')
    return texto, bool(r.get('isError')), (r.get('_meta') or {}).get('miguguel/error', ''), ms


def listar(url):
    herramientas, cursor = [], None
    while True:
        r = rpc(url, 'tools/list', {'cursor': cursor} if cursor else {})['result']
        herramientas += r['tools']
        cursor = r.get('nextCursor')
        if not cursor:
            return herramientas


def rellenar(valor, datos):
    if isinstance(valor, str):
        for k, v in datos.items():
            valor = valor.replace('{' + k + '}', v)
        return valor.replace('{{}}', '{}')
    return valor


def comprobar(url, c, datos):
    """(fallo o '', milisegundos, respuesta)."""
    argumentos = {k: rellenar(v, datos) for k, v in c['args'].items()}
    try:
        texto, es_error, codigo, ms = llamar(url, c['h'], argumentos)
    except Exception as e:
        return 'no contestó: %s' % e, 0, ''
    if codigo in ('interno', 'protocolo'):
        return 'error %s' % codigo, ms, texto
    if es_error != c['error']:
        return ('dio un error' if es_error else 'tenía que rechazarlo y no lo hizo'), ms, texto
    if not re.search(c['espera'], texto):
        return 'la respuesta no dice lo que toca (%s)' % c['espera'], ms, texto
    for nombre, patron in c['guarda'].items():
        m = re.search(patron, texto)
        if not m:
            return 'no aparece «%s» en la respuesta' % nombre, ms, texto
        datos[nombre] = m.group(1)
    if c['disco'] and not c['disco'](datos['ej']):
        return 'el disco no quedó como toca', ms, texto
    return '', ms, texto


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--puerto', type=int, required=True)
    p.add_argument('--ejemplo', required=True)
    p.add_argument('--salida')
    p.add_argument('--detalle', action='store_true')
    a = p.parse_args()
    if a.puerto == 8080:
        sys.exit('No: el 8080 es el servidor del usuario. Usa tools\\comprobar-mcp.ps1.')
    url = 'http://127.0.0.1:%d/mcp?herramientas=todas' % a.puerto
    herramientas = listar(url)
    datos = {'ej': a.ejemplo}
    tabla = {h['name']: dict(ms=0, fallos=[], bien=False, avisos=[]) for h in herramientas}
    sobran = sorted({c['h'] for c in CASOS} - set(tabla))

    # Sin los argumentos obligatorios, cada herramienta tiene que decirlo, no romperse.
    for h in herramientas:
        if h['inputSchema'].get('required'):
            texto, es_error, codigo, _ = llamar(url, h['name'], {})
            if not es_error or codigo in ('interno', 'protocolo'):
                tabla[h['name']]['fallos'].append(('sin sus argumentos obligatorios: ' + (codigo or 'no da error'), texto))

    for c in CASOS:
        if c['h'] in sobran:
            continue
        t = tabla[c['h']]
        fallo, ms, texto = comprobar(url, c, datos)
        t['ms'] = max(t['ms'], ms)
        if fallo:
            t['fallos'].append((fallo, texto))
        elif c['aviso']:
            t['avisos'].append(c['aviso'])
        else:
            t['bien'] = True

    con_caso = {c['h'] for c in CASOS}
    filas = []
    for nombre in sorted(tabla):
        t = tabla[nombre]
        if t['fallos']:
            estado, nota = 'FALLA', '; '.join(f for f, _ in t['fallos'])
        elif nombre not in con_caso:
            estado, nota = 'SIN CASO', 'añádelo en tools\\comprobar-mcp.py'
        elif t['bien']:
            estado, nota = 'funciona', ''
        else:
            estado, nota = 'solo aviso', t['avisos'][0]
        filas.append((nombre, estado, t['ms'], nota))

    cuenta = {e: sum(1 for f in filas if f[1] == e) for e in ('funciona', 'solo aviso', 'FALLA', 'SIN CASO')}
    print('%d herramientas: %d funcionan, %d solo aviso, %d fallan, %d sin caso.' % (
        len(filas), cuenta['funciona'], cuenta['solo aviso'], cuenta['FALLA'], cuenta['SIN CASO']))
    for nombre, estado, ms, nota in filas:
        if estado in ('FALLA', 'SIN CASO'):
            print('  %s  %s: %s' % (estado, nombre, nota))
            if a.detalle:
                for _, texto in tabla[nombre]['fallos']:
                    print('      ' + texto[:700].replace('\n', '\n      '))
    for h in sobran:
        print('  SOBRA  %s: tiene caso, pero el servidor no la anuncia' % h)
    lentas = sorted((f for f in filas if f[2] >= 1000), key=lambda f: -f[2])
    if lentas:
        print('  Más de un segundo: ' + ', '.join('%s (%.1f s)' % (f[0], f[2] / 1000) for f in lentas))
    if a.salida:
        with open(a.salida, 'w', encoding='utf-8') as f:
            f.write('| Herramienta | Estado | ms | Nota |\n|---|---|---|---|\n')
            for fila in filas:
                f.write('| `%s` | %s | %d | %s |\n' % (fila[0], fila[1], fila[2], fila[3].replace('|', '\\|')))
        print('Tabla completa: ' + a.salida)
    sys.exit(1 if cuenta['FALLA'] or cuenta['SIN CASO'] or sobran else 0)


main()
