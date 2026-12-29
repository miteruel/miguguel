# Copyright: Antonio Alcazar Ruiz 2026
# Comprueba que los manuales no se han quedado atrás respecto a las herramientas MCP:
#  1. Cada herramienta de docs\HERRAMIENTAS_MCP.md aparece nombrada en algún otro manual (docs\*.md, README, AGENTS o CLAUDE).
#  2. Las cifras «N herramientas» de README.md, AGENTS.md y docs\CLIENTES_MCP.md coinciden con el total real.
#  3. La tabla de grupos de TuGuguel en docs\TUGUGUEL_BASICO.md.
#  4. La tabla de grupos del README («| `grupo` | N |») tiene los grupos de las fichas
#     (src\Nucleo\MiGuguel.Nucleo.Herramientas.pas), cada uno con su número de herramientas.
#  5. Ningún manual (ni los capítulos del libro) lleva caracteres de control: un tabulador, \b, \v o \f dentro de un
#     texto suele ser una ruta de Windows («tools\banco») que un script de Python convirtió en escape al escribirla.
#  6. Las traducciones (README.en.md, docs\en\*.md): su primera línea nombra el original y su huella; si el original
#     cambió, avisa sin fallar. También sus cifras de herramientas y la tabla de grupos de README.en.md.
# Uso: powershell -ExecutionPolicy Bypass -File tools\comprobar-manuales.ps1 [-ActualizarHuellas]
# Sale con código 1 si algo no cuadra. Para actualizar la tabla de herramientas: tools\generar-herramientas-mcp.ps1.
# -ActualizarHuellas escribe en cada traducción la huella actual de su original: úsalo después de revisarla.
param([string]$Raiz = (Split-Path -Parent $PSScriptRoot), [switch]$ActualizarHuellas)

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$generado = Join-Path $Raiz 'docs\HERRAMIENTAS_MCP.md'
$tabla = [IO.File]::ReadAllText($generado, $utf8)
$herramientas = @([regex]::Matches($tabla, '(?m)^\| `([a-z_0-9]+)` \|') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
$total = $herramientas.Count

# Los manuales: todo lo que no es la tabla generada (las hojas de ruta antiguas están fuera, en archivo\hojas-de-ruta\).
$manuales = @(Get-ChildItem (Join-Path $Raiz 'docs') -Filter '*.md' |
    Where-Object { $_.Name -notin @('HERRAMIENTAS_MCP.md') })
$manuales += @('README.md', 'AGENTS.md', 'CLAUDE.md') | ForEach-Object { Get-Item (Join-Path $Raiz $_) }
$texto = ($manuales | ForEach-Object { [IO.File]::ReadAllText($_.FullName, $utf8) }) -join "`n"

$fallos = @()
$sinManual = @($herramientas | Where-Object { $texto -notmatch ('\b' + [regex]::Escape($_) + '\b') })
if ($sinManual.Count -gt 0) {
    $fallos += "herramientas que ningún manual nombra ($($sinManual.Count)): $($sinManual -join ', ')"
}

$cifras = @(
    @{ Archivo = 'README.md'; Patron = '(?:unas\s+)?(\d{2,3})\s+herramientas' },
    @{ Archivo = 'AGENTS.md'; Patron = '(?:unas\s+)?(\d{2,3})\s+herramientas' },
    @{ Archivo = 'AGENTS.md'; Patron = '\*\*Herramientas MCP:\*\*\s+(?:unas\s+)?(\d{2,3})' },
    @{ Archivo = 'docs\CLIENTES_MCP.md'; Patron = 'herramientas\s+\((?:unas\s+)?(\d{2,3})\)' })
foreach ($c in $cifras) {
    $contenido = [IO.File]::ReadAllText((Join-Path $Raiz $c.Archivo), $utf8)
    foreach ($m in [regex]::Matches($contenido, $c.Patron)) {
        if ([int]$m.Groups[1].Value -ne $total) {
            $fallos += "$($c.Archivo) dice $($m.Groups[1].Value) herramientas y hay $total"
        }
    }
}

# 3. La tabla de grupos de docs\TUGUGUEL_BASICO.md nombra los grupos que TuGuguel ofrece: los bloques {$IFNDEF SIN_<GRUPO>} de
#    MiGuguel.dpr y «makerai» (grupo virtual: no es un bloque del .dpr, ver TTuGuguel.Grupos).
$dpr = [IO.File]::ReadAllLines((Join-Path $Raiz 'MiGuguel.dpr'), $utf8)
$gruposDpr = @(); $pila = New-Object System.Collections.Stack
foreach ($linea in $dpr) {
    if ($linea -match '\{\$IFNDEF SIN_(\w+)\}') { $pila.Push($Matches[1].ToLower()) }
    elseif ($linea -match '\{\$ENDIF\}') { if ($pila.Count -gt 0) { [void]$pila.Pop() } }
    elseif ($pila.Count -gt 0 -and $linea -match "^\s*MiGuguel\.[\w.]+ in '") { $gruposDpr += $pila.Peek() }
}
$esperados = @($gruposDpr | Sort-Object -Unique) + 'makerai'
$guia = [IO.File]::ReadAllText((Join-Path $Raiz 'docs\TUGUGUEL_BASICO.md'), $utf8)
$enTabla = @([regex]::Matches($guia, '(?m)^\| ([a-z]+) \| ') | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -ne 'grupo' })
$faltan = @($esperados | Where-Object { $enTabla -notcontains $_ })
$sobran = @($enTabla | Where-Object { $esperados -notcontains $_ })
if ($faltan.Count -gt 0) { $fallos += "docs\TUGUGUEL_BASICO.md no nombra los grupos de TuGuguel: $($faltan -join ', ')" }
if ($sobran.Count -gt 0) { $fallos += "docs\TUGUGUEL_BASICO.md nombra grupos que TuGuguel ya no ofrece: $($sobran -join ', ')" }
# 4. La tabla de grupos del README contra las fichas: cada Ficha('nombre', 'grupo', ...) cuenta una herramienta en su grupo.
#    La tabla se desfasó una vez (decía calidad 86 y revisión 38, y sumaba 204) sin que lo viera la comprobación del total.
$fichas = [IO.File]::ReadAllText((Join-Path $Raiz 'src\Nucleo\MiGuguel.Nucleo.Herramientas.pas'), $utf8)
$porGrupo = @{}
foreach ($m in [regex]::Matches($fichas, "Ficha\('[a-z_0-9]+', '([a-z]+)'")) {
    $porGrupo[$m.Groups[1].Value] = 1 + [int]$porGrupo[$m.Groups[1].Value]
}
$readme = [IO.File]::ReadAllText((Join-Path $Raiz 'README.md'), $utf8)
$enReadme = @{}
foreach ($m in [regex]::Matches($readme, '(?m)^\| `([a-z]+)` \| (\d+) \|')) { $enReadme[$m.Groups[1].Value] = [int]$m.Groups[2].Value }
foreach ($g in $porGrupo.Keys) {
    if (-not $enReadme.ContainsKey($g)) { $fallos += "README.md: la tabla de grupos no tiene «$g» ($($porGrupo[$g]) herramientas)" }
    elseif ($enReadme[$g] -ne $porGrupo[$g]) { $fallos += "README.md: el grupo «$g» dice $($enReadme[$g]) herramientas y tiene $($porGrupo[$g])" }
}
foreach ($g in $enReadme.Keys) {
    if (-not $porGrupo.ContainsKey($g)) { $fallos += "README.md: la tabla de grupos nombra «$g», que no tiene herramientas" }
}

