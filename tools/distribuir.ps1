# Copyright: Antonio Alcazar Ruiz 2026
<#
.SYNOPSIS
  Genera la distribución completa de MiGuguel con un solo comando: compila, monta el paquete, lo prueba y crea el zip
  portable y el instalador.

.DESCRIPTION
  Pasos:
    1. Comprueba lo necesario antes de tocar nada: RAD Studio, MakerAI, sqlite3.dll, MiGuguel.ini.ejemplo y la lista.
    2. (Con -Comprobar) pasa tools\comprobar-todo.ps1; si falla, no se distribuye.
    3. Compila en release el servidor, el puente stdio, la orden de consola y la extensión de Delphi en dist\compilado\. No toca el MiGuguel.exe de la raíz,
       así que puede hacerse con el servidor en marcha.
    4. Monta paquete\: los ejecutables, comprimidos con UPX si está, lo que diga tools\paquete.lista y la
       configuración de ejemplo. El .map no va dentro: se guarda en salida-instalador\MiGuguel-<versión>.map. NUNCA copia tu MiGuguel.ini ni datos\.
    5. Arranca el paquete en una carpeta temporal y un puerto libre y pide cada página (tools\pruebas-humo.ps1).
    6. Crea salida-instalador\MiGuguel-<versión>.zip y, si está Inno Setup 6, MiGuguel-instalador-<versión>.exe,
       con un .sha256.txt de ambos. Copia el zip a descargas\ para que el panel lo ofrezca en /descargas/paquete.
  paquete\ se conserva: de ahí lo toman el instalador (instalador\MiGuguel.iss) y la imagen Docker (docker\).

.PARAMETER MakerAI
  Carpeta Source de MakerAI para el perfil completo. Por defecto, vendor\MakerAi-13\Source; si ahí no está, la de la
  variable makerai de RAD Studio (la misma con la que compila el IDE), con un aviso.
.PARAMETER Version
  Versión de la distribución. Por defecto, la de la aplicación (VersionAplicacion en MiGuguel.Aplicacion.Aplicacion).
.PARAMETER Comprobar
  Pasa antes tools\comprobar-todo.ps1 (pruebas, compilación de todos los perfiles y comprobaciones). Tarda varios minutos.
.PARAMETER SinCompilar
  No compila: usa el MiGuguel.exe de la raíz y el MiguguelPuente.exe de puente\ (avisa si el código es más nuevo).
.PARAMETER SinPrueba
  No arranca el paquete para probarlo.
.PARAMETER SinInstalador
  No compila el instalador aunque esté Inno Setup.
.PARAMETER SinUpx
  No comprime los ejecutables aunque esté upx.exe (en el PATH o en salida-instalador\).
.PARAMETER ExigirInstalador
  Falla si no se puede compilar el instalador (por defecto, sin Inno Setup solo avisa).

.EXAMPLE
  distribuir.cmd
.EXAMPLE
  distribuir.cmd -Version 1.3.0 -Comprobar
#>
param(
  [string]$Version,
  [string]$MakerAI,
  [switch]$Comprobar,
  [switch]$SinCompilar,
  [switch]$SinPrueba,
  [switch]$SinInstalador,
  [switch]$SinUpx,
  [switch]$ExigirInstalador
)

$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
$utf8 = New-Object System.Text.UTF8Encoding($false)
$inicio = Get-Date

function Fallo([string]$Texto) {
  Write-Host ''
  Write-Host ('NO SE HA GENERADO LA DISTRIBUCIÓN: ' + $Texto) -ForegroundColor Red
  exit 1
}
function Paso([string]$Texto) { Write-Host ''; Write-Host ('== ' + $Texto) -ForegroundColor Cyan }
function Aviso([string]$Texto) { Write-Host ('AVISO: ' + $Texto) -ForegroundColor Yellow }
function Mb([string]$Ruta) { '{0:N1} MB' -f ((Get-Item -LiteralPath $Ruta).Length / 1MB) }

