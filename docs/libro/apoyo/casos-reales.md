# Casos reales para el libro

Reunidos el 2026-11-01 (fase 1). Cada caso sale de este repositorio y de su historial; las cifras son las medidas entonces. Sirven de «caso real» en la ficha de cada herramienta (pregunta 5) y de ejemplo en los capítulos de teoría. Si una cifra va a citarse en el libro, se vuelve a comprobar antes: el programa cambia.

El formato de cada caso: **qué pasó**, **qué herramienta lo vio o lo habría visto**, **qué se hizo** y **la lección**.

## A. Calidad del código

### A1. Sesenta y dos avisos, todos falsos (`aridad_llamadas`) · caps. 16 y 20
- **Qué pasó.** La auditoría del repositorio dio 62 avisos de «llamada con distinto número de argumentos». Al revisarlos uno a uno, ninguno era un error: la herramienta contaba como argumentos las comas que había dentro de cadenas, de arrays `[a, b]` y de genéricos `TPair<string, string>`.
- **Qué se hizo.** `TAridad.NumeroArgumentos` aprendió a saltarse esos tres casos y se añadió un test. Commit `a0db190`. Tras recompilar, la herramienta devolvía 0 avisos.
- **Lección.** Un aviso no es un hallazgo hasta que lo has mirado. Capítulo de teoría sobre falsos positivos (cap. 20).

