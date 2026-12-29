# Qué herramientas de MiGuguel funcionan con otros lenguajes

Volver al [README](../README.md) · [manual de usuario](MANUAL_USUARIO.md) · [búsqueda y semántica](BUSQUEDA_Y_SEMANTICA.md) · [diseño y datos](DISENO_Y_DATOS.md)

MiGuguel nació para Object Pascal, pero indexa también Python, JavaScript/TypeScript y C#. Este documento explica qué herramientas funcionan en esos lenguajes, cuáles no, y por qué.

Lo que sigue está comprobado **leyendo el código**. No he ejecutado las herramientas contra proyectos reales de Python, JavaScript o C#: si necesitas certeza sobre una herramienta concreta, pruébala con un proyecto tuyo.

## Cómo funciona por dentro

Cada extensión tiene un **analizador** (`TRegistroAnalizadores`, en `src\Parsers\MiGuguel.Parsers.Registro.pas`). El analizador lee el archivo y devuelve cuatro cosas:

1. **Líneas y subpalabras**: el texto indexado, que usan la búsqueda de texto y la semántica.
2. **Símbolos**: unidades, clases, rutinas, propiedades, constantes… cada uno con tipo, padre, firma y líneas.
3. **Referencias**: qué identificador se usa en qué línea (sirve para «quién llama a X»).
4. **Dependencias y miembros de proyecto**: qué archivos importa o usa un archivo.

Las herramientas son consultas SQL sobre esa base de datos. Así que hay una regla simple:

> Si el analizador de un lenguaje no produce algo, la herramienta que lo necesita no encuentra nada. No da error: queda vacía.

Por eso el mismo nombre de herramienta puede funcionar bien en un lenguaje y no devolver nada en otro.

## Qué produce cada analizador

| Extensiones | Analizador | Símbolos | Referencias | Dependencias | Notas |
|---|---|---|---|---|---|
| `pas` | Pascal (`MiGuguel.Parsers.Pascal`) | Sí: unidad, clase, record, interfaz, procedure, function, property, const, type, constructor, destructor | Sí | Sí: cláusulas `uses` (interface e implementation) | Lexer propio con cadenas y comentarios de Pascal |
| `dfm`, `fmx` | Formulario (`MiGuguel.Parsers.Formulario`) | Sí: clase raíz, componentes y manejadores de evento | Sí: eventos | Sí | Solo los de texto; los binarios se descartan |
| `dpr`, `dpk`, `dproj`, `groupproj` | Proyecto (`MiGuguel.Parsers.Proyecto`) | No | No | Sí: unidades del proyecto | Miembros de proyecto, no símbolos |
| `py`, `pyw` | Python (`MiGuguel.Parsers.Python`) | Sí: clase, function, constructor, property, const, unit (módulo) | Sí | Sí: `import` resueltos contra el disco | Sangría para cerrar bloques |
| `js`, `jsx`, `mjs`, `ts`, `tsx` | JavaScript/TypeScript (`MiGuguel.Parsers.JavaScript`) | Sí: function, clase, interfaz, enum, type, namespace, property, const, unit (módulo) | Sí | Sí: `import`, `export ... from`, `require()` e `import()` resueltos contra el disco | Cada archivo es un módulo |
| `cs` | C# (`MiGuguel.Parsers.CSharp`) | Sí: namespace, clase, record, interfaz, enum, function, constructor, destructor, property, const | Sí | Sí: los `using` de nivel superior | La unidad es el namespace |
| `as` | ActionScript 3 (`MiGuguel.Parsers.ActionScript`) | Sí: clase, interfaz, procedure (`:void`), function, constructor, property (`get`/`set`), const, unit (paquete y clase) | Sí | Sí: `import`, `include` y las clases del mismo paquete | |
| `mxml` | MXML de Flex y Royale (`MiGuguel.Parsers.Mxml`) | Sí: clase (el archivo, con la etiqueta raíz de padre), lo de sus `fx:Script` como en `as`, y unit | Sí: también etiquetas, manejadores y enlaces | Sí: lo de `as`, `fx:Script source` y los componentes de un paquete usados como etiqueta | Lo que hay en `fx:Style` no se analiza |
| resto de extensiones | Texto plano (`MiGuguel.Parsers.Texto`) | **No** | No | No | Solo líneas y subpalabras |

