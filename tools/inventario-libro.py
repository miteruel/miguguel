# Copyright: Antonio Alcazar Ruiz 2026
# Genera docs/libro/apoyo/inventario.md cruzando docs/HERRAMIENTAS_MCP.md (todas las herramientas), el uso medido con
# uso_herramientas y el mapa a mano de abajo (herramienta -> capítulo del libro, problema que resuelve, caso real).
#
# Uso:  python tools/inventario-libro.py [--uso fichero.txt]
#   --uso  salida de la herramienta MCP uso_herramientas guardada en un fichero. Sin él se usa la foto de abajo (2026-12-27).
# Solo usa la biblioteca estándar de Python 3. Si hay una herramienta nueva que el mapa no conoce, lo dice al final:
# añádela al diccionario M con su capítulo y su problema.
import re, os, sys, collections

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
doc = open(os.path.join(RAIZ, 'docs', 'HERRAMIENTAS_MCP.md'), encoding='utf-8').read()
herr = dict(re.findall(r'^\| `([a-z_0-9]+)` \| (.*) \|$', doc, re.M))

USO = """unit_dependencies 498|leer_archivo 405|estado_indice 155|search_code 94|reindexar_trabajo 41|leer_buzon 39|
tarea_estado_pareja 39|enviar 38|tarea_pedir 33|hallazgos 28|contexto_inicial 24|estado_de_cambios 23|find_usages 21|
marcar_hallazgo 21|uso_herramientas 21|archivar_archivos 20|proyecto_resumen 20|gugu_sesiones 17|camino 15|
configuracion_trabajo 12|registrar_accion 12|carnet_proyecto 11|estado_pareja 11|gugu_recibir_sobres 11|
resumen_carpeta 10|analizar_hallazgos 9|buscar_firma 9|errores_recientes 9|participantes 9|unidades_dios 9|
arbol_clases 8|catalogo 8|mapa_capas 8|sin_prueba 8|auditoria_mcp 7|cambios_pendientes 7|leer_rutina 7|
registrar_sesion 7|tuguguel_estado 7|acoplamiento 6|diagnostico 6|glosario 6|muertas_confianza 6|
analizar_estructuras 5|ejemplos_de_uso 5|estado_comprobacion 5|ficha_unidad 5|frescura 5|
limpiar_historial_resumenes 5|recorrido 5|riesgo_cambio 5|tareas_pendientes 5|aridad_llamadas 4|bloques_comentados 4|
buscar_por_intencion 4|capas 4|cobertura_tests 4|codigo_dificil 4|docker_de_pareja 4|excepciones_vacias 4|impact 4|
prompts_listar 4|rastro_rutina 4|reglas 4|antes_de_cambiar 3|ask_code 3|ayuda_herramienta 3|cambios_juntos 3|
comprobar_proyecto 3|copias_entre_proyectos 3|desarchivar_archivos 3|docker_estado 3|explicar_error 3|gugu_auditoria 3|
modelos_makerai 3|parejas 3|repos_de_pareja 3|anidamiento 2|auditoria_completa 2|bloqueos 2|capsula_ticket 2|
comprobar_cambio 2|constantes_repetidas 2|consulta_vigencia 2|cuaderno_sesion 2|documentacion_huerfana 2|
esqueleto_tests 2|gugu_abrir_sesion 2|gugu_enviar_sobre 2|impacto_cambios 2|nombres_mejorables 2|perfil 2|
prever_indexacion 2|reutilizable 2|siguiente_paso 2|tablas_sql 2|tendencias 2|tuguguel_proyectos 2|atajos_busqueda 1|
atlas_revisar 1|bom_revisar 1|cadenas_heredadas 1|comparar_trabajos 1|decisiones_de 1|diagrama_llamadas 1|
documentacion_arquitectura 1|enlace_revision 1|informe_revision 1|mezcla_indentacion 1|modulos_activos 1|
notas_de_codigo 1|pantallas 1|plan_de_cambio 1|preguntas_revision 1|pruebas_de_unidad 1|puerta_de_commit 1|
puntos_entrada 1|resumen_semanal 1|tarea_aprobar 1|traspaso 1|tuguguel_compilar 1|tuguguel_crear 1|
unidades_fuera_de_lugar 1|unidades_repetidas 1|verificar_esquema 1"""
if '--uso' in sys.argv:
    # Líneas «- nombre: N llamadas (...)» de uso_herramientas.
    USO = open(sys.argv[sys.argv.index('--uso') + 1], encoding='utf-8').read()
    uso = {m[0]: int(m[1]) for m in re.findall(r'^- ([a-z_0-9]+): (\d+) llamadas', USO, re.M)}
