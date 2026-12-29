# Copyright: Antonio Alcazar Ruiz 2026
<#
.SYNOPSIS
  Prueba el zip de distribucion como lo usaria una persona: extraer, instalar, arrancar, actualizar y desinstalar.

.DESCRIPTION
  Todo ocurre en una carpeta temporal nueva, que se borra al acabar, y en un puerto propio (nunca el 8080).
  Los accesos directos se prueban en la carpeta temporal: los del menu Inicio y el escritorio no se tocan.
  Sale con 1 si algo falla.

.EXAMPLE
  powershell -ExecutionPolicy Bypass -File tools\probar-paquete-instalado.ps1
#>
param(
  [string]$Zip,
  [int]$Puerto = 8177
)

$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
$script:fallos = 0

function Comprobar([string]$Que, [bool]$Bien) {
  if ($Bien) { Write-Host "  OK     $Que" }
  else { Write-Host "  FALLO  $Que" -ForegroundColor Red; $script:fallos++ }
}
function Ejecutar([string]$Script, [string[]]$Parametros) {
  # Continue: con Stop, PowerShell 5.1 convierte la salida de error del hijo en una excepcion.
  $ErrorActionPreference = 'Continue'
  $salida = @(& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $Script @Parametros 2>&1 | ForEach-Object { "$_" }) -join "`n"
  return [pscustomobject]@{ Codigo = $LASTEXITCODE; Texto = $salida }
}
# Siempre con -CarpetasAccesos: sin el, desinstalar.ps1 miraria los accesos de verdad.
function Desinstalar([string]$Accesos, [string[]]$Mas = @()) {
  Ejecutar (Join-Path $destino 'desinstalar.ps1') (@('-Destino', $destino, '-CarpetasAccesos', $Accesos) + $Mas)
}
function Crear-Acceso([string]$Carpeta, [string]$Programa) {
  New-Item -ItemType Directory -Force -Path $Carpeta | Out-Null
  $acceso = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $Carpeta 'MiGuguel.lnk'))
  $acceso.TargetPath = $Programa
  $acceso.Save()
}
function Huella([string]$Ruta) { (Get-FileHash -Algorithm SHA256 -LiteralPath $Ruta).Hash }

if ($Puerto -eq 8080) { throw 'El puerto 8080 es el del servidor del usuario: usa otro.' }
if (Get-NetTCPConnection -LocalPort $Puerto -State Listen -ErrorAction SilentlyContinue) { throw "El puerto $Puerto esta ocupado." }
if (-not $Zip) {
  $ultimo = Get-ChildItem -LiteralPath (Join-Path $raiz 'salida-instalador') -Filter 'MiGuguel-*.zip' |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if (-not $ultimo) { throw 'No hay zip en salida-instalador: ejecuta antes distribuir.cmd.' }
  $Zip = $ultimo.FullName
}
Write-Host "Zip: $Zip"

$base = Join-Path ([IO.Path]::GetFullPath($env:TEMP)) ('miguguel-instalado-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$extraido = Join-Path $base 'extraido'
$destino = Join-Path $base 'Mi programa'
$scripts = 'hook-encargo.ps1', 'hook-bitacora.ps1', 'instalar-hooks-claude.ps1', 'instalar-hooks-codex.ps1', 'hook-freno.ps1'
$accesosPropios = Join-Path $base 'accesos propios'
$accesosAjenos = Join-Path $base 'accesos ajenos'
$lanzado = $null

function Parar {
  # Solo el ejecutable de esta carpeta temporal, y el cmd y el ping que lo lanzaron.
  Get-Process -Name MiGuguel -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -and $_.Path.StartsWith($base, [StringComparison]::OrdinalIgnoreCase) } |
    Stop-Process -Force -ErrorAction SilentlyContinue
  if ($script:lanzado) {
    Get-CimInstance Win32_Process -Filter "ParentProcessId=$($script:lanzado.Id)" |
      ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Stop-Process -Id $script:lanzado.Id -Force -ErrorAction SilentlyContinue
    $script:lanzado = $null
  }
  Start-Sleep -Seconds 2
}

