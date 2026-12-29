# Conclusiones: qué puede hacer MiGuguel por Claude y Codex (2026-12-22)

¿Se puede mejorar la ayuda de MiGuguel a un agente? ¿Qué límites tiene hacerlo por MCP? ¿Qué conviene, qué no y qué futuro tiene una herramienta así? Este documento responde con las medidas que hay. Lo que es opinión o hipótesis lo dice.

> **Aviso, el mismo día.** Este documento juzga MiGuguel por lo que ayuda al agente. Su autor aclaró después que ese no es el fin: es informar a la persona de lo hecho y de su porqué. Las medidas y los límites del MCP siguen valiendo; las prioridades, no. Las sustituye `PROPUESTA_CONTROL_PARA_PERSONAS.md`.

## 1. Respuesta corta

**Sí se puede mejorar, pero no con más herramientas de búsqueda.** En un repositorio que cabe en Grep, un agente actual ya encuentra lo que necesita. MiGuguel compite ahí con algo gratuito, exacto y que el modelo conoce mejor.

MiGuguel puede aportar en tres sitios:

1. **Lo que el agente no puede ver:** formularios binarios, código antiguo, varios proyectos a la vez.
2. **Lo que el agente no debería dar por bueno sin comprobar:** si compila, qué pruebas afecta, si algo está muerto de verdad.
3. **Lo que tiene que pasar siempre, se acuerde o no el agente:** BOM, archivos protegidos, bitácora.

De los tres, solo del tercero hay prueba directa. El primero tiene un indicio a favor (una tarea). El segundo es una hipótesis razonable sin medir. **Lo siguiente es medir esos dos, no construir más.**

El cambio de fondo es de papel: de *biblioteca que el agente consulta si se acuerda* a *comprobador que actúa en el momento justo*.

## 2. Lo que sabemos y lo que no

| Hecho | Dato | Qué indica |
|---|---|---|
| Los agentes no llaman a MiGuguel dentro de este repositorio | 0 de 54 sesiones con el MCP disponible en noviembre y 0 de 20 el 2026-12-22, sin hooks | No es un problema de tener pocas herramientas |
| Los hooks actuales apenas lo cambian | 2 sesiones de 20, con los mismos aciertos | Tampoco es solo falta de aviso |
| Sin MiGuguel ya aciertan | 27 respuestas buenas de 27 en las tareas sobre este repositorio | Aquí no queda margen que ganar |
| Donde Grep no ve, sí ayudó | `.dfm` binario de Programa: falló sin MCP y acertó la sesión que usó `search_code` | Buen indicio, pero es una sola tarea |
| El uso se concentra | 4 herramientas suman 1147 de 1850 llamadas (62 %); 47 no se han usado nunca | Hay mucha más superficie que uso |
| El uso real cae | Claude Code: 133 llamadas la semana del 2 de noviembre y 14 la del 21 de diciembre, aún sin terminar | Incluye pruebas: el uso espontáneo es menor |
| Codex casi no lo usa | 20 llamadas en siete semanas | De Codex no se puede concluir nada |

**Una prueba más, de la sesión que escribe esto.** Las instrucciones del servidor piden anotar cada paso con `registrar_accion`. En toda la sesión no se hizo ni una vez. El hook de la bitácora, desde que se activó, anotó los comandos sin que nadie se acordara. La misma tarea, el mismo agente y el mismo día: la instrucción no funcionó y el mecanismo automático sí.

**Lo que no sabemos:**

- Si MiGuguel ayuda al **editar**. Todas las tareas del banco son preguntas; ninguna cambia código. Es el hueco más grande.
- Si ayuda en código ajeno, antiguo o muy grande, que es para lo que mejor encaja.
- Cómo se comporta Codex. Y todo lo medido es con Sonnet: otro modelo puede usarlo de otra forma.

## 3. Los límites de mejorar a un agente por MCP

Unos vienen de cómo funciona el protocolo y otros son nuestros. Conviene no confundirlos.

### Los que no podemos quitar

1. **Decide el modelo.** Un servidor MCP ofrece, no obliga. Se puede mejorar la descripción, no garantizar la llamada.
2. **No lo hace más inteligente.** Le da datos y acciones. Si el fallo es de razonamiento, un dato más no lo arregla; si le faltaba un dato, sí.
3. **Compite con herramientas conocidas.** El agente domina Grep, Read y la consola. Una herramienta nueva tiene que ser claramente mejor, no solo algo mejor.
4. **El servidor no ve la conversación.** Recibe unos argumentos, no la intención. Por eso las herramientas que «aconsejan» se quedan en genéricas: no saben qué está intentando hacer el agente.
5. **Cada cliente es distinto.** Claude Code y Codex no tratan igual las instrucciones, los hooks ni los avisos. Lo que dependa de un detalle de uno se rompe en el otro o en la versión siguiente.

