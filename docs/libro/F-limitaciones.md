# Apéndice F. Lo que MiGuguel todavía no hace bien

Un libro que presume de decir la verdad tiene que acabar con esto. Son las limitaciones que aparecen en los capítulos, reunidas.

## Falsas alarmas y huecos conocidos

- **`muertas_confianza` busca por nombre.** Si dos rutinas se llaman igual y solo se usa una, la otra también parece viva. (Cap. 18)
- **`capas` solo conoce las capas de MiGuguel**; para otro proyecto usa `mapa_capas`, que a su vez incluye unidades de la RTL. (Cap. 9)
- **`comprobar_cambio` puede decir «sin hallazgos»** después de romper llamadas: no es un sustituto de `aridad_llamadas`. (Cap. 14)
- **`ejemplos_de_uso` incluye las líneas de declaración**; `find_usages` ya no. (Cap. 5)
- **`tablas_sql` puede ver una «tabla» que no lo es** (la palabra `class`). (Cap. 11)
- **`catalogo` es coincidencia de palabras**, no de significado: en el banco de 30 tareas con que se mide acierta a la primera en 26, y falla cuando el nombre de la herramienta no comparte ninguna palabra con la pregunta. (Cap. 33)
- **Los perfiles de `perfil_de_trabajo` son una opinión sobre el orden**, no una medida: no se ha comprobado que un agente trabaje mejor siguiéndolos. (Cap. 33)
- **No está medido que un agente trabaje mejor con MiGuguel.** En el banco de tareas fáciles acertó lo mismo con él que sin él, y no lo llamó ni una vez. (Cap. 33)

- **`/sentencias-with` dice dónde están, no de quién es cada nombre.** (Cap. 16)
- **Las recetas comparan textos.** Que una línea ya no salga no prueba que se arreglara. (Cap. 20)
- **pastree toma por librería ajena** lo que cuelga del *Library Path* de Delphi. (Cap. 5)
- **Los proyectos traídos de GitHub no se actualizan solos.** (Cap. 7)

## Seguir a los agentes

- **Los hooks no lo ven todo**: un comando en segundo plano se ve empezar, pero no acabar, y Codex no dice cómo terminó cada uno. (Cap. 21)
- **Lo que pasa con MiGuguel parado no se registra después.** (Cap. 22)
- **«Lo que dijo y lo que se vio» solo reconoce frases claras**, en español o en inglés. (Cap. 23)
- **Son coincidencias, no causas**: qué arregló un error, o qué archivo lo provocó, lo decides tú. (Cap. 23)
- **Tus cambios a mano se mezclan** con los del encargo que estuviera en marcha. (Cap. 22, 24)
- **Qué pasaría si se deshace un encargo se ve, pero no se deshace**, y no cuenta lo que Git ignora. (Cap. 22)
- **El freno no mira dentro de los scripts** ni resuelve alias o variables. (Cap. 25)
- **Los tokens de Codex no se cuentan.** (Cap. 22)
- **`/mis-reglas` avisa, no frena.** (Cap. 19)
- **La extensión de Delphi solo es para Delphi 13**, y sin hooks no sabe qué agente cambió un archivo. (Cap. 24)

## Límites de diseño

- **La búsqueda de varias palabras exige la misma línea.** (Cap. 4)
- **La búsqueda por contenido carga todos los ids antes de paginar**, y la semántica carga todos los vectores del ámbito en memoria.
- **Solo se genera un trabajo a la vez**; uno en espera no se puede cancelar hasta que le toque.
- **vec0 no devuelve más de 4096 vecinos.**
- **El `.dproj` está escrito a mano** y MSBuild no lo compila: la compilación verificada es la de `dcc64`.
- **Bajo el depurador del IDE el servidor va más lento** (unos 100 ms por petición).

## Seguridad

- **Las parejas no cifran** y la clave se guarda sin cifrar; solo para red local de confianza. (Cap. 27)
- **El token del buzón viaja en claro** por `127.0.0.1` y no protege frente a un atacante local decidido. (Cap. 26)
- **Los sobres de GuGu-LLM no van cifrados si no lo enciendes** (`GuguLlmCifrado=1`), y no hay rotación de claves. (Cap. 32)
- **GuGu-LLM no tiene no repudio**: la clave es compartida y cualquiera de las dos partes podría fabricar un sobre «del otro». (Cap. 32)
- **La clave de una sesión de GuGu-LLM depende de Windows** (DPAPI): copiar la base a otro usuario o equipo deja las sesiones inservibles. (Cap. 32)
- **Los encargos guardan conversaciones enteras.** Se quitan los secretos con forma conocida, no todo lo privado. (Cap. 25)
- **La copia diaria no va cifrada** y lleva esas conversaciones. (Cap. 25)

## Sin verificar

- **La indexación completa de un proyecto dentro de Docker** no está confirmada: el panel arranca, pero falta esa prueba. (Cap. 27)
- **Las salidas de este libro son de una tienda pequeña inventada**, salvo donde se dice lo contrario; en proyectos de miles de archivos, los tiempos y las cantidades cambian.
