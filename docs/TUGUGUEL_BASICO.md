# TuGuguel: guía de uso

TuGuguel crea proyectos nuevos de Delphi a partir de las unidades de MiGuguel que necesitan. Cada proyecto es una carpeta con su `.dpr`, su `compilar.cmd` y, si lo has pedido, su servidor web. Este documento viene con cada proyecto que se genera, como `LEEME.md`.

## Qué puedes crear

- **Consola:** un programa de línea de órdenes. Por defecto solo lleva la base mínima (unas 7 unidades). Si marcas grupos, lleva las unidades de esos grupos.
- **Web mínima:** un servidor propio en el puerto **6969**. Responde en `/`, en `/estado` y en `/estaticos/...`. No admite grupos.
- **Web custom:** la web mínima con su propio índice de código, en `datos\indice.db`. No admite grupos. Trae:
  - `/utilidades`: indexa una carpeta y enseña el progreso.
  - `/buscar`: busca texto; cada resultado abre su archivo en la línea que casa.
  - `/archivo?id=N`: un archivo del índice con sus números de línea. Solo abre archivos indexados.
  - `/dependencias`: qué unidades usa una unidad y cuáles la usan, con enlaces para seguir.
  - API JSON para scripts: `/api/buscar?q=`, `/api/usos?nombre=` y `/api/dependencias?unidad=` (con `limit=` en las dos primeras).
  - Servidor MCP en `POST /mcp`, con cuatro herramientas que solo leen: `search_code`, `find_usages`, `unit_dependencies` y `leer_archivo`. Ver «Usar el MCP de un proyecto custom».

## Cómo crear un proyecto

1. Abre `/tuguguel` en MiGuguel (desde la página Herramientas, tarjeta TuGuguel).
2. Escribe el nombre: letras sin acento, números y guion bajo, hasta 40 caracteres, sin empezar por número.
3. Elige el **tipo**: consola, web mínima o web custom.
4. Si es consola, marca los **grupos** que necesites (son opcionales).
5. Elige el **modo**:
   - **Copiar:** el proyecto lleva sus propias copias de las unidades. Sigue funcionando aunque MiGuguel cambie o se mueva.
   - **Enlazar:** el proyecto apunta a las unidades originales de MiGuguel. No ocupa espacio, pero depende de que esa carpeta siga en su sitio.
6. Pulsa **Crear proyecto**.

Los proyectos se guardan en `E:\proyectos-tuguguel`.

## Grupos

| Grupo | Qué aporta |
|---|---|
| revision | Revisión de cambios, decisiones y conocimiento del proyecto |
| calidad | Comprobaciones de calidad y análisis del código |
| ia | Preguntas al código con modelo de IA (necesita Ollama o MakerAI) |
| documentacion | Documentación de arquitectura en Markdown |
| equipo | Emparejar con otros MiGuguel de la red local |
| coordinacion | Mensajes y reclamos entre sesiones de IA |
| gugullm | GuGu-LLM: sobres firmados entre dos partes, con auditoría encadenada |
| pastree | Plugin pastree: índice semántico de Delphi (referencias, renombrado e impacto por identidad de símbolo). El ejecutable `pastree-mcp.exe` no viene con el proyecto: se compila aparte |
| atlas | Plugin Atlas: linter de Delphi (usos sobrantes, lecturas sin codificación...). El ejecutable `AtlasServer.exe` no viene con el proyecto: se compila aparte |
| api | API JSON y su documentación OpenAPI/Swagger |
| makerai | Plugin MakerAI: chat con LM Studio y otras API compatibles con OpenAI. El proyecto enlaza la biblioteca de `vendor\MakerAi-13` del MiGuguel de origen, así que ese MiGuguel debe tenerla. Solo aparece si el origen la trae |

La lista de grupos sale de `MiGuguel.dpr` (cada bloque `{$IFNDEF SIN_<GRUPO>}` es un grupo), más `makerai`, que no es un bloque del `.dpr`. Esta tabla tiene que nombrar todos: `tools\comprobar-manuales.ps1` falla si falta alguno o sobra uno que ya no existe.

Cuantos más grupos marques, más grande es el proyecto. Si solo necesitas un programa sencillo, no marques ninguno.

## Compilar

Pulsa **Compilar** en la lista de proyectos. La compilación tarda unos segundos y corre en segundo plano.

- Para ver el resultado, pulsa **estado y log**. Verás `Estado: ok`, `Estado: fallo` o `Estado: en curso`, y las últimas líneas del compilador.
- El ejecutable queda en la carpeta del proyecto, con el mismo nombre que el proyecto.
- Hace falta RAD Studio 37 instalado en `C:\Program Files (x86)\Embarcadero\Studio\37.0`.

## Ejecutar un proyecto web

1. Abre una consola en la carpeta del proyecto, o haz doble clic en el `.exe`.
2. Abre `http://127.0.0.1:6969/` en el navegador.
3. Para parar el servidor, pulsa **Ctrl+C** en su ventana.

El proyecto web lleva sus propios estilos y su logo, en la carpeta `estaticos`. Si borras esa carpeta, la página sale sin formato.

## Usar el MCP de un proyecto custom

Con el proyecto en marcha, conéctalo a Claude Code desde la carpeta en la que vayas a trabajar:

```
claude mcp add --transport http mi-proyecto http://127.0.0.1:6969/mcp
```

Primero indexa la carpeta del código en `/utilidades`: sin índice, las herramientas no encuentran nada. `leer_archivo` solo lee archivos del índice, 400 líneas como mucho por llamada (`desde` y `hasta`). Solo atiende a clientes de esta máquina: una petición con otro `Host` u `Origin` recibe 403. No es el MCP de MiGuguel: no tiene las otras herramientas ni la auditoría.

## Abrir, borrar y mover proyectos

- **Abrir carpeta:** el botón de la lista abre la carpeta del proyecto en el Explorador.
- **Borrar:** borra la carpeta del proyecto. Antes para su ejecutable (Ctrl+C) y cierra el proyecto si lo tienes abierto en Delphi, porque Windows no deja borrar un archivo en uso.
- **Mover:** si es de modo copia, muévelo entero. Si es de modo enlace, el proyecto depende de la carpeta de MiGuguel: no lo muevas sin ella.

## Problemas frecuentes

- **«No se encuentra RAD Studio»:** el compilador no está en la ruta de arriba. Instala RAD Studio 37 o no puedes compilar desde TuGuguel.
- **«Ya existe un proyecto con ese nombre»:** elige otro nombre o borra el anterior.
- **«No hay un trabajo miguguel indexado»:** MiGuguel no tiene su índice. Indexa la carpeta de MiGuguel desde la página de trabajos.
- **La página web sale sin estilo:** falta la carpeta `estaticos` del proyecto. Vuelve a crear el proyecto, o copia `app.css`, `tema.css` y `logo.svg` desde `estaticos` de MiGuguel.
- **El puerto 6969 está ocupado:** otro programa lo usa. Para el proceso que lo tiene.
