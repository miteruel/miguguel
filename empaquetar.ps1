# Copyright: Antonio Alcazar Ruiz 2026
<#
.SYNOPSIS
  Atajo de tools\distribuir.ps1 (distribuir.cmd), el comando único para generar la distribución.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File empaquetar.ps1 -Version 1.3.0
#>
param([string]$Version)
$argumentos = @{}
if ($Version) { $argumentos['Version'] = $Version }
& (Join-Path $PSScriptRoot 'tools\distribuir.ps1') @argumentos
exit $LASTEXITCODE
