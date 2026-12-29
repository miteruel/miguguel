# 27. Otros ordenadores: parejas y Docker

*Cómo hablan entre sí dos instalaciones de MiGuguel, qué comparten y qué no. Y cómo probar algo en otra máquina sin levantarte de la silla.*

![Otros ordenadores: parejas y Docker](imagenes/cap27.svg)

> **Sin:** Lo probé en mi portátil y funciona.
>
> **Con:** ¿Y en el servidor de pruebas?
>
> **Sin:** No lo he mirado.
>
> **Con:** Pues se lo pregunto yo. Sin levantarme.

Este capítulo es para quien tiene **más de un ordenador**. Si no es tu caso, sáltatelo sin remordimientos.

## Teoría exprés: confianza entre máquinas

Cuando un programa habla con otro en la red, hay tres preguntas que conviene hacerse antes que ninguna: **¿quién eres?** (autenticación), **¿puedes hacer esto?** (autorización) y **¿quién más está escuchando?** (confidencialidad). Casi todos los problemas de seguridad entre máquinas son una de las tres sin contestar.

Las parejas de MiGuguel responden con **mínimo privilegio**: cada instalación puede *preguntar* a otra, casi siempre en **solo lectura**, y lo poco que escribe lo hace cuando alguien lo pide y el otro lado lo permite.

## Montar una pareja

Está pensado para una **red local**, no para Internet:

1. En el `MiGuguel.ini` de cada ordenador: un `GuguPuerto` (distinto del normal; `0` lo deja apagado) y un `NombreGugu`, cómo se presenta.
2. En el ordenador **A**, en `/parejas`: *Generar código para otra máquina*. Sale un código de **8 caracteres, válido 10 minutos y de un solo uso**.
3. En el ordenador **B**, en `/parejas`: la dirección de A y el código. *Emparejar*.

Ambos quedan con una **clave compartida**, y desde entonces cada petición va **firmada** con ella. Si alguien la altera por el camino, se rechaza; si la graba y la repite, también.

## Qué se puede preguntar y qué se puede pedir

| Herramienta | Qué hace |
|---|---|
| `parejas` | Qué ordenadores hay emparejados (no enseña las claves) |
| `estado_pareja` | Los trabajos visibles de la otra máquina: estado, archivos, última indexación |
| `docker_de_pareja` | Si tiene Docker instalado y qué versión |
| `repos_de_pareja`, `recibir_repo` | Qué repositorios comparte, y descargar uno |
| `reindexar_en_pareja` | Pedirle que reindexe un trabajo suyo |
| `enviar` con `pareja` | Dejar un mensaje en su buzón, **solo si ella tiene `GuguMensajes=1`** |

El patrón: **mirar es gratis; escribir tiene que estar permitido en el otro lado.** Mandan las claves de la máquina que recibe.

`recibir_repo` merece una nota, porque **escribe archivos en tu máquina**. La que comparte lo declara en `ReposGugu` y las parejas solo ven el nombre. Llega como un zip, sin `.git` ni datos, y se descomprime siempre en `CarpetaRecepcion`, nunca en una carpeta que elija el otro.

## Tareas: que otra máquina haga algo

**El problema.** Quieres saber si tu proyecto compila en otro Windows, sin sentarte delante.

**La herramienta.** `tarea_pedir` pide a una pareja que ejecute una tarea **de su lista blanca**. Y lo importante: **no se ejecuta sola**. Queda pendiente hasta que alguien la **aprueba en el panel de la otra máquina** (`/tareas`). Para que exista siquiera la posibilidad, la otra tiene que haberlo configurado a propósito:

- `PermitirEjecucion=1`.
- `TareasGugu`: la lista blanca, tarea por tarea. Vacía, ninguna.
- `CarpetaRecepcion`: dónde llegan los repositorios.
- `TareasAutomaticas=0` (de fábrica): aprobar a mano. Con `1` se ejecutan sin preguntar: **no lo pongas** salvo en una máquina aislada y solo tuya.

