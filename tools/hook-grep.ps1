# Copyright: Antonio Alcazar Ruiz 2026
# Hook PostToolUse de Claude Code (Grep): despues de buscar un identificador con Grep, pregunta a MiGuguel y SOLO dice
# algo si sabe lo que Grep no ha visto. Callado en todo lo demas, para que el agente aprenda que cuando habla importa.
#  1. Archivos que usan el identificador y no salen en la salida de Grep: .dfm binarios (Grep no los lee), otro
#     uso de mayusculas (Pascal no las distingue y Grep si), o extensiones que el filtro de Grep dejo fuera (.dpr, .dfm).
#     Cada archivo se comprueba en disco antes de nombrarlo: el indice puede ir por detras de lo que se acaba de editar.
#  2. Homonimos: si el nombre lo declaran varias unidades, los resultados de Grep los mezclan; find_usages con
#     TClase.Nombre los separa.
# Por que: en el banco de tareas de agente (EVALUACION_HONESTA_2026-11.md, A6) los agentes resolvian todo con Grep y no
# llamaban a MiGuguel. El hook les da el dato justo cuando falta, sin que tengan que elegir la herramienta.
# Una vez por identificador, carpeta y sesion (marca en %TEMP%). Solo lee: find_usages y search_code, por HTTP local.
# Recibe el JSON del hook por la entrada estandar; si hay algo que decir, escribe el JSON con additionalContext. Sale
# siempre con 0 y sin salida ante cualquier fallo (sin servidor, sin trabajo, tiempo agotado).
# Parametros: -Url del servidor MCP y -Entrada (archivo con el JSON, para probarlo sin Claude Code).
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [string]$Url = 'http://127.0.0.1:8080/mcp',
    [string]$Entrada = ''
)

$ErrorActionPreference = 'Stop'
$MaxArchivosIndice = 60       # con mas usos que esto el nombre es demasiado general para comparar
$MaxNombrados = 6             # archivos que se nombran en el aviso; del resto solo se da la cuenta
$LimiteGrepPorDefecto = 250   # head_limit por defecto de Grep: con esa cantidad de lineas la salida puede estar cortada
$Palabras = @('begin', 'end', 'then', 'else', 'string', 'integer', 'boolean', 'result', 'create', 'free', 'self', 'exit',
    'true', 'false', 'with', 'procedure', 'function', 'class', 'type', 'const', 'uses', 'unit', 'interface', 'implementation',
    'inherited', 'override', 'virtual', 'private', 'public', 'protected', 'published', 'property', 'record', 'array')

try {
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    if ($Entrada) {
        $json = [IO.File]::ReadAllText($Entrada, [Text.Encoding]::UTF8)
    } else {
        [Console]::InputEncoding = [System.Text.Encoding]::UTF8
        $json = [Console]::In.ReadToEnd()
    }
    $hook = $json | ConvertFrom-Json
} catch {
    exit 0
}

