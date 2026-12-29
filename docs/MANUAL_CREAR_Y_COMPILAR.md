# Cómo crear y compilar un proyecto Delphi (y MiGuguel)

Manual práctico para crear un programa Object Pascal desde cero, compilarlo con la línea de comandos y, en el caso de MiGuguel, añadir funcionalidad por grupos opcionales que se pueden dejar fuera del binario.

Nota: los ejemplos ya no están en el repositorio. Se archivaron en `_Archivados\ejemplos\`, una carpeta local que git ignora. Los comandos de este capítulo valen para esa copia.

Ejemplos probados: `_Archivados\ejemplos\MiniProyecto\` (una unidad de grupo opcional) y `_Archivados\ejemplos\ProyectoMinimo\` (proyecto con perfil mínimo, órdenes y configuración en `.ini`). Todo lo que aquí se dice sobre comandos se ha comprobado con ese proyecto y con MiGuguel.

---

## 1. Requisitos

- **Delphi 13** (RAD Studio 37.0) instalado. Por defecto en `C:\Program Files (x86)\Embarcadero\Studio\37.0`.
- Windows 10 o 11, 64 bits.
- No hace falta abrir el IDE para compilar. Basta con `dcc64.exe`, el compilador de 64 bits que trae Delphi.

Si RAD Studio está en otra carpeta, define la variable antes de compilar:

```bat
set BDS=D:\Programas\Embarcadero\Studio\37.0
```

---

## 2. Crear un proyecto mínimo

Un proyecto mínimo son dos cosas: un fichero `.dpr` (el programa principal) y las unidades `.pas` que usa.

### 2.1 Estructura

```
MiProyecto\
  MiProyecto.dpr      programa principal
  compilar.cmd        compilación con perfiles (opcional, recomendable)
  src\
    Saludo.pas        unidad base
```

### 2.2 El programa principal (`MiProyecto.dpr`)

```pascal
program MiProyecto;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Saludo in 'src\Saludo.pas';

begin
  Writeln(Saludo.Hola);
end.
```

- La cláusula `uses` lista las unidades. Cada unidad fuera de la carpeta del `.dpr` lleva su ruta con `in '...'`.
- `{$APPTYPE CONSOLE}` hace que el programa sea de consola.

### 2.3 Una unidad (`src\Saludo.pas`)

```pascal
unit Saludo;

interface

/// <summary>Texto de saludo.</summary>
function Hola: string;

implementation

function Hola: string;
begin
  Result := 'Hola desde el proyecto.';
end;

