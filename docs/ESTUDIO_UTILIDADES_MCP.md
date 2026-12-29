# Estudio: utilidades MCP de MiGuguel para el trabajo con código

Fecha: 2026-10-28. Proyecto medido: `miguguel` (código de MiGuguel, sin `vendor\`), con el servidor en marcha.

## 1. Método

- **Tiempo:** segundos de ida y vuelta de cada llamada MCP (HTTP local), y del equivalente en disco (recorrido de los `.pas` y `.dpr` con expresiones regulares).
- **Tokens:** aproximación de 4 caracteres por token sobre la salida de cada herramienta. Es el coste que añade el resultado a mi contexto, no el coste total de la tarea.
- **Calidad:** comparación del resultado con una verdad de fondo sacada de los propios ficheros (conjunto de archivos que mencionan un identificador, cláusulas `uses` de una unidad).
- **Lo que haría yo sin MiGuguel:** estimado, no medido. Suele ser una búsqueda con Grep más la lectura de los archivos que devuelve.

## 2. Calidad (cruce con la verdad de fondo)

| Tarea | Precisión | Cobertura | Lectura |
|---|---|---|---|
| `find_usages` de `TBuzon` | 1,00 | 0,82 | No devuelve el archivo que declara la clase (busca usos, no definiciones). Además se le escapa `Datos.Coordinacion.pas`, que no he verificado a fondo. |
| `search_code` de `ExtraerDeTexto` | 1,00 | 1,00 | Acierto completo. |
| `unit_dependencies` de `Entidades` (sección «usa») | 1,00 | 1,00 | Acierto completo. Las unidades que aparecían «de más» salían de la sección «La usan:», que es otra pregunta. |

Conclusión: en las búsquedas por identificador o texto, la herramienta no mete ruido. El hueco de `find_usages` es de criterio (usos frente a definiciones) y hay que revisarlo.

## 3. Tiempo y tamaño de la respuesta

| Tarea | MCP (s) | MCP (tokens~) | Equivalente en disco (s) | Equivalente en disco (tokens~) |
|---|---|---|---|---|
| Usos de `TBuzon` (`find_usages`) | 0,08–0,12 | 1.349 | 0,19 | 4.031 |
| Búsqueda de `ExtraerDeTexto` (`search_code`) | 0,01–0,03 | 132 | 0,09 | 86 |
| Dependencias de `Entidades` (`unit_dependencies`) | 0,02–0,03 | 216 | 0,10 | 12.525 (sin filtrar, no comparable) |
| Estado del índice (`estado_indice`) | 0,01–0,03 | 162 | — | — |
| Ficha de unidad (`ficha_unidad`) | 0,04 | 232 | — | — |
| Ruta entre unidades (`camino`) | 0,12 | 18 | — | — |
| Unidades sin pruebas (`sin_prueba`) | 1,08 | 436 | — | — |
| Código muerto (`muertas_confianza`) | 0,38 | 1.747 | — | — |
| Comprobar un archivo editado (`comprobar_cambio`) | 0,02 | 116 | — | — |
| Últimos errores web (`errores_recientes`) | 0,03 | 229 | — | — |

Lectura:
- **En tiempo** la diferencia es pequeña: el repositorio es pequeño y el recorrido en disco tarda decenas de milisegundos. Donde sí importa es en repositorios grandes (`proyecto-a`), que no he medido aquí.
- **En tokens** la diferencia es grande: `find_usages` devuelve unos 3 veces menos texto que la búsqueda en disco, y `search_code` no llega a la mitad. La herramienta resume y ordena; el disco devuelve cada línea.

## 4. Mi coste sin MiGuguel (estimado)

| Tarea | Con MiGuguel | Sin MiGuguel (estimado) |
|---|---|---|
| Usos de un identificador | 1 llamada, ~1.350 tokens | Grep (~4.000 tokens) y lectura de 2–3 archivos (~3.000 tokens) |
| Dependencias de una unidad | 1 llamada, ~220 tokens | Lectura de la cabecera de la unidad (~1.500 tokens) |
| Estado de la indexación | 1 llamada, ~160 tokens | Lectura del registro (~1.000 tokens) |
| Comprobación tras editar | 1 llamada, ~120 tokens | Revisar BOM, registro en `.dpr` y reglas a mano (varias llamadas) |

## 5. Utilidades útiles para mí, y por qué

**Búsqueda y navegación** (sustituyen a Grep y a lecturas completas):
- `search_code`, `find_usages`: texto e identificadores con las líneas y el contexto.
- `buscar_firma`, `buscar_por_intencion`: rutinas por firma o por lo que hacen (la segunda necesita embeddings).
- `ficha_unidad`, `unit_dependencies`, `camino`, `mapa_capas`, `capas`: estructura del proyecto sin leer `uses` a mano.

**Antes de cambiar** (evitan romper cosas):
- `antes_de_cambiar`, `riesgo_cambio`, `impact`: qué se ve afectado por un cambio.
- `ejemplos_de_uso`: cómo se llama una rutina en los tests, para escribir uno igual.
- `cambios_juntos`: unidades que suelen cambiar juntas.

**Verificación** (sustituyen a comprobaciones manuales):
- `comprobar_cambio`: BOM, acentos, SQL concatenado, registro en `.dpr`/`.dproj`, dependencias circulares. Úsala después de cada edición.
- `puerta_de_commit`: revisión de todo lo cambiado antes de un commit.
- `comprobar_proyecto` + `estado_comprobacion`: la comprobación completa en segundo plano, con su resultado.
- `auditoria_completa`: junta las comprobaciones de calidad en un informe.
- `sin_prueba`, `muertas_confianza`, `bloques_comentados`, `excepciones_vacias`: calidad concreta.

**Estado y diagnóstico:**
- `estado_indice`: si los resultados pueden estar incompletos (trabajo indexando o en otra fase).
- `errores_recientes`: últimos errores de la web, con su símbolo cuando el mapa lo resuelve.
- `frescura`, `cambios_pendientes`: si el índice está al día con el disco.
- `reindexar_trabajo`, `reanalizar_codigo`: poner el índice al día.
- `arbol_clases`: jerarquía de herencia (necesita reindexar tras el cambio del analizador).

**Memoria de trabajo entre sesiones:**
- `cuaderno_sesion`, `registrar_decision`, `decisiones_de`, `notas_de_codigo`: decisiones y notas ligadas a unidades, para no repetir discusiones.

**Coordinación:** `enviar`, `leer_buzon`, `participantes` para pasar trabajo a otra sesión.

## 6. Qué mejorar

1. `find_usages`: separar «usos» de «definiciones» (o indicarlo en la salida) y revisar por qué se escapa `Datos.Coordinacion.pas`.
2. `codigo_dificil`: sale un nombre genérico (`Create`) con 24.671 usos; excluir o avisar de los nombres demasiado comunes.
3. `ask_code` sin semántica: que devuelva error al momento, no después de unos 40 segundos.
4. `muertas_confianza` sin límite por defecto: 958 rutinas en `miguguel` es demasiado para una primera pasada.

## 7. Limitaciones

- Repositorio pequeño: las diferencias de tiempo son de milisegundos y pueden cambiar en `proyecto-a`.
- Tokens aproximados (4 caracteres por token), no los de un modelo concreto.
- Mi coste sin MiGuguel es una estimación; no lo he medido en una sesión real.
- La precisión y cobertura salen de cuatro tareas. Son indicativas, no una evaluación completa.
