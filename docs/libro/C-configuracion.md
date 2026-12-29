# Apéndice C. `MiGuguel.ini`: las claves por temas

El detalle de cada clave (con su valor por defecto y su validación) está en `docs\MANUAL_USUARIO.md`. Aquí se agrupan por **para qué sirven**. Si no sabes cuáles tocar, empieza por el **asistente** (`/asistente`, capítulo 21): explica las que importan y las escribe por ti. Los cambios se aplican **al arrancar**: reinicia el servidor tras editar el `.ini`, y no lo cambies en la instalación de nadie sin que lo pida.

## Qué se carga

- `Modulos`: grupos de herramientas activos (`todos`, `basico` o una lista). Capítulo 33.
- `McpHerramientas` (`esenciales` por defecto, o `todas`): cuántas herramientas se anuncian a la IA. Con `esenciales` son 23 y el resto se pide con `catalogo`, `ayuda_herramienta` y `usar`. Capítulo 33.
- `SoloLectura`: rechaza todo lo que escribe.
- `Idioma` (`es` por defecto): idioma de las páginas y los textos; `en`, o `auto` para seguir al navegador.

## El registro de tus agentes

- `EncargosTrabajos` (vacío por defecto): los trabajos cuyas peticiones y respuestas se guardan. Vacío, ninguno. Capítulo 21.
- `EncargosDias` (365) y `BitacoraDias` (90): cuánto se conservan. Capítulo 25.
- `EncargosFotosDias` (`0`: apagada): días que se guarda cómo estaban los archivos antes y después de cada encargo, para ver qué pasaría si se deshace. Los pasos, en `docs\MANUAL_USUARIO.md`.
- `PreciosTokens` (vacío): los precios de tus modelos, para estimar lo que cuesta cada encargo. Vacío, solo se ven los tokens. Capítulo 22.
- `ScriptsDesdeWeb` (`0`): con `1`, la página de registrar agentes puede escribir los hooks, y la de comprobaciones lanzar scripts de la lista cerrada.

## Copias y código de fuera

- `CopiaDiariaCarpeta` (vacía: apagada) y `CopiaDiariaDias` (14): dónde se guarda cada día lo que no se puede rehacer, y cuántos días se conserva. Mejor en otro disco. Capítulo 25.
- `ProyectosWebCarpeta` (vacía: apagada): dónde se guardan los proyectos que traes de GitHub. Capítulo 7.

## Búsqueda por significado y modelos

- `SemanticaActiva` (por defecto `0`): sin ella no hay ninguna petición a Ollama.
- `OllamaTiempoChatSegundos` (600 por defecto): cuánto espera cada respuesta del chat antes de dar error. Súbelo si los resúmenes se caen por tiempo con modelos lentos.
- `OllamaUrl`, `OllamaModelo` (embeddings), `OllamaModeloChat`.
- `ProveedorChat`, `MakerAiDriver`, `MakerAiUrl`, `MakerAiModeloChat`: otro proveedor de chat. Capítulo 28.
- `ResumenesActivos`, `ResumenesDocumentos`, `EntidadesActivas`: procesos de IA al indexar.
- `DecisionActiva`, `DecisionModelo`: un modelo pequeño que clasifica los hallazgos por tipo.
- `ResumenesRafaga`, `ResumenesDescansoSeg`, `EmbeddingsRafaga`, `EmbeddingsDescansoSeg`: repartir la carga del modelo en ráfagas con descanso.

## Parejas y coordinación

- `GuguPuerto`, `NombreGugu`, `GuguMensajes`. Capítulo 27.
- `CarpetaRecepcion`, `ReposGugu`, `TareasGugu`, `TareasAutomaticas`, `PermitirEjecucion`: lo que otras máquinas pueden pedirte.
- `BuzonTokens`: tokens de las sesiones. Capítulo 26.
- `GuguLlm` (por defecto `0`): activa los sobres firmados de GuGu-LLM, el panel `/sobres-gugu` y las herramientas `gugu_*`. Capítulo 32.
- `GuguLlmCifrado` (por defecto `0`): cifra el contenido de los sobres. Tiene que estar en los dos lados. Capítulo 32.
- `GuguLlmClaveEnMcp` (por defecto `0`): con `1`, las herramientas MCP muestran la clave de una sesión y permiten unirse con ella. Con `0` la clave solo la ve una persona en el panel, para que no pase por el modelo. Capítulo 32.

## Seguridad y límites

- `ApiToken`, `AuditoriaApi`: acceso a `/api`.
- `McpTiempoMaximoSeg`: límite por herramienta.
- `McpMaxCaracteres` (`0` por defecto, sin tope; recomendado 25000): recorta las respuestas muy largas, con aviso.
- `McpRegistro`, `McpRegistroDias`, `McpRegistroMaxCaracteres`: guardar los mensajes MCP (pueden contener datos, y los tokens del buzón si pasan por aquí).

## Comprobaciones automáticas

- `ComprobacionNocturna`, `ComprobacionTrabajos`, `ComprobacionMinutosMax`, `ComprobacionEnfriamientoSeg`.

## Comodidad

- `Tema`: `auto` (sigue al sistema), `claro` u `oscuro`.
- `ConsultaLentaMs` (1000 por defecto): a partir de cuántos milisegundos una consulta cuenta como lenta en el registro.
- `VigilanciaEsperaSegundos`: cuánto esperar antes de reindexar una carpeta vigilada.
- `EditorComando`: plantilla de «Abrir en el IDE».
- `ExtensionIde` (`0`): con `1`, atiende a la extensión de Delphi. Capítulo 24.
- `Trazado`: registro de tiempos (activo por defecto).

Tres reglas para quien añade claves: se definen en **un** sitio (la tabla de claves, capítulo 31), llevan valor por defecto y validación, y se documentan.