# ---------------------------------------------------------------------------------------------------------------------
Paso '1. Requisitos'

$fuenteVersion = Join-Path $raiz 'src\Aplicacion\MiGuguel.Aplicacion.Aplicacion.pas'
$m = [regex]::Match([IO.File]::ReadAllText($fuenteVersion, $utf8), "VersionAplicacion\s*=\s*'(\d+)\.(\d+)\.(\d+)")
if (-not $Version) {
  if (-not $m.Success) { Fallo "no encuentro VersionAplicacion en $fuenteVersion; pasa -Version." }
  $Version = '{0}.{1}.{2}' -f $m.Groups[1].Value, $m.Groups[2].Value, $m.Groups[3].Value
} elseif ($m.Success) {
  $deLaAplicacion = '{0}.{1}.{2}' -f $m.Groups[1].Value, $m.Groups[2].Value, $m.Groups[3].Value
  if ($deLaAplicacion -ne $Version) {
    Aviso "la aplicación dice ser la $deLaAplicacion (VersionAplicacion) y la distribución será la $Version."
  }
}
if ($Version -notmatch '^\d+\.\d+\.\d+$') { Fallo "versión no válida: «$Version» (forma x.y.z)." }
Write-Host "Versión: $Version"

$bds = if ($env:BDS) { $env:BDS } else { 'C:\Program Files (x86)\Embarcadero\Studio\37.0' }
$rsvars = Join-Path $bds 'bin\rsvars.bat'
$dcc = Join-Path $bds 'bin\dcc64.exe'
$faltan = @()
if (-not $SinCompilar) {
  if (-not (Test-Path -LiteralPath $rsvars)) { $faltan += "RAD Studio en «$bds» (define la variable BDS)" }
  # MakerAI: el parámetro, vendor\ o, si vendor\ está vacío, la carpeta con la que compila el IDE.
  $marca = 'Agents\uMakerAi.Agents.pas'
  if ($MakerAI) {
    if (-not (Test-Path -LiteralPath (Join-Path $MakerAI $marca))) { $faltan += "MakerAI en «$MakerAI» (no está $marca)" }
  } elseif (Test-Path -LiteralPath (Join-Path $raiz "vendor\MakerAi-13\Source\$marca")) {
    $MakerAI = Join-Path $raiz 'vendor\MakerAi-13\Source'
  } else {
    $delIde = $null
    try {
      $delIde = (Get-ItemProperty -Path 'HKCU:\Software\Embarcadero\BDS\37.0\Environment Variables' -Name makerai -ErrorAction Stop).makerai
    } catch { }
    if ($delIde -and (Test-Path -LiteralPath (Join-Path $delIde $marca))) {
      $MakerAI = $delIde.TrimEnd('\')
      Aviso "vendor\MakerAi-13 está vacío: se compila con el MakerAI del IDE ($MakerAI)."
    } else {
      $faltan += 'MakerAI 4.1 en vendor\MakerAi-13 (ver la sección MakerAI del README), o pasa -MakerAI <carpeta Source>'
    }
  }
}
foreach ($obligatorio in 'sqlite3.dll', 'MiGuguel.ini.ejemplo', 'tools\paquete.lista', 'instalador\MiGuguel.iss') {
  if (-not (Test-Path -LiteralPath (Join-Path $raiz $obligatorio))) { $faltan += $obligatorio }
}

# La lista de contenido: se lee aquí para comprobar lo obligatorio antes de compilar.
$entradas = @()
foreach ($linea in (Get-Content -LiteralPath (Join-Path $raiz 'tools\paquete.lista') -Encoding UTF8)) {
  $l = $linea.Trim()
  if ($l -eq '' -or $l.StartsWith('#')) { continue }
  $entradas += $l
  if (-not $l.StartsWith('-') -and -not $l.StartsWith('?') -and -not (Test-Path -LiteralPath (Join-Path $raiz $l.TrimStart('=')))) {
    $faltan += "$l (de tools\paquete.lista)"
  }
}
if ($faltan.Count -gt 0) { Fallo ('falta: ' + ($faltan -join '; ')) }
if (-not (Test-Path -LiteralPath (Join-Path $raiz 'vec0.dll'))) { Aviso 'no hay vec0.dll: el paquete irá sin la extensión sqlite-vec.' }

# UPX: en el PATH o donde lo deja el usuario, junto a los paquetes.
$upx = $null
if (-not $SinUpx) {
  $comando = Get-Command upx.exe -ErrorAction SilentlyContinue
  if ($comando) { $upx = $comando.Source }
  elseif (Test-Path -LiteralPath (Join-Path $raiz 'salida-instalador\upx.exe')) { $upx = Join-Path $raiz 'salida-instalador\upx.exe' }
  if ($upx) { Write-Host "UPX: $upx" } else { Aviso 'no está upx.exe (en el PATH o en salida-instalador\): los ejecutables irán sin comprimir.' }
}

# Inno Setup 6: en el PATH, en Archivos de programa o instalado por usuario (winget).
$iscc = $null
if (-not $SinInstalador) {
  $comando = Get-Command ISCC.exe -ErrorAction SilentlyContinue
  $candidatos = @()
  if ($comando) { $candidatos += $comando.Source }
  $candidatos += @((Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'), (Join-Path $env:ProgramFiles 'Inno Setup 6\ISCC.exe'),
    (Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe'))
  $iscc = $candidatos | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
  if (-not $iscc) {
    $texto = 'no está Inno Setup 6, así que no habrá instalador .exe (el zip portable sí). Para tenerlo: winget install JRSoftware.InnoSetup'
    if ($ExigirInstalador) { Fallo $texto }
    Aviso $texto
  } else {
    Write-Host "Inno Setup: $iscc"
  }
}

# ---------------------------------------------------------------------------------------------------------------------
if ($Comprobar) {
  Paso '2. Comprobación completa (tools\comprobar-todo.ps1)'
  & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $raiz 'tools\comprobar-todo.ps1')
  if ($LASTEXITCODE -ne 0) { Fallo 'comprobar-todo.ps1 no pasa.' }
} else {
  Paso '2. Comprobación completa: omitida (pasa -Comprobar para hacerla)'
}

# ---------------------------------------------------------------------------------------------------------------------
$compilado = Join-Path $raiz 'dist\compilado'
if ($SinCompilar) {
  Paso '3. Compilación: omitida, se usa el ejecutable que hay'
  $exe = Join-Path $raiz 'MiGuguel.exe'
  $puente = @((Join-Path $raiz 'puente\MiguguelPuente.exe'), (Join-Path $raiz 'MiguguelPuente.exe')) |
    Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
  if (-not (Test-Path -LiteralPath $exe)) { Fallo "no está $exe." }
  if (-not $puente) { Fallo 'no está MiguguelPuente.exe (ni en puente\ ni en la raíz).' }
  $consola = Join-Path $raiz 'consola\mg.exe'
  if (-not (Test-Path -LiteralPath $consola)) { Fallo 'no está consola\mg.exe (se compila con consola\construir.cmd).' }
  $extension = Join-Path $raiz 'ide\salida'
  $masNuevo = Get-ChildItem -LiteralPath (Join-Path $raiz 'src') -Recurse -Filter *.pas |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if ($masNuevo.LastWriteTime -gt (Get-Item -LiteralPath $exe).LastWriteTime) {
    Aviso "$($masNuevo.Name) es más nuevo que MiGuguel.exe: el paquete puede llevar código viejo."
  }
  Aviso 'el ejecutable de la raíz es de depuración (construir.cmd), no de release.'
} else {
  Paso '3. Compilación en release (dist\compilado\)'
  if (Test-Path -LiteralPath $compilado) { Remove-Item -LiteralPath $compilado -Recurse -Force }
  New-Item -ItemType Directory -Force -Path $compilado, (Join-Path $raiz 'dcu\Win64\Release'), (Join-Path $raiz 'dcu\Puente\Release'), (Join-Path $raiz 'dcu\consola\Release') | Out-Null
  Write-Host "MakerAI: $MakerAI"
  $vendor = (@('Agents', 'Chat', 'Core', 'Design', 'Embeddings', 'MCPClient', 'MCPServer', 'Memory', 'RAG', 'Tools', 'Utils') |
    ForEach-Object { Join-Path $MakerAI $_ }) -join ';'
  $unidades = 'src\Nucleo;src\Datos;src\Web;src\Indexador;src\Parsers;src\Busqueda;src\Semantica;src\Adaptadores;src\Estructuras;src\Aplicacion;' + $vendor
  # -GD deja el .map: con él, los errores del registro llevan el nombre de la rutina (MiGuguel.Nucleo.Simbolos).
  $comun = '-B -Q -W -H -$O+ -$D- -GD'
  # Del compilador se enseña lo nuestro y el resumen; los avisos de MakerAI (código de terceros) solo se cuentan.
  function Compilar([string]$Que, [string]$Argumentos) {
    Write-Host "Compilando $Que..."
    $lineas = @(& cmd.exe /c "cd /d `"$raiz`" && call `"$rsvars`" >nul && `"$dcc`" $comun $Argumentos 2>&1")
    $codigo = $LASTEXITCODE
    $deTerceros = 0
    foreach ($l in $lineas) {
      $t = "$l"
      if ($t -match '^(Embarcadero Delphi|Copyright \(c\))') { continue }
      if ($t -match '(Warning|Hint): ' -and ($t.StartsWith('vendor\') -or $t.StartsWith($MakerAI))) { $deTerceros++; continue }
      Write-Host "  $t"
    }
    if ($deTerceros -gt 0) { Write-Host "  ($deTerceros avisos y pistas en MakerAI, código de terceros: no se enseñan)" }
    if ($codigo -ne 0) { Fallo "la compilación de $Que ha fallado (mira los errores de arriba)." }
  }
  # MakerAI 4.1 incluye uMakerAi.Version.inc (en Source\Core) desde unidades de otras carpetas: hace falta -I.
  Compilar 'el servidor (MiGuguel.exe)' "-NUdcu\Win64\Release -E`"$compilado`" -I`"$(Join-Path $MakerAI 'Core')`" -U`"$unidades`" MiGuguel.dpr"
  Compilar 'el puente stdio (MiguguelPuente.exe)' "-NUdcu\Puente\Release -E`"$compilado`" puente\MiguguelPuente.dpr"
  Compilar 'la orden de consola (mg.exe)' "-NUdcu\consola\Release -E`"$compilado`" consola\mg.dpr"
  $exe = Join-Path $compilado 'MiGuguel.exe'
  $puente = Join-Path $compilado 'MiguguelPuente.exe'
  $consola = Join-Path $compilado 'mg.exe'
  # Aparte de ide\salida: esa puede tenerla cargada el Delphi de este equipo.
  $extension = Join-Path $compilado 'ide'
  Write-Host 'Compilando la extensión de Delphi (MiGuguelIDE370.bpl, 32 y 64 bits)...'
  $lineas = @(& cmd.exe /c "`"$(Join-Path $raiz 'ide\compilar.cmd')`" `"$extension`" 2>&1")
  if ($LASTEXITCODE -ne 0) { $lineas | ForEach-Object { Write-Host "  $_" }; Fallo 'la compilación de la extensión de Delphi ha fallado.' }
  Write-Host ("Compilado: MiGuguel.exe ({0}), MiguguelPuente.exe ({1})." -f (Mb $exe), (Mb $puente))
}

# ---------------------------------------------------------------------------------------------------------------------
Paso '4. Paquete (paquete\)'
$paquete = Join-Path $raiz 'paquete'
if (Test-Path -LiteralPath $paquete) {
  try { Remove-Item -LiteralPath $paquete -Recurse -Force }
  catch { Fallo "no se puede vaciar paquete\: ¿está en marcha su MiGuguel.exe? ($($_.Exception.Message))" }
}
New-Item -ItemType Directory -Force -Path $paquete | Out-Null

Copy-Item -LiteralPath $exe -Destination (Join-Path $paquete 'MiGuguel.exe')
$mapa = [IO.Path]::ChangeExtension($exe, '.map')
# El .map (60 MB) solo sirve para que los errores lleven nombres de rutina: no va en el paquete, se guarda aparte.
# Uno de otra compilación daría nombres falsos: solo vale si es del mismo momento que el ejecutable.
$mapaValido = (Test-Path -LiteralPath $mapa) -and
  ([Math]::Abs(((Get-Item -LiteralPath $mapa).LastWriteTime - (Get-Item -LiteralPath $exe).LastWriteTime).TotalMinutes) -le 10)
if (-not $mapaValido) { Aviso 'no hay un MiGuguel.map de esta compilación: no se guardará.' }
Copy-Item -LiteralPath $puente -Destination (Join-Path $paquete 'MiguguelPuente.exe')
Copy-Item -LiteralPath $consola -Destination (Join-Path $paquete 'mg.exe')
if ($upx) {
  foreach ($nombre in 'MiGuguel.exe', 'MiguguelPuente.exe', 'mg.exe') {
    $programa = Join-Path $paquete $nombre
    $antes = Mb $programa
    & $upx -q $programa | Out-Null
    if ($LASTEXITCODE -ne 0) { Fallo "UPX no ha podido comprimir $nombre (con -SinUpx va sin comprimir)." }
    & $upx -q -t $programa | Out-Null
    if ($LASTEXITCODE -ne 0) { Fallo "$nombre no pasa la comprobación de UPX." }
    Write-Host "Comprimido ${nombre}: $antes -> $(Mb $programa)"
  }
}
foreach ($bits in 'Win32', 'Win64') {
  $bpl = Join-Path $extension "$bits\MiGuguelIDE370.bpl"
  if (-not (Test-Path -LiteralPath $bpl)) { Aviso "no está ${bpl}: el paquete va sin la extensión de Delphi de $bits."; continue }
  $carpetaBpl = Join-Path $paquete "extension-delphi\$bits"
  New-Item -ItemType Directory -Force -Path $carpetaBpl | Out-Null
  Copy-Item -LiteralPath $bpl -Destination $carpetaBpl
}

$excluir = @()
foreach ($e in $entradas) {
  if ($e.StartsWith('-')) { $excluir += $e.Substring(1); continue }
  if ($e.StartsWith('=')) {
    $destino = Join-Path $paquete $e.Substring(1)
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destino) | Out-Null
    Copy-Item -LiteralPath (Join-Path $raiz $e.Substring(1)) -Destination $destino
    continue
  }
  $ruta = if ($e.StartsWith('?')) { $e.Substring(1) } else { $e }
  $origen = Join-Path $raiz $ruta
  if (-not (Test-Path -LiteralPath $origen)) { continue }
  if (Test-Path -LiteralPath $origen -PathType Container) {
    Copy-Item -LiteralPath $origen -Destination (Join-Path $paquete (Split-Path -Leaf $ruta)) -Recurse -Force
  } else {
    Copy-Item -LiteralPath $origen -Destination $paquete -Force
  }
}
foreach ($x in $excluir) {
  $p = Join-Path $paquete $x
  if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force }
}
# El README del paquete va sin los enlaces a la revista, que no se incluye, y sin el apartado «Descargar»: lleva las sumas
# de la distribución anterior y el paquete no puede contener la suya.
$leeme = Join-Path $paquete 'README.md'
if (Test-Path -LiteralPath $leeme) {
  $textoLeeme = [regex]::Replace([IO.File]::ReadAllText($leeme), '(?s)<!-- distribucion:inicio .*?<!-- distribucion:fin -->(\r?\n)*', '')
  $lineas = $textoLeeme -split "`r`n"
  [IO.File]::WriteAllText($leeme, (@($lineas | Where-Object { $_ -notlike '*docs/revista/*' }) -join "`r`n"), [Text.UTF8Encoding]::new($true))
}
# Nada generado ni de usuario, aunque se cuele por una carpeta de la lista.
Get-ChildItem -LiteralPath $paquete -Recurse -Directory -Force |
  Where-Object { $_.Name -in '__history', '__recovery' } | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue

# Configuración: la de ejemplo del repositorio, con dos nombres. El instalador (.iss e instalar.ps1) instala
# MiGuguel.ini.ejemplo como MiGuguel.ini solo si no existe; MiGuguel.ini está para quien use el zip sin instalar.
Copy-Item -LiteralPath (Join-Path $raiz 'MiGuguel.ini.ejemplo') -Destination (Join-Path $paquete 'MiGuguel.ini.ejemplo')
Copy-Item -LiteralPath (Join-Path $raiz 'MiGuguel.ini.ejemplo') -Destination (Join-Path $paquete 'MiGuguel.ini')
if (Test-Path -LiteralPath (Join-Path $paquete 'datos')) { Fallo 'paquete\ lleva una carpeta datos\: quítala de tools\paquete.lista.' }

$archivos = Get-ChildItem -LiteralPath $paquete -Recurse -File
Write-Host ("{0} archivos, {1:N1} MB." -f $archivos.Count, (($archivos | Measure-Object -Property Length -Sum).Sum / 1MB))

# ---------------------------------------------------------------------------------------------------------------------
if ($SinPrueba) {
  Paso '5. Prueba de arranque: omitida'
} else {
  Paso '5. Prueba de arranque del paquete (copia temporal, puerto libre)'
  $escucha = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
  $escucha.Start(); $puerto = $escucha.LocalEndpoint.Port; $escucha.Stop()
  $prueba = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-distribucion-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
  Copy-Item -LiteralPath $paquete -Destination $prueba -Recurse
  # La configuración del paquete tal cual, salvo puerto, bandeja y Gugu (la primera aparición de una clave es la que vale).
  $ini = [IO.File]::ReadAllText((Join-Path $prueba 'MiGuguel.ini'), $utf8).TrimStart([char]0xFEFF)
  $ini = $ini -replace '(?m)^\[General\]\r?\n', ("[General]`r`nPuerto=$puerto`r`nBandeja=0`r`nGuguPuerto=0`r`n")
  [IO.File]::WriteAllText((Join-Path $prueba 'MiGuguel.ini'), $ini, $utf8)
  # Con Bandeja=0 el servidor se para al acabarse la entrada estándar: el ping la mantiene abierta.
  $lanzador = Join-Path $prueba 'lanzar.cmd'
  [IO.File]::WriteAllText($lanzador, "@ping -t 127.0.0.1 > NUL | `"%~dp0MiGuguel.exe`"`r`n", [Text.Encoding]::ASCII)
  Start-Process -FilePath cmd.exe -ArgumentList '/c', "`"$lanzador`"" -WorkingDirectory $prueba -WindowStyle Hidden
  $url = "http://127.0.0.1:$puerto"
  $resultadoPrueba = $null
  try {
    $listo = $false
    for ($i = 0; $i -lt 30 -and -not $listo; $i++) {
      Start-Sleep -Seconds 2
      try { $listo = ((Invoke-WebRequest -Uri "$url/estado" -UseBasicParsing -TimeoutSec 5).StatusCode -eq 200) } catch { }
    }
    if (-not $listo) {
      $log = Join-Path $prueba 'datos\miguguel.log'
      if (Test-Path -LiteralPath $log) { Get-Content -LiteralPath $log -Tail 15 | ForEach-Object { Write-Host "  $_" } }
      $resultadoPrueba = 'el paquete no arranca: /estado no respondió en 60 s.'
    } else {
      Write-Host "Arrancado en $url. Pidiendo cada página..."
      & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $raiz 'tools\pruebas-humo.ps1') -Url $url -Raiz $raiz
      if ($LASTEXITCODE -ne 0) { $resultadoPrueba = 'alguna página del paquete falla (ver arriba).' }
    }
  } finally {
    Get-Process -Name MiGuguel -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$prueba*" } |
      ForEach-Object { Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue }
    Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -and $_.CommandLine -like "*$lanzador*" } | ForEach-Object {
      Get-CimInstance Win32_Process -Filter "ParentProcessId=$($_.ProcessId)" |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
      Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
    }
    Start-Sleep -Seconds 2
    Remove-Item -LiteralPath $prueba -Recurse -Force -ErrorAction SilentlyContinue
  }
  if ($resultadoPrueba) { Fallo $resultadoPrueba }
}

# ---------------------------------------------------------------------------------------------------------------------
Paso '6. Zip portable e instalador (salida-instalador\)'
$salida = Join-Path $raiz 'salida-instalador'
New-Item -ItemType Directory -Force -Path $salida | Out-Null
$zip = Join-Path $salida "MiGuguel-$Version.zip"
$instalador = Join-Path $salida "MiGuguel-instalador-$Version.exe"
foreach ($viejo in $zip, $instalador) { if (Test-Path -LiteralPath $viejo) { Remove-Item -LiteralPath $viejo -Force } }

if ($mapaValido) { Copy-Item -LiteralPath $mapa -Destination (Join-Path $salida "MiGuguel-$Version.map") -Force }

Compress-Archive -Path (Join-Path $paquete '*') -DestinationPath $zip -CompressionLevel Optimal
Write-Host ("Zip portable: {0} ({1})" -f $zip, (Mb $zip))

$generados = @($zip)
if ($iscc) {
  & $iscc /Q "/DMyAppVersion=$Version" (Join-Path $raiz 'instalador\MiGuguel.iss')
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $instalador)) { Fallo 'Inno Setup no ha podido compilar el instalador.' }
  Write-Host ("Instalador: {0} ({1})" -f $instalador, (Mb $instalador))
  $generados += $instalador
}

$sumas = foreach ($g in $generados) { '{0}  {1}' -f (Get-FileHash -LiteralPath $g -Algorithm SHA256).Hash.ToLower(), (Split-Path -Leaf $g) }
$rutaSumas = Join-Path $salida "MiGuguel-$Version.sha256.txt"
[IO.File]::WriteAllLines($rutaSumas, [string[]]$sumas, $utf8)

& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $raiz 'tools\actualizar-descargas-readme.ps1') -Version $Version
if ($LASTEXITCODE -ne 0) { Aviso 'los README no llevan el enlace ni las sumas de esta distribución (ver arriba).' }

# El panel ofrece en /descargas/paquete el MiGuguel-*.zip más reciente de descargas\.
$descargas = Join-Path $raiz 'descargas'
New-Item -ItemType Directory -Force -Path $descargas | Out-Null
Copy-Item -LiteralPath $zip -Destination $descargas -Force

# ---------------------------------------------------------------------------------------------------------------------
Write-Host ''
Write-Host ("DISTRIBUCIÓN $Version LISTA en {0:mm\:ss}" -f ((Get-Date) - $inicio)) -ForegroundColor Green
foreach ($g in $generados + $rutaSumas) { Write-Host "  $g" }
Write-Host "  paquete\ (lo que va dentro; de aquí lo toman el instalador y docker\)"
Write-Host "  descargas\MiGuguel-$Version.zip (lo sirve el panel en /descargas/paquete)"
exit 0