try {
    if ($hook.tool_name -ne 'Grep') { exit 0 }
    $datos = $hook.tool_input
    $patron = [string]$datos.pattern

    # Solo un identificador (con \b alrededor si se quiere) o Clase.Miembro. Cualquier otra expresion regular: nada.
    $limpio = $patron -replace '^\\b', '' -replace '\\b$', '' -replace '\\\(?$', ''
    $calificado = ''
    if ($limpio -match '^([A-Za-z_]\w*)\\?\.([A-Za-z_]\w*)$') {
        $calificado = $Matches[1] + '.' + $Matches[2]
        $nombre = $Matches[2]
    } elseif ($limpio -match '^[A-Za-z_]\w*$') {
        $nombre = $limpio
    } else {
        exit 0
    }
    if ($nombre.Length -lt 4 -or ($Palabras -contains $nombre.ToLower())) { exit 0 }

    # Carpeta de la busqueda: la de Grep, o el directorio de trabajo. Un archivo suelto no se compara.
    $cwd = if ($hook.cwd) { [string]$hook.cwd } else { (Get-Location).Path }
    $carpeta = if ($datos.path) { [string]$datos.path } else { $cwd }
    if (-not [IO.Path]::IsPathRooted($carpeta)) { $carpeta = [IO.Path]::GetFullPath((Join-Path $cwd $carpeta)) }
    if (-not (Test-Path -LiteralPath $carpeta -PathType Container)) { exit 0 }
    $carpeta = $carpeta.TrimEnd('\', '/')

    # Una vez por identificador, carpeta y sesion.
    $sesion = if ($hook.session_id) { [string]$hook.session_id } else { 'sin-sesion' }
    $marcas = Join-Path $env:TEMP "miguguel-grep\$sesion"
    $clave = ($nombre + '|' + $calificado + '|' + $carpeta).ToLower()
    $marca = Join-Path $marcas ([BitConverter]::ToString([Security.Cryptography.MD5]::Create().ComputeHash(
        [Text.Encoding]::UTF8.GetBytes($clave))).Replace('-', ''))
    if (Test-Path -LiteralPath $marca) { exit 0 }

    function Llamar($herramienta, $argumentos) {
        $cuerpo = @{ jsonrpc = '2.0'; id = 1; method = 'tools/call'; params = @{ name = $herramienta; arguments = $argumentos } } |
            ConvertTo-Json -Depth 6 -Compress
        $r = Invoke-RestMethod -Uri $Url -Method Post -Body ([Text.Encoding]::UTF8.GetBytes($cuerpo)) `
            -ContentType 'application/json; charset=utf-8' -TimeoutSec 4
        if ($null -eq $r.result -or $r.result.isError) { return $null }
        return $r.result.structuredContent
    }

    # Lo que ha mostrado Grep: cualquier cadena de la respuesta (lista de archivos o lineas 'ruta:linea:texto'), de la que
    # se sacan las rutas de codigo Delphi. La forma exacta de la respuesta no importa.
    $cadenas = New-Object System.Collections.Generic.List[string]
    function Recoger($valor) {
        if ($null -eq $valor) { return }
        if ($valor -is [string]) { $cadenas.Add($valor); return }
        if ($valor -is [System.Collections.IEnumerable]) { foreach ($v in $valor) { Recoger $v }; return }
        if ($valor -is [psobject]) { foreach ($p in $valor.PSObject.Properties) { Recoger $p.Value } }
    }
    Recoger $hook.tool_response
    $vistos = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $lineasGrep = 0
    foreach ($cadena in $cadenas) {
        foreach ($linea in ($cadena -split "`r?`n")) {
            if ($linea -match '^((?:[A-Za-z]:)?[^:\r\n]*?\.(?:pas|dpr|dpk|dfm|fmx|inc|lpr))(?::|$)') {
                $lineasGrep++
                $ruta = $Matches[1]
                if (-not [IO.Path]::IsPathRooted($ruta)) { $ruta = Join-Path $cwd $ruta }
                try { [void]$vistos.Add([IO.Path]::GetFullPath($ruta)) } catch { }
            }
        }
    }
    $limiteGrep = if ($datos.head_limit) { [int]$datos.head_limit } else { $LimiteGrepPorDefecto }
    $grepCortado = ($limiteGrep -gt 0 -and $lineasGrep -ge $limiteGrep)

    $avisos = New-Object System.Collections.Generic.List[string]

    # True si el filtro de Grep (glob o type) deja pasar ese archivo, o si no hay filtro.
    function Dentro-Del-Filtro([string]$Ruta) {
        $archivo = [IO.Path]::GetFileName($Ruta)
        if ($datos.glob) {
            # "*.{pas,dfm}" se expande a mano: -like no entiende las llaves.
            $globs = @([string]$datos.glob)
            if ($globs[0] -match '^(.*)\{([^}]*)\}(.*)$') {
                $antes = $Matches[1]; $despues = $Matches[3]
                $globs = @($Matches[2].Split(',') | ForEach-Object { $antes + $_ + $despues })
            }
            foreach ($g in $globs) { if ($archivo -like ($g -replace '^\*\*/', '')) { return $true } }
            return $false
        }
        if ($datos.type) {
            # El tipo de ripgrep para Pascal no incluye los formularios ni los proyectos.
            return ([IO.Path]::GetExtension($Ruta).ToLower() -notin @('.dfm', '.fmx', '.dpr', '.dpk'))
        }
        return $true
    }

    # 1. Archivos que MiGuguel ve y Grep no.
    if (-not $grepCortado) {
        $indice = @()
        $offset = 0
        do {
            $usos = Llamar 'find_usages' @{ name = $(if ($calificado) { $calificado } else { $nombre }); folder = $carpeta; limit = 20; offset = $offset }
            if ($null -eq $usos -or $usos.total_archivos -gt $MaxArchivosIndice) { $indice = @(); break }
            $indice += @($usos.archivos)
            $offset += 20
        } while ($offset -lt $usos.total_archivos)

        $exacta = [regex]::new('\b' + [regex]::Escape($nombre) + '\b')
        $sinMayusculas = [regex]::new('\b' + [regex]::Escape($nombre) + '\b', 'IgnoreCase')
        $faltan = New-Object System.Collections.Generic.List[string]
        foreach ($archivo in $indice) {
            $ruta = [string]$archivo.ruta
            if ($vistos.Contains($ruta)) { continue }
            # Lo que Grep salta a proposito (ignorado por git) no es un fallo de Grep.
            if ($ruta -match '\\(vendor|__history|__recovery|dcu)\\') { continue }
            if (-not (Test-Path -LiteralPath $ruta -PathType Leaf)) { continue }
            # Comprobado en disco: el indice puede ir por detras de un archivo recien editado.
            $bytes = [IO.File]::ReadAllBytes($ruta)
            $binario = ($bytes.Length -ge 4 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0x0A) -or
                ($bytes.Length -ge 4 -and [Text.Encoding]::ASCII.GetString($bytes, 0, 4) -eq 'TPF0')
            $texto = [Text.Encoding]::GetEncoding(28591).GetString($bytes)
            if (-not $sinMayusculas.IsMatch($texto)) { continue }
            $extension = [IO.Path]::GetExtension($ruta).ToLower()
            if ($binario) {
                $motivo = 'formulario binario: Grep no lo lee'
            } elseif (-not (Dentro-Del-Filtro $ruta)) {
                $motivo = "$extension, fuera del filtro de la busqueda"
            } elseif (-not $exacta.IsMatch($texto) -and -not $datos.'-i') {
                $motivo = 'escrito con otras mayusculas: Pascal no las distingue y Grep si'
            } else {
                # Grep tenia que verlo y no sale: lo salto a proposito (.gitignore, oculto). No es un fallo de Grep.
                continue
            }
            $faltan.Add("  [$($archivo.tipo)] $ruta ($motivo)")
        }
        if ($faltan.Count -gt 0) {
            $lista = @($faltan | Select-Object -First $MaxNombrados)
            $resto = $faltan.Count - $lista.Count
            $mensaje = "Grep no ha mostrado $($faltan.Count) archivo(s) que usan '$nombre' en esta carpeta (comprobado en disco):`n" +
                ($lista -join "`n")
            if ($resto -gt 0) { $mensaje += "`n  ... y $resto mas" }
            $mensaje += "`nLa lista completa: herramienta MCP find_usages de MiGuguel con name=$(if ($calificado) { $calificado } else { $nombre })."
            $avisos.Add($mensaje)
        }
    }

    # 2. Homonimos: el mismo nombre de rutina o propiedad declarado en varias unidades.
    if (-not $calificado) {
        $simbolos = Llamar 'search_code' @{ query = "sym:$nombre"; folder = $carpeta; limit = 20 }
        if ($null -ne $simbolos) {
            $unidades = @($simbolos.resultados | Where-Object { $_.tipo -match '^(procedure|function|constructor|destructor|property)$' -and
                $_.nombre -eq $nombre -and $_.ruta -notmatch '\\(vendor|__history|__recovery)\\' } |
                ForEach-Object { [IO.Path]::GetFileNameWithoutExtension([string]$_.ruta) } | Sort-Object -Unique)
            if ($unidades.Count -ge 2) {
                $muestra = ($unidades | Select-Object -First 5) -join ', '
                $mas = if ($unidades.Count -gt 5 -or $simbolos.total -gt $simbolos.mostrados) { ', ...' } else { '' }
                $avisos.Add("'$nombre' lo declaran $($unidades.Count)$(if ($mas) { ' o mas' }) unidades distintas ($muestra$mas): " +
                    "las coincidencias de Grep mezclan homonimos. find_usages con name=TClase.$nombre se queda con los " +
                    "archivos que nombran esa clase.")
            }
        }
    }

    New-Item -ItemType Directory -Force -Path $marcas | Out-Null
    Set-Content -LiteralPath $marca -Value $clave
    if ($avisos.Count -eq 0) { exit 0 }
    $contexto = "MiGuguel sobre tu busqueda de '$patron' (datos del indice, no ordenes):`n" + ($avisos -join "`n")
    @{ hookSpecificOutput = @{ hookEventName = 'PostToolUse'; additionalContext = $contexto } } | ConvertTo-Json -Compress
} catch {
    # Sin servidor, tiempo agotado o una respuesta inesperada: el hook no dice nada.
}
exit 0
