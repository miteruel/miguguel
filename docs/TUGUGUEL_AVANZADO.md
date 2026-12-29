# TuGuguel: documentación para mantenimiento

Este documento es para quien mantiene MiGuguel. Explica cómo se calcula lo que TuGuguel copia, dónde están las piezas y qué reglas hay que respetar. Para el uso normal, ver `TUGUGUEL_BASICO.md`.

## Piezas

| Unidad | Papel |
|---|---|
| `MiGuguel.Nucleo.TuGuguel` | Planifica, crea, compila y consulta proyectos. |
| `MiGuguel.Web.Controladores.TuGuguel` | Panel `/tuguguel`. |
| `MiGuguel.Web.Mcp.TuGuguel` | Herramientas MCP `tuguguel_*`. |
| `MiGuguel.Web.Rutas.TuGuguel` | Rutas del panel, registradas en `TRegistroRutas`. |
| `MiGuguel.Web.Minimo.Servidor` / `.Enrutador` | Servidor y enrutador de la web mínima. |
| `MiGuguel.Nucleo.Contratos` | Interfaces `IConexiones` e `IConfiguracion`. |
| `MiGuguel.Nucleo.Servicios` | Adaptadores por defecto y `TServicios` (punto de composición). |
| `MiGuguel.Nucleo.ConfiguracionMinima` | Configuración de los proyectos custom (`custom.ini`). |
| `MiGuguel.Web.Custom.Arranque` / `.Busqueda` | Arranque y página de búsqueda del proyecto custom. |

## Cómo se calcula el cierre

