<!-- traduccion-de: docs/CLIENTES_MCP.md huella: 7176afe4fd21 -->
# Connecting MCP clients to MiGuguel

> English translation of [CLIENTES_MCP.md](../CLIENTES_MCP.md). The Spanish version is the reference: if they differ, it is the one that holds.

MiGuguel exposes its index as an MCP server at `http://127.0.0.1:8080/mcp` (the port is the one in `Puerto` in `MiGuguel.ini`). There are two ways to connect it:

- **Over HTTP**, directly: Claude Code.
- **Over stdio**, through the bridge `puente\MiguguelPuente.exe`: Claude Desktop and Codex, which need a program that speaks stdio.

Before connecting any client, the MiGuguel server must be running. If it is not, the tools fail.

The tools (171) are listed in `docs\HERRAMIENTAS_MCP.md`.

**Response language.** The descriptions of the tools and the text of their responses come out in the language of the `Idioma` key of `MiGuguel.ini` (`es` or `en`). With `Idioma=auto`, each request chooses with its `Accept-Language` header, and a client that does not send one gets Spanish. Tool and parameter names are the same in every language.

## Claude Code

There are two ways. Both point to the same URL.

**1. With the project's `.mcp.json` file.** It is already included in the MiGuguel root:

```json
{
  "mcpServers": {
    "miguguel": {
      "type": "http",
      "url": "http://127.0.0.1:8080/mcp"
    }
  }
}
```

**2. With the `claude mcp add` command** (works for any folder):

```
claude mcp add --transport http miguguel http://127.0.0.1:8080/mcp
```

If you change the `Puerto` of `MiGuguel.ini`, change the URL too.

**Lazy loading: only the essential ones.** The full list takes about 178,000 characters. By default (the `McpHerramientas=esenciales` key, or `?herramientas=esenciales` in one client's URL), the server announces 23: the ones to search and read, the ones for before and after a change, the mailbox, `registrar_accion` (the log of what was done) and four entry tools. One of them, `perfil_de_trabajo`, gives the recipe of tools for what you are doing (inspecting someone else's project, refactoring legacy code, debugging, reviewing, auditing or coordinating). The others still exist: `catalogo` says which ones fit a task, `ayuda_herramienta` returns the parameters, the risk and an example of any of them, and `usar` runs it with the same rules (modules, confirmation, read-only and audit under the name of the real tool). The instructions the server gives on connecting explain that flow. `?herramientas=todas` announces the full list to one client (and `McpHerramientas=todas`, to every client). It can be combined with `?modulos=`:

```
http://127.0.0.1:8080/mcp?herramientas=esenciales
```

**Only the ones that read.** With `?herramientas=lectura`, that client can only read: the server announces the tools that neither write nor run processes (121 with every group), and rejects any other even if it is called by name or through `usar`. The rejection is recorded in `auditoria_mcp`. Unlike `esenciales` and `todas`, it does not only change what is announced. Use it to connect a program of yours that must not touch anything. The list is sent whole, in a single page, because some clients do not ask for the next one. It is not a permission: whoever can change the client's URL can remove it; for the whole server there is the `SoloLectura` key.

```
http://127.0.0.1:8080/mcp?herramientas=lectura
```

**Fewer tools for a client.** Every tool the server announces is context tokens in every session. With `?modulos=` in the URL, that client only sees the groups you ask for (`basico` is always there): `http://127.0.0.1:8080/mcp?modulos=basico,calidad,revision`. It only restricts: a group switched off in the server's `Modulos` key stays off even if the client asks for it, and a tool from a group you did not ask for is rejected if a call is attempted. This project's `.mcp.json` asks for `basico,calidad,revision,equipo,coordinacion` and leaves out `ia`, `documentacion` and `gugullm` (13 tools out of 160). The groups are `basico`, `revision`, `calidad`, `equipo`, `coordinacion`, `ia`, `documentacion` and `gugullm`.

## Claude Desktop

