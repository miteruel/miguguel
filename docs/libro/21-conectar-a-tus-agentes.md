# 21. Conectar a tus agentes: hooks, MCP y el asistente

*Una puerta por la que el agente pregunta y un testigo que apunta lo que hace. Qué es cada cosa, qué hay que activar y un asistente para no tener que aprendérselo.*

![Conectar a tus agentes: hooks, MCP y el asistente](imagenes/cap21.svg)

Empieza la **parte 6: seguir a tus agentes**. Hasta aquí has mirado el código. Ahora miras a quien lo cambia, que muchas tardes no eres tú: es Claude Code, Codex o el que uses, trabajando mientras haces otra cosa.

> **Sin:** Le he puesto en las instrucciones que apunte todo lo que haga.
>
> **Con:** ¿Y lo apunta?
>
> **Sin:** Dice que sí.
>
> **Con:** ¿Lo has mirado?
>
> **Sin:** Está vacío.

El diálogo es una exageración muy pequeña. En este mismo proyecto se le pidió al agente, por escrito y en sus instrucciones, que anotara cada paso. En una sesión entera no lo hizo **ni una sola vez**. No por mala fe: tenía otras cosas en el contexto. La sesión sí quedó registrada, y con detalle, porque además del agente había otro que apuntaba.

## Teoría exprés: la puerta y el testigo

Hay dos maneras de unir un agente con MiGuguel, y van en sentidos contrarios:

- El **MCP es una puerta.** El agente entra a preguntar («¿quién usa esto?») o a pedir algo. Entra **si le parece oportuno**.
- Un **hook es un testigo.** Es un pequeño programa que Claude Code o Codex lanzan **solos** cuando pasa algo: al enviar tu petición, después de una edición, al terminar. Lo ejecuta la aplicación, no el modelo, así que al modelo no se le puede olvidar.

| | Hook | Herramienta MCP |
|---|---|---|
| Quién lo lanza | El programa, siempre que ocurre algo | El modelo, si quiere |
| ¿Se le puede olvidar? | No, si está puesto y aceptado | Sí |
| ¿Gasta contexto? | Solo si contesta algo al modelo | Sí |
| ¿Puede impedir una acción? | Sí, algunos | No |
| Le sirve sobre todo a | Ti | Al agente |

La regla para elegir es corta: **si tiene que pasar siempre, un hook; si depende de lo que el agente necesite, MCP.** Escribir «hazlo siempre» en unas instrucciones es una petición, y las peticiones a veces no se cumplen.

Los dos juntos dan algo que ninguno da por separado: **comparar lo que el agente dice con lo que se vio**. De eso viven los tres capítulos siguientes.

## Los hooks que trae MiGuguel

Para lo de esta parte bastan dos, y hacen lo mismo siempre: **anotar y callar**. No le dicen nada al agente, no gastan contexto y no lo frenan.

| Hook | Cuándo salta | Qué manda |
|---|---|---|
| `hook-encargo.ps1` | Al enviar tu petición y al terminar la respuesta | Lo que pediste y lo que contestó |
| `hook-bitacora.ps1` | Después de cada edición y de cada comando | La ruta o el comando, y cómo acabó |

Si MiGuguel no está en marcha, no pasa nada: el agente trabaja igual. Pero **lo que ocurra mientras está parado no se registra después**.

Hay un tercero, el **freno**, que no registra: impide. Tiene su sitio en el capítulo 25.

## Ponerlos en tu proyecto

**Desde la web.** En *Trabajos → Registrar agentes* (`/registrar-agentes`) eliges el trabajo y el agente. Te enseña lo que escribiría y la orden para hacerlo tú. Para que lo escriba la propia página hace falta `ScriptsDesdeWeb=1`, que viene apagado.

**Desde la terminal,** con un script para cada uno:

```
tools\instalar-hooks-claude.ps1 -Carpeta <tu proyecto>
tools\instalar-hooks-codex.ps1 -Carpeta <tu proyecto>
```

Los dos se quitan con `-Quitar`, y ninguno toca tu configuración general: solo la de esa carpeta.

**Y ahora el paso que se olvida.** Codex **no ejecuta un hook hasta que lo aceptas**, uno por uno, en *Settings > Hooks* o con `/hooks` en la terminal. Si más adelante el hook cambia, hay que volver a aceptarlo. Claude Code, en cambio, solo te pide una vez que confíes en la carpeta. Si has instalado todo y no aparece nada, mira esto antes que nada.

¿Por qué no hay una herramienta para que el agente se los instale solo? Porque un hook ejecuta órdenes **con tus permisos**. Es justo el tipo de cosa que no debe decidir el vigilado.

## Encender el registro de lo que pides

Los hooks mandan, pero MiGuguel solo guarda tus peticiones de los trabajos que hayas nombrado. Viene **apagado de fábrica**, porque son conversaciones enteras y pueden llevar cosas privadas:

```
EncargosTrabajos=tienda
```

Y se reinicia. Con la clave vacía, los comandos y las ediciones sí se anotan en cuanto el hook está puesto, pero lo que pediste y lo que te contestó no se guarda en ningún sitio.

## El asistente: seis pasos para no buscar claves

