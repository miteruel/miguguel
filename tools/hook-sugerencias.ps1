# Copyright: Antonio Alcazar Ruiz 2026
# Hook PostToolUse de Claude Code (Read|Edit): sugiere la herramienta de MiGuguel que ahorra trabajo en ese momento,
# sin bloquear nada. Los agentes tienden a leer archivos enteros y a renombrar con reemplazos de texto aunque el MCP
# tenga algo mejor (EVALUACION_HONESTA_2026-11.md); este hook se lo recuerda justo cuando importa.
#  - Leer entero un .pas de mas de 400 lineas: leer_archivo modo=interfaz (la API sin los cuerpos) o leer_rutina.
#  - Un Edit con replace_all de un identificador en un .pas: pastree_renombrar (todas las posiciones exactas).
# Cada sugerencia sale una vez por archivo y sesion (marca en %TEMP%). Recibe el JSON del hook por la entrada
# estandar y, si hay algo que decir, escribe en la salida estandar el JSON con additionalContext. Sale siempre con 0.
$ErrorActionPreference = 'Stop'
try {
    [Console]::InputEncoding = [System.Text.Encoding]::UTF8
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    $entrada = [Console]::In.ReadToEnd() | ConvertFrom-Json
} catch {
    exit 0
}
$herramienta = $entrada.tool_name
$datos = $entrada.tool_input
$ruta = $datos.file_path
if (-not $ruta -or -not $ruta.ToLower().EndsWith('.pas')) { exit 0 }

function Una-Vez([string]$Clave) {
    # True la primera vez que se pide en esta sesion; deja una marca para las siguientes.
    $sesion = if ($entrada.session_id) { $entrada.session_id } else { 'sin-sesion' }
    $carpeta = Join-Path $env:TEMP "miguguel-sugerencias\$sesion"
    $marca = Join-Path $carpeta ([BitConverter]::ToString([Security.Cryptography.MD5]::Create().ComputeHash(
        [Text.Encoding]::UTF8.GetBytes($Clave.ToLower()))).Replace('-', ''))
    if (Test-Path -LiteralPath $marca) { return $false }
    New-Item -ItemType Directory -Force -Path $carpeta | Out-Null
    Set-Content -LiteralPath $marca -Value $Clave
    return $true
}

$texto = ''
if ($herramienta -eq 'Read' -and -not $datos.offset -and -not $datos.limit -and (Test-Path -LiteralPath $ruta)) {
    $lineas = ([IO.File]::ReadAllLines($ruta)).Count
    if ($lineas -gt 400 -and (Una-Vez "leer|$ruta")) {
        $texto = "Has leido entero $([IO.Path]::GetFileName($ruta)) ($lineas lineas). Si solo necesitas su API, la herramienta MCP " +
            "leer_archivo de MiGuguel con modo=interfaz da solo la seccion interface (tipos, firmas y comentarios, sin cuerpos), " +
            "normalmente una quinta parte; para una rutina concreta, leer_rutina con su nombre."
    }
}
elseif ($herramienta -eq 'Edit' -and $datos.replace_all -and ($datos.old_string -match '^[A-Za-z_]\w*$') -and
    (Una-Vez "renombrar|$($datos.old_string)")) {
    $texto = "Estas cambiando '$($datos.old_string)' por '$($datos.new_string)' en un solo archivo. Si es un renombrado, el " +
        "identificador puede usarse en otras unidades y en los .dfm: la herramienta MCP pastree_renombrar de MiGuguel " +
        "(plugin pastree) da todas las posiciones exactas segun el compilador, y find_usages las de cualquier archivo indexado."
}
if ($texto) {
    @{ hookSpecificOutput = @{ hookEventName = 'PostToolUse'; additionalContext = $texto } } | ConvertTo-Json -Compress
}
exit 0
