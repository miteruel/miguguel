# Copyright: Antonio Alcazar Ruiz 2026
# Hook PreToolUse de Claude Code (Edit/Write): impide editar el MiGuguel.ini de la raiz del proyecto.
# MiGuguel.ini es la configuracion del usuario. Otros .ini no se bloquean.
# Recibe el JSON del hook por la entrada estandar. Sale con 2 y el aviso en la salida de error para que
# Claude lo lea y no cambie el fichero; con 0 en cualquier otro caso.
# Los mensajes van sin acentos: la salida de error de PowerShell 5.1 usa la pagina de codigos de la consola.
$ErrorActionPreference = 'Stop'
try {
    [Console]::InputEncoding = [System.Text.Encoding]::UTF8
    $entrada = [Console]::In.ReadToEnd() | ConvertFrom-Json
    $ruta = $entrada.tool_input.file_path
} catch {
    exit 0
}
if (-not $ruta) { exit 0 }

$raiz = if ($env:CLAUDE_PROJECT_DIR) { $env:CLAUDE_PROJECT_DIR } else { Split-Path -Parent $PSScriptRoot }
try {
    $iniRaiz = [IO.Path]::GetFullPath((Join-Path $raiz 'MiGuguel.ini')).Replace('/', '\')
    $destino = [IO.Path]::GetFullPath($ruta).Replace('/', '\')
} catch {
    exit 0
}

if ([string]::Equals($destino, $iniRaiz, [StringComparison]::OrdinalIgnoreCase)) {
    [Console]::Error.WriteLine('MiGuguel.ini es la configuracion del usuario: no se cambia sin que lo pida. Pidele permiso o dile el cambio para que lo haga el.')
    exit 2
}
exit 0