end.
```

- Lo que va en `interface` es lo que ven las demás unidades. Lo demás queda oculto en `implementation`.
- El nombre de la unidad debe coincidir con el nombre del fichero (`Saludo` ↔ `Saludo.pas`). En MiGuguel se usan nombres con puntos, como `MiGuguel.Datos.Trabajos.pas`.

### 2.4 Codificación: el BOM y los acentos

**Regla importante:** si un `.pas` contiene acentos (en comentarios o en cadenas), guárdalo como **UTF-8 con BOM**. Sin BOM, Delphi lee el fichero como ANSI y los textos salen rotos (`Ã­ndice`).

Cómo comprobarlo: el fichero debe empezar por los bytes `EF BB BF`. En PowerShell puedes añadirlo así:

```powershell
$f = 'src\Saludo.pas'
$raw = [IO.File]::ReadAllBytes($f)
if ($raw[0] -ne 0xEF) { [IO.File]::WriteAllBytes($f, [byte[]](0xEF,0xBB,0xBF) + $raw) }
```

MiGuguel incluye `tools\comprobar-bom.ps1`, que avisa de los `.pas` con acentos sin BOM.

---

## 3. Compilar

### 3.1 Con la línea de comandos (sin script)

```bat
call "%BDS%\bin\rsvars.bat"
dcc64 -B -Q -W -H -DDEBUG -NUdcu -E. MiProyecto.dpr
MiProyecto.exe
```

Significado de las opciones:

| Opción | Qué hace |
|---|---|
| `-B` | Compila todo, aunque no haya cambios. |
| `-Q` | Silencioso: sin la lista de unidades. |
| `-W` | Muestra **avisos** (warnings). |
| `-H` | Muestra **pistas** (hints). |
| `-DDEBUG` | Define el símbolo `DEBUG`, que puedes usar con `{$IFDEF DEBUG}`. |
| `-NUdcu` | Carpeta donde se guardan los `.dcu` intermedios. |
| `-E.` | Carpeta donde se deja el `.exe`. |

`rsvars.bat` carga las rutas de RAD Studio en la sesión. Sin él, `dcc64` no encuentra las RTL.

### 3.2 Con el script de compilación del ejemplo

```bat
_Archivados\ejemplos\MiniProyecto\compilar.cmd                    completo
_Archivados\ejemplos\MiniProyecto\compilar.cmd salida             completo, el .exe a la carpeta «salida»
_Archivados\ejemplos\MiniProyecto\compilar.cmd salida basico      sin el grupo opcional
```

El script usa una carpeta de `.dcu` distinta por perfil (`dcu\completo`, `dcu\basico`). Así un perfil no reutiliza objetos compilados con los símbolos de otro.

### 3.3 Qué NO hacer

- **No compiles con MSBuild ni con `msbuild MiProyecto.dproj`.** El `.dproj` de MiGuguel se mantiene a mano y no se compila con MSBuild. Usa `dcc64`.
- **No compiles sobre un `.exe` que esté en marcha.** Windows no deja sobrescribirlo. Compila a otra carpeta (`salida`) y para el programa antes de copiarlo.

---

### 3.4 Compilar con resumen de avisos (en MiGuguel)

`tools\resumen-compilacion.ps1 -Carpeta <salida> [-Perfil basico]` ejecuta `construir.cmd` y muestra solo los errores, los avisos de nuestro código que no estén en `tools\avisos-conocidos.txt` y el resumen final. Los avisos de `vendor\` se cuentan y no se muestran. Con `-Probar` hace lo mismo con `probar.cmd`. El código de salida es el del comando.

## 4. Añadir una unidad al proyecto

1. Crea `src\Nueva.pas` con su `unit`, `interface` e `implementation`.
2. Úsala desde el `.dpr` o desde otra unidad: añádela a su cláusula `uses`.
3. Si el `.dpr` la nombra por su ruta, registra la unidad con `in 'src\Nueva.pas'`. Así `dcc64` la encuentra aunque no esté en la lista de búsqueda.
4. En MiGuguel, además, regístrala en `MiGuguel.dproj` con `<DCCReference Include="src\...\Nueva.pas"/>`. El IDE lo necesita.

Compila. Si el compilador dice `E2003 Undeclared identifier`, casi siempre falta una unidad en `uses`.

---

## 5. Grupos opcionales: dejar código fuera del binario

Un programa grande tiene funcionalidad que no todos necesitan. MiGuguel la agrupa (revisión, calidad, equipo, coordinación, ia y documentación) y puede compilarse sin ella. El ejemplo `MiniProyecto` reproduce el mismo patrón en pequeño.

### 5.1 La idea

- La unidad base (`Saludo.pas`) está siempre.
- La unidad de grupo (`Extra.pas`) solo entra si el símbolo **no** está definido.
- Un perfil es un conjunto de símbolos. `basico` define `SIN_EXTRA` y deja fuera el grupo.

### 5.2 Código

En el `.dpr`, la unidad de grupo y su uso van entre directivas:

```pascal
uses
  System.SysUtils,
  Saludo in 'src\Saludo.pas'
{$IFNDEF SIN_EXTRA}
  , Extra in 'src\Extra.pas'
{$ENDIF}
  ;