### A2. La herramienta que nunca detectaba nada (`aridad_llamadas`) · cap. 16
- **Qué pasó.** Al preparar el proyecto de demostración se puso una llamada con un argumento de menos (`Redondear(Result)` donde la rutina pide dos). La herramienta decía «ninguna llamada descuadrada». Causa: solo miraba nombres que aparecían **una vez** en el índice, y toda rutina declarada en la `interface` y definida en la `implementation` aparece dos veces. Solo detectaba rutinas privadas.
- **Qué se hizo.** Ahora vale cualquier nombre cuyas declaraciones piden todas los mismos parámetros. Para no subir los falsos positivos se ignoran las llamadas calificadas (`LCliente.Execute(...)` puede ser un método de la RTL) y el texto de las cadenas (`'Usa ('` no es una llamada). Sobre las 271 unidades de `src\` da 0 avisos; antes de esos dos filtros daba 2, ambos falsos.
- **Lección.** Una herramienta que no avisa nunca tampoco es fiable. Se prueba también con un caso que **debe** saltar.

### A3. Una rutina de 242 líneas (`unidades_dios`, `codigo_dificil`) · cap. 16
- **Qué pasó.** `THiloTrabajo.Execute` hacía cuatro fases de indexado en una sola rutina de 242 líneas.
- **Qué se hizo.** Se partió en un procedimiento por fase (`IndexarParcelas`, `IndexarArchivos`, `GenerarResumenesYUltraresumen`, `ExtraerEntidadesDeDocumentos`, `GenerarEmbeddingsDeFragmentos`) y `Execute` quedó en unas 80 líneas, con el mismo orden y comportamiento. Commit `6a0efeb`. Se comprobó reindexando un trabajo real: las cuatro fases terminaron.
- **Lección.** Partir sin cambiar el comportamiento es el mejor momento para `antes_de_cambiar` y para reindexar después.

### A4. Ciento veintidós literales iguales (`constantes_repetidas`) · cap. 17
- **Qué pasó.** El texto `'text/html; charset=utf-8'` estaba escrito 122 veces en unos 49 archivos de la web.
- **Qué se hizo.** Una constante `TipoHtml` y un reemplazo mecánico. Commit `e1c659a`.
- **Lección.** Un cambio mecánico y enorme se delega y se verifica con el compilador y los tests, no a ojo.

## B. Errores de las propias herramientas

### B1. `List index out of bounds (0)` · caps. 19 y 25
- **Qué pasó.** `documentacion_huerfana` fallaba en su segunda consulta. Más tarde `explicar_error` tuvo el mismo fallo. La causa de los dos: reutilizar un mismo `TFDQuery` para dos consultas con distinto número de parámetros.
- **Qué se hizo.** Una consulta por `TFDQuery`, que es la regla del proyecto. Commits `45a4498` y `a79da2f`. En el segundo caso, el test nuevo falla sin el arreglo.
- **Lección.** Cada herramienta que se ejecuta por primera vez enseña algo; por eso cada capítulo se escribe ejecutándola. Y una regla escrita en `AGENTS.md` no impide el mismo fallo dos veces.

### B2. Herramientas que pasaban la ruta donde se esperaba el nombre · cap. 26
- **Qué pasó.** `traspaso` y `pedir_revision` llamaban a `CambiosPendientes` con la ruta de la carpeta, y su apartado de cambios siempre decía «No hay un trabajo llamado «E:\…»». Además, `puerta_de_commit` y `cambios_pendientes` contestaban con texto normal ante un trabajo que no existía.
- **Qué se hizo.** Commit `8b564bd`, con tests.

### B3. `notas_de_codigo` mezclaba todos los trabajos · cap. 15
- **Qué pasó.** Sin ruta, devolvía las notas de todos los trabajos (salieron tres de `proyecto-a` al pedir `miguguel`). Y `antes_de_cambiar`, en una unidad con puntos en el nombre, decía «riesgo desconocido» porque buscaba el nombre del archivo como si fuera un identificador.
- **Qué se hizo.** Commit `9141c49`.

### B4. Diez millones de pares (`cambios_juntos`) · cap. 12
- **Qué pasó.** La consulta emparejaba todos los archivos de cada indexación. Una de ellas tenía 4417 archivos: unos diez millones de pares. La herramienta pasaba de 60 s y, al seguir en segundo plano, retenía el cerrojo de la base: hasta `estado_indice` tardó 8,5 s. Las herramientas que la usan (`capsula_ticket`, `antes_de_cambiar`) daban tiempo agotado.
- **Qué se hizo.** Se ignoran las indexaciones de más de 200 archivos (cargas iniciales y refactors masivos, que no dicen qué cambia junto). Sobre la base real, de más de 60 s a 0,02-0,05 s. Commit `4204e20`.
- **Lección.** Un fallo de rendimiento de una herramienta se nota en las demás. Se mide con datos reales.

## C. Datos y modelos

### C1. Un trabajo parado en 0 (embeddings) · cap. 6 y teoría de embeddings
- **Qué pasó.** El trabajo `proyecto-b` se quedaba en «embeddings 0/16591» por mucho que se reiniciara. El primer lote incluía `uFontAwesomeIcons.pas` (1,8 MB, un solo fragmento de 1811 trozos) y `uBootstrapIcons.pas` (1,5 MB, 1505 trozos): 3445 trozos en una petición a Ollama, que no cabía en los 120 s de espera. Había 102 fragmentos pendientes de más de 20 000 caracteres.
- **Qué se hizo.** Se vectorizan como mucho 24 trozos por fragmento y cada petición lleva como mucho 64. Con el lote real: de 3445 trozos en una petición a 85 en dos peticiones, 6,3 s. Commit `83c1f9b`.
- **Lección.** Los límites de tamaño no son un detalle: un dato atípico bloquea un proceso entero.

### C2. Cuando el modelo falla, el trabajo se pausa · caps. 22, 24
- **Qué pasó.** Si Ollama no respondía en 120 s, el trabajo terminaba con la fase «omitida» y al relanzarlo el contador empezaba en 0, aunque los vectores ya guardados no se perdían.
- **Qué se hizo.** Un fallo del modelo deja el trabajo **Pausado** con el motivo; al reanudarlo repite el paso y el contador suma lo hecho. Commit `47fd9df`, con tres tests que fallan con el gestor anterior.

### C3. El árbol de clases de un proyecto real · cap. 10
- **Qué pasó.** Sobre `proyecto-a`: 4156 clases, 372 con al menos dos hijos. `TRemotable` tiene 427 hijos: el grafo muestra 16 y «… y 411 más».
- **Qué se hizo.** Cuando varios hijos se llaman igual, el nodo lleva la unidad: `Address · ServicioClientes` (comprobado con un proyecto de prueba que tenía `Address` en tres unidades). Commit `ece921b`. El enlace sigue yendo por nombre: es un límite conocido.

## D. Equipos de máquinas y de IAs

### D1. Prueba completa de Docker en otro ordenador · caps. 22 y 23
- **Qué pasó.** Diez tareas pedidas a la máquina `equipo2` con `tarea_pedir` y aprobadas una a una en su panel: `repo-listar`, `docker-version`, `repo-actualizar`, `docker-build`, `docker-up`, `docker-estado`, `docker-logs`, `wine-prueba`, `docker-reiniciar` y `docker-down`, todas con código 0. `docker-limpiar` no se pidió: borra el volumen de datos.
- **Qué se vio.** El panel cargaba bien en `http://127.0.0.1:8082`. El log del contenedor decía «escuchando en 8080» mientras el puerto publicado era 8082→8081.
- **Lección.** Pedir una tarea y que la otra parte la apruebe es lo que hace seguro el trabajo entre máquinas.

