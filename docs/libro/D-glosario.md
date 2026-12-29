# Apéndice D. Glosario

Los términos, en el sentido que tienen en este libro.

**Aridad.** Número de argumentos que espera una rutina. `aridad_llamadas` avisa de las llamadas que pasan otro número.

**Bitácora.** La lista de lo que hicieron los agentes, acción por acción, con su resultado (`/bitacora`). Capítulo 22.

**BOM.** Marca de tres bytes al principio de un archivo que dice «esto es UTF-8». Sin ella, Delphi lee un `.pas` con acentos como ANSI y los textos salen rotos (`Ã­ndice`).

**Cierre (de dependencias).** Todo lo que hay que llevarse para que una pieza compile: lo que usa, lo que usan esas, y así hasta el final. Lo calcula TuGuguel.

**Confianza (alta, media, baja).** Nota de `muertas_confianza`: cuánto te puedes fiar de que algo no se usa.

**Cerrojo.** El candado que protege la conexión compartida de escritura a la base. `bloqueos` mide quién lo retiene.

**Ciclo.** Dos o más unidades que se usan entre sí (`Clientes` ↔ `Pedidos`). Rompe las capas.

**Declarado / observado.** Lo que el agente dice que hizo, frente a lo que vio un hook. Capítulo 22.

**Embedding / vector.** Lista de números que representa el significado de un trozo de texto; permite buscar «por significado».

**Encargo.** Una petición tuya a un agente, con su respuesta, los archivos que cambiaron y los commits (`/encargos`). Capítulo 22.

**Freno.** Hook que impide unas pocas órdenes sin vuelta atrás, como `git push`. Capítulo 25.

**FTS5.** El motor de búsqueda de texto completo de SQLite. En MiGuguel, cada línea de código es un documento.

**Fragmento.** Trozo de código que se indexa y se vectoriza (con sus trozos de 1200 caracteres y solape).

**GuGu-LLM.** Protocolo opcional de **sobres** para que dos sesiones se pasen mensajes verificables: firmados (`GuguLlm=1`) y, si quieres, cifrados (`GuguLlmCifrado=1`). También guarda copias fijas de encargos. Capítulo 32.

**Gugu-mi.** Protocolo de parejas entre ordenadores con MiGuguel. No confundir con **GuGu-LLM**, que es para mensajes entre sesiones de IA.

**Hook.** Programa que Claude Code o Codex lanzan solos cuando pasa algo (una edición, un comando, el final de una respuesta). Capítulo 21.

**Índice invertido.** Estructura que dice, para cada palabra, en qué sitios aparece; es lo que hace rápida la búsqueda.

**Línea base.** El primer informe de un proyecto; sirve para no empeorarlo.

**MCP.** Protocolo con el que una IA llama a herramientas externas. MiGuguel es un servidor MCP con 171.

**`mg`.** La orden de consola que consulta el índice sin MCP. Capítulo 21.

**Pareja.** Otro ordenador con MiGuguel, emparejado con el tuyo.

**Perfil básico.** Compilación sin ningún grupo opcional.

**Receta.** Informe que montas encadenando herramientas que solo leen; cada vez dice qué ha cambiado (`/recetas`). Capítulo 20.

**Reclamo.** Cartel que dice «estoy editando este archivo»; dura dos horas y no impide nada.

**RRF.** Fusión por rango recíproco: forma de combinar la lista de la búsqueda por palabras y la de significado.

**Sesión.** Una IA (o persona) registrada con `registrar_sesion`, con nombre `<herramienta>-<proyecto>` y token.

**Símbolo.** Una clase, rutina o tipo que el analizador encuentra. La declaración y la definición cuentan como dos.

**Subpalabras.** Las partes de un identificador en CamelCase (`PedidosDeCliente` → pedidos, de, cliente).

**Token (de un modelo).** El trozo de texto con el que cuentan, y cobran, los modelos de IA. Capítulo 22.

**Token (del buzón).** Contraseña de 64 caracteres de una sesión; no se puede volver a pedir.

**Trabajo.** Una carpeta indexada.

**Trigrama.** Grupo de tres caracteres seguidos; permite buscar nombres por trozos.

**Vista previa.** Lo que enseñan las herramientas que escriben antes de hacerlo; se aplica con `confirmar=1`.

**Zombi.** Archivo sin cambios hace mucho, sin pruebas y con rutinas que nadie llama. Página `/zombis`.