begin
  Writeln(Saludo.Hola);
{$IFNDEF SIN_EXTRA}
  Writeln(Extra.Mensaje);
{$ENDIF}
end.
```

Ojo con la coma: dentro de la guarda empieza con `, Extra`, y el `;` final queda fuera. Si la unidad de grupo fuera la última de la lista y no tuviera guarda, la coma sobraría.

### 5.3 Resultado

| Perfil | Comando | Salida al ejecutar |
|---|---|---|
| completo | `compilar.cmd salida` | Hola… / Grupo extra incluido… |
| básico | `compilar.cmd salida basico` | Solo la primera línea. |

### 5.4 Cómo se hace en MiGuguel (los seis grupos)

Para separar un grupo de MiGuguel se repite esta lista. Cada paso se hizo ya para revisión, calidad, equipo, coordinación, ia y documentación:

1. **Herramientas MCP** (`MiGuguel.Web.Mcp.pas`): se mueven los handlers, el registro y la rama de despacho a una unidad `MiGuguel.Web.Mcp.<Grupo>.pas`. Esa unidad exporta `Registrar…` y `Despachar…`. `Mcp.pas` las llama dentro de `{$IFNDEF SIN_<GRUPO>}`.
2. **Rutas web** (`MiGuguel.Web.Enrutador.pas`): las definiciones y los casos de despacho del grupo se mueven a `MiGuguel.Web.Rutas.<Grupo>.pas`. El enrutador las llama antes de su `case`, también dentro de la guarda.
3. **Proyecto**: `MiGuguel.dpr` y `MiGuguel.dproj` registran las unidades nuevas. Cada `Mcp.<Grupo>` y `Rutas.<Grupo>` lleva su guarda en el `.dpr`.
4. **Página de herramientas** (`MiGuguel.Web.Controladores.Informes.pas`): las tarjetas que enlazan rutas del grupo van entre `{$IFNDEF}`/`{$ENDIF}`, para no dejar enlaces que den 404.
5. **Configuración** (`MiGuguel.Nucleo.Modulos.pas`): si `Modulos=` pide un grupo que no está compilado, el arranque falla con un error claro (`EConfiguracionInvalida`).
6. **Perfil** (`construir.cmd`): el perfil `basico` añade todos los `-DSIN_…`.
7. **Herramientas de soporte**: `comprobar-registro.ps1`, `pruebas-humo.ps1` y `generar-herramientas-mcp.ps1` leen los ficheros `MiGuguel.Web.Rutas.*.pas` y `MiGuguel.Web.Mcp.*.pas` con un patrón.

Lo que **no** hay que hacer:

- No dejar en una unidad de grupo referencias a tipos de otro grupo. Si un handler de calidad usa un tipo definido en una unidad de revisión, el perfil sin revisión no compila. Hay que mover el tipo a su grupo o a una unidad común.
- No meter un `uses` de unidad de grupo en la parte `interface` de una unidad común si esa unidad debe compilar sin el grupo.

### 5.5 Perfiles de MiGuguel

| Comando | Qué compila |
|---|---|
| `construir.cmd <carpeta>` | Todos los grupos (perfil completo). |
| `construir.cmd <carpeta> basico` | Solo el núcleo. `minimo` es un alias de `basico`. |

Cada perfil usa su propia carpeta de `.dcu` (`dcu\Win64\Debug` y `dcu\Win64\Debug-basico`), así que no se mezclan objetos.

El perfil decide qué **existe** en el binario. La clave `Modulos` del `MiGuguel.ini` decide qué grupos **se usan** dentro de los compilados. Si `Modulos` pide un grupo que no está compilado, el programa no arranca y lo dice.

Para ver qué hay activo en un servidor en marcha:

- En el panel `/estado`, la tarjeta **Módulos** muestra cada grupo, si está compilado y si está activo.
- Por MCP, la herramienta `modulos_activos` devuelve lo mismo en texto.

### 5.6 Medir el efecto

Compila los dos perfiles a carpetas distintas y compara los tamaños:

```powershell
Get-ChildItem salida-completo\MiGuguel.exe, salida-basico\MiGuguel.exe |
  ForEach-Object { '{0}  {1:N0} bytes' -f $_.Directory.Name, $_.Length }