Claude Desktop connects to MiGuguel through the stdio bridge. Add the server in `claude_desktop_config.json` (in `%APPDATA%\Claude\`):

```json
{
  "mcpServers": {
    "miguguel": {
      "command": "E:\\claudecode\\googleme\\MiGuguel\\puente\\MiguguelPuente.exe",
      "args": ["http://127.0.0.1:8080/mcp", "3660"]
    }
  }
}
```

Restart Claude Desktop after saving the file.

## Codex

Codex reads its configuration from `~/.codex/config.toml` (on Windows, `%USERPROFILE%\.codex\config.toml`). Add this block:

```toml
[mcp_servers.miguguel]
command = 'E:\claudecode\googleme\MiGuguel\puente\MiguguelPuente.exe'
args = ["http://127.0.0.1:8080/mcp", "3660"]
startup_timeout_sec = 20
tool_timeout_sec = 3660
```

### Why `tool_timeout_sec` matters

By default Codex cuts off a call to an MCP tool after 60 seconds. Some MiGuguel tools take longer (for example, the ones that query the chat model or walk through a large index). With the default value, Codex would report an error even though MiGuguel is still working.

`tool_timeout_sec = 3660` matches the bridge's waiting time (the second value of `args`, 3660 seconds). That way the bridge does not cut off before Codex does.

There is a second limit on MiGuguel's side: the `McpTiempoMaximoSeg` key of `MiGuguel.ini` (60 seconds by default, 0 = no limit, maximum 3600). If a tool goes over that time, MiGuguel answers with an error even if the client waits longer. For a slow tool to get to answer, raise `McpTiempoMaximoSeg` as well.

## Logging the communications

With `McpRegistro=1` in `MiGuguel.ini`, MiGuguel keeps every message that reaches it through `/mcp` and the response it returns (including rejected ones, such as a disallowed `Origin`). It goes to `datos\mcp\mcp-AAAAMMDD.jsonl`, one file per day and one JSON line per exchange, with `t`, `cliente`, `metodo`, `herramienta`, `estado`, `ms`, `entrada` and `salida`. It does not keep headers. Since both Claude Code and the stdio bridge go through here, every client is recorded. It is off by default because the messages can carry code and paths; `McpRegistroDias` (30) and `McpRegistroMaxCaracteres` (20000) limit what is kept. It removes the tokens, keys and signatures it recognises, but it is a safety net, not a guarantee.

Apart from that log, there is an **always-on audit** of every call (`mcp_auditoria`, `McpAuditoriaDias`, 90 by default): tool, risk, result, time, client, job and a redacted summary of the arguments, without the response. It is queried with the `auditoria_mcp` tool.

## SSE stream (prototype, optional)

By default `/mcp` answers one JSON per request and `GET /mcp` gives 405. There is a prototype of the «Streamable HTTP»
transport with SSE (`MiGuguel.Web.Mcp.Flujo`). It is only used if the client asks for `/mcp?sse=1` **and** sends
`Accept: text/event-stream`. Claude Code already sends that `Accept`, but without `?sse=1` it still gets the usual JSON.
To try it, change the client's URL to `http://127.0.0.1:8080/mcp?sse=1`.

- **POST:** the response arrives as a `message` event of a `text/event-stream` stream. If the request carries
  `params._meta.progressToken`, while the tool works `notifications/progress` arrives with its **real progress**
  (`progress` out of `total` = 1,000,000, which never goes back, and a `message` such as «referencias: archivo 150 de 874 (70 %)»),
  at most once a second and only when it changes. It is reported by `auditoria_completa` (one stretch per section) and by
  everything that goes through the count of visible usages (`codigo_dificil`, `muertas_confianza`...). A tool that does not
  report sends the seconds it has been running every 5 s, as before. Without `progressToken`, a comment every 5 s so that the
  connection does not expire. The `McpTiempoMaximoSeg` limit stays the same.
- **Cancel:** `notifications/cancelled` with the `requestId` of a running call cancels it, with `?sse=1` or without it,
  if it comes from the same client (the same IP and the same User-Agent). The tool notices on its next step and answers
  that it was cancelled at the client's request; the ones that do not check for cancellation finish anyway.
- **GET:** opens a long stream with a heartbeat every 15 s, through which the server can send notices (`TFlujoMcp.Publicar`).
  At most 4 streams can be open at once and the fifth gets 503. When the server stops, the streams close in less than
  a second.
- **Tool list:** `initialize` over `?sse=1` announces `capabilities.tools.listChanged`; without `?sse=1` it is not
  announced, because that client has nowhere to receive the notice. When pastree or Atlas is switched on or off in `/estado`,
  their tools change description (while they are off they carry a note saying that they are switched off) and
  `notifications/tools/list_changed` arrives through the open GETs, so that the client asks for `tools/list` again.
- The same defences as the JSON: local `Host` and `Origin` (403 if not) and the same audit and log.

Live test on an isolated copy: `tools\probar-mcp-sse.ps1 -Ejecutable <MiGuguel.exe compiled separately>`.

## Paginated lists and resources

`tools/list` returns 50 tools per page. If the response carries `nextCursor`, there are more: ask for the list again with `params.cursor` set to the value received, until `nextCursor` no longer comes. A client that does not follow the cursor will only see the first 50 tools.

The server exposes two read-only resources, with `resources/list` and `resources/read`:

- `miguguel://docs/herramientas-mcp`: the tool table (`docs/HERRAMIENTAS_MCP.md`).
- `miguguel://docs/manual-usuario`: the user manual (`docs/MANUAL_USUARIO.md`, or its translation `docs/en/MANUAL_USUARIO.md` if the request is in English).

Only those two documents are read: the client does not give file paths.

## Programs built with MakerAI

MakerAI's MCP client (`TMCPClientHttp`) connects directly, without the bridge:

```pascal
Cliente.URL := 'http://127.0.0.1:8080/mcp?herramientas=lectura';
Cliente.Params.Values['URL'] := Cliente.URL;
Cliente.Params.Values['RpcEndpointSuffix'] := '';
Cliente.Params.Values['Timeout'] := '20000';
```

- **Ask for `lectura`.** That client does not ask for the next page of `tools/list`: with `todas` it would only see the first 50.
- **Empty `RpcEndpointSuffix`**, because MiGuguel answers at `/mcp`, with nothing after it.
- **A useful first recipe**, the review of the day: `bitacora` (`horas=24`), `diff_semantico`, `cobertura_de_cambio`, `hallazgos` (`severidad=grave`) and `puerta_de_commit`, all with `root` and the name of the job. The panel already has the same one, in `/recetas`.

It is checked with `tools\probar-recetas.ps1 -MakerAi`.

## Alongside an IDE MCP

A client can have both MiGuguel and an MCP server of the Delphi IDE at the same time: on the development machine there is one (`mcpcore`) with `compilar_proyecto` (dcc64 with the IDE's Library path, over an allow-list of projects), Pascal script sessions and DLL search, plus the RAD Studio debugging skills. They do not step on each other; each does its own thing:

| To | Use | Why |
|---|---|---|
| Search, read, see usages, impact, risk and tests of a unit | MiGuguel | It is the index: the IDE does not have it |
| Compile the IDE's projects (the ones on its allow-list), with its Library path | the IDE MCP | It knows the IDE's paths and packages |
| Compile MiGuguel or a single unit, without touching the running executable | MiGuguel (`compilar_unidad`, `comprobar_proyecto`) | It compiles in `dcu\compilar-unidad` and in temporary folders |
| Debug step by step, breakpoints, inspect variables | the IDE's debugging skills | MiGuguel does not run the debugger |
| Understand a compiler error | MiGuguel (`explicar_error`), with whatever compiler output you have | It gives the routine at that line and the similar cases on record |

`explicar_error` accepts dcc64 output wherever it comes from, including the IDE's `compilar_proyecto` (`ruta.pas(123) Error: E2003 …`), and the IDE and MSBuild format with a column (`ruta.pas(123,5): error E2003: …`). The file has to be in an indexed job; if it is not, it says so and asks you to reindex.

There is a difference worth keeping in mind: MiGuguel's tools that run something ask for `confirmar=1` and are recorded in its audit (`auditoria_mcp`); the IDE MCP's tools follow their own rules and do not go through that audit.

## Without MCP: the console command

`consola\mg.exe` queries the index from a console. It serves a person, a script and an agent that cannot use MCP: it runs it like any other command. It needs MiGuguel running and it only reads. Its commands and messages are in Spanish.

| Command | What it gives |
|---|---|
| `mg buscar <text>` | Lines of code, with the same syntax as the Search page |
| `mg usos <name>` | Where an identifier is used |
| `mg dependencias <unit>` | Which units it uses and which ones use it |
| `mg rutina <name>` | The code of a routine |
| `mg unidad <name>` | The card of a unit |
| `mg trabajos` | The indexed jobs and their folder |

- **The job is the one of the folder you are in.** If it is in none, `buscar`, `usos` and `dependencias` look in all of them, and the others ask for `--trabajo <name>`. With `--todos` it looks in all of them.
- **Another port:** `--url http://127.0.0.1:8090`, or the environment variable `MIGUGUEL_URL`.
- **Exit code:** 0 fine, 1 MiGuguel answered with an error, 2 the command is badly written, 3 MiGuguel does not respond. Warnings and errors go to the error output.
- **Accents:** when redirected, the output is UTF-8. In Windows PowerShell 5.1, to keep it in a variable, first run `[Console]::OutputEncoding = [Text.Encoding]::UTF8`.
- **It is in the audit** as `mg-consola`.

It comes in the package; with the source code, compile it with `consola\construir.cmd`. For an agent to use it in a project, put this in its `AGENTS.md` or `CLAUDE.md`, with the path of your `mg.exe`:

```
To search the Delphi code use `mg` before grep: `mg usos <name>` says who uses an identifier,
`mg rutina <name>` gives the code of a routine and `mg dependencias <unit>` which units use it. `mg ayuda` shows everything.
If it exits with 3, MiGuguel is stopped: use grep and say so.
```

MCP is still the complete way: it has all the tools, their permissions and checked arguments.

## Configuration summary

| Client | How it connects | Where it is configured |
|---|---|---|
| Claude Code | Direct HTTP | The project's `.mcp.json` or `claude mcp add` |
| Claude Desktop | stdio bridge (`MiguguelPuente.exe`) | `claude_desktop_config.json` |
| Codex | stdio bridge (`MiguguelPuente.exe`) | `~/.codex/config.toml` |
| Programs with MakerAI | Direct HTTP, with `?herramientas=lectura` | In the program itself (`TMCPClientHttp`) |

The bridge accepts two optional arguments: the server URL and the seconds to wait. Without arguments it uses `http://127.0.0.1:8080/mcp` and 3660 seconds.

---

Copyright: Antonio Alcazar Ruiz 2026
