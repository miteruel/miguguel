# Copyright: Antonio Alcazar Ruiz 2026
# Ejecuta el analizador estático StaticCodeAnalyser (CLI sin ventana, https://github.com/nrodear/StaticCodeAnalyser) sobre un proyecto
# y deja los informes SARIF y JSON. Solo lee el proyecto: escribe únicamente los dos informes. El ejecutable no viene hecho: se
# compila desde su repositorio (StaticCodeAnalyserForm\StaticCodeAnalyser.d12.dproj, Win64 Release, con msbuild y
# /p:DCC_ExeOutput=<carpeta> para no ensuciar su árbol).
#
# Los hallazgos de ese analizador son otra opinión, no veredictos: sobre MiGuguel, sus 9 «errores» eran todos intencionados
# (migraciones con UPDATE/DELETE sin WHERE, cerrojos cuyo Leave está en otro método) y las 130 «vulnerabilidades» SCA003 eran
# SQL concatenada con constantes y parámetros. Úsalo para comparar, no para bloquear.
# Uso: .\tools\sca-analizar.ps1 -Exe <StaticCodeAnalyser.d12.exe> -Proyecto <X.dproj|X.groupproj|carpeta> -Salida <carpeta>
# Nota: su JSON trae las claves ruleId y ruleID a la vez; PowerShell 5.1 no lo lee (Python sí). El SARIF no tiene el problema.
param(
    [Parameter(Mandatory = $true)][string]$Exe,
    [Parameter(Mandatory = $true)][string]$Proyecto,
    [Parameter(Mandatory = $true)][string]$Salida,
    [string]$Perfil = '',
    [int]$Segundos = 600
)
$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $Exe)) { throw "No existe ${Exe}." }
if (-not (Test-Path -LiteralPath $Proyecto)) { throw "No existe ${Proyecto}." }
if (-not (Test-Path -LiteralPath $Salida)) { New-Item -ItemType Directory -Path $Salida | Out-Null }
$ruta = (Resolve-Path -LiteralPath $Proyecto).Path
$modo = if (Test-Path -LiteralPath $ruta -PathType Container) { '--path' }
        elseif ($ruta -match '\.(groupproj|lpg)$') { '--project-group' } else { '--project' }
$nombre = [IO.Path]::GetFileNameWithoutExtension($ruta)
$sarif = Join-Path $Salida "$nombre.sarif"
$json = Join-Path $Salida "$nombre.json"
$salidaTxt = Join-Path $Salida "$nombre.consola.txt"
$argumentos = @($modo, $ruta, '--report-sarif', $sarif, '--report-json', $json, '--quiet')
if ($Perfil) { $argumentos += @('--profile', $Perfil) }
$p = Start-Process -FilePath $Exe -ArgumentList $argumentos -PassThru -WindowStyle Hidden -RedirectStandardOutput $salidaTxt -RedirectStandardError ($salidaTxt + '.err')
if (-not $p.WaitForExit($Segundos * 1000)) { $p.Kill(); throw "El análisis no terminó en $Segundos s." }
$resumen = Get-Content -LiteralPath $salidaTxt -Encoding UTF8 | Where-Object { $_ -match '^Summary:' } | Select-Object -Last 1
if (-not $resumen) { throw "No hay resumen: mira $salidaTxt." }
Write-Host $resumen
Write-Host "Informes: $sarif ; $json"