# Copyright: Antonio Alcazar Ruiz 2026
# Escribe en README.md y README.en.md el apartado «Descargar»: el enlace al instalador y los SHA-256 de la distribución
# que hay en salida-instalador\. Lo lanza tools\distribuir.ps1 al acabar, y se puede repetir a mano.
# Solo cambia lo que hay entre las dos marcas «distribucion»; si faltan, falla y no escribe nada.
#
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\actualizar-descargas-readme.ps1 -Version 1.3.0
#
# Los enlaces van a salida-instalador\, que no está en Git: valen en esta carpeta. «Publicar repositorio» los cambia por
# los de la entrega (release) v<versión> de GitHub. El README del paquete no lleva el apartado: no puede contener su
# propia suma.
param([Parameter(Mandatory = $true)][ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version,
      [string]$Raiz = '')

$ErrorActionPreference = 'Stop'
# Aquí y no en param: con un parámetro obligatorio, PowerShell 5.1 aún no tiene $PSScriptRoot al leerlo.
if (-not $Raiz) { $Raiz = Split-Path -Parent $PSScriptRoot }
$salida = Join-Path $Raiz 'salida-instalador'
$archivos = @("MiGuguel-instalador-$Version.exe", "MiGuguel-$Version.zip" | Where-Object { Test-Path -LiteralPath (Join-Path $salida $_) })
if ($archivos.Count -eq 0) { Write-Host "No hay ninguna distribución $Version en $salida."; exit 1 }
$sumas = "MiGuguel-$Version.sha256.txt"

$textos = @{
    'README.md' = @{ titulo = 'Descargar'; exe = 'Instalador para Windows'; zip = 'Versión portable (zip)'; cabecera = '| Descarga | Tamaño | SHA-256 |'
        cultura = 'es-ES'
        pie = "Las mismas sumas, en [$sumas](salida-instalador/$sumas). Para comprobar lo descargado, en PowerShell: ``Get-FileHash .\$($archivos[0])``. El instalador no está firmado: Windows puede avisar al abrirlo." }
    'README.en.md' = @{ titulo = 'Download'; exe = 'Windows installer'; zip = 'Portable version (zip)'; cabecera = '| Download | Size | SHA-256 |'
        cultura = 'en-US'
        pie = "The same checksums, in [$sumas](salida-instalador/$sumas). To check what you downloaded, in PowerShell: ``Get-FileHash .\$($archivos[0])``. The installer is not signed: Windows may warn when you open it." }
}
$patron = '(?s)(<!-- distribucion:inicio [^\r\n]*-->\r?\n).*?(<!-- distribucion:fin -->)'
$nuevos = @{}
foreach ($nombre in $textos.Keys) {
    $t = $textos[$nombre]
    $lineas = @("## $($t.titulo)", '', $t.cabecera, '|---|---|---|')
    foreach ($a in $archivos) {
        $f = Get-Item -LiteralPath (Join-Path $salida $a)
        $que = if ($a -like '*.exe') { $t.exe } else { $t.zip }
        $mb = ($f.Length / 1MB).ToString('N1', [Globalization.CultureInfo]::GetCultureInfo($t.cultura))
        $lineas += "| $que`: [$a](salida-instalador/$a) | $mb MB | ``$((Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash.ToLower())`` |"
    }
    $lineas += '', $t.pie, ''
    $bloque = $lineas -join "`r`n"
    $ruta = Join-Path $Raiz $nombre
    $texto = [IO.File]::ReadAllText($ruta)
    if ([regex]::Matches($texto, $patron).Count -ne 1) { Write-Host "A $nombre le faltan las marcas «distribucion»: no se ha escrito nada."; exit 1 }
    $nuevos[$ruta] = [regex]::Replace($texto, $patron, { param($m) $m.Groups[1].Value + $bloque + $m.Groups[2].Value })
}
foreach ($ruta in $nuevos.Keys) {
    $b = [IO.File]::ReadAllBytes($ruta)
    $bom = $b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF
    [IO.File]::WriteAllText($ruta, $nuevos[$ruta], [Text.UTF8Encoding]::new($bom))
}
Write-Host "README.md y README.en.md: enlace y SHA-256 de la $Version."
exit 0
