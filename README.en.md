<!-- traduccion-de: README.md huella: 52841bc5b9e6 -->
# MiGuguel

> English translation of [README.md](README.md). The Spanish version is the reference: if they differ, it is the one that holds.
>
> Documentation in English: [user manual](docs/en/MANUAL_USUARIO.md) · [MCP clients](docs/en/CLIENTES_MCP.md). The rest is in Spanish: [programmer's manual](docs/MANUAL_PROGRAMADOR.md) · [Claude Code manual](docs/MANUAL_CLAUDE_CODE.md) · [hooks manual](docs/MANUAL_HOOKS.md) · [decision models](docs/MANUAL_MODELOS_DECISION.md) · [TuGuguel basics](docs/TUGUGUEL_BASICO.md) · [TuGuguel advanced](docs/TUGUGUEL_AVANZADO.md) · [rules for Claude Code](CLAUDE.md)

![MiGuGuEl](miguguel-lupa-512px.png)

**MiGuguel helps programmers follow and control the projects they develop with AI agents:** what they asked for, what the agent did, what changed, what failed and why the code is the way it is.

It is a local program for Windows, designed mainly for Object Pascal. It indexes and searches code, records what the agents do and shows it in a web panel. It also has an MCP server so that Claude Code, Codex or Claude Desktop can query your code. It is written in Delphi 13 (WebBroker, WebStencils and htmx) and stores everything in SQLite with FTS5. It only listens on `127.0.0.1`: it runs on your machine and nothing leaves it.

The interface and the MCP responses can be in Spanish or English: the `Idioma` key of `MiGuguel.ini` (`es`, `en` or `auto`, which follows each request's `Accept-Language` header).

<!-- distribucion:inicio (lo escribe tools/actualizar-descargas-readme.ps1) -->
## Download

| Download | Size | SHA-256 |
|---|---|---|
| Windows installer: [MiGuguel-instalador-1.3.0.exe](../../releases/download/v1.3.0/MiGuguel-instalador-1.3.0.exe) | 14.8 MB | `7fcddc34fa9c146512a284c977b4446f0d13dbe8ce8060be063a283fef0a09d3` |
| Portable version (zip): [MiGuguel-1.3.0.zip](../../releases/download/v1.3.0/MiGuguel-1.3.0.zip) | 14.0 MB | `27cfdd64eea8ec3217beff0e75c61db3fc47c68becda144b5264ad640ff2f07c` |

The same checksums, in [MiGuguel-1.3.0.sha256.txt](../../releases/download/v1.3.0/MiGuguel-1.3.0.sha256.txt). To check what you downloaded, in PowerShell: `Get-FileHash .\MiGuguel-instalador-1.3.0.exe`. The installer is not signed: Windows may warn when you open it.
<!-- distribucion:fin -->

## The problem: keeping up with an agent

With an AI agent, writing code is no longer the slow part. The hard part is knowing what has been done. In one afternoon it can touch dozens of files, run hundreds of commands and leave several commits. The programmer is still responsible, but has no longer written every line.

| Difficulty | What happens in practice |
|---|---|
| **The reason gets lost** | The code stays in git, but the reason stayed in a conversation that nobody reads again |
| **The agent tells its own version** | It says "the tests pass", and that may be true, incomplete or a mistake. Something has to check it |
| **Less is reviewed than is produced** | Reading carefully takes longer than generating, and you end up accepting without looking |
| **Every session starts from scratch** | What was tried and ruled out is proposed again weeks later |
| **There is more than one agent** | Claude in one window, Codex in another, and both on the same files |
| **Coming back is costly** | After a few days away from the project, you do not know where it stood or what is left |

Asking the agent to write it down is not enough. In this very project, the instructions asked it to note every step, and in a whole session it did not do so once. The automatic record, on the other hand, kept noting the commands without anyone having to remember. That is where MiGuguel's main idea comes from: **what matters for control cannot depend on the agent's memory.**

## The tools change, and so does the way of working

Working with agents is recent and there is no settled method. The models change, and so do the programs and what each one allows. MiGuguel has had to change with them:

| The initial idea | What turned out | Now |
|---|---|---|
| A good search engine will make the agent better | In a small repository, the agent already finds what it needs with its own tools | The main purpose is to inform the person |
| The more MCP tools, the better | Announcing them all costs more and gets no more right | 23 are announced and the rest are within reach |
| The agent will note what it does | It forgets | The hooks note it, silently |
| What works for one agent works for another | Claude Code and Codex do not offer the same hooks or the same data | One shared record, with an installer for each |

What is MCP or hooks today may be something else tomorrow. That is why the valuable part (the index, the requests, the log) lives in the core and in your database, and the connections to each agent are kept as thin as possible.

## A base to build on, not a finished product

MiGuguel is not the only way to do this, and probably not the best one either. It is a starting point that works, made by one person and several AIs, so that whoever starts a new project can follow it from day one.

That recursive nature has let MiGuguel take part in its own creation. Programmer, models and result form a kind of symbiosis, and its own MCP tools have been used to analyse and improve the project's code.

**What it already gives you:** each request with its answer and its changes, each command with its result, and a search that crosses it all with the code, the commits and the decisions.

**What can be done better:**

- The Pascal analysis works by name and does not resolve types, so it sometimes confuses two methods with the same name.
- It has been tested less with Codex than with Claude Code.
- The check of what the agent says against what was seen only recognises clear sentences about tests, builds and commits.
- It has been used mostly in its own development. It still needs to be tried in other people's projects and in teams of several people.

What is tried and does not work out is also kept, with its figures, in [EXPERIMENTOS_FALLIDOS.md](docs/EXPERIMENTOS_FALLIDOS.md). What is left to do, in the [roadmap](docs/HOJA_DE_RUTA.md) (both in Spanish).

## The person is in control

**MiGuguel exists so that the person can know and decide**, without depending on what the agent says about itself. For that it uses two different connections, which complement each other:

| | MCP | Hooks |
|---|---|---|
| What it is | A door: the agent asks MiGuguel questions and requests things | A witness: Claude Code or Codex tell MiGuguel what happens |
| Who triggers it | The model, when it sees fit | The program, every time the event happens |
| Can it be forgotten? | Yes | No, if it is installed and accepted |
| Whom it mainly serves | The agent, to work with better information | The person, to know what happened and set limits |
| Example | `search_code`, `antes_de_cambiar` | `hook-bitacora.ps1`, `hook-encargo.ps1` |

With both, what the agent **says** is checked against what was **seen**: if it declares that the tests pass and the hook saw them fail, the log marks it as «contradicha» (contradicted).

**What you can look up**

| Your question | Where |
|---|---|
| What needs my attention today? | `/atencion` |
| What was done today or this week? | `/mi-dia` |
| What did I ask, what did it answer and which files changed? | `/encargos` |
| Which commands did it run and which failed? | `/bitacora` |
| Why is this file the way it is? And this line? | "How it got here", when viewing the file, or click the line number |
| If I undo what it did, what would happen to each file? | The request, with `EncargosFotosDias` set. For now it only shows it |
| Which errors keep coming back? Which files give the most trouble? | `/fallos-repetidos`, `/archivos-conflictivos` |
| Where was this discussed? Was it already done or tried? | `/buscar-todo` |
| What did they say to each other? | `/dialogos` |
| What did the agent ask MiGuguel for? | `/uso-mcp` |

**Attention: the first page to open.** When agents work on several projects, the hard part is not finding the information but knowing what to look at first. `/atencion` looks at all the repositories in the indexed folders at once and shows only what asks something of you:

| Shown | Why it matters to you |
|---|---|
| **Requests to review** | They finished in the last 14 days and changed files, ended up failing or are waiting for your answer. Failing ones first. If the agent said the tests pass and that was not seen, it tells you too |
| **Code changed after the last tests** | What was tested is not what is there now |
| **Uncommitted changes** | Work that can be lost, with the requests that touched it |
| **Commits that are only on this disk** | If the disk fails, they are lost |

When you have reviewed a request, press **Reviewed** and it leaves the list; if the agent goes on working on it afterwards, it comes back. If nothing is pending, the page says so in one line. The "Attention" link is on the home page and in almost every menu, with the number of requests to review.

Requests are only shown for the projects you put in `EncargosTrabajos`; without that you will see only what git knows. The page warns, it does not judge: a request not being there does not mean it is right.

**Requests and the log are not the same.** A **request** is what you asked for, with the answer, the files and the commits that came of it. The **log** is what the agent did to get there: each edit and each command, and whether it gave an error. Start with the request to know *what came out*, and go down to the log when something does not add up and you want to know *how*.

**Search everything, when you do not know where to look.** The reason for a change is hardly ever in the code: it is in a conversation, a commit or an experiment that went wrong. `/buscar-todo` searches requests, decisions, commits, log, dialogues and code at once. Use it **before asking for something**, in case it was already done or ruled out; **when you come back to a project** after a while; and when you remember talking about it, but not where. It only finds what was kept.

The full comparison is in the [user manual](docs/en/MANUAL_USUARIO.md), "What has been done".

**What you decide:** which projects keep your requests (`EncargosTrabajos`; none by default), for how long, what is deleted, what is archived and which tools each agent sees. You can also put a **brake** on Codex in any project (`-Freno`) so that `git push`, `git reset --hard` and `git clean` are your decision; with Claude Code, for now, it only comes in the MiGuguel repository ([hooks manual](docs/MANUAL_HOOKS.md), in Spanish). Your requests and the answers are not handed to any agent over MCP.

**What it cannot do:** hooks only see the moments each program offers, and with MiGuguel stopped nothing is recorded. It is information for you to decide with, not a substitute for reviewing the code.

**How to integrate them**

1. Start MiGuguel and index your project.
2. Connect the MCP: `claude mcp add --transport http miguguel http://127.0.0.1:8080/mcp`. For Codex, see [CLIENTES_MCP.md](docs/en/CLIENTES_MCP.md).
3. Install the hooks. In the MiGuguel folder, Claude Code already has them. For another project and for Codex, see the [hooks manual](docs/MANUAL_HOOKS.md) (in Spanish).
4. Choose what is kept: `EncargosTrabajos` in `MiGuguel.ini`, and restart.
5. Ask for a small change and check that it shows up in `/encargos` and `/bitacora`.
6. Open `/atencion`: it will be there, waiting for review.

If you prefer to be guided, open **Tools > Setup assistant** (`/asistente`): it explains each AI, MCP and recording option, leaves the advisable ones ticked and writes nothing until you confirm.

Each works without the other: with only the hooks you have the record, and with only the MCP the agent has the tools, but you only know what it declares.

## Main parts

| Part | What it does | Where |
|---|---|---|
| Index and search | Indexes code folders and searches by words, phrases, symbols, usages and dates. Reindexing only rereads what changed. | `/trabajos`, `/buscar` |
| Pascal analysis | Symbols, usages, dependencies, inheritance, difficult code, duplicates and routines with no usages. | `/dependencias`, `/arbol-clases`, `/duplicados`, `/muertas` |
| Semantic search | Searches by meaning with Ollama embeddings, and in hybrid mode mixes keywords and meaning. | `/buscar` (Semantic and Hybrid tabs) |
| Ask the code | Answers in natural language and cites the fragments it relies on. | Ask tab |
| Findings | Hints per unit to review and mark: static detectors and, optionally, a model. | `/hallazgos` |
| MCP server | 171 tools for Claude Code, Codex and Claude Desktop. | `/mcp` endpoint |
| MCP usage | Every call audited; per tool, its trend over the last four weeks, errors and times, and the ones never used, grouped with their reason. | `/uso-mcp` |
| CSV analysis | Profile of each column and natural-language questions with Ollama. Delphi does the calculation, not the model. | `/csv` |
| Data schema | Records, fields and relations of each table in the database. | `/esquema` |
| Plots | Duplicate folders in very large repositories, by the hash of each file (also over 2 GB), with a filter by files per folder. | `/parcelas` |
| My rules | Tell it what you want pointed out, in the code or in what the agents do, by putting conditions together with blocks. It shows up in Attention; it only warns. | `/mis-reglas` |
| Recipes | Your own reports: chain read-only tools with blocks, run them together on a job and see what has changed since last time. | `/recetas` |
| Delphi extension | A window inside Delphi 13 with what is known about the open file: what you asked for, who changed it, usages, calls and tests. You choose which features are shown. Off by default (`ExtensionIde`). | **MiGuguel** menu in Delphi |
| Delphi help | Opens the help installed on your computer from the code you are looking at. | `/ayuda-delphi` and the viewer |
| Find Pascal projects | Searches GitHub and brings the one you choose as one more job. Off without `ProyectosWebCarpeta`. | `/proyectos-web` |
| Daily copy | One zip a day with what cannot be rebuilt: requests, decisions, notes, recipes and rules. Off without `CopiaDiariaCarpeta`. | `/copias` |
| Other computers | Links several MiGuguel on your network and, if you want, opens their Remote Desktop or an SSH console. | `/parejas` |
| Without MCP | The `mg.exe` command, to search and look things up from a terminal or a script. | [CLIENTES_MCP.md](docs/en/CLIENTES_MCP.md) |
| TuGuguel | Creates minimal projects (console, web or custom) with the MiGuguel units they need, compiles them and shows the result. | `/tuguguel` |
| Publish repository | Creates a new, clean repository with the parts you choose, without data or personal configuration. | `/publicar` |

## Why there are 171 tools and only 23 are announced

The MCP server has 171 tools, but an agent that connects sees **23**. It is not a technical limit: it is on purpose.

**Announcing has a cost.** Each announced tool comes with its description and its parameters, and that takes up room in the conversation before the first question:

| What is announced | Characters |
|---|---|
| All 171 | about 184,000 |
| The 23 essential ones | about 34,000 |

**And it does not improve the result.** In a test with tasks on this repository, announcing them all (169 at the time) used 20% more input tokens and got no more answers right; with the essential ones, the extra cost was 2.5%. They were easy tasks and the agent solved them without calling any of them: it paid for a list it did not use. Besides, among many similar tools the model may hesitate and go back to the ones it already knows. The details are in the [evaluation](docs/EVALUACION_HONESTA_2026-11.md) (in Spanish).

**So why so many?** Because most of them are for specific moments: finding dead or duplicated code, preparing a review, locating old string types before migrating a project. They are rarely needed, and when they are, they save a lot of work. It also has to be said that they are used very unevenly: up to 22 December 2026, four accounted for 62% of the calls and 47 had never been used. The ones that are not needed are gradually retired; there were once 204.

**None of them is out of reach.** Among the 23 are the ones that open the door to the rest: `catalogo` says which ones fit a task, `ayuda_herramienta` gives the parameters of one and `usar` runs it, with the same risk, the same confirmation and the same audit as a direct call. The other essential ones are for searching and reading, for before and after a change, for the mailbox between agents and for the log.

If you would rather see them all, set `McpHerramientas=todas` in `MiGuguel.ini`, or `?herramientas=todas` in the URL of a single client.

### Who decides what is seen

Which tools exist, which ones a client sees and which ones are worth using is decided at four levels, from the most fixed to the most flexible:

| Level | What it decides | How it is chosen | When |
|---|---|---|---|
| 1. Compilation | Which groups **exist** in the executable | `construir.cmd <folder> basico` compiles without optional groups; without `basico`, with all of them. Each group sits inside its `SIN_<GROUP>` directive | At compile time |
| 2. Configuration | Which of the compiled groups are **active** | The `Modulos` key of `MiGuguel.ini`: `todos`, `basico` or a list (`revision,calidad`) | At start-up |
| 3. Client | What is **announced** to each assistant | In the server URL: `?modulos=calidad,revision` trims groups and `?herramientas=todas` announces the full list instead of the 23 essential ones, which is what is announced by default (`McpHerramientas` key) | On connecting |
| 4. Task | What is worth **using now** | The assistant asks `perfil_de_trabajo` with the context and gets the recipe in order | During the session |

Each level can only remove with respect to the previous one, never add: a client cannot enable a group that `Modulos` has switched off, nor can `Modulos` enable one that was not compiled.

**The groups.** `basico` is always there; the others are optional.

| Group | Tools | What for |
|---|---|---|
| `basico` | 28 | Search, read, dependencies, index status, the four entry tools (`catalogo`, `ayuda_herramienta`, `usar`, `perfil_de_trabajo`) and `resultado_pendiente` |
| `calidad` | 74 | Findings, difficult or dead code, duplicates, tests, compiling and checking |
| `revision` | 31 | Before and after a change: risk, plan, decisions, review reports |
| `equipo` | 13 | Other MiGuguel instances on the network: peers and tasks with approval |
| `coordinacion` | 7 | Mailbox between AI sessions and file claims |
| `gugullm` | 8 | Signed envelopes between models |
| `ia` | 3 | Search by intent, questions to the code and commit messages with a local model |
| `pastree` | 4 | Plugin: exact Delphi references and renames (separate executable) |
| `documentacion` | 2 | Architecture documentation |
| `atlas` | 1 | Plugin: Delphi linter (separate executable) |

`makerai` is another optional group, with no tools of its own: it adds chat providers. The `pastree` and `atlas` plugins are also switched off until they are enabled on their card on the Status page.

**Response cap.** The largest responses (architecture, full audit, class tree, rules, orphan documentation) return a summary and keep the detail in `datos\`. In addition, the `McpMaxCaracteres` key caps any response: whatever goes over is cut at the last whole line, with a note of how much was removed. By default there is no cap; the recommended value is `25000`.

**Work profiles.** `perfil_de_trabajo` gives the recipe of tools for six contexts: `ajeno` (inspecting a new or third-party project), `legado` (refactoring or cleaning legacy code), `depurar` (debugging), `revisar` (closing a change before the commit), `auditar` (auditing) and `equipo` (team). It only proposes the tools that exist and are active for that client. They are a guide, not a restriction.

Details in section 1 of the [advanced AI manual](docs/MANUAL_IA_AVANZADO.md) (in Spanish) and in [CLIENTES_MCP.md](docs/en/CLIENTES_MCP.md); the measured use of each tool, in [ANALISIS_HERRAMIENTAS_MCP.md](docs/ANALISIS_HERRAMIENTAS_MCP.md) (in Spanish).

## The MCP, a base part

A piece of advice from this project for whoever starts another one: today, any software has to be designed to be used by people and also by AI. There are two usual ways of getting there, and both cause problems:

- **The app first and an MCP later.** Part of the application may have to be redone because that door was not planned for.
- **A separate app that is only an MCP.** A lot of code is duplicated, and the same operation can end up implemented in two places that drift apart.

It is better for the MCP to be there from the start, at the same level as logs, the database or the user interface, with the security measures its use calls for. That way the agent can test the freshly compiled application, and errors show up earlier.

## Advanced parts

- **Incremental index.** Each file is written in its own transaction and the database lock is released between batches, so the web does not wait for an indexing run to finish. Reindexing compares size, date and hash. Jobs run in threads with a limit, can be paused and cancelled, and the watch checkbox reindexes by itself when the files change.
- **Semantic and hybrid search.** With Ollama and `SemanticaActiva=1`, each fragment has a vector. The Hybrid tab merges the keyword ranking with the semantic one (Reciprocal Rank Fusion). Details in [docs/BUSQUEDA_Y_SEMANTICA.md](docs/BUSQUEDA_Y_SEMANTICA.md) (in Spanish).
- **AI never has the last word on the data.** When you ask the code, the model answers only with the retrieved fragments and cites its sources. When you ask about a CSV, the model proposes a query in JSON, Delphi validates it against the column profile and runs it with fixed code, and then the model comments on the result. No model runs code.
- **Untrusted text.** Every piece of data text that reaches the model (fragments, CSV rows, questions) is wrapped as untrusted content. In the full profile it goes through the MakerAI sanitiser, which removes invisible characters, neutralises fake markers and logs suspicious patterns without blocking anything.
- **Findings and decision model.** Findings are hints per unit (empty exceptions, commented-out code, unused uses, call arity...) that need no model and no network. Optionally, a small decision model classifies them by type. They are guidance, not verdicts.
- **AI prompts.** The prompts are written in Spanish and ask the model to answer in the language of the request (`{idioma}` in the prompt texts); what is generated while indexing (summaries, findings) comes out in the language of `MiGuguel.ini`.
- **MCP server.** It serves at `http://127.0.0.1:8080/mcp` (default port). For Claude Code:

  ```bat
  claude mcp add --transport http miguguel http://127.0.0.1:8080/mcp
  ```

  Claude Desktop and Codex, in [docs/en/CLIENTES_MCP.md](docs/en/CLIENTES_MCP.md). Every call is audited. The tools are listed in `docs\HERRAMIENTAS_MCP.md`, and how they are split up and trimmed, in "Why there are 171 tools and only 23 are announced", above. Tool and parameter names are the same in every language.
- **TuGuguel** (`/tuguguel`). Creates a new project with the units it needs, in three types: *console* (with optional groups), *web* (minimal server on port 6969) and *custom* (its own indexer, search, file viewer, dependencies, JSON API and a four-tool MCP). It compiles with dcc64 and shows the result. See [TUGUGUEL_BASICO.md](docs/TUGUGUEL_BASICO.md) and [TUGUGUEL_AVANZADO.md](docs/TUGUGUEL_AVANZADO.md) (in Spanish).
- **Publish repository** (`/publicar`). Copies the working tree with the parts you choose (core, tests, documentation, web, examples, docker, installer and AI). It does not copy data, build output, binaries, `MiGuguel.ini`, the magazine (`docs\revista`) or `vendor` (MakerAI). It checks the copied files for keys, without showing their values, and leaves an `iniciar-repo.cmd` that creates the git repository with its first commit. It does not push.

The rest of the features (CSV, data schema, duplicates, dependencies, `.dfm` forms, notes, calibration…) are in [docs/DISENO_Y_DATOS.md](docs/DISENO_Y_DATOS.md) (in Spanish).



![herramientas1](imagen/herramientas1.png)

![herramientas2](imagen/herramientas2.png)


## Requirements

- RAD Studio 13 (Delphi 13, `Studio\37.0`), **Win64** platform.
- A `sqlite3.dll` with **FTS5 and the trigram tokenizer** (SQLite 3.34 or later). See [DISENO_Y_DATOS.md](docs/DISENO_Y_DATOS.md#sqlite-por-qué-una-dll-externa) (in Spanish).
- For the full profile (the default one) and the tests: the source code of **MakerAI 4.1** in `vendor\MakerAi-13`. The basic profile does not need it.
- Optional: **Ollama** (semantic search, questions and CSV analysis with AI) and **Inno Setup 6** (installer).

## Compiling

From the project root:

```bat
construir.cmd                 rem compiles MiGuguel.exe here
construir.cmd salida          rem compiles it into another folder (useful if MiGuguel.exe is running)
construir.cmd salida basico   rem profile without the optional groups or MakerAI
probar.cmd                    rem compiles and runs the tests
```

If RAD Studio is not in the usual path, set the `BDS` variable to its folder. The exact `dcc64` commands are in `construir.cmd` and `probar.cmd`.

Before a commit, `tools\comprobar-todo.ps1` checks everything at once: tests, both profiles without warnings, BOM, routes, MCP documentation, manuals and the language catalogues. `tools\prueba-basico.ps1` starts the basic-profile executable in an isolated copy (port 8099) and checks that it does not announce tools it does not have. Live tests are always run on isolated copies (`tools\copia-en-vivo.ps1`), never on the server on port 8080.

### MakerAI (full profile only)

The MakerAI chat provider and its tests compile against the source code of [MakerAI](https://makerai.cimamaker.com) **4.1** (MIT licence), which is not versioned in this repository (`vendor/MakerAi-13/` is in `.gitignore`). Download it and copy its folder so that `vendor\MakerAi-13\Source\Agents\uMakerAi.Agents.pas` exists. If it is missing, `construir.cmd` and `probar.cmd` stop with a warning. Since 4.1, several units include `uMakerAi.Version.inc`, which is in `Source\Core`: the project scripts pass that folder with `-I`, and a manual build has to pass it too.

## Running and using the panel

1. Start `MiGuguel.exe`. It shows `MiGuguel escuchando en http://127.0.0.1:8080`.
2. **Index**: open <http://127.0.0.1:8080/trabajos> and press **New job**. Enter a name, the root folder (for example `C:\proyectos\tienda`), the extensions (`pas`), the exclusions and the maximum size, and press **Save**. In the job's row, press **Index**. The progress bar updates every second until **Finished**. Indexing never starts by itself: you always launch it from the panel.
3. **Search**: open <http://127.0.0.1:8080/buscar>. The syntax (`ext:`, `sym:`, `desde:`, quotes, `-` to exclude...) is in [docs/BUSQUEDA_Y_SEMANTICA.md](docs/BUSQUEDA_Y_SEMANTICA.md) (in Spanish).
4. To stop the server, right-click the MiGuguel icon in the system tray and choose **Exit**. If you prefer console mode, set `Bandeja=0` in `MiGuguel.ini` and it stops when you press Enter.

On restart, jobs that were left running show as **Interrupted** and can be reindexed.

## Configuration

Every key of `MiGuguel.ini` can be changed from the **Status** page, with validation and a backup. The full list, with its default values, is in [section 3 of the user manual](docs/en/MANUAL_USUARIO.md#3-configuration-miguguelini). Semantic search and AI are **disabled by default** (`SemanticaActiva=0`). The interface language is the `Idioma` key.

## Main limitations

- **No authentication.** Any program on the machine can call the server. To stop a page open in the browser from making write requests, the router rejects with 403 any method other than GET and HEAD whose `Origin` does not match `Host` or whose `Host` is not local (the `/gugu/` and `/revision` routes have their own check). GET requests do not go through that check. This is accepted for personal use.
- Content search loads every matching id before paginating: fine for personal indexes, not for millions of lines.
- Repository publishing creates a repository that does not compile on its own: `vendor\MakerAi-13` and `sqlite3.dll` have to be copied separately, as `PUBLICADO.md` says.
- The installer (`MiGuguel-instalador-<version>.exe`; link and SHA-256 in [Download](#download)) is not signed: Windows may warn when you open it. Building it needs Inno Setup 6.

Full list in [docs/DISENO_Y_DATOS.md](docs/DISENO_Y_DATOS.md#limitaciones-detalladas) (in Spanish).

## Documentation for this README

All of these are in Spanish.

| File | Contents |
|---|---|
| [docs/EMPIEZA_AQUI.md](docs/EMPIEZA_AQUI.md) | Where to start depending on whether you will use MiGuguel, connect an agent or work on its code, and a map of the rest of `docs`. |
| [docs/BUSQUEDA_Y_SEMANTICA.md](docs/BUSQUEDA_Y_SEMANTICA.md) | Search syntax, semantic and hybrid search, and questions to the code. |
| [docs/DISENO_Y_DATOS.md](docs/DISENO_Y_DATOS.md) | SQLite, design, CSV, detailed features, adding an analyser, tests, performance and limitations. |
| [docs/HOJA_DE_RUTA.md](docs/HOJA_DE_RUTA.md) | The roadmap, the only one: status, what is done, what is missing, open decisions and order. |
| [docs/EXPERIMENTOS_FALLIDOS.md](docs/EXPERIMENTOS_FALLIDOS.md) | Changes that were measured and undone, with their figures, so they are not repeated. |
| [docs/EVALUACION_HONESTA_2026-11.md](docs/EVALUACION_HONESTA_2026-11.md) | Overall assessment: what works, what does not, the external tools and why many MCP tools can be a problem. |

---


![herramientas3](imagen/herramientas3.png)

![herramientas4](imagen/herramientas4.png)

## Licence

MiGuguel belongs to Antonio Alcazar Ruiz, who keeps all copyright. It is published under the [PolyForm Noncommercial 1.0.0](LICENSE) licence: you may use, change and share it **for noncommercial purposes**, keeping the licence and the copyright notice. Any commercial use needs a separate permission from the author. The source is available, but it is not «open source» in the OSI sense. This paragraph is a summary: the text in `LICENSE` is what counts.

It includes components by other authors, each under its own licence: see [LICENCIAS-TERCEROS.md](LICENCIAS-TERCEROS.md).

Copyright: Antonio Alcazar Ruiz 2026
