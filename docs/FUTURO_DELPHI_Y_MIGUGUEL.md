# El futuro de Delphi y el de MiGuguel

Escrito el 2026-12-29. Compara lo que Embarcadero dice que hará con RAD Studio con lo que MiGuguel ya hace, y saca de ahí qué conviene hacer y qué no. Es un análisis; de lo que propone, el mismo día se hicieron las ideas 1 y 4.

**De dónde sale**

- **El artículo:** [The Future of RAD Studio](https://blogs.embarcadero.com/the-future-of-rad-studio/), de Ben Schwenk, director general de Embarcadero, del 28 de diciembre de 2026.
- **El comentario:** un texto local con el análisis que hizo una IA de ese artículo. Coincide con el original en lo importante, pero añade deducciones propias. Aquí se separan (apartado 2).
- **Kai hoy:** [el anuncio de mayo de 2026](https://blogs.embarcadero.com/kai-for-rad-studio-is-now-available/). Hay versiones posteriores que no se han mirado, así que puede hacer más de lo que se dice aquí.
- **MiGuguel:** su código, su hoja de ruta y sus medidas. No se ha probado Kai ni nada de lo anunciado.

## 1. Sinopsis

Embarcadero quiere que Delphi se pueda usar sin abrir el IDE, por una persona o por un agente. Anuncia tres cosas:

1. **Las herramientas de Delphi sueltas:** compiladores, bibliotecas y construcción sin instalar el IDE. En desarrollo.
2. **Un analizador de Delphi nuevo**, para programas de millones de líneas. En desarrollo. Los agentes también podrán consultarlo, pero eso está solo planeado.
3. **Kai fuera del IDE:** repartir tareas entre varios agentes, seguirlos y revisar su trabajo. Es una visión.

No hay fechas, versiones ni precios, y el artículo avisa de que puede que nada de eso llegue a publicarse.

**Qué supone para MiGuguel:**

- **Pierde valor buscar usos y navegar por el código.** Si el analizador oficial llega y es bueno, lo hará mejor. MiGuguel ya sabe que ese es su punto débil.
- **Gana valor contar qué se hizo, por qué y si es de fiar.** Con más agentes trabajando a la vez, hace más falta. Es justo la meta de MiGuguel desde el 2026-12-22.
- **El competidor de verdad sería Kai, no el analizador.** Su revisión de cambios apunta al mismo sitio que los encargos de MiGuguel.

**Recomendación:** no parar nada, no escribir un analizador propio y preparar MiGuguel para usar el oficial si llega.

## 2. Qué dice el artículo y qué no

| Tema | Lo que dice | Estado |
|---|---|---|
| Herramientas sin el IDE | Compiladores de Delphi y C++Builder, bibliotecas y construcción. Que compilar y probar desde la consola o con Claude Code o Codex sea tan fácil como desde RAD Studio | En desarrollo |
| Compilación limpia | Un entorno limpio para cada *pull request*, sin RAD Studio en el servidor | Objetivo |
| Analizador nuevo | «Avances significativos», y «aún queda trabajo». Admite quejas sobre la fiabilidad de Code Insight en programas grandes | En desarrollo |
| Análisis para los agentes | El mismo conocimiento del código, por las herramientas nuevas. Su ejemplo: encontrar todas las llamadas a un método antes de cambiar su firma | Planeado |
| Kai independiente | Encargar a varios agentes, seguirlos, corregirlos y revisar el cambio junto al informe original, la compilación y las pruebas | Visión |
| Usar otro agente | Las herramientas se podrán usar sin Kai | En diseño |
| El IDE | Sigue, y se seguirá mejorando | Compromiso de palabra |

**No dice nada de** MCP, LSP, Linux, gestor de paquetes, VCL ni FireMonkey, ni de cambios en el lenguaje.

**Lo que añade el comentario y el artículo no promete:** resolver sobrecargas, analizar el impacto de un cambio y renombrar con seguridad desde un agente. Es razonable esperarlo de un buen analizador, pero es una deducción.

## 3. Comparación

| Capacidad | Embarcadero | MiGuguel hoy | Quién queda mejor si cumplen |
|---|---|---|---|
| Usos exactos de un símbolo | Analizador nuevo | Por nombres y con parte de los tipos: 90 % de precisión si se da la clase, 12 % si no. Exacto con el plugin pastree (100 % en 27 símbolos) | Embarcadero, o pastree |
| Funcionar en programas muy grandes | Lo da como objetivo | Lo hace: indexa millones de referencias, aunque no lo resuelva todo | Por ver |
| Código que no compila, o sin proyecto | No lo menciona | Sí: indexa carpetas | MiGuguel |
| Otros lenguajes | C++ | Python, JavaScript, TypeScript, C# y ActionScript 3 | Distinto |
| Buscar en todos los proyectos a la vez | No lo menciona | Sí | MiGuguel |
| Compilar sin el IDE | Herramientas sueltas | No abre el IDE, pero necesita RAD Studio instalado | Embarcadero |
| Escribir código con un agente | Kai | No es su trabajo | Kai, Claude Code, Codex |
| Repartir tareas entre agentes | Kai, visión | Un buzón entre sesiones; no reparte ni dirige | Kai |
| Revisar un cambio con su petición, su compilación y sus pruebas | Kai, visión | Hecho: `/encargos`, «Lo que dijo y lo que se vio» y «¿Me lo creo?» | MiGuguel va por delante |
| Saber meses después por qué está así una línea | No lo menciona | Hecho: visor y extensión de Delphi | MiGuguel |
| Frenar lo difícil de deshacer | No lo menciona | Freno para `git push` y similares | MiGuguel |
| Todo en tu máquina | Kai admite modelos locales y dice no pasar por sus servidores | Sí, sin IA de fábrica | Parecidos |
| Coste | Kai va por suscripción anual, aparte de la de RAD Studio | Gratis para uso no comercial | — |

«No lo menciona» se refiere al artículo y al anuncio de Kai. No prueba que no lo tengan o no lo piensen hacer.

## 4. Qué ideas aportan

### Lo que MiGuguel ya tenía

- Mirar las llamadas antes de cambiar una firma: `antes_de_cambiar`, `impact` y `find_usages`.
- Comparar lo que dice el agente con la compilación y las pruebas que se vieron.
- Trabajar igual con Claude Code y con Codex, y también sin MCP (`mg.exe`).

### Lo que sí es nuevo

| # | Idea | Para qué | Esfuerzo |
|---|---|---|---|
| 1 | **Comprobar lo confirmado, no lo que hay en la carpeta. Hecha: `tools\comprobar-commit.ps1`.** Sacar el commit a una carpeta limpia y compilar y probar allí | `comprobar-todo.ps1` usa la carpeta de trabajo: un archivo nuevo sin añadir a Git pasa la prueba aquí y falla en otro equipo. `comparar-paginas.ps1` ya compila así una versión, y sirve de base | S o M |
| 2 | **Lo que pedí, punto por punto.** En el encargo, la persona apunta qué tenía que cumplirse y marca qué se cumple | Hoy solo hay «Revisado». Permitiría decir «aceptado», «a medias» o «rechazado, y por qué» | M |
| 3 | **Encargos en paralelo.** Ver qué agentes trabajan ahora y si dos tocan el mismo archivo | Es la parte útil de dirigir varios agentes: avisar a la persona, sin mandar a nadie | M |
| 4 | **Un solo sitio para decir dónde está el compilador. Hecha** | `construir.cmd` y los guiones aceptan la variable `BDS`, y TuGuguel, que llevaba fija la ruta de Delphi 13, ahora también. Con las herramientas sueltas la ruta será otra | S |
| 5 | **El analizador oficial como otro motor de `find_usages`** | Ya se elige entre `nativo` y `pastree`; sería el tercero. No se puede empezar hasta que exista | M, cuando salga |
| 6 | **Comprobar si lo hecho desde Kai queda en los encargos** | Kai admite agentes externos por ACP, según el artículo. Si lanza Claude Code o Codex, quizá funcionen los mismos hooks. Sin probar; necesita Kai | S para probar |

### Lo que no conviene copiar

- **Un analizador completo de Delphi.** Es caro, pastree ya cubre la parte exacta y ahora el fabricante hace el suyo.
- **Un entorno para dirigir agentes.** Ya existen varios, y MiGuguel informa a la persona; no manda a los agentes.

## 5. Qué futuro tiene MiGuguel en los planes de Delphi

En los planes de Embarcadero, ninguno: el artículo no habla de herramientas de terceros. La pregunta útil es qué sitio le queda si esos planes se cumplen.

| Si pasa esto | MiGuguel... |
|---|---|
| **No llega nada, o tarda años** | Sigue igual. pastree cubre los usos exactos |
| **Llegan las herramientas sueltas** | Sale ganando: más fácil de compilar y probar en un equipo sin el IDE |
| **Llega el analizador y se puede consultar desde fuera** | Pierde peso su análisis de Pascal y gana una fuente mejor. Pasa a guardar, cruzar y explicar |
| **Llega el analizador, pero solo dentro de Kai o del IDE** | Sigue haciendo falta para consultar desde fuera, con pastree |
| **Kai independiente revisa bien los cambios** | Compite con los encargos para quien pague Kai. A MiGuguel le quedan la historia larga, varios agentes y varios proyectos |

**Lo que queda en pie en todos los casos:**

1. **La memoria.** Qué se pidió, qué se hizo y por qué, aunque se cambie de agente o de herramienta.
2. **Ser independiente.** Quien vende el agente no es quien mejor puede decir si el agente acertó.
3. **El código antiguo.** Carpetas sin proyecto, versiones viejas y programas que ya no compilan.
4. **Verlo todo junto.** Todos los proyectos a la vez, con la historia de cada uno.

**Lo que hay que admitir:** en las medidas de noviembre, dentro de este repositorio, los agentes no llamaron a MiGuguel ni una vez en las dos tandas y acertaron igual con Grep. La búsqueda para agentes ya valía poco aquí antes de este anuncio. El anuncio no cambia el rumbo: lo confirma.

## 6. Qué haría y en qué orden

1. **Hecha:** la idea 4 (la ruta del compilador), pequeña y útil pase lo que pase.
2. **Hecha:** la idea 1 (comprobar lo confirmado), que sirve hoy sin esperar a Embarcadero.
3. **Si se usan los encargos a diario:** la idea 2, y luego la 3.
4. **Cuando se pueda probar el analizador:** medirlo antes de integrarlo, con el banco de `medir-analizadores` (27 símbolos, con la respuesta sacada del compilador). Si no iguala el 100 % de pastree, no entra.
5. **No hacer:** más trabajo en el análisis de tipos propio, salvo para arreglar fallos.

## 7. Qué vigilar

- La primera versión de prueba de las herramientas sueltas, y si se pueden usar con la licencia que ya se tiene.
- Si el analizador se consulta por MCP, por LSP, por consola o solo desde Kai. Es lo que decide el apartado 5.
- Si necesita un proyecto que compile. De eso depende que sirva para código antiguo.
- Qué guarda Kai de cada tarea, y si deja sacarlo.

---

Copyright: Antonio Alcazar Ruiz 2026