```

En MiGuguel el perfil básico pesa unos 2,4 MB menos que el completo (17 %). Sin embargo, el enlazador ya descarta el código que nadie llama: quitar una unidad del `.dpr` ahorra poco si otra unidad la sigue usando.

---

## 6. Errores frecuentes

Estos son los que han salido de verdad al compilar MiGuguel y el ejemplo.

| Mensaje | Causa | Solución |
|---|---|---|
| `E2004 Identifier redeclared: 'System.SysUtils'` | La misma unidad aparece en `interface` y en `implementation`. | Déjala solo en `interface` si la necesitas en la declaración; en `implementation`, bórrala. |
| `E2003 Undeclared identifier: 'X'` | Falta una unidad en `uses`, o la quitaste y algo la usaba. | Añade la unidad que define `X`. |
| `E2029 ')' expected` / `E2153 ';' not allowed before 'ELSE'` | Un `;` antes de `else` dentro de un `if … then … else`. | Quita el `;` de la línea anterior al `else`. |
| `E2035 Not enough actual parameters` | Llamas a una rutina sin sus argumentos extra, por ejemplo `HerramientaSuscribir(AArgumentos)` cuando necesita `(AArgumentos, 1)`. | Pasa todos los argumentos. |
| `F2063 Could not compile used unit 'X.pas'` | Consecuencia de otro error en `X.pas`. | Corrige primero el primer error que aparece. |
| `W1072` (conversión de 64 a 32 bits) | `Length` o `High` usados en una expresión de 32 bits. | Envuelve en `Integer(...)`. |
| `Ã­ndice` en la salida o en la web | El `.pas` con acentos no tiene BOM. | Añade el BOM (ver 2.4). |
| `em no se reconoce como un comando…` al compilar | El `.cmd` tiene LF en vez de CRLF, o caracteres no ASCII. `cmd` lo lee mal. | Guarda los `.cmd` en ASCII con CRLF. |
| Acentos rotos al ejecutar el programa de consola | `Writeln` escribe en la página de códigos ANSI de la consola, no en UTF-8. El fichero está bien. | Usa texto sin acentos en la salida de consola, o muéstralo en la web o en un fichero. |

---

## 6b. Ejemplo con perfil mínimo

`_Archivados\ejemplos\ProyectoMinimo\` es una aplicación de consola con tres grupos de órdenes (núcleo, `informe`, `eco`). Muestra el mismo patrón que MiGuguel en pequeño: un perfil `minimo` que deja fuera los grupos, y un `ProyectoMinimo.ini` con la clave `Modulos`. Su `README.md` tiene los comandos y los resultados comprobados.

```bat
_Archivados\ejemplos\ProyectoMinimo\compilar.cmd salida              rem completo
_Archivados\ejemplos\ProyectoMinimo\compilar.cmd salida-minimo minimo rem sin los grupos
```

## 7. Probar y comprobar

- **Pruebas unitarias de MiGuguel**: `probar.cmd`. Ejecuta DUnitX sobre `tests\MiGuguel.Tests.dpr`; la suite tiene más de mil pruebas. El criterio es 0 fallos, 0 fugas y ningún aviso de compilación.
- **Herramientas MCP y grupos**: `modulos_activos` (o el panel `/estado`) confirma qué grupos están compilados y activos.
- **Registro de rutas y unidades**: `tools\comprobar-registro.ps1`. Verifica que cada ruta esté en `TRutaWeb`, en `Definir` y en el despacho, y que cada unidad `src` esté en el `.dpr` y en el `.dproj`.
- **Prueba de humo**: `tools\pruebas-humo.ps1 -Url http://127.0.0.1:PUERTO`. Pide por GET cada página y comprueba que ninguna dé error del servidor. Solo funciona con el servidor en marcha; usa una copia en otro puerto, nunca el de tu uso diario.

Para probar un binario sin tocar el servidor que usas a diario:

1. Copia el `.exe` a una carpeta nueva, junto con `sqlite3.dll`, `estaticos\` y `plantillas\`.
2. Crea su `MiGuguel.ini` con otro `Puerto=` y una `RutaBaseDatos=` propia.
3. Arráncalo con `Bandeja=0`. Si lo lanzas con `Start-Process -WindowStyle Hidden`, no se cierra al terminar el comando.
4. Para pararlo, usa `Stop-Process -Id <PID>` con el PID que devolvió `Start-Process`.

---

## 8. Resumen rápido

```bat
rem 1. Compilar el proyecto de ejemplo, perfil completo y perfil básico
_Archivados\ejemplos\MiniProyecto\compilar.cmd salida
_Archivados\ejemplos\MiniProyecto\compilar.cmd salida-basico basico

rem 2. Ejecutar
salida\MiniProyecto.exe

rem 3. MiGuguel: compilar a una carpeta aparte, sin tocar el ejecutable en marcha
construir.cmd salida-completo
construir.cmd salida-basico basico

rem 4. Comprobar MiGuguel
probar.cmd
powershell -ExecutionPolicy Bypass -File tools\comprobar-registro.ps1
```

---

Copyright: Antonio Alcazar Ruiz 2026