Los analizadores de Python, JavaScript, C# y ActionScript son **heurísticos y por líneas**: no compilan el código ni entienden sus tipos. Reconocen declaraciones con patrones de texto y cierran bloques por sangría o por llaves equilibradas. Un código muy poco convencional puede escapar.

## Herramientas que funcionan en varios lenguajes

Estas no dependen de la sintaxis de Pascal. Sirven en cualquier extensión indexada, aunque con más o menos detalle según lo que produzca su analizador.

| Herramienta | Qué hace | En otros lenguajes |
|---|---|---|
| Búsqueda de texto (`search_code`, pestaña Contenido) | Busca palabras y frases en las líneas | Funciona en todos, incluido texto plano |
| Búsqueda por nombre y archivo (`archivo:`, `carpeta:`, `path:`, `ext:`) | Filtra por ruta y extensión | Funciona en todos |
| Búsqueda por símbolo (`sym:`, `tipo:`) | Busca declaraciones por nombre y tipo | Funciona en Pascal, Python, JavaScript y C#. Con texto plano no hay símbolos |
| Quién usa X (`find_usages`, pestaña Usos) | Lista las líneas donde aparece un identificador | Funciona en los cuatro lenguajes con analizador propio: tienen referencias |
| Búsqueda semántica y Preguntar al código | Vectores de fragmentos y respuesta con fuentes | Funciona en todos los que tienen fragmentos. Requiere `SemanticaActiva=1` |
| Resúmenes de unidades (`ResumenesActivos=1`) | El modelo resume cada unidad | Lista de extensiones con resumen: `pas`, `py`, `pyw`, `js`, `jsx`, `mjs`, `ts`, `tsx`, `cs` |
| Duplicados y rutinas difíciles | Compara rutinas (fragmentos con símbolo) | Funciona donde el analizador produce rutinas: Pascal, Python, JavaScript y C# |
| Frescura y cambios de la última indexación | Compara el índice con el disco | Funciona en todos |
| Vigilancia de carpetas y reindexado | Reindexa cuando cambian los archivos | Funciona en todos |

## Herramientas que solo funcionan con `.pas`

Estas filtran por la extensión `pas` en su SQL, así que ignoran Python, JavaScript y C# aunque esté indexado. Lo he comprobado buscando el filtro en el código.

| Herramienta | Por qué es solo de Pascal |
|---|---|
| Hallazgos estáticos (`analizar_hallazgos`, `HallazgosEstaticos`) | Solo recorre `.pas`. Sus detectores son de Pascal: `except` que no registra el error, bloques comentados con `{}` y `(* *)`, llamadas con distinto número de argumentos y `uses` sin usar |
| Hallazgos con modelo (`modo=ia`, `HallazgosIA`) | Solo revisa `.pas` |
| Usos sin usar (`uses` sin usar, `UsesSinUsar`) | Depende de la cláusula `uses` y de las secciones `interface`/`implementation` |
| Aridad de llamadas (`aridad_llamadas`) | Compara llamadas con la firma de la rutina, solo en `.pas` |
| Bloques comentados, excepciones vacías, mezcla de indentación, cadenas heredadas y profundidad de rutinas (`Estilo`) | Filtran por `.pas`. Las excepciones y los bloques comentados usan la sintaxis de Pascal (`except`, `{ }`, `(* *)`) |
| Sin prueba (`sin_prueba`) y constantes repetidas (`Calidad`) | El filtro del SQL es `.pas`, y las pruebas son DUnitX |
| Unidades repetidas, pureza de rutinas, carnet de proyecto, reglas | Filtran por `.pas` (el carnet también mira `py` en la parte de archivos antiguos) |
| Mover unidad (`MoverUnidad`) | Solo acepta `.pas` |
| Codificación BOM (`bom_revisar`, `bom_corregir`) | La regla es de Delphi: los `.pas` con acentos deben guardarse en UTF-8 con BOM para que el compilador no los lea como ANSI |

## Herramientas que no tienen sentido fuera de Delphi

