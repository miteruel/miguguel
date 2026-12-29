# Propuesta: que la persona sepa qué se ha hecho y por qué (2026-12-22)

**Para qué es MiGuguel**, en palabras de su autor: informar al programador, con algo que se pueda consultar, de lo que hay hecho y de todo lo útil en su construcción. No es mejorar a Claude o a Codex. Esta propuesta parte de ahí y sustituye la orientación de `CONCLUSIONES_AGENTES_Y_MCP.md`, que medía otra cosa.

## 1. La idea

Los agentes trabajan deprisa y dejan código. Lo que se pierde es la historia: qué se pidió, qué se descartó, qué se probó, qué quedó a medias. Claude Code borra sus conversaciones a los 30 días por defecto, y con ellas el porqué.

**MiGuguel puede guardar esa historia sin pedir nada al agente, y dejar que la persona la busque desde el código.**

Regla de integración: **capturar en silencio y no pedir**. Si algo depende de que el agente se acuerde, saldrá incompleto; si le habla, le estorba.

## 2. Lo que hay y lo que falta

La bitácora funcionó hoy por primera vez en una sesión real. Recogió 35 acciones, y sirven para ver el hueco:

| Pregunta de la persona | ¿Responde la bitácora hoy? |
|---|---|
| ¿Qué comandos se lanzaron y cuáles fallaron? | Sí |
| ¿Qué pedí yo? | No |
| ¿Qué archivos cambiaron? | No: 0 de 35 acciones, aunque se tocaron más de una docena. Solo los anota si el agente usa su herramienta de edición, y esta vez editó con comandos |
| ¿Pasaron las pruebas? | Mal: 3 acciones salen como «prueba» y ninguna lo era. Basta con que el comando nombre un script de pruebas |
| ¿Qué se decidió y por qué? | No |
| ¿Qué quedó pendiente? | No |

El resto está repartido. MiGuguel tiene más de cien páginas y varias tocan esto (`/bitacora`, `/decisiones`, `/historia`, `/boletin`, `/cambios`, `/repos`, `/sobres-gugu`, `/auditoria-gugu`), cada una con su trozo. **No faltan páginas: falta unirlas.**

## 3. La pieza central: el encargo

Un **encargo** es lo que va desde que la persona pide algo hasta que el agente termina de responder. Es la unidad en la que piensa una persona; el comando no lo es.

Así se vería uno de hoy:

> **Hacer que los hooks se ejecuten** · Claude Code · MiGuguel · 22 de diciembre
>
> **Pediste:** «haz 1»
> **Resultado:** los hooks de MiGuguel ya funcionan al abrir Claude Code en `googleme`…
> **Archivos:** `googleme\.claude\settings.json` (nuevo, fuera de git)
> **Comprobado:** 1 fallo provocado a propósito
> **Commit:** ninguno
> [Ver la conversación] [Ver los 6 comandos] [Anotar una decisión]

| Dato | De dónde sale | Coste para el agente |
|---|---|---|
| Lo que pediste | Hook `UserPromptSubmit`, campo `prompt` | Ninguno |
| La respuesta final | Hook `Stop`, campo `last_assistant_message` | Ninguno |
| Archivos cambiados | Comparar el estado de git y las fechas al empezar y al acabar. Lo hace MiGuguel, así que da igual cómo se editara | Ninguno |
| Comandos y resultado | La bitácora actual | Ninguno |
| Commits | git, por fecha y rama | Ninguno |
| Decisiones | Lo que tú marques. `registrar_accion` queda como complemento | Ninguno obligatorio |

Claude Code: **probado el 2026-12-22**. Los dos hooks traen el mismo `prompt_id`, así que la petición y la respuesta se emparejan sin adivinar. En segundo plano, el del final se pierde con `claude -p`, y por eso va en primer plano. Codex: hecho según su documentación (2026-12-22), que da `turn_id` en vez de `prompt_id`; probado con una sesión real el 2026-12-27.