# 6. Traducciones (README.en.md y docs\en\*.md): la primera línea dice de qué archivo son y la huella del original
#    («<!-- traduccion-de: docs/MANUAL_USUARIO.md huella: 0123456789ab -->»). La huella son los 12 primeros caracteres
#    del SHA-256 del original sin BOM y con finales LF. Si el original cambió, avisa sin fallar: hay que revisar la
#    traducción y después ejecutar este script con -ActualizarHuellas. También comprueba sus cifras y la tabla de grupos.
$traducciones = @(Get-Item (Join-Path $Raiz 'README.en.md') -ErrorAction SilentlyContinue) +
    @(Get-ChildItem (Join-Path $Raiz 'docs\en') -Filter '*.md' -ErrorAction SilentlyContinue)
$avisos = @()
$sha = [Security.Cryptography.SHA256]::Create()
foreach ($t in $traducciones) {
    $contenido = [IO.File]::ReadAllText($t.FullName, $utf8)
    $marca = [regex]::Match($contenido, '\A\uFEFF?<!-- traduccion-de: (\S+) huella: (\S+) -->')
    if (-not $marca.Success) { $fallos += "$($t.Name): falta la primera línea «<!-- traduccion-de: <original> huella: <huella> -->»"; continue }
    $original = Join-Path $Raiz ($marca.Groups[1].Value -replace '/', '\')
    if (-not (Test-Path $original)) { $fallos += "$($t.Name): el original $($marca.Groups[1].Value) no existe"; continue }
    $normal = [IO.File]::ReadAllText($original, $utf8).TrimStart([char]0xFEFF) -replace "`r`n", "`n"
    # El apartado de descargas lo escribe un guion en los dos idiomas en cada distribución: no cuenta como cambio.
    $normal = $normal -replace '(?s)(<!-- distribucion:inicio [^\n]*-->\n).*?(<!-- distribucion:fin -->)', '$1$2'
    $huella = (($sha.ComputeHash($utf8.GetBytes($normal)) | ForEach-Object { $_.ToString('x2') }) -join '').Substring(0, 12)
    if ($marca.Groups[2].Value -ne $huella) {
        if ($ActualizarHuellas) {
            $nuevo = $contenido.Substring(0, $marca.Groups[2].Index) + $huella + $contenido.Substring($marca.Groups[2].Index + $marca.Groups[2].Length)
            [IO.File]::WriteAllText($t.FullName, $nuevo, $utf8)
            Write-Host "Huella actualizada: $($t.Name) ($($marca.Groups[1].Value))"
        } else {
            $avisos += "$($marca.Groups[1].Value) ha cambiado desde su traducción ($($t.FullName.Substring($Raiz.Length + 1))): revísala y ejecuta tools\comprobar-manuales.ps1 -ActualizarHuellas"
        }
    }
}
$cifrasEn = @(
    @{ Archivo = 'README.en.md'; Patron = '(\d{2,3})\s+tools\b' },
    @{ Archivo = 'docs\en\CLIENTES_MCP.md'; Patron = 'tools\s+\((\d{2,3})\)' })
foreach ($c in $cifrasEn) {
    $ruta = Join-Path $Raiz $c.Archivo
    if (-not (Test-Path $ruta)) { continue }
    foreach ($m in [regex]::Matches([IO.File]::ReadAllText($ruta, $utf8), $c.Patron)) {
        if ([int]$m.Groups[1].Value -ne $total) { $fallos += "$($c.Archivo) dice $($m.Groups[1].Value) tools y hay $total" }
    }
}
$readmeEn = Join-Path $Raiz 'README.en.md'
if (Test-Path $readmeEn) {
    $enReadmeEn = @{}
    foreach ($m in [regex]::Matches([IO.File]::ReadAllText($readmeEn, $utf8), '(?m)^\| `([a-z]+)` \| (\d+) \|')) { $enReadmeEn[$m.Groups[1].Value] = [int]$m.Groups[2].Value }
    foreach ($g in $porGrupo.Keys) {
        if ($enReadmeEn[$g] -ne $porGrupo[$g]) { $fallos += "README.en.md: el grupo «$g» dice $($enReadmeEn[$g]) herramientas y tiene $($porGrupo[$g])" }
    }
    foreach ($g in $enReadmeEn.Keys) {
        if (-not $porGrupo.ContainsKey($g)) { $fallos += "README.en.md: la tabla de grupos nombra «$g», que no tiene herramientas" }
    }
}

# 5. Caracteres de control (salvo los saltos de línea): casi siempre una ruta convertida en escape (\t, \b, \v, \f).
$conLibro = $manuales + $traducciones + @(Get-ChildItem (Join-Path $Raiz 'docs\libro') -Filter '*.md' -ErrorAction SilentlyContinue)
foreach ($m in $conLibro) {
    $contenido = [IO.File]::ReadAllText($m.FullName, $utf8)
    $raro = [regex]::Match($contenido, '[\x00-\x08\x0B\x0C\x0E-\x1F\t]')
    if ($raro.Success) {
        $desde = [Math]::Max(0, $raro.Index - 20)
        $trozo = $contenido.Substring($desde, [Math]::Min(40, $contenido.Length - $desde)) -replace '[\x00-\x1F]', '?'
        $fallos += "$($m.Name): carácter de control 0x$('{0:X2}' -f [int]$raro.Value[0]) cerca de «$trozo» (¿una ruta con \t, \b, \v o \f?)"
    }
}

$avisos | ForEach-Object { Write-Host "  AVISO: $_" }
if ($fallos.Count -eq 0) {
    Write-Host "Manuales al día: $total herramientas, todas nombradas, cifras correctas; $($esperados.Count) grupos de TuGuguel en su guía; $($porGrupo.Count) grupos en la tabla del README; $($traducciones.Count) traducciones, $($avisos.Count) con el original cambiado."
    exit 0
}
$fallos | ForEach-Object { Write-Host "  - $_" }
exit 1