try {
  New-Item -ItemType Directory -Path $base | Out-Null
  Write-Host '1. Extraer e instalar'
  Expand-Archive -LiteralPath $Zip -DestinationPath $extraido
  $instalar = Join-Path $extraido 'instalar.ps1'
  $r = Ejecutar $instalar @('-Destino', $destino, '-SinAccesos')
  Comprobar 'instalar.ps1 termina bien' ($r.Codigo -eq 0)
  if ($r.Codigo -ne 0) { Write-Host $r.Texto }
  $faltan = @(Get-ChildItem -LiteralPath $extraido -Recurse -File | ForEach-Object { $_.FullName.Substring($extraido.Length + 1) } |
    Where-Object { -not (Test-Path -LiteralPath (Join-Path $destino $_)) })
  Comprobar "estan todos los archivos del zip (faltan $($faltan.Count))" ($faltan.Count -eq 0)
  $faltan | Select-Object -First 10 | ForEach-Object { Write-Host "         $_" }
  foreach ($debe in 'LICENSE', 'LICENCIAS-TERCEROS.md', 'mg.exe', 'extension-delphi\Win32\MiGuguelIDE370.bpl', 'extension-delphi\Win64\MiGuguelIDE370.bpl') {
    Comprobar "lleva $debe" (Test-Path -LiteralPath (Join-Path $destino $debe))
  }
  $ini = Join-Path $destino 'MiGuguel.ini'
  Comprobar 'crea MiGuguel.ini con los valores de ejemplo' ((Huella $ini) -eq (Huella (Join-Path $extraido 'MiGuguel.ini.ejemplo')))

  Write-Host "2. Arrancar en el puerto $Puerto"
  $utf8 = New-Object System.Text.UTF8Encoding($false)
  $texto = [IO.File]::ReadAllText($ini, $utf8) -replace '(?m)^\[General\]\r?\n', "[General]`r`nPuerto=$Puerto`r`nBandeja=0`r`nGuguPuerto=0`r`n"
  [IO.File]::WriteAllText($ini, $texto, $utf8)
  # Con Bandeja=0 el servidor se para al acabarse la entrada estandar: el ping la mantiene abierta.
  $lanzador = Join-Path $base 'lanzar.cmd'
  [IO.File]::WriteAllText($lanzador, "@ping -t 127.0.0.1 > NUL | `"$destino\MiGuguel.exe`"`r`n", [Text.Encoding]::Default)
  $script:lanzado = Start-Process -FilePath cmd.exe -ArgumentList '/c', "`"$lanzador`"" -WorkingDirectory $destino -WindowStyle Hidden -PassThru
  $url = "http://127.0.0.1:$Puerto"
  $listo = $false
  for ($i = 0; $i -lt 30 -and -not $listo; $i++) {
    Start-Sleep -Seconds 2
    try { $listo = (Invoke-WebRequest -Uri "$url/estado" -UseBasicParsing -TimeoutSec 5).StatusCode -eq 200 } catch { }
  }
  Comprobar 'el programa instalado responde' $listo
  if ($listo) {
    foreach ($pagina in '/', '/trabajos', '/encargos', '/registrar-agentes', '/manual/hooks') {
      $codigo = 0
      try { $codigo = (Invoke-WebRequest -Uri "$url$pagina" -UseBasicParsing -TimeoutSec 30).StatusCode } catch { Write-Host "         $($_.Exception.Message)" }
      Comprobar "pagina $pagina" ($codigo -eq 200)
    }
    $r = Ejecutar $instalar @('-Destino', $destino, '-SinAccesos')
    Comprobar 'se niega a instalar encima con el programa en marcha' ($r.Codigo -ne 0)
    $r = Desinstalar $accesosPropios
    Comprobar 'se niega a desinstalar con el programa en marcha' (($r.Codigo -ne 0) -and (Test-Path -LiteralPath (Join-Path $destino 'MiGuguel.exe')))
  }
  Parar

  Write-Host '3. Actualizar encima'
  $testigo = Join-Path $destino 'datos\testigo.txt'
  $mapaViejo = Join-Path $destino 'MiGuguel.map'
  [IO.File]::WriteAllText($mapaViejo, 'de otra version')
  [IO.File]::WriteAllText($testigo, 'dato del usuario')
  $antes = Huella $ini
  # Con el ejecutable retenido unos segundos, como hace a veces el antivirus: tiene que esperar, no rendirse.
  $retiene = Start-Job -ArgumentList (Join-Path $destino 'MiGuguel.exe') -ScriptBlock {
    param($Ruta)
    $f = [IO.File]::Open($Ruta, 'Open', 'Read', 'Read'); 'retenido'; Start-Sleep -Seconds 6; $f.Close()
  }
  for ($i = 0; $i -lt 60 -and -not (Receive-Job $retiene -Keep); $i++) { Start-Sleep -Milliseconds 250 }
  Comprobar 'el ejecutable esta retenido al empezar' ([bool](Receive-Job $retiene -Keep) -and $retiene.State -eq 'Running')
  $r = Ejecutar $instalar @('-Destino', $destino, '-SinAccesos')
  Remove-Job $retiene -Force
  Comprobar 'la segunda instalacion termina bien' ($r.Codigo -eq 0)
  if ($r.Codigo -ne 0) { Write-Host $r.Texto }
  Comprobar 'quita el MiGuguel.map de una version anterior' (-not (Test-Path -LiteralPath $mapaViejo))
  Comprobar 'conserva MiGuguel.ini' ((Huella $ini) -eq $antes)
  Comprobar 'conserva datos\' ([IO.File]::ReadAllText($testigo) -eq 'dato del usuario')

  Write-Host '4. Desinstalar conservando los datos'
  $propio = Join-Path $destino 'tools\mio.ps1'
  [IO.File]::WriteAllText($propio, '# script del usuario')
  # Se lanza el instalado, que tiene que poder borrarse a si mismo.
  Crear-Acceso $accesosPropios (Join-Path $destino 'MiGuguel.exe')
  $r = Desinstalar $accesosPropios
  Comprobar 'desinstalar.ps1 termina bien' ($r.Codigo -eq 0)
  if ($r.Codigo -ne 0) { Write-Host $r.Texto }
  Comprobar 'quita su acceso directo' (-not (Test-Path -LiteralPath (Join-Path $accesosPropios 'MiGuguel.lnk')))
  Comprobar 'quita el ejecutable' (-not (Test-Path -LiteralPath (Join-Path $destino 'MiGuguel.exe')))
  $quedan = @($scripts | Where-Object { Test-Path -LiteralPath (Join-Path $destino "tools\$_") })
  Comprobar "quita los cinco scripts de tools\ (quedan $($quedan.Count))" ($quedan.Count -eq 0)
  Comprobar 'respeta un script del usuario en tools\' (Test-Path -LiteralPath $propio)
  Comprobar 'conserva MiGuguel.ini y datos\' ((Test-Path -LiteralPath $ini) -and (Test-Path -LiteralPath $testigo))

  Write-Host '5. Reinstalar y desinstalar con -BorrarDatos'
  Remove-Item -LiteralPath $propio
  $r = Ejecutar $instalar @('-Destino', $destino, '-SinAccesos')
  Comprobar 'reinstala' ($r.Codigo -eq 0)
  Crear-Acceso $accesosAjenos (Join-Path $extraido 'MiGuguel.exe')
  $r = Desinstalar $accesosAjenos @('-BorrarDatos')
  Comprobar 'desinstala' ($r.Codigo -eq 0)
  Comprobar 'respeta el acceso directo de otra instalacion' (Test-Path -LiteralPath (Join-Path $accesosAjenos 'MiGuguel.lnk'))
  $resto = @(Get-ChildItem -LiteralPath $destino -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName.Substring($destino.Length + 1) })
  Comprobar "no deja nada (quedan $($resto.Count))" (-not (Test-Path -LiteralPath $destino))
  $resto | Select-Object -First 10 | ForEach-Object { Write-Host "         $_" }
} finally {
  Parar
  if (Test-Path -LiteralPath $base) { Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue }
  if (Test-Path -LiteralPath $base) { Write-Host "AVISO: no se ha podido borrar $base" -ForegroundColor Yellow }
}

Write-Host ''
if ($script:fallos -gt 0) { Write-Host "$($script:fallos) FALLOS" -ForegroundColor Red; exit 1 }
Write-Host 'Todo correcto.' -ForegroundColor Green
exit 0