### Los que se pueden reducir

6. **Contexto.** Todo lo anunciado ocupa sitio. Medido: las 169 herramientas costaban un 20 % más de tokens de entrada; las esenciales, un 2,5 %. Resuelto en su mayor parte.
7. **Un paso de más.** Con la carga diferida, el agente ve el nombre y tiene que pedir el esquema antes de llamar. Grep no tiene ese peaje.
8. **Datos atrasados.** El índice va por detrás del disco mientras se edita, justo cuando el agente más pregunta. Un dato atrasado es peor que ninguno, porque parece bueno.
9. **Confianza.** Si el agente tiene que comprobar la respuesta con Grep, ha pagado dos veces. Una herramienta con un 12 % de precisión, como `find_usages` antes de filtrar por clase, enseña a no usarla.

## 4. Una regla para decidir

Una herramienta merece estar delante del agente si responde que sí a las cuatro:

1. **¿Le da algo que no puede conseguir con Grep, Read o la consola en uno o dos pasos?**
2. **¿Se puede fiar sin comprobarlo?** O es exacta, o dice claramente dónde no llega.
3. **¿Llega cuando hace falta?** Si depende de que se acuerde, contar con que no pasará.
4. **¿Se puede medir que ayuda?** Con aciertos, pasos o errores evitados, no con llamadas.

Ejemplos con lo que ya hay:

| Pieza | 1 | 2 | 3 | Conclusión |
|---|---|---|---|---|
| Aviso de BOM (hook) | Sí | Sí | Sí | El modelo a seguir |
| Bitácora por hook | Sí | Sí | Sí | Bien. `registrar_accion` es solo un complemento |
| `search_code` sobre `.dfm` binarios | Sí | Sí | A medias | Reforzar el momento |
| pastree (referencias y renombrado) | Sí | Sí | No | Útil para cambios grandes; falta llevarlo a su momento |
| `compilar_unidad`, `pruebas_de` | En parte | Sí | No | Medir como hook: la consola también compila |
| `search_code` en este repositorio | No | Sí | — | Compite con Grep y pierde |
| `donde_va_esto` | Sí | No (9 de 18) | No | No ofrecerlo al agente como consejo |

## 5. Lo que está mal y tiene arreglo

Por orden de lo que haría antes. El efecto en el agente está sin medir, salvo donde se dice.

### 5.1. Las reglas del proyecto pesan demasiado

`CLAUDE.md` incluye `AGENTS.md`: juntos son unos 50 000 caracteres, entre 12 000 y 15 000 tokens (estimado), en cada sesión y antes de la primera pregunta. **Es más que las 23 herramientas esenciales con sus esquemas (34 169 caracteres).** Hemos cuidado el coste del MCP y no el de casa.

Con Codex hay además un riesgo concreto. Su documentación dice que deja de añadir instrucciones al llegar a 32 KiB (32 768 bytes) y `AGENTS.md` ocupa 31 055. Quedan 1 713 bytes, y ahí cuentan también las instrucciones globales que tenga el usuario. Unas pocas reglas más y Codex podría dejar de leer parte.

- **Arreglo:** dejar en `AGENTS.md` lo que evita errores graves (unos 10 000 caracteres) y pasar el resto a las skills y documentos que ya existen.
- **De paso:** `AGENTS.md` empieza con el BOM repetido, desde el commit `16d47a1`. No se ha visto que cause un fallo, pero sobra.

### 5.2. Las instrucciones del servidor no empiezan por lo importante

Son 2119 caracteres. La documentación de Codex recomienda que los 512 primeros se entiendan solos, porque son los que pesan al decidir cómo usar el servidor. Los nuestros se gastan en `search_code`, `catalogo` y `perfil_de_trabajo`. No dicen **cuándo MiGuguel es mejor que Grep**, que es lo único que el agente necesita saber. Más de un tercio del texto explica cómo coordinarse por el buzón, algo que casi ninguna sesión hace.

- **Arreglo:** empezar por algo como «Usa Grep para buscar texto en el repositorio abierto. Usa MiGuguel para formularios binarios, código de otras carpetas, usos de un método con homónimos y para compilar y probar lo que cambies». El buzón, solo en la respuesta de `registrar_sesion`.
- Decirle cuándo **no** usarlo le da más motivo para creer el resto.