## 4. GuGu: el archivo de los diálogos

GuGu registra y guarda diálogos, y ya tiene lo difícil: sesiones, registro encadenado que delata cambios, exportación y panel. Lo que le falta es que le lleguen diálogos: hoy el agente tiene que escribir cada sobre a mano.

**Propuesta:** que los encargos capturados puedan archivarse en GuGu sin que el agente haga nada, junto a los sobres que ya existen. Una sola página de diálogos, con el origen a la vista:

- **Firmado:** un sobre que una parte firmó.
- **Capturado:** lo que MiGuguel vio pasar. La cadena prueba que no se ha tocado desde entonces, no quién lo dijo. Llamarlo «firmado» sería mentir.

## 5. Dónde buscar

Un solo buscador, con filtro por fuente, proyecto, agente y fecha:

| Fuente | Responde a | Estado |
|---|---|---|
| Código | ¿Dónde está? | Hecho |
| Encargos y diálogos | ¿Por qué se hizo así? ¿Ya lo pedí? | Por hacer |
| Commits (mensaje y archivos) | ¿Cuándo cambió? | Hay historial en git; falta buscarlo aquí |
| Decisiones, notas y experimentos fallidos | ¿Se probó otra cosa? | Existe por separado |
| Bitácora | ¿Falló algo parecido? | Existe por separado |
| Sobres GuGu y buzón | ¿Qué se dijeron los agentes? | Existe por separado |

**Lo más útil sería el camino inverso.** Al ver un archivo o una rutina, un apartado **«Cómo se llegó aquí»**: los encargos que lo tocaron, sus commits, decisiones y pruebas. De la línea al motivo en un clic. Es lo que ni git ni el agente dan hoy.

### Cómo se haría «Cómo se llegó aquí»

El paso 2 ya guarda lo que hace falta: qué encargo cambió qué archivo y qué commits salieron de él. Con eso, tres niveles:

1. **El archivo.** En `/archivo/ver`, una línea de tiempo con los encargos que lo tocaron, sus commits (`git log --follow`), las decisiones ancladas a su ruta y los experimentos fallidos que lo nombran. Es una consulta por ruta: seguro y barato.
2. **La rutina o la línea.** `git blame` da el commit de cada línea, y el commit da el encargo. Si varios encargos cambiaron el archivo antes de confirmarlo, el commit no dice cuál escribió esa línea.
3. **Lo que falta para que el 2 sea exacto.** Guardar también, en cada encargo, qué líneas cambió. Ocupa más y duplica código en la base; mejor decidirlo después de usar el 1.

Cada enlace diría cuánto se puede creer:

| Se muestra | Cuándo |
|---|---|
| **Este encargo** | El commit se hizo dentro de él y ningún otro había tocado el archivo desde el commit anterior |
| **Uno de estos** | Varios encargos tocaron el archivo antes de ese commit: salen todos, sin elegir |
| **Cambiado en este y confirmado después** (añadido al hacerlo) | Lo cambió un solo encargo, y el commit se hizo fuera de él: lo normal si pides el commit aparte |
| **Solo el commit** | Es anterior a la captura, o el cambio se hizo a mano |

Límite que no tiene arreglo: lo de antes de encender la captura solo tendrá commits, y el mensaje del commit es todo el porqué que queda.

## 6. Control de los repositorios

`/repos` ya dice qué repositorios tienen cambios sin confirmar o no tienen remoto. Falta una portada que diga **qué necesita tu atención**, de todos a la vez:

- cambios sin commit, desde cuándo y de qué encargo vienen;
- commits que solo están en este disco (el propio MiGuguel no tiene remoto);
- encargos que acabaron con algo fallando o que esperan una respuesta tuya;
- código cambiado después de la última comprobación completa;
- archivos que el agente tocó y nadie ha revisado, con un botón «revisado».