Llegados aquí hay una clave para la IA local, otra para los modelos, otra para lo que se anuncia por MCP, otra para los encargos, un script para los hooks... Cada una es sencilla. Juntas, son una tarde.

Por eso existe **Herramientas → Asistente de configuración** (`/asistente`):

1. **Inicio:** las tres piezas (IA local, conexión y registro) y cómo las tienes ahora.
2. **IA local:** mira qué modelos hay en tu Ollama, si se lo pides, y deja marcado lo que puedes usar.
3. **Conexión (MCP):** qué herramientas ve el agente y lo que hay que copiar para conectarlo.
4. **Registro (hooks):** en qué trabajos se guardan los encargos y si su carpeta tiene los hooks.
5. **Con cuidado:** lo que tiene un riesgo. Sale como lo tengas, sin recomendar encenderlo.
6. **Revisar y guardar:** cada cambio, con el valor de ahora y el que quedaría.

![El paso de la IA local](generado/paginas/asistente.png)

Cada opción dice tres cosas: qué hace, **por qué** te conviene y qué debes tener en cuenta. Lo recomendable sale ya marcado, pero **no se escribe nada hasta el último paso**, y al guardar deja una copia del `.ini` anterior. Si Ollama no responde o te falta un modelo, no te deja encender lo que no funcionaría: te dice cómo instalarlo. Y los modelos que Ollama ejecuta **en la nube** no los propone, porque les llegaría tu código.

Lo que **no** hace: no instala hooks y no toca la configuración de tus agentes. Te da el enlace o la orden, y lo haces tú.

> **Sin:** ¿Y si marco algo que no debía?
>
> **Con:** En el paso seis lo ves antes de que exista.

## Dos puertas más estrechas

El MCP abre la puerta grande: 171 herramientas, algunas de las cuales escriben. No siempre conviene, y no siempre se puede.

**Solo leer.** Si conectas un programa que no debería cambiar nada, dale esta dirección en lugar de la normal:

```
http://127.0.0.1:8080/mcp?herramientas=lectura
```

Solo ve las herramientas que leen, y si pide otra por su nombre, se le rechaza. No depende de que se porte bien.

**Sin MCP: la orden `mg`.** Hay agentes que no hablan MCP, empresas que no lo permiten y personas que viven en una consola. Para todos ellos está `mg.exe`, que pregunta al MiGuguel que tengas en marcha. Son seis órdenes y todas leen: `buscar`, `usos`, `dependencias`, `rutina`, `unidad` y `trabajos`. Desde la carpeta de la demostración:

```
> mg usos Redondear
3 archivos usan «Redondear» (solo usos: las declaraciones no cuentan).
Por tipo: 3 código, 0 tests, 0 formularios.
[código] C:\Tienda\src\Producto.pas
  54: Result := Redondear(FPrecio * 1.21, 2);   (en TProducto.PrecioConIva)
  65: Result := Redondear(FPeso * 2.5, 2);   (en TProductoFisico.GastosDeEnvio)
...
[código] C:\Tienda\src\Pedidos.pas
  98: Result := Redondear(Result);   (en TPedido.Total)
```

Es la respuesta del capítulo 5, sin abrir el navegador. No hay que decirle el proyecto: es el de la carpeta en la que estás.

Para que un agente la use, díselo en su `AGENTS.md` o `CLAUDE.md`, con la ruta de tu `mg.exe` (el texto para copiar está en `docs\CLIENTES_MCP.md`). Pero recuerda la teoría de este capítulo: eso es **pedírselo**, no obligarle.

**Cuándo no.** Si puedes usar MCP, úsalo: `mg` tiene seis órdenes y el MCP lo tiene todo. Y ninguna de las dos puertas anota lo que hace el agente en tu código; para eso sigue haciendo falta el testigo.

> **Sin:** Mi agente no tiene MCP. ¿Puedo conectarlo?
>
> **Con:** ¿Sabe escribir en una consola?
>
> **Sin:** Es lo único que hace.
>
> **Con:** Entonces ya está conectado.

## Dónde falla

- **Codex cuenta menos.** Cuando un comando falla, su hook no recibe el código de salida. MiGuguel lo busca en el archivo de la sesión y, si no lo encuentra, anota `desconocido`. Prefiere no saber a inventarse un «ok».
- **Lo que un agente hace en segundo plano** se ve empezar, pero no acabar. También queda como `desconocido`.
- **Los hooks cambian con cada versión** de los agentes. Lo que se cuenta aquí se comprobó en diciembre de 2026; el detalle, evento por evento, está en `docs\MANUAL_HOOKS.md`.

## Resumen para llevar

| Quieres… | Usa… |
|---|---|
| Que el agente pregunte a MiGuguel | MCP (paso 3 del asistente) |
| Que un programa solo pueda leer | `/mcp?herramientas=lectura` |
| Preguntar sin MCP, desde una consola | `mg` |
| Que quede anotado lo que hace, se acuerde o no | Los hooks, desde `/registrar-agentes` |
| Guardar también lo que le pides | `EncargosTrabajos` |
| No tener que recordar nada de esto | `/asistente` |
| Saber por qué Codex no anota | Aceptar sus hooks en *Settings > Hooks* |

Ya hay alguien apuntando. En el siguiente capítulo, lo que apunta.
