# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo de /encargo/deshacer (que pasaria si se deshace un encargo) sobre una copia aislada (puerto 8209 por defecto;
# nunca el 8080), con el hook de verdad y un repositorio git temporal:
#  - de fabrica no se guarda ningun contenido, y la pagina dice como encenderlo;
#  - con EncargosFotosDias, dice de cada archivo si se puede deshacer, si se conserva lo de despues o si choca;
#  - las lineas que cambiarian, solo de los archivos del encargo;
#  - mirar no cambia ningun archivo, no hay ninguna ruta que lo haga y ninguna herramienta MCP lo ofrece;
#  - al borrar el encargo se borra lo guardado; en ingles tambien.
# Con -Archivos N mide lo que tardan los dos hooks con N archivos sin commit de 20 KB.
# Sale con 0 si todo sale como se espera y con 1 si no.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-deshacer-encargo.ps1 -Ejecutable <MiGuguel.exe> [-Archivos 500]
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param([string]$Ejecutable = '', [int]$Puerto = 8209, [int]$Archivos = 0, [string]$Salida = '')
$ErrorActionPreference = 'Stop'
if (-not $Ejecutable) { $Ejecutable = Join-Path (Split-Path -Parent $PSScriptRoot) 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$url = "http://127.0.0.1:$Puerto"
$fallos = 0
function Comprobar([string]$Que, [bool]$Bien, [string]$Detalle = '') {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLO $Que"; if ($Detalle) { Write-Host "      $Detalle" } }
}
function Hook([string]$Evento, [string]$Peticion) {
    $datos = @{ hook_event_name = $Evento; session_id = 's1'; prompt_id = $Peticion; cwd = $repo; prompt = "Encargo $Peticion"; last_assistant_message = 'Hecho' }
    $archivo = Join-Path $base "evento.json"
    [IO.File]::WriteAllText($archivo, ($datos | ConvertTo-Json))
    $reloj = [Diagnostics.Stopwatch]::StartNew()
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'hook-encargo.ps1') -Url $url -Entrada $archivo | Out-Null
    return $reloj.Elapsed.TotalSeconds
}
function Pagina([string]$Ruta, [string]$Metodo = 'Get', [string]$Idioma = 'es') {
    try {
        $p = @{ Uri = $url + $Ruta; UseBasicParsing = $true; TimeoutSec = 60; Method = $Metodo; Headers = @{ 'Accept-Language' = $Idioma }; ErrorAction = 'SilentlyContinue' }
        $r = Invoke-WebRequest @p
        return @{ Codigo = [int]$r.StatusCode; Texto = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()) }
    } catch [Net.WebException] { return @{ Codigo = [int]$_.Exception.Response.StatusCode; Texto = '' } }
}
function Estado([string]$Html, [string]$Archivo) { return [regex]::Match($Html, [regex]::Escape($Archivo) + '</td><td class="[^"]*">([^<]*)<').Groups[1].Value }
function Huellas { return (Get-ChildItem -LiteralPath $repo -File | Get-FileHash | ForEach-Object { $_.Hash }) -join ' ' }
$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-deshacer-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$repo = Join-Path $base 'repo'
$copia = $null
$lineas = 1..12 | ForEach-Object { "linea $_" }
function Unidad([string]$Nombre, [string[]]$Texto) { [IO.File]::WriteAllText((Join-Path $repo $Nombre), ($Texto -join "`r`n") + "`r`n") }
try {
    New-Item -ItemType Directory -Path $repo | Out-Null
    foreach ($n in 'Limpio.pas', 'Mezcla.pas', 'Choque.pas', 'Quitado.pas') { Unidad $n $lineas }
    foreach ($orden in @(@('init', '-q'), @('config', 'core.autocrlf', 'false'), @('add', '.'), @('-c', 'user.name=prueba', '-c', 'user.email=prueba@example.invalid', 'commit', '-q', '-m', 'Primero'))) { & git -C $repo $orden }

    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'apagada') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('EncargosTrabajos=repo', 'Idioma=auto')
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre repo -Raiz $repo
    $null = Hook 'UserPromptSubmit' 'p0'; Unidad 'Limpio.pas' @('x'); $null = Hook 'Stop' 'p0'; Unidad 'Limpio.pas' $lineas
    $hay = @(Get-ChildItem -LiteralPath (Join-Path $base 'apagada') -Recurse -Directory | Where-Object { $_.Name -like '*-fotos' }).Count
    Comprobar 'de fabrica no se guarda nada, y se dice como encenderlo' ($hay -eq 0 -and (Pagina '/encargos').Texto.Contains('EncargosFotosDias') -and -not (Pagina '/encargo?id=1').Texto.Contains('/encargo/deshacer'))
    Parar-CopiaEnVivo -Copia $copia; $copia = $null

    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'encendida') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('EncargosTrabajos=repo', 'EncargosFotosDias=30', 'Idioma=auto')
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre repo -Raiz $repo
    $null = Hook 'UserPromptSubmit' 'p1'
    $suyas = $lineas.Clone(); $suyas[2] = 'del agente'
    foreach ($n in 'Limpio.pas', 'Mezcla.pas', 'Choque.pas') { Unidad $n $suyas }
    Unidad 'Nuevo.pas' @('<b>nuevo</b>')
    Remove-Item -LiteralPath (Join-Path $repo 'Quitado.pas')
    $null = Hook 'Stop' 'p1'
    $null = Hook 'UserPromptSubmit' 'p2'
    $otras = $suyas.Clone(); $otras[10] = 'del segundo'; Unidad 'Mezcla.pas' $otras
    $null = Hook 'Stop' 'p2'
    $mias = $lineas.Clone(); $mias[2] = 'mia'; Unidad 'Choque.pas' $mias
    $antes = Huellas
    Comprobar 'el encargo enlaza la pagina' (Pagina '/encargo?id=1').Texto.Contains('/encargo/deshacer?id=1')
    $p = Pagina '/encargo/deshacer?id=1'
    if ($Salida) { [IO.File]::WriteAllText($Salida, $p.Texto) }
    $visto = 'Limpio.pas', 'Nuevo.pas', 'Quitado.pas', 'Mezcla.pas', 'Choque.pas' | ForEach-Object { Estado $p.Texto $_ }
    Comprobar 'lo que nadie ha tocado despues se puede deshacer' ($visto[0] -eq 'se puede deshacer' -and $visto[1] -eq $visto[0] -and $visto[2] -eq $visto[0]) ($visto -join ' | ')
    Comprobar 'lo cambiado despues en otra parte se conserva, y dice que encargo fue' ($visto[3] -like '*conservando*' -and $p.Texto -match 'href="/encargo\?id=2"') $visto[3]
    Comprobar 'lo cambiado en el mismo sitio choca' ($visto[4] -like 'choca*') $visto[4]
    function Lineas([string]$Nombre) { return Pagina ('/encargo/deshacer/lineas?id=1&ruta=' + [Uri]::EscapeDataString((Join-Path $repo $Nombre))) }
    $l = Lineas 'Mezcla.pas'
    Comprobar 'las lineas: quita la suya y no la del segundo' ($l.Codigo -eq 200 -and $l.Texto -match 'quitada.*del agente' -and $l.Texto -match 'anadida.*linea 3<' -and $l.Texto -notmatch '(quitada|anadida)"><td[^>]*>\d*</td><td[^>]*>\d*</td><td[^>]*>.</td><td[^>]*>del segundo') $l.Codigo
    Comprobar 'el HTML del archivo sale escapado' ((Lineas 'Nuevo.pas').Texto.Contains('&lt;b&gt;nuevo'))
    Comprobar 'una ruta que no es del encargo, 404' ((Pagina '/encargo/deshacer/lineas?id=1&ruta=C%3A%5CWindows%5Cwin.ini').Codigo -eq 404 -and (Pagina '/encargo/deshacer?id=99').Codigo -eq 404)
    Comprobar 'mirar no cambia ningun archivo' ((Huellas) -eq $antes)
    Comprobar 'no hay ninguna ruta que deshaga' ((Pagina '/encargo/deshacer?id=1' 'Post').Codigo -ge 400)
    $m = Invoke-WebRequest -Uri "$url/mcp" -Method Post -UseBasicParsing -ContentType 'application/json' -Body '{"jsonrpc":"2.0","id":1,"method":"tools/list"}'
    Comprobar 'ninguna herramienta MCP lo ofrece' (-not ($m.Content -match '"name"\s*:\s*"[^"]*deshacer'))
    Comprobar 'en ingles' ((Pagina '/encargo/deshacer?id=1' 'Get' 'en').Texto.Contains('can be undone'))
    $guardados = @(Get-ChildItem -LiteralPath (Join-Path $base 'encendida') -Recurse -Filter '*.z').Count
    foreach ($id in 2, 1) { $null = Invoke-WebRequest -Uri "$url/encargos/borrar" -Method Post -Body "id=$id" -UseBasicParsing }
    $quedan = @(Get-ChildItem -LiteralPath (Join-Path $base 'encendida') -Recurse -Filter '*.z').Count
    Comprobar 'al borrar los encargos se borra lo guardado' ($guardados -gt 0 -and $quedan -eq 0) "$guardados -> $quedan"

    if ($Archivos -gt 0) {
        $azar = New-Object Random 7
        foreach ($i in 1..$Archivos) { Unidad "Suelto$i.pas" (1..500 | ForEach-Object { 'linea ' + $azar.Next() + ' del archivo de prueba' }) }
        Write-Host ("      {0} archivos sin commit: al pedir {1:N1} s; otra vez, ya guardados, {2:N1} s" -f $Archivos, (Hook 'UserPromptSubmit' 'm1'), (Hook 'UserPromptSubmit' 'm2'))
        foreach ($i in 1..$Archivos) { [IO.File]::AppendAllText((Join-Path $repo "Suelto$i.pas"), 'mas') }
        Write-Host ("      cambiados todos: al terminar {0:N1} s" -f (Hook 'Stop' 'm2'))
        $s = Get-ChildItem -LiteralPath (Join-Path $base 'encendida') -Recurse -Filter '*.z' | Measure-Object Length -Sum
        Write-Host ("      guardado: {0:N1} MB en {1} archivos" -f ($s.Sum / 1MB), $s.Count)
    }
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    if (Test-Path -LiteralPath $base) { Remove-Item -Recurse -Force -LiteralPath $base -ErrorAction SilentlyContinue }
}
if ($fallos) { Write-Host "$fallos comprobaciones fallan."; exit 1 }
Write-Host 'Todo como se espera.'