### 5.3. Los hooks son lentos y solo sirven a Claude

Cada uno arranca un PowerShell; en el banco sumaron unos 2,7 s por sesión. Los dos clientes admiten ya, según su documentación, hooks que llaman directamente a una herramienta MCP (`mcp_tool`), y Codex tiene los mismos momentos básicos: inicio, antes y después de una herramienta, y parada.

- **Arreglo:** pasar la lógica de `hook-grep.ps1` a MiGuguel, en Delphi y con pruebas, y que el hook solo la llame. Una sola pieza para los dos clientes.
- **Cuidado:** empezar por un solo hook. Hay que comprobar que el aviso llega al agente por esa vía y que, con el servidor apagado, no molesta. El bloqueo de `MiGuguel.ini` debe seguir siendo un script: una protección no puede depender de que el servidor esté en marcha.

### 5.4. El contexto inicial cuenta lo que no hace falta

Hoy da quince clases con su número de usos, cinco parejas de archivos y «Decisiones recientes: ninguna registrada todavía». El proyecto está lleno de decisiones, pero en los documentos y en git, no donde mira la herramienta. Saber que `TFabricaConexiones` tiene 1983 usos no ayuda a hacer nada.

- **Arreglo:** diez líneas con lo que no se deduce del código: estado de git, qué se probó y falló (`EXPERIMENTOS_FALLIDOS.md`), qué no tocar. Si no hay nada útil, callar.

### 5.5. El índice puede ir por detrás sin decirlo

- **Arreglo:** al responder, comparar la fecha de los archivos que se nombran con la del índice, y releer del disco los cambiados o avisar. `hook-grep` ya comprueba en disco; debería hacerlo la herramienta. Es condición para que el agente pueda fiarse.

### 5.6. Medimos lo fácil

El banco pregunta cosas que Grep resuelve. No puede enseñar una mejora aunque la haya.

- **Arreglo:** dos bancos nuevos, en el apartado 8. Van antes que cualquier función nueva.

## 6. Lo que conviene explorar

1. **Comprobar después de cambiar.** Al terminar una tanda de ediciones, compilar y pasar solo las pruebas afectadas, y devolver nada más que los errores nuevos. Encaja con el punto fuerte de un agente: corregir cuando se le dice exactamente qué falla. *Hipótesis:* el agente ya sabe lanzar `construir.cmd`; la ganancia estaría en no olvidarlo y en una salida corta. Al parar, no tras cada edición: a medio cambio, no compilar es normal.
2. **Delphi antiguo y ajeno.** `.dfm` binarios, codificaciones viejas, miles de unidades, copias entre proyectos. Es lo que las herramientas generales tratan peor y donde MiGuguel ya tiene trabajo hecho. **Es su mejor hueco.**
3. **Exactitud prestada.** pastree acertó el 100 % en la medida. Mejor llevar su respuesta al momento del renombrado que escribir otro analizador.
4. **LSP en lugar de MCP para navegar.** Claude Code tiene una herramienta de LSP. Si un servidor LSP de Delphi (DelphiLSP o el de Atlas) funciona con ella, «ir a la definición» y «referencias» llegarían por una vía propia del cliente. Está sin probar, y si sale bien haría innecesaria parte de MiGuguel. Hay que mirarlo por eso mismo.

## 7. Lo que no es buena idea

| Idea | Por qué no |
|---|---|
| Añadir herramientas para que se use más | 47 siguen sin estrenar. El problema no es ese |
| Prohibir Grep u obligar a pasar por MiGuguel | Grep es exacto aquí. Subiría el uso y empeoraría el trabajo |
| Cambiar en silencio lo que devuelve Grep | Claude Code permite sustituir la salida de una herramienta. Si el agente no sabe qué está leyendo, no puede razonar bien. Añadir, sí; sustituir, no |
| Tener todas las herramientas siempre cargadas | Es volver al 20 % de sobrecoste. Probarlo con dos o tres, como mucho, y midiendo |
| Que un modelo pequeño redacte o juzgue para uno grande | El grande lee el código mejor. Tiene sentido para trabajo sin conexión o para la persona, no como consejero |
| Consejos con acierto de cara o cruz | Una sugerencia mala gasta contexto y resta crédito a las buenas |
| Más avisos de hooks | Que `hook-grep` calle casi siempre es una virtud. Si habla sin necesidad, se le deja de hacer caso |
| Una memoria propia para el agente | Claude y Codex traen la suya. Dos memorias acaban contradiciéndose. Las decisiones del proyecto, en el repositorio |
| Usar el número de llamadas como meta | Se puede subir sin ayudar a nadie. La meta es acertar más o tardar menos |