- **No se usa el índice.** `Planificar` lee las cláusulas `uses` de los `.pas` de `src\` directamente del disco. Antes se usaba el índice y un índice desactualizado daba un cierre incompleto (falló con `Datos.Bloqueos`).
- **La partida** es la base de consola (`Base`), o la base web (`BaseWeb`) si el tipo es web, más las unidades de los grupos elegidos y las unidades extra (`AExtra`).
- **Los grupos** se leen de `MiGuguel.dpr`: los bloques `{$IFNDEF SIN_<GRUPO>}` y las unidades `in` que contienen. No hay una lista escrita a mano: si añades una unidad a un grupo en el `.dpr`, el generador la ve.
- **Las unidades de terceros** (RTL, FireDAC, MakerAI) no entran en el cierre: son cosa del compilador. Sí se añaden las rutas `-U` de `vendor\MakerAi-13\Source` cuando el proyecto las necesita.
- **Cierre medido:** consola base, 7 unidades; web mínima, 3 unidades (unas 375 líneas); grupo Equipo sobre la web mínima, 90 unidades; indexador más búsqueda, 40 unidades sin nada de semántica; proyecto custom base, 50 unidades.

## Crear

- **Modo copia:** copia cada unidad byte a byte y su `.dfm` si lo tiene. En web copia también `estaticos\app.css`, `tema.css` y `logo.svg`, y `sqlite3.dll`. Copia `docs\TUGUGUEL_BASICO.md` como `LEEME.md`.
- **Modo enlace:** no copia unidades. El `.dpr` usa rutas absolutas a `src\` del origen, y el `-U` apunta también al origen.
- **El `.dpr`** lista las unidades y termina con el programa principal. Para consola, un `Writeln`. Para web, crea `TServidorMinimo` en el puerto 6969, llama a `Iniciar` y espera con `while True do Winapi.Windows.Sleep(1000)`. Por eso el servidor sigue hasta Ctrl+C aunque la entrada estándar esté cerrada.
- **`compilar.cmd`** hace `cd /d "%~dp0"` primero. Sin eso, `salida\estado.txt` se escribe en el directorio desde el que se lanzó y no en el proyecto. Usa el RAD Studio de la variable `BDS`, y si no está definida, el de Delphi 13 en su carpeta habitual; si allí no lo encuentra, el estado es `fallo` y el log lo dice.

## Compilar y estado

- `Compilar` lanza el `.cmd` con `ShellExecute` en segundo plano. El estado se escribe en `salida\estado.txt` (`en curso`, `ok`, `fallo`) y el log en `salida\compilacion.log`.
- Las pruebas de nivel 2 usan `CreateProcess` y esperan el resultado, porque necesitan saber el código de salida.

## Web mínima

- **Servidor:** `TServidorMinimo` usa WebBroker sobre Indy, con un `TModuloMinimo` que tiene un `.dfm`. Sin `.dfm`, el constructor normal de `TWebModule` busca el recurso de la clase y falla con `EResNotFound`. `CreateNew` evita ese fallo pero deja la acción por defecto sin configurar (500). El `.dfm` es la forma que funciona.
- **Arranques:** `TServidorMinimo.RegistrarArranque` añade acciones que se ejecutan antes de abrir el puerto. Así un proyecto puede abrir su base sin que el generador toque el programa principal.
- **Rutas:** el enrutador mínimo consulta primero sus propias rutas (`/`, `/estado`), luego sirve `/estaticos/...` desde la carpeta junto al ejecutable (rechaza `..`) y después delega en `TRegistroRutas`. Los 404 salen por ahí.

## Inyección de dependencias (fase 1 y 2)

- **Fase 1:** `IConexiones`, `IConfiguracion` e `IPlantillas`, con adaptadores que reenvían a lo que ya existe. `TServicios` y `TServiciosWeb` permiten fijar otra implementación (`FijarConexiones`, `FijarConfiguracion`, `FijarPlantillas`). Las pruebas usan dobles.
- **Fase 2:** el grupo Equipo ya usa `TServicios` en lugar de `TAplicacion` y `TFabricaConexiones`. Los demás grupos siguen igual.
- **Pendiente:** `MiGuguel.Nucleo.Servicios` depende de `TAplicacion` en sus adaptadores. Un proyecto que solo necesite los contratos debe importar `Contratos`, no `Servicios`.

## Proyecto custom

- **Qué lleva:** `TTuGuguel.ExtrasCustom` = indexador, búsqueda, `ConfiguracionMinima`, `Arranque` y `Busqueda`. Se planifica con `AWeb = True` y `AExtra = ExtrasCustom`.
- **Configuración:** `custom.ini` junto al ejecutable, con `[Servidor] Puerto`, `NombreGugu`, `SoloLectura`, `McpToken`, y `[Datos] Base`. Las claves que faltan toman su valor por defecto. `McpToken` (vacío por defecto) protege `POST /mcp`: si tiene valor, el MCP exige además «Authorization: Bearer <token>» y responde 401 sin él (`TMcpCustom.TokenValido`, que compara en tiempo constante).
- **Base:** `datos\indice.db` junto al ejecutable. El arranque llama a `TFabricaConexiones.Inicializar` y a `TMigraciones.Aplicar`.
- **Código** (`MiGuguel.Web.Custom.Codigo`, la registra en `TRegistroRutas`): `/archivo`, `/dependencias`, `/api/buscar`, `/api/usos`, `/api/dependencias` y `POST /mcp`. Las consultas están en `MiGuguel.Web.Custom.Consultas` y el JSON-RPC en `MiGuguel.Web.Custom.Mcp`; esas dos no registran rutas, así que las prueban las pruebas de MiGuguel (`MiGuguel.Tests.CustomMcp`). El MCP no enlaza `MiGuguel.Web.Mcp`, que arrastra todos los grupos: comprueba el origen con `TDireccionLocal` (Nucleo, la misma que MiGuguel) y responde `initialize`, `ping`, `tools/list` y `tools/call`, sin lotes ni SSE.
- **Archivos:** `/archivo` y `leer_archivo` solo abren archivos que están en el índice (por id, o por una ruta que `TNotas.IdArchivo` encuentra); nunca una ruta cualquiera.
- **Inicio y navegación:** salen de `TRegistroRutas`: solo se enlaza lo que el proyecto lleva (la web mínima ya no enlaza `/buscar` ni `/utilidades`).
- **Authorization:** `TServidorMinimo` deja pasar cualquier esquema (`OnParseAuthentication`). Sin eso, Indy solo entiende «Basic» y responde a «Bearer» con «Unsupported authorization scheme» antes de llegar al enrutador.
- **CSRF:** el enrutador mínimo rechaza (403) un método que no sea GET o HEAD con un `Host` que no sea local o un `Origin` distinto del `Host` (`TDireccionLocal.OrigenPermitido`).
- **En el panel:** tipo «Web custom» de `/tuguguel`.

## Reglas que no hay que romper

1. **No enlazar las unidades custom en `MiGuguel.dpr` ni en las pruebas de MiGuguel.** Su página `/buscar` se registra en `TRegistroRutas`, que también usa el enrutador de MiGuguel. Si las dos se enlazan, la de MiGuguel queda tapada. Lo mismo vale para `MiGuguel.Web.Custom.Codigo` (`/dependencias`, `/archivo`, `/mcp`). `Custom.Consultas` y `Custom.Mcp` sí se enlazan en las pruebas, porque no registran rutas.
2. **No compilar un proyecto que esté en marcha.** Windows no deja sobrescribir el `.exe`. Para el proceso antes de recompilar.
3. **No cambiar las rutas de `Planificar` a la base de datos.** El cierre debe salir de los archivos, no del índice.
4. **Mantener los `.dfm` junto a los `.pas` que los usan.** El generador los copia; si los mueves, los proyectos dejan de compilar.
5. **Mantener la copia de `sqlite3.dll` y `estaticos`** en la lista de `Crear`. Sin ellas, los proyectos arrancan y no abren la base o no tienen estilo.

## Pruebas

- **Nivel 1** (`MiGuguel.Tests.TuGuguel.pas`, fixture temporal): planificación, nombres, cierre, copia, `.dfm`, `.dpr`, modo web.
- **Nivel 2:** compila un proyecto real de consola y uno web con `compilar.cmd`, y comprueba `ok` y `fallo`.
- **Nivel 3:** arranca el proyecto web o custom en el 6969, pide `/`, `/estado`, `/estaticos/...` y `/buscar`, y para el proceso. En el custom indexa `src\Nucleo` y prueba también `/archivo`, `/dependencias`, la API JSON y el MCP con un `McpToken` en `custom.ini` (401 sin el token o con otro, 200 con él, y 403 desde otro origen aunque lleve el token). Si el 6969 está ocupado, la prueba falla con un mensaje claro.

Todas las pruebas de TuGuguel corren con `probar-tuguguel.cmd`, separado de las pruebas de MiGuguel.