else:
    uso = {m[0]: int(m[1]) for m in re.findall(r'([a-z_0-9]+) (\d+)', USO)}

# nombre: (capítulo, problema que resuelve, caso real si lo hay)
M = {
# Cap. 3 - salud del índice
'estado_indice': ('3', 'Saber si el índice está al día antes de fiarte de cualquier respuesta', 'De las más usadas'),
'frescura': ('3', 'Un archivo cambió en disco y el índice no lo sabe', ''),
'controlar_trabajo': ('3', 'Pausar, reanudar o cancelar una indexación sin abrir la web', 'Probada con dos indexaciones reales, una en cola'),
'reindexar_trabajo': ('3', 'Refrescar el índice tras cambiar código, sin entrar a la web', 'Reindexar python1 tras partir Gestor.Execute'),
'prever_indexacion': ('3', 'Saber cuánto tardará una reindexación antes de lanzarla', ''),
'reanalizar_codigo': ('3', 'Rehacer solo el análisis del código sin regenerar resúmenes caros', ''),
'configuracion_trabajo': ('3', 'Saber por qué una carpeta o extensión no aparece en el índice', ''),
'verificar_esquema': ('29', 'Detectar que la base real no coincide con la que crean las migraciones', ''),
'compactar_base': ('3', 'Recuperar el espacio que deja borrar trabajos', ''),
'modulos_activos': ('3', 'Saber qué grupos de herramientas están compilados y activos', ''),
# Cap. 4-7 encontrar
'search_code': ('4', 'Encontrar dónde está algo sin abrir archivos a ciegas', ''),
'find_usages': ('5', 'Ver quién usa un identificador antes de cambiarlo', ''),
'buscar_firma': ('5', 'Localizar una rutina por la forma de su firma', ''),
'ejemplos_de_uso': ('5', 'Aprender cómo se llama una rutina viendo sus tests', ''),
'rastro_rutina': ('5', 'Ver cómo ha cambiado la firma de una rutina entre indexaciones', ''),
'leer_rutina': ('5', 'Leer solo una rutina en lugar del archivo entero', 'Gasta una fracción del contexto'),
'leer_archivo': ('5', 'Leer un archivo indexado respetando rutas y límites', 'Segunda más usada'),
'ask_code': ('6', 'Preguntar en lenguaje natural y recibir una respuesta con los fragmentos que la apoyan', ''),
'buscar_por_intencion': ('6', 'Buscar por lo que quieres hacer cuando no sabes cómo se llama', ''),
'atajos_busqueda': ('7', 'Reutilizar las búsquedas que ya llevaron a un archivo', ''),
'resumen_carpeta': ('7', 'Entender qué contiene una carpeta sin recorrerla', ''),
'ficha_unidad': ('7', 'Ver de golpe qué es una unidad, qué usa y quién la usa', ''),
'catalogo': ('7', 'Descubrir qué herramienta sirve para la tarea que vas a hacer', 'Respuesta al problema de las 66 sin usar'),
'ejemplos_dummy': None,
# Cap. 8 mapas
'proyecto_resumen': ('8', 'Entrar a un proyecto ajeno y saber su forma en una llamada', ''),
'carnet_proyecto': ('8', 'Tener la ficha de identidad del proyecto: qué es, tamaño, tecnologías', ''),
'puntos_entrada': ('8', 'Ver qué API se consume de verdad y cuál queda sin usar', ''),
'recorrido': ('8', 'Visita guiada de cinco pasos con una pregunta al final de cada uno', ''),
'pantallas': ('8', 'Saber qué pantalla maneja cada evento y qué eventos no tienen código', ''),
'contexto_inicial': ('8', 'Empezar una sesión con arquitectura, vocabulario y decisiones recientes', ''),
'glosario': ('8', 'Aprender el vocabulario propio del proyecto', ''),
'tendencias': ('8', 'Contestar si el código crece, se simplifica o se fragmenta', ''),
'analizar_estructuras': ('8', 'Agrupar CSV, TSV y XLSX por la forma de sus columnas', ''),
# Cap. 9 dependencias y capas
'unit_dependencies': ('9', 'Saber qué usa una unidad y quién la usa', 'La más llamada'),
'camino': ('9', 'Explicar por qué una unidad acaba dependiendo de otra', ''),
'acoplamiento': ('9', 'Encontrar dónde un cambio se propaga más', ''),
'capas': ('9', 'Comprobar que una capa baja no usa una alta', ''),
'mapa_capas': ('9', 'Ver las capas ordenadas y los ciclos de dependencias', ''),
'unidades_fuera_de_lugar': ('9', 'Detectar una unidad que no se parece a las de su carpeta', ''),
# Cap. 10 llamadas y herencia
'diagrama_llamadas': ('10', 'Dibujar quién llama a quién desde una rutina', 'Página /llamadas'),
'arbol_clases': ('10', 'Entender la herencia de las clases', '4156 clases de proyecto-a; TRemotable con 427 hijos'),
'cadenas_heredadas': ('16', 'Encontrar tipos de cadena heredados (AnsiString, WideString, AnsiChar)', ''),
# Cap. 11 datos
'tablas_sql': ('11', 'Saber qué tablas toca el código y con qué sentencias', ''),
'notas_dummy': None,
# Cap. 12 antes de tocar
'antes_de_cambiar': ('12', 'Reunir riesgo, usos, decisiones previas y archivos acoplados antes de editar', ''),
'impact': ('12', 'Medir el impacto de cambiar un identificador', ''),
'impacto_cambios': ('12', 'Medir el impacto de lo editado y todavía sin indexar', ''),
'riesgo_cambio': ('12', 'Poner un nivel de riesgo a un cambio', ''),
'cambios_juntos': ('12', 'Descubrir qué archivos suelen cambiar a la vez', ''),
'capsula_ticket': ('12', 'Obtener los archivos probables para una tarea descrita en texto', ''),
'consulta_vigencia': ('12', 'Saber si una respuesta guardada sigue valiendo', ''),
# Cap. 13 pruebas
'sin_prueba': ('13', 'Listar lo que ningún test nombra', ''),
'cobertura_tests': ('13', 'Ver qué parte del código nombran los tests', ''),
'pruebas_de_unidad': ('13', 'Saber qué tests ejercitan una unidad', ''),
'esqueleto_tests': ('13', 'Partir de un test escrito a medias en lugar de una hoja en blanco', ''),
'comprobar_proyecto': ('13', 'Compilar y ejecutar las pruebas desde el agente', ''),
'ejecutar_script': ('13', 'Montar el libro, el inventario o la documentación desde el agente, con una lista cerrada de scripts', 'Probada de verdad: el PDF de 158 páginas, regenerado en 5 s'),
'estado_comprobacion': ('13', 'Consultar una comprobación en marcha sin esperar', ''),
'cancelar_comprobacion': ('13', 'Parar una comprobación que se alarga', ''),
# Cap. 14 después de tocar
'comprobar_cambio': ('14', 'Comprobar los efectos de un cambio concreto', ''),
'puerta_de_commit': ('14', 'Comprobar si se puede hacer commit', 'Inconsistencia: isError:false si no hay trabajo'),
'cambios_pendientes': ('14', 'Ver lo cambiado y aún sin confirmar', ''),
'preguntas_revision': ('14', 'Saber qué preguntar antes de dar por bueno un cambio', ''),
'pedir_revision': ('14', 'Pedir una revisión a otra sesión o pareja', ''),
'informe_revision': ('14', 'Resumir una revisión para quien la lee', ''),
'enlace_revision': ('14', 'Compartir una revisión con un enlace', ''),
'explicar_error': ('14', 'Convertir un error del compilador en la rutina responsable', ''),
'errores_recientes': ('14', 'Ver los errores que MiGuguel ha registrado', ''),
# Cap. 15 decisiones
'registrar_decision': ('15', 'Dejar escrito por qué cambió algo o por qué se dejó como está', ''),
'decisiones_de': ('15', 'Recuperar el porqué antes de deshacer algo', ''),
'anotar': ('15', 'Dejar una nota anclada a un archivo o rutina', ''),
'notas_de_codigo': ('15', 'Leer las notas antes de tocar código', ''),
'cuaderno_sesion': ('15', 'Resumir lo hecho en una sesión', ''),
'resumen_semanal': ('15', 'Resumir la semana de un trabajo', ''),
# Cap. 16 difícil
'codigo_dificil': ('16', 'Encontrar las rutinas más difíciles de mantener', ''),
'anidamiento': ('16', 'Encontrar rutinas con demasiada sangría', ''),
'unidades_dios': ('16', 'Encontrar unidades con demasiadas responsabilidades', '9 usos; origen del trabajo sobre Gestor.Execute'),
'aridad_llamadas': ('16', 'Detectar un cambio de firma que no se propagó', '62 avisos, todos falsos positivos; corregido'),
'nombres_mejorables': ('16', 'Señalar nombres vacíos como Valor, Id o Procesar', ''),
'excepciones_vacias': ('16', 'Encontrar errores que se tragan en silencio', ''),
'mezcla_indentacion': ('16', 'Encontrar archivos con tabuladores y espacios mezclados', ''),
'hallazgos': ('16', 'Ver por qué unidad empezar a revisar y qué avisos ya miraste', 'Probada con una carpeta de código de terceros: 18 hallazgos en 350 ms'),
'marcar_hallazgo': ('16', 'Que un falso positivo no vuelva a salir mientras el código no cambie', 'Comprobado reanalizando después de marcar'),
'analizar_hallazgos': ('16', 'Rellenar el índice de hallazgos, sin modelo o con él', 'Estático probado; con modelo, solo con un modelo falso'),
'bloques_comentados': ('16','Encontrar código apartado que nadie borró', ''),
# Cap. 17 duplicados
'unidades_repetidas': ('17', 'Encontrar la misma unidad en dos sitios', ''),
'copias_entre_proyectos': ('17', 'Encontrar rutinas copiadas entre proyectos', ''),
'reutilizable': ('17', 'Encontrar carpetas candidatas a una librería común', ''),
'constantes_repetidas': ('17', 'Encontrar literales repetidos que piden una constante', 'Constante TipoHtml: 122 apariciones'),
# Cap. 18 muerto
'muertas_confianza': ('18', 'Encontrar rutinas que nadie usa, con nivel de confianza', ''),
'archivar_archivos': ('18', 'Apartar código muerto con simulación y deshacer', '20 usos'),
'desarchivar_archivos': ('18', 'Deshacer un archivado', ''),
# Cap. 19 reglas, doc, formato
'reglas': ('19', 'Comprobar lo que dice CLAUDE.md sobre el código', ''),
'documentacion_huerfana': ('19', 'Encontrar documentación que habla de algo que ya no existe', 'Reveló un fallo real en su segunda consulta'),
'documentacion_arquitectura': ('19', 'Comparar lo que dice la documentación con la arquitectura real', ''),
'bom_revisar': ('19', 'Encontrar .pas que Delphi leerá mal por falta de BOM', ''),
'bom_corregir': ('19', 'Corregir BOM con vista previa', ''),
# Cap. 20
'auditoria_completa': ('20', 'Pasar todas las comprobaciones de calidad de una vez', 'Auditoría del repositorio'),
# Cap. 26 sesiones
'registrar_sesion': ('26', 'Darle a cada agente un nombre y un token propios', ''),
'participantes': ('26', 'Saber quién más trabaja en el proyecto', ''),
'enviar': ('26', 'Mandar un mensaje a otra sesión', ''),
'leer_buzon': ('26', 'Leer lo que te han mandado', ''),
'reclamar': ('26', 'Avisar de que vas a editar un archivo', ''),
'quien_edita': ('26', 'Saber si otro está editando lo que vas a tocar', ''),
'bloqueos': ('26', 'Ver si la base está bloqueada y por quién', ''),
'siguiente_paso': ('26', 'Que el estado diga qué conviene hacer ahora', ''),
'traspaso': ('26', 'Dejar a otra sesión todo lo necesario para retomar', ''),
# Cap. 27 parejas
'parejas': ('27', 'Ver qué ordenadores están emparejados', ''),
'estado_pareja': ('27', 'Saber si la pareja responde y qué tiene', ''),
'comparar_trabajos': ('27', 'Comparar dos trabajos del mismo ordenador', ''),
'reindexar_en_pareja': ('27', 'Reindexar en el otro ordenador', ''),
'repos_de_pareja': ('27', 'Ver qué repositorios tiene la pareja', ''),
'recibir_repo': ('27', 'Traerte un repositorio de la pareja', ''),
'tarea_pedir': ('27', 'Pedir una tarea a la pareja con su aprobación', 'Tareas 13-22 de la prueba de Docker'),
'gugu_abrir_sesion': ('32', 'Crear una sesión de sobres firmados entre dos partes (la clave la ve una persona, no el modelo)', 'Prueba con dos MiGuguel reales'),
'gugu_cerrar_sesion': ('32', 'Cerrar una sesión conservando sus sobres', ''),
'gugu_sesiones': ('32', 'Ver las sesiones, sus partes y cuántos sobres faltan por llegar', ''),
'gugu_enviar_sobre': ('32', 'Mandar un mensaje firmado a la otra parte, y entregarlo a una pareja', 'Prueba con dos MiGuguel reales'),
'gugu_entregar_sobre': ('32', 'Reintentar una entrega fallida (renueva la fecha del sobre)', 'Se encontró al repasar: pasados 5 minutos fallaba'),
'gugu_recibir_sobres': ('32', 'Leer los sobres nuevos y válidos, en el orden en que se dijeron', 'Prueba con dos MiGuguel reales'),
'gugu_validar_sobre': ('32', 'Comprobar un sobre (hash y firma) sin guardarlo', ''),
'gugu_auditoria': ('32', 'Ver lo ocurrido y comprobar que la cadena de hashes sigue íntegra', 'Prueba con dos MiGuguel reales'),
'tarea_estado_pareja': ('27', 'Seguir una tarea pedida', 'Usada 33 veces en la prueba de Docker'),
'tarea_aprobar': ('27', 'Aprobar una tarea que te piden', ''),
'tarea_rechazar': ('27', 'Rechazar una tarea que te piden', ''),
'tarea_cancelar': ('27', 'Cancelar una tarea: en curso, pendiente o una que pediste a una pareja', 'Probada con dos MiGuguel reales'),
'tareas_pendientes': ('27', 'Ver las tareas que esperan tu aprobación', ''),
# Cap. 27 docker
'docker_estado': ('27', 'Ver si el contenedor está arriba', ''),
'docker_de_pareja': ('27', 'Ver el Docker de la pareja', 'Prueba completa en otra máquina de la red'),
# Cap. 28 IA por lotes
'consulta_lote': ('28', 'Lanzar una consulta larga al modelo sin bloquear nada', ''),
'prompts_listar': ('28', 'Ver los prompts que usa MiGuguel', ''),
'modelos_makerai': ('28', 'Ver qué modelos de chat hay disponibles', ''),
'limpiar_historial_resumenes': ('28', 'Quitar versiones repetidas de resúmenes', ''),
# Cap. 32 TuGuguel
'tuguguel_crear': ('32', 'Crear un proyecto mínimo con solo las unidades que necesita', ''),
'tuguguel_compilar': ('32', 'Compilar ese proyecto', ''),
'tuguguel_estado': ('32', 'Consultar la compilación', ''),
'tuguguel_proyectos': ('32', 'Listar los proyectos creados', ''),
# Cap. 33 medir
'uso_herramientas': ('33', 'Ver qué herramientas se usan de verdad', 'Origen de esta tabla'),
'diagnostico': ('33', 'Diagnosticar MiGuguel en una sola llamada', ''),
'perfil': ('33', 'Ver dónde se va el tiempo', ''),
# Herramientas añadidas después de la versión 168 del mapa.
'incorporacion': ('8', 'Entrar en un proyecto que no conoces: tamaño, por dónde empezar y capas', 'Primera llamada al abrir un proyecto ajeno'),
'pureza_rutinas': ('13', 'Saber qué rutinas se pueden probar o reutilizar sin efectos', ''),
'auditoria_mcp': ('25', 'Ver qué herramientas se llamaron, cuándo, con qué resultado y cuánto tardaron', ''),
'explicar_rutina': ('7', 'Entender una rutina ajena en lenguaje llano, sin leer todo el archivo', 'Requiere SemanticaActiva y un modelo de chat'),
'secretos': ('20', 'Encontrar claves y contraseñas escritas en el código antes de compartirlo', ''),
# Añadidas el 2026-11-20 (las 33 que el mapa no conocía). El caso real solo lleva cifras medidas.
'ayuda_herramienta': ('7', 'Saber los parámetros y el riesgo de una herramienta que no tienes cargada', ''),
'usar': ('7', 'Llamar a cualquier herramienta aunque el cliente solo vea las esenciales', ''),
'perfil_de_trabajo': ('7', 'Saber qué herramientas usar, y en qué orden, para la tarea de ahora', ''),
'pastree_referencias': ('5', 'Ver los usos reales de un símbolo cuando el nombre es ambiguo', 'TFabricaConexiones.BloquearLectura: 145 referencias, las mismas que Atlas'),
'pastree_consultar': ('10', 'Ver llamadores, llamados, miembros o el esquema de una unidad con el analizador de pastree', ''),
'donde_va_esto': ('12', 'Decidir en qué capa y junto a qué unidades va el código nuevo', 'Acierta la capa 9 de 18 en las reservas escritas por una persona (8 antes del vocabulario de capa)'),
'plan_de_cambio': ('12', 'Convertir una tarea en texto en las unidades a tocar, en orden, con sus pruebas y riesgos', 'Sobre 8 commits reales incluye de media el 75 % de las unidades tocadas'),
'perfiles_afectados': ('12', 'Saber si un cambio rompe el perfil básico además del completo', ''),
'verificar_afirmacion': ('12', 'Comprobar con citas una frase sobre el código antes de fiarte de ella', ''),
'pastree_impacto': ('12', 'Ver qué alcanza un cambio por llamadores reales, antes de editar o con el diff', ''),
'pastree_renombrar': ('12', 'Planear un renombrado exacto, posición a posición, sin escribir nada', 'En seco: 147 ediciones en 53 archivos, igual que Atlas'),
'pruebas_de': ('13', 'Ejecutar solo las pruebas de una unidad en segundos', ''),
'fugas_de': ('13', 'Encontrar qué prueba deja memoria sin liberar', ''),
'compilar_unidad': ('14', 'Compilar una sola unidad y ver sus avisos sin tocar el ejecutable en marcha', ''),
'diff_semantico': ('14', 'Ver el cambio por rutinas (nuevas, quitadas, renombradas) y no por líneas', ''),
'cobertura_de_cambio': ('14', 'Saber qué rutinas tocadas no nombra ninguna prueba', ''),
'refactor_seguro': ('14', 'Renombrar un símbolo privado de una unidad y verificar que compila y pasa las pruebas', ''),
'atlas_revisar': ('18', 'Encontrar usos sobrantes en los uses en segundos, en vez de compilar unidad a unidad', 'unused-uses: 43 de 43 confirmados por el compilador; 329 quitados en MiGuguel'),
'auditar_sesion': ('25', 'Revisar al cerrar qué cambió un agente sin consultar antes o sin comprobar después', ''),
'mensaje_de_commit': ('28', 'Un borrador del mensaje de commit a partir de los cambios', 'Requiere SemanticaActiva y un modelo de chat'),
'copia_aislada': ('30', 'Probar en vivo con un MiGuguel propio sin tocar el servidor del usuario', ''),
'reproducir_llamada': ('30', 'Repetir una llamada MCP guardada y ver si la respuesta cambió', ''),
'estado_de_cambios': ('3', 'Saber si el servidor en marcha está al día con el disco antes de fiarte de él', ''),
'bitacora': ('22', 'Ver qué hicieron los agentes y qué respaldan los hooks', ''),
'registrar_accion': ('22', 'Dejar constancia de un paso con su resultado real', 'En una sesión entera no se usó ni una vez: por eso están los hooks'),
'resultado_pendiente': ('3', 'Recoger el resultado de una herramienta que se pasó de tiempo', ''),
'importar_hallazgos': ('16', 'Traer al índice los avisos de otra herramienta (SARIF)', ''),
'por_que_lento': ('33', 'Saber qué coincidió con una petición lenta: bloqueos, consultas o pasos', ''),
}
M = {k: v for k, v in M.items() if v}