**Congelar, sin borrar:** A2A, tareas entre parejas y las herramientas que nadie usa. (Aquí figuraba también GuGu-LLM, por error: su fin es registrar diálogos, no que los agentes hablen mejor, y no se puede juzgar por sus llamadas.) Ya se decidió no retirarlas ni fusionarlas, y ocultas no cuestan contexto. Pero sí cuestan pruebas y traducciones, así que no deberían crecer hasta que alguien las necesite. Si dentro de unos meses siguen igual, merece la pena revisar esa decisión.

## 8. Qué haría, y cuándo pararía

| Paso | Qué | Seguir si | Parar si |
|---|---|---|---|
| 1 | Acortar `AGENTS.md` y reescribir las instrucciones del servidor (5.1 y 5.2) | Mismos aciertos con menos tokens | Aparecen errores que las reglas evitaban: se recupera esa regla |
| 2 | **Banco de código antiguo:** proyecto pequeño con `.dfm` binarios, mayúsculas distintas y homónimos; sin MCP, esenciales y hooks | Con MiGuguel acierta claramente más | No hay diferencia: MiGuguel queda como herramienta para personas |
| 3 | **Banco de edición:** cambios con una prueba que dice si están bien, con y sin comprobación automática | Menos cambios rotos al terminar, o menos pasos | El agente ya compila por su cuenta y da igual |
| 4 | Un hook `mcp_tool` en Claude y en Codex (5.3) | Llega el aviso y tarda décimas | Es frágil entre versiones: se queda el PowerShell |
| 5 | Probar un LSP de Delphi en Claude Code | Da referencias exactas | No arranca o necesita el IDE abierto |

El 1 es barato y sirve aunque lo demás salga mal. **El 2 y el 3 deciden el resto.** El 4 y el 5 no deberían empezar antes de tener esas respuestas.

Los criterios se fijan antes de medir y las tareas no se retocan para que salga bien, como ya pide `EXPERIMENTOS_FALLIDOS.md`.

## 9. Qué futuro tienen las herramientas como MiGuguel

Esto es opinión.

- **Pierde valor buscar y resumir código.** Los modelos leen más, más barato y con mejor criterio. Un índice de texto para un repositorio pequeño ya no se justifica por el agente.
- **Gana valor comprobar.** Cuanto más código escriban los agentes, más falta hace algo que no opine: que compile, pruebe, mida y diga «esto no». No lo sustituye un modelo mejor, porque su utilidad es precisamente no ser un modelo.
- **Gana valor la constancia.** Qué hizo cada agente, qué dijo y qué se observó. La bitácora va por ahí, y le sirve a la persona, no al agente.
- **Aguanta lo especializado.** Delphi no es la prioridad de nadie grande. Código de veinte años, formularios binarios y componentes sin documentar seguirán necesitando a alguien que los entienda.
- **El MCP será una tubería, no el producto.** Hoy es MCP, hooks o LSP; mañana, otra cosa. Conviene que lo valioso viva en el núcleo de Delphi y que cada puerta sea fina.

**Y hay un futuro que no depende de los agentes.** MiGuguel tiene un usuario claro: la persona que mira el mapa, las relaciones, el código muerto o la bitácora en el navegador. Para ella, un grafo o un informe valen mucho aunque a un agente no le digan nada. Son dos productos con reglas distintas, y mezclarlos ha llevado a poner como herramienta MCP casi todo lo que era una buena página web.

## 10. Hasta dónde llega este análisis

- **Pocas medidas y fáciles:** un repositorio, un modelo, preguntas de solo lectura y entre una y tres repeticiones.
- **Codex está sin medir.** Lo que se dice de él sale de su documentación.
- **La documentación de los clientes** (Claude Code y Codex, consultada el 2026-12-22) se leyó en gran parte a través de resúmenes. Antes de programar sobre `mcp_tool` o los límites de tamaño hay que probarlo.
- **Lo escribe Claude**, que es juez y parte: un agente puede infravalorar una ayuda que no usa. Por eso el apartado 8 pone números, y no esta opinión, a decidir.

**En una frase:** MiGuguel no debe ayudar al agente a buscar mejor, sino a ver lo que no ve y a no equivocarse sin enterarse. Si los dos bancos no lo confirman, sigue siendo una buena herramienta para personas, y no pasa nada por reconocerlo.

---

Copyright: Antonio Alcazar Ruiz 2026
