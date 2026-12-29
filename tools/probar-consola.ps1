# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo de la orden de consola (mg.exe) contra una copia aislada (puerto 8191 por defecto; nunca el 8080):
# cada orden, el trabajo de la carpeta actual, los códigos de salida, los acentos, el servidor parado y que en la
# auditoría sale con su nombre. Compila mg.exe en una carpeta temporal. Sale con 1 si algo falla.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-consola.ps1 [-Ejecutable <MiGuguel.exe>] [-Puerto 8191]
param(
    [string]$Ejecutable = '',
    [int]$Puerto = 8191
)
$ErrorActionPreference = 'Stop'
if ($Puerto -eq 8080) { throw 'El 8080 es el del servidor del usuario.' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$raiz = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $raiz 'MiGuguel.exe' }
$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-consola-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
$codigo = Join-Path $base 'proyecto'
$fuera = Join-Path $base 'fuera'
New-Item -ItemType Directory -Force $codigo, $fuera, (Join-Path $codigo 'sub'), (Join-Path $base 'mg') | Out-Null
$script:fallos = 0
function Comprobar([string]$Que, [bool]$Bien, [string]$Detalle = '') {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLA $Que $Detalle" }
}
# Lanza mg desde una carpeta y devuelve su salida, su error y su código, leídos en UTF-8.
function Mg([string]$Carpeta, [string]$Argumentos) {
    $i = New-Object Diagnostics.ProcessStartInfo $script:mg, $Argumentos
    $i.WorkingDirectory = $Carpeta; $i.UseShellExecute = $false; $i.CreateNoWindow = $true
    $i.RedirectStandardOutput = $true; $i.RedirectStandardError = $true
    $i.StandardOutputEncoding = [Text.Encoding]::UTF8; $i.StandardErrorEncoding = [Text.Encoding]::UTF8
    $i.EnvironmentVariables['MIGUGUEL_URL'] = "http://127.0.0.1:$Puerto"
    $p = [Diagnostics.Process]::Start($i)
    $e = $p.StandardError.ReadToEndAsync()
    $s = $p.StandardOutput.ReadToEnd()
    $p.WaitForExit()
    [pscustomobject]@{ Salida = $s; Error = $e.Result; Codigo = $p.ExitCode }
}
$bom = New-Object Text.UTF8Encoding($true)
[IO.File]::WriteAllText((Join-Path $codigo 'Cuentas.pas'), "unit Cuentas;`r`n`r`ninterface`r`n`r`nuses`r`n  Textos;`r`n`r`nfunction SumarIva(AImporte: Currency): Currency;`r`n`r`nimplementation`r`n`r`nfunction SumarIva(AImporte: Currency): Currency;`r`nbegin`r`n  // C$([char]0xE1)lculo con a$([char]0xF1)o`r`n  Result := AImporte * 1.21;`r`nend;`r`n`r`nend.`r`n", $bom)
[IO.File]::WriteAllText((Join-Path $codigo 'Textos.pas'), "unit Textos;`r`n`r`ninterface`r`n`r`nconst`r`n  Saludo = 'hola';`r`n`r`nimplementation`r`n`r`nend.`r`n", $bom)
[IO.File]::WriteAllText((Join-Path $codigo 'sub\Ventas.pas'), "unit Ventas;`r`n`r`ninterface`r`n`r`nimplementation`r`n`r`nuses`r`n  Cuentas;`r`n`r`nprocedure Vender;`r`nbegin`r`n  SumarIva(100);`r`nend;`r`n`r`nend.`r`n", $bom)

$copia = $null
try {
    & (Join-Path $raiz 'consola\construir.cmd') (Join-Path $base 'mg') | Out-Null
    $script:mg = Join-Path $base 'mg\mg.exe'
    Comprobar 'mg.exe compila' (($LASTEXITCODE -eq 0) -and (Test-Path -LiteralPath $script:mg))

    $r = Mg $codigo 'usos SumarIva'
    Comprobar 'sin servidor sale con 3 y lo dice' (($r.Codigo -eq 3) -and ($r.Error -match 'no responde') -and ($r.Salida -eq '')) $r.Error

    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia') -Ejecutable $Ejecutable -Puerto $Puerto
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'tienda' -Raiz $codigo

    $r = Mg $fuera 'trabajos'
    Comprobar 'trabajos: nombre y carpeta' (($r.Codigo -eq 0) -and $r.Salida.Contains("tienda`t$codigo")) $r.Salida
    $r = Mg (Join-Path $codigo 'sub') 'usos SumarIva'
    Comprobar 'usos, desde una subcarpeta del trabajo' (($r.Codigo -eq 0) -and ($r.Salida -match 'Ventas\.pas') -and ($r.Error -eq '')) ($r.Salida + $r.Error)
    $r = Mg $fuera 'usos SumarIva'
    Comprobar 'desde fuera mira en todos y lo avisa aparte' (($r.Codigo -eq 0) -and ($r.Salida -match 'Ventas\.pas') -and ($r.Error -match 'se mira en todos')) ($r.Salida + $r.Error)
    $r = Mg $codigo ('buscar c' + [char]0xE1 + 'lculo')
    Comprobar 'buscar, con acentos de ida y de vuelta' (($r.Codigo -eq 0) -and $r.Salida.Contains('C' + [char]0xE1 + 'lculo con a' + [char]0xF1 + 'o')) $r.Salida
    $r = Mg $codigo 'dependencias Cuentas'
    Comprobar 'dependencias en los dos sentidos' (($r.Codigo -eq 0) -and ($r.Salida -match 'Textos') -and ($r.Salida -match 'Ventas')) $r.Salida
    $r = Mg $codigo 'rutina SumarIva'
    Comprobar 'rutina da su codigo' (($r.Codigo -eq 0) -and ($r.Salida -match '1\.21')) $r.Salida
    $r = Mg $codigo 'unidad Cuentas'
    Comprobar 'unidad da su ficha' (($r.Codigo -eq 0) -and ($r.Salida -match 'Cuentas')) $r.Salida
    $r = Mg $fuera 'rutina SumarIva'
    Comprobar 'rutina fuera de un trabajo pide cual' (($r.Codigo -eq 2) -and ($r.Error -match '--trabajo')) $r.Error
    $r = Mg $fuera 'rutina SumarIva --trabajo tienda'
    Comprobar 'y con --trabajo funciona' (($r.Codigo -eq 0) -and ($r.Salida -match '1\.21')) ($r.Salida + $r.Error)
    $r = Mg $codigo 'rutina SumarIva --trabajo noexiste'
    Comprobar 'un trabajo que no existe sale con 1, por la salida de error' (($r.Codigo -eq 1) -and ($r.Error -ne '') -and ($r.Salida -eq '')) ("$($r.Codigo) " + $r.Salida + $r.Error)
    $r = Mg $codigo 'borrar todo'
    Comprobar 'una orden que no existe sale con 2' (($r.Codigo -eq 2) -and ($r.Error -match 'No conozco')) $r.Error
    $r = Mg $codigo ''
    Comprobar 'sin nada, la ayuda' (($r.Codigo -eq 0) -and ($r.Salida -match 'mg usos')) $r.Salida
    $a = Llamar-Mcp -Copia $copia -Herramienta 'auditoria_mcp' -Argumentos @{ cliente = 'mg-consola' }
    Comprobar 'la auditoria la nombra' ($a -match 'find_usages') $a
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
if ($script:fallos -gt 0) { Write-Host "RESULTADO: $($script:fallos) fallos."; exit 1 }
Write-Host 'RESULTADO: todo bien.'