### D2. Un prototipo que parece más seguro de lo que es · cap. 32
- **Qué pasó.** Al escribirle tests a `gugu\delphi`: `EncryptAES256GCM` es en realidad un XOR; el validador acepta cualquier hash de 64 caracteres que no empiece por `0000` y cualquier firma de 64 caracteres; las claves y los IV salen de `Random`. El documento de especificación sigue diciendo «AES-256-GCM».
- **Qué se hizo.** Se marcó como prototipo en los encabezados y el README. No se ha arreglado.
- **Lección.** Una especificación no es una implementación; y un nombre (`EncryptAES256GCM`) tampoco.

## E. Medir y documentar

### E1. Herramientas que nadie llama · cap. 33
- **Qué pasó.** De 147 herramientas, 54 no se habían usado nunca desde que se mide. Probadas 16 de ellas, cuatro tenían un defecto o una debilidad clara. Detalle en `apoyo/revision-herramientas.md`.
- **Lección.** `uso_herramientas` dice qué se usa, pero no por qué: casi siempre es un hábito que falta o una función que necesita otra máquina.

### E2. Los manuales se quedan atrás · cap. 19
- **Qué pasó.** 23 herramientas no aparecían en ningún manual y las cifras (`unas 100 herramientas`, `107 tests`) llevaban meses desfasadas.
- **Qué se hizo.** `tools\comprobar-manuales.ps1`, un paso más de la comprobación completa. Commit `60f6fdd`.

### E3. Medir bajo el depurador · cap. 33
- **Qué pasó.** Bajo el depurador del IDE, cada petición tarda unos 100 ms más (se detiene en excepciones internas de Indy); sin depurar, unos 2 ms.
- **Lección.** Antes de decidir que algo es lento, comprueba cómo lo estás ejecutando.

## F. Diseño de la web

### F1. Tres defectos que solo se ven mirando · caps. 8 y 25
- **Qué pasó.** Una revisión visual de `/decisiones`, `/boletin`, `/tareas` y `/estado` con capturas encontró tres defectos de diseño (logs que ensanchaban la tabla, una cabecera sin navegación, tarjetas desbordadas). Commit `c3b1118`. Después, el color de los enlaces y el rótulo de las clases repetidas (`ece921b`).
- **Lección.** Se mira lo que se construye. Las capturas del libro se generan con un script (`tools\generar-material-libro.ps1`).

### F2. El visor multimedia · cap. 7
- **Qué pasó.** Una página nueva para ver y escuchar los ficheros de una carpeta. Para poder saltar dentro de un vídeo hubo que implementar peticiones por rangos (`206` y `416`), y como el navegador envía una ruta, hubo que validarla (sin `..`, unidades ni rutas absolutas).
- **Qué se hizo.** Commit `f15436c`, con 15 tests y cuatro intentos de escapar de la carpeta, todos con 404.
- **Lección.** Todo lo que viene del navegador es un dato no fiable, también una ruta de un fichero que existe.