Dependen del compilador, del formato de proyecto o del propio MiGuguel como proyecto Delphi:

| Herramienta | Por qué |
|---|---|
| `comprobar-uses-compilador` y `/usos-compilador` | Compila cada unidad sin una cláusula `uses` con `dcc64` para ver si el compilador la acepta |
| `construir.cmd`, `probar.cmd`, `comprobar-todo.ps1` | Compilan con `dcc64` y ejecutan DUnitX |
| Pruebas de unidad (`pruebas_de_unidad`, `esqueleto_tests`, `cobertura_tests`) | Buscan tests DUnitX (`TestFixture`) |
| TuGuguel (`tuguguel_crear`, `tuguguel_compilar`) | Genera y compila proyectos Delphi |
| Capas (`capas`, `mapa_capas`) | Usa las capas de la arquitectura de MiGuguel: la capa es el segundo segmento del nombre de la unidad (`MiGuguel.Nucleo.X` está en `Nucleo`). Solo tiene sentido en este proyecto |
| Formularios `.dfm`/`.fmx` y proyectos `.dpr`/`.dproj` | Son formatos de Delphi. Los análisis de proyecto (`miembros`, unidades del proyecto) no existen en otros lenguajes |

## Herramientas que funcionan a medias

| Herramienta | Qué pasa |
|---|---|
| Dependencias (`unit_dependencies`, `/dependencias`, grafo) | Todos tienen grafo. En C# es menos preciso: un `using` nombra un namespace, que puede estar repartido en muchos archivos |
| Árbol de clases (`arbol_clases`, `/arbol-clases`) | Lee la clase base de la firma del símbolo: la lista de Pascal (`class(TBase, IIntf)`), `extends`, los dos puntos de C# o los paréntesis de Python. En C# no se distingue una interfaz de una clase: `class Foo : IBar` sale como hija de `IBar` |

## Por qué es así

Hay tres razones:

1. **Pascal tiene reglas propias que los otros lenguajes no tienen.** La cláusula `uses`, la separación entre `interface` e `implementation`, el nombre de unidad igual al del archivo y la necesidad de BOM en los `.pas` son conceptos que solo existen en Delphi. Los detectores escritos sobre ellos no tienen equivalente directo.
2. **Los detectores buscan palabras clave concretas.** Un detector como «except que no registra el error» busca `except`. En C# hay `catch`, y en Python, `except`, con reglas distintas. Adaptarlo significa escribir otra regla, no cambiar un nombre.
3. **Los analizadores de otros lenguajes son más recientes y más simples.** Reconocen lo necesario para la búsqueda, las referencias y el reindexado. No entienden tipos más allá de los que se declaran a la vista.

## Cómo ampliar una herramienta a otro lenguaje

Depende de qué falte:

- **Solo el filtro**: si el detector solo necesita líneas o rutinas, cambia el filtro `LOWER(extension) = 'pas'` por la lista de extensiones que corresponda. Hazlo solo si la regla tiene sentido en ese lenguaje: un detector de `except` vacío no vale para Python sin reescribirlo.
- **Herencia**: el analizador deja en la firma la línea de la declaración, y `TArbolClases.PadreDe` y `THerencia.AgregarTipo` tienen que saber leer su sintaxis.
- **Un lenguaje nuevo**: crea su unidad de analizador, implementa `IAnalizadorArchivo` (`Extensiones` y `Analizar`) y regístralo en `CrearRegistroPorDefecto`. Las reglas de comentarios y cadenas van en `TLexicoCodigo` (`MiGuguel.Parsers.Lexico`).

## Resumen

- **Sí en varios lenguajes**: búsqueda de texto y de nombres, búsqueda por símbolo, quién usa X, búsqueda semántica, Preguntar al código, resúmenes y reindexado.
- **Solo Pascal**: hallazgos estáticos, uses sin usar, aridad, estilo, BOM, pruebas DUnitX, mover unidad y la mayoría de los filtros de calidad.
- **Solo Delphi**: compilador, construir y probar, TuGuguel, formularios y proyectos.
- **A medias**: dependencias de C# (por namespace, no por archivo) y su árbol de clases (no distingue interfaces).

---

Copyright: Antonio Alcazar Ruiz 2026
