# Copyright: Antonio Alcazar Ruiz 2026
# Comprueba que cada .pas con caracteres no ASCII (acentos) esté guardado en UTF-8 con BOM.
# Sin BOM, Delphi lee el fichero como ANSI y los textos salen rotos (Ã­ndice).
# Uso: powershell -ExecutionPolicy Bypass -File tools\comprobar-bom.ps1
# Sale con código 1 si encuentra algún fichero sin BOM.
param([string]$Raiz = (Split-Path -Parent $PSScriptRoot))

$ErrorActionPreference = 'Stop'
$excluidos = '\\vendor\\|\\agentes\\|\\dcu\\|\\__history\\|\\scratchpad\\'

$ficheros = Get-ChildItem -Path $Raiz -Filter *.pas -Recurse |
    Where-Object { $_.FullName -notmatch $excluidos }

$sinBom = @()
foreach ($fichero in $ficheros) {
    $bytes = [System.IO.File]::ReadAllBytes($fichero.FullName)
    $tieneBom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
    $tieneNoAscii = $false
    foreach ($b in $bytes) {
        if ($b -gt 127) { $tieneNoAscii = $true; break }
    }
    if ($tieneNoAscii -and -not $tieneBom) {
        $sinBom += $fichero.FullName.Substring($Raiz.Length).TrimStart('\')
    }
}

Write-Output ("Ficheros .pas revisados: {0}" -f $ficheros.Count)
if ($sinBom.Count -eq 0) {
    Write-Output 'Todos los .pas con acentos tienen BOM.'
    exit 0
}
Write-Output ("Sin BOM y con acentos ({0}):" -f $sinBom.Count)
$sinBom | ForEach-Object { Write-Output ("  " + $_) }
exit 1