falta = sorted(set(herr) - set(M))
sobra = sorted(set(M) - set(herr))

def clave(n):
    c = M[n][0]
    return (int(c), n)

filas = []
for n in sorted(M, key=clave):
    if n not in herr:
        continue
    cap, prob, caso = M[n]
    u = uso.get(n, 0)
    filas.append((cap, n, prob, u, caso))

por_cap = collections.OrderedDict()
for f in filas:
    por_cap.setdefault(f[0], []).append(f)

sin_uso = [f for f in filas if f[3] == 0]
sin_caso = [f for f in filas if not f[4]]

out = []
out.append('# Inventario de herramientas para el libro (fase 0)\n')
out.append('Generado cruzando `docs/HERRAMIENTAS_MCP.md` (%d herramientas), el uso medido con `uso_herramientas` y el mapa de capítulos de `archivo/hojas-de-ruta/HOJA_DE_RUTA_LIBRO_2026-11-10.md`. La columna «Problema» es el material de partida de la primera pregunta de cada ficha; «Caso real» está vacía donde todavía hay que ejecutar la herramienta y encontrar uno.\n' % len(herr))
out.append('## Resumen\n')
out.append('- Herramientas: **%d**; asignadas a capítulo: **%d**.' % (len(herr), len(filas)))
out.append('- Con uso medido: **%d**; sin ningún uso: **%d**.' % (len(filas) - len(sin_uso), len(sin_uso)))
out.append('- Con caso real ya conocido: **%d**; sin caso real todavía: **%d**.' % (len(filas) - len(sin_caso), len(sin_caso)))
if falta:
    out.append('- Sin asignar: ' + ', '.join('`%s`' % x for x in falta))