Si no hay nada que atender, una línea. Una portada que siempre avisa deja de mirarse.

## 7. Qué recibe el agente y qué no

| | Al agente | A la persona |
|---|---|---|
| Captura de encargos y comandos | No se entera | Sí |
| Protecciones (`MiGuguel.ini`, BOM) | Sí: evitan un daño | Sí |
| Aviso de Grep | Sí, solo si Grep no vio algo | — |
| Contexto inicial | Corto | Completo en la web |
| Diálogos y bitácora | No por iniciativa propia; solo si tú se lo pides | Sí |
| `registrar_accion`, sobres GuGu | Voluntario | Se ven junto a lo capturado |

Los diálogos no se le entregan solos por un motivo de seguridad que el proyecto ya aplica: pueden contener texto de fuera, y devolvérselo como contexto sería darle órdenes de un desconocido.

## 8. Cuidado con esto

- **Es información delicada.** Una petición puede llevar claves o datos personales. Todo en local, con los secretos quitados antes de guardar, **apagado por defecto**, por proyecto, y con un botón para borrar un encargo. Quitar secretos por patrones no es infalible, y hay que decirlo.
- **Borrar y encadenar chocan.** GuGu no borra para no romper la cadena. Por eso el encargo se guarda primero en la bitácora, donde se puede borrar, y pasa a GuGu solo cuando tú lo archives.
- **La respuesta del agente no es la verdad.** Se muestra como «lo que dijo», al lado de lo observado. Es lo mejor que ya tiene la bitácora.
- **Dos sesiones a la vez** en el mismo repositorio mezclan sus cambios. Se marcará «compartido con otra sesión», sin adivinar.
- **No leer los archivos de conversación de los clientes** como base. Codex avisa de que su formato puede cambiar. Los hooks son la vía estable; importar lo antiguo, si acaso, una vez y a petición tuya.
- **Nada de resúmenes automáticos con un modelo pequeño** al principio. Las palabras de la petición y de la respuesta ya son un buen resumen.

## 9. Por dónde empezar

| Paso | Qué | Cómo se sabe que sirve |
|---|---|---|
| 1 (hecho, 2026-12-22) | Arreglar la bitácora: archivos cambiados de verdad y pruebas bien clasificadas | Los comandos de hoy salen bien etiquetados y se ven los archivos |
| 2 (hecho, 2026-12-22; apagado hasta poner `EncargosTrabajos`) | El encargo: capturar petición, respuesta y archivos; página `/encargos`, con buscador propio | Lees la mañana de trabajo en un minuto sin abrir la conversación |
| 3 (hecho, 2026-12-22) | Buscador para todo (`/buscar-todo`) y «Cómo se llegó aquí» en cada archivo, nivel 1 | Encuentras el porqué de un cambio de hace semanas |
| 4 (hecho, 2026-12-27: `/atencion`; «revisado» va por encargo, no por archivo, y lo que no tiene remoto sale como nota) | Portada de atención para todos los repositorios | La abres a diario por gusto |
| 5 (hecho, 2026-12-22) | Archivar en GuGu y la página única de diálogos (`/dialogos`) | Consultas ahí un diálogo entero |
| 6 (hecho, 2026-12-22; probado con una sesión real el 2026-12-27) | Codex: `tools\instalar-hooks-codex.ps1` | Sus encargos salen igual que los de Claude |
| 7 (hecho, 2026-12-27) | Aprovechar lo capturado: `/mi-dia`, «Lo que dijo y lo que se vio» en cada encargo, `/fallos-repetidos`, `/archivos-conflictivos` y el motivo de cada línea en el visor (nivel 2 de «Cómo se llegó aquí») | Dejas de abrir la conversación para saber si algo se probó |

Después del 2 conviene usarlo unos días antes de seguir. El 1 y el 2 bastan para saber si la idea funciona, y todo lo demás se apoya en ellos.

---

Copyright: Antonio Alcazar Ruiz 2026
