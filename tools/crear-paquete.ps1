# Copyright: Antonio Alcazar Ruiz 2026
<#
.SYNOPSIS
  Atajo de tools\distribuir.ps1 -SinCompilar: monta la distribución con el MiGuguel.exe que ya hay en la raíz.
.DESCRIPTION
  Lo normal es distribuir.cmd, que compila en release. Esto sirve cuando no hay RAD Studio a mano; avisa si el código
  es más nuevo que el ejecutable. Los demás parámetros de distribuir.ps1 (-Version, -SinPrueba...) se pasan tal cual.
.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File tools\crear-paquete.ps1
#>
& (Join-Path $PSScriptRoot 'distribuir.ps1') -SinCompilar @args
exit $LASTEXITCODE
