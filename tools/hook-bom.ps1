# Copyright: Antonio Alcazar Ruiz 2026
# Hook PostToolUse de Claude Code (Edit/Write): avisa si el .pas editado tiene caracteres no ASCII y no tiene BOM.
# Sin BOM, Delphi lee el fichero como ANSI y los textos salen rotos. Recibe el JSON del hook por la entrada estandar.
# Sale con 2 y el aviso en la salida de error para que Claude lo lea y corrija el fichero; con 0 si no hay nada.
# Los mensajes van sin acentos: la salida de error de PowerShell 5.1 usa la pagina de codigos de la consola.
$ErrorActionPreference = 'Stop'
try {
    [Console]::InputEncoding = [System.Text.Encoding]::UTF8
    $entrada = [Console]::In.ReadToEnd() | ConvertFrom-Json
    $ruta = $entrada.tool_input.file_path
    if (-not $ruta -and $entrada.tool_response) { $ruta = $entrada.tool_response.filePath }
} catch {
    exit 0
}
if (-not $ruta -or [System.IO.Path]::GetExtension($ruta) -ne '.pas' -or -not (Test-Path -LiteralPath $ruta)) { exit 0 }

$bytes = [System.IO.File]::ReadAllBytes($ruta)
$tieneBom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
if ($tieneBom) { exit 0 }
$tieneNoAscii = $false
foreach ($b in $bytes) {
    if ($b -gt 127) { $tieneNoAscii = $true; break }
}
if (-not $tieneNoAscii) { exit 0 }

# Si el contenido no es UTF-8 valido, anadir el BOM no basta: el fichero esta en ANSI y hay que convertirlo.
$utf8Estricto = New-Object System.Text.UTF8Encoding($false, $true)
try {
    [void]$utf8Estricto.GetString($bytes)
    $consejo = 'El contenido es UTF-8 valido: basta con anadir el BOM (EF BB BF) al principio sin tocar el resto.'
} catch {
    $consejo = 'El contenido NO es UTF-8 valido (parece ANSI/Windows-1252): conviertelo a UTF-8 y guardalo con BOM.'
}
[Console]::Error.WriteLine("MiGuguel: $ruta tiene caracteres no ASCII y no empieza con BOM UTF-8. Delphi lo leeria como ANSI y los acentos saldrian rotos. $consejo")
exit 2