if sobra:
    out.append('- En el mapa pero no en la documentación: ' + ', '.join('`%s`' % x for x in sobra))
out.append('\n| Cap. | Herramientas | Con uso | Sin uso |')
out.append('|---|---|---|---|')
for cap, fs in por_cap.items():
    out.append('| %s | %d | %d | %d |' % (cap, len(fs), sum(1 for f in fs if f[3]), sum(1 for f in fs if not f[3])))
out.append('\n## Tabla por capítulo\n')
for cap, fs in por_cap.items():
    out.append('### Capítulo %s\n' % cap)
    out.append('| Herramienta | Problema que resuelve | Usos | Caso real |')
    out.append('|---|---|---|---|')
    for _, n, prob, u, caso in fs:
        out.append('| `%s` | %s | %s | %s |' % (n, prob, u if u else '0', caso))
    out.append('')
out.append('## Herramientas sin ningún uso medido\n')
out.append('Candidatas a explicarse con cuidado en el libro, o a retirarse si no se les encuentra un caso.\n')
out.append(', '.join('`%s`' % f[1] for f in sin_uso) + '\n')

dest = os.path.join(RAIZ, 'docs', 'libro', 'apoyo')
os.makedirs(dest, exist_ok=True)
open(os.path.join(dest, 'inventario.md'), 'w', encoding='utf-8', newline='\n').write('\n'.join(out))
print(len(herr), len(filas), 'sin usar', len(sin_uso), 'sin caso', len(sin_caso))
print('falta:', falta)
print('sobra:', sobra)