No hay una tarea «ejecuta este comando»: **no se puede pedir nada que no esté en el menú.** Es la diferencia entre un control remoto y un camarero.

El ciclo: pides con `tarea_pedir`; en la otra, `tareas_pendientes` la lista y quien administra la aprueba (`tarea_aprobar`) o la rechaza (`tarea_rechazar`); y tú sigues el resultado con `tarea_estado_pareja`. `tarea_cancelar` la para, con el proceso y sus hijos. Las que deciden **no hacen nada sin `confirmar=1`**.

> **Sin:** O sea que si me pide algo una máquina, yo decido.
>
> **Con:** Siempre. Es lo único que hace que me fíe de dejarlo encendido.

## Docker: una caja con lo justo

«En mi máquina funciona» tiene casi siempre una causa aburrida: **tu máquina tiene cosas que no sabes que tiene**. Un **contenedor** es una caja con todo lo necesario y nada más, que se construye siempre igual.

MiGuguel es un programa de Windows, así que el truco de su imagen es que **no compila nada**: toma el `MiGuguel.exe` ya compilado y lo ejecuta en Linux bajo **Wine**. En la carpeta `docker\` está la receta y un `README.md` con las dos formas de usarla: el servidor completo, con el panel en `http://127.0.0.1:8082`, o solo el MCP, para que lo lance un cliente.

Dos decisiones que conviene conocer: tu código se monta en **solo lectura**, así que las herramientas que escriben fallarán a propósito; y los datos viven en un **volumen** aparte, que sobrevive a reconstruir la imagen.

**`docker_estado`** dice si tu máquina tiene Docker y qué contenedores de MiGuguel corren. Y en la lista blanca de tareas hay varias: `docker-version`, `docker-build`, `docker-up`, `docker-down`, `docker-logs`... Con una se tiene cuidado: `docker-limpiar` **borra el volumen de datos**, y el panel pide una confirmación adicional.

**Una prueba real.** Se pidieron diez tareas a otra máquina de la red, se aprobaron una a una y las diez acabaron bien. Por el camino, `wine-prueba` falló porque el comando `wine64` no estaba en la imagen: es el tipo de problema que **solo aparece al probar en otro sitio**. Lo que no está confirmado es la **indexación completa** de un proyecto dentro del contenedor. Arranca y sirve el panel; de ahí no se ha pasado.

**Cuándo sí.** Para comprobar que un cambio no depende de tu máquina, o para tener un MiGuguel de pruebas aislado. **Cuándo no.** Como instalación de diario: con Wine por medio es más lento y hay más piezas que pueden fallar.

## Qué NO es esto

Las parejas suenan más seguras de lo que son:

- **No cifran.** El código de emparejamiento y la clave **viajan en claro por la red local**. La firma evita que alguien *altere* las peticiones, no que las *lea*.
- **La clave se guarda sin cifrar** en la base local.
- **Las direcciones son IP.** Si una máquina cambia de IP, hay que emparejar de nuevo.
- **Quitar una pareja solo la quita de tu lado.**
- **Un salto como máximo:** B ve a A, pero no a los emparejados con A.

La conclusión práctica: **sí, entre tus propios ordenadores, en tu red.** No es una forma de dar acceso a un desconocido.

## Resumen para llevar

| Quieres… | Usa… |
|---|---|
| Ver qué máquinas tienes y cómo van | `parejas`, `estado_pareja` |
| Que otra máquina haga algo (con su permiso) | `tarea_pedir` → ella aprueba → `tarea_estado_pareja` |
| Llevarle un repositorio | `repos_de_pareja`, `recibir_repo` |
| Saber si hay Docker, aquí o allí | `docker_estado`, `docker_de_pareja` |
| Probar en una caja limpia | Las tareas `docker-*` |

**Entre máquinas se pregunta mucho, se manda poco, y quien recibe decide.** En el siguiente capítulo, otro trabajo que se hace «aparte»: los procesos de IA por lotes.
