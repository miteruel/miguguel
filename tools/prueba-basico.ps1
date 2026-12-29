# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo del ejecutable del perfil básico (sin grupos opcionales). Lo compila en una carpeta temporal, lo levanta
# en una copia aislada (tools\copia-en-vivo.ps1: puerto, base y carpeta propios; nunca el 8080) y comprueba por MCP que:
#   1. con ?herramientas=esenciales, tools/list solo anuncia herramientas del grupo basico;
#   2. ningún perfil de trabajo propone como paso una herramienta de otro grupo;
#   3. usar con una herramienta que no está compilada (compilar_unidad) dice que su grupo no está compilado;
#   4. las instrucciones de initialize no nombran compilar_unidad, antes_de_cambiar ni registrar_sesion.
# Para la copia y borra lo temporal aunque algo falle. Sale con 0 si todo pasa y con 1 si algo falla.
#
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\prueba-basico.ps1 [-Puerto 8099] [-Ejecutable <exe>]
#   -Ejecutable usa uno ya compilado y se salta la compilación. Con el del perfil completo, las cuatro comprobaciones
#   deben fallar: así se ve que la prueba distingue un ejecutable de otro.
param([int]$Puerto = 8099, [string]$Ejecutable = '')

$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')

# Grupo de cada herramienta, leído de su ficha en el código: Ficha('nombre', 'grupo', ...
$grupos = @{}
foreach ($linea in (Get-Content -LiteralPath (Join-Path $raiz 'src\Nucleo\MiGuguel.Nucleo.Herramientas.pas') -Encoding UTF8)) {
    if ($linea -match "Ficha\('([a-z0-9_]+)',\s*'([a-z0-9_]+)'") { $grupos[$Matches[1]] = $Matches[2] }
}
if ($grupos.Count -lt 100) { throw "Solo se leyeron $($grupos.Count) fichas: ¿ha cambiado el formato de MiGuguel.Nucleo.Herramientas.pas?" }

$temporal = Join-Path $env:TEMP ('mg-basico-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$copia = $null
$fallos = New-Object System.Collections.Generic.List[string]

function Llamar-Rpc([string]$Ruta, [string]$Metodo, $Parametros) {
    $cuerpo = @{ jsonrpc = '2.0'; id = 1; method = $Metodo; params = $Parametros } | ConvertTo-Json -Depth 8
    $r = Invoke-WebRequest -Uri "http://127.0.0.1:$Puerto$Ruta" -Method Post -Body ([Text.Encoding]::UTF8.GetBytes($cuerpo)) `
        -ContentType 'application/json' -UseBasicParsing -TimeoutSec 120
    # Se decodifica a mano: Windows PowerShell no siempre lee el cuerpo como UTF-8 y los acentos saldrían rotos.
    return ([Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()) | ConvertFrom-Json)
}

function Texto-Herramienta([string]$Nombre, $Argumentos) {
    $r = Llamar-Rpc '/mcp' 'tools/call' @{ name = $Nombre; arguments = $Argumentos }
    if ($r.error) { return "ERROR MCP: $($r.error.message)" }
    return (($r.result.content | ForEach-Object { $_.text }) -join "`n")
}

try {
    if ($Ejecutable -eq '') {
        $salida = Join-Path $temporal 'bin'
        New-Item -ItemType Directory -Path $salida | Out-Null
        Write-Output 'Compilando el perfil básico...'
        $registro = & cmd /c "`"$raiz\construir.cmd`" `"$salida`" basico" 2>&1
        if ($LASTEXITCODE -ne 0) {
            $registro | Select-Object -Last 20 | ForEach-Object { Write-Output $_ }
            throw 'No compiló el perfil básico.'
        }
        $Ejecutable = Join-Path $salida 'MiGuguel.exe'
    }
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $temporal 'copia') -Ejecutable $Ejecutable -Puerto $Puerto

    # 1. Las esenciales anunciadas son todas del grupo basico.
    $nombres = @()
    $cursor = $null
    do {
        $parametros = @{}
        if ($cursor) { $parametros.cursor = $cursor }
        $r = Llamar-Rpc '/mcp?herramientas=esenciales' 'tools/list' $parametros
        $nombres += @($r.result.tools | ForEach-Object { $_.name })
        $cursor = $r.result.nextCursor
    } while ($cursor)
    $ajenas = @($nombres | Where-Object { $grupos[$_] -ne 'basico' } | ForEach-Object { "$_ ($($grupos[$_]))" })
    if ($nombres.Count -eq 0) { $fallos.Add('1. tools/list con esenciales no anuncia ninguna herramienta.') }
    elseif ($ajenas.Count -gt 0) { $fallos.Add('1. tools/list con esenciales anuncia herramientas de otros grupos: ' + ($ajenas -join ', ')) }
    else { Write-Output "1. ok: $($nombres.Count) esenciales anunciadas, todas del grupo basico." }

    # 2. Ningún paso de ningún perfil es de un grupo que no está compilado.
    $lista = Texto-Herramienta 'perfil_de_trabajo' @{}
    $perfiles = @([regex]::Matches($lista, '(?m)^- ([a-z]+):') | ForEach-Object { $_.Groups[1].Value })
    $pasos = 0
    $malos = @()
    foreach ($perfil in $perfiles) {
        $texto = Texto-Herramienta 'perfil_de_trabajo' @{ nombre = $perfil }
        foreach ($m in [regex]::Matches($texto, '(?m)^\d+\. ([a-z0-9_]+):')) {
            $pasos++
            $herramienta = $m.Groups[1].Value
            if ($grupos[$herramienta] -ne 'basico') { $malos += "$perfil/$herramienta ($($grupos[$herramienta]))" }
        }
    }
    if ($perfiles.Count -eq 0) { $fallos.Add('2. perfil_de_trabajo no lista ningún perfil.') }
    elseif ($malos.Count -gt 0) { $fallos.Add('2. Perfiles con pasos de grupos no compilados: ' + ($malos -join ', ')) }
    else { Write-Output "2. ok: $($perfiles.Count) perfiles, $pasos pasos, todos del grupo basico." }

    # 3. usar con una herramienta no compilada lo dice, en vez de «desconocida».
    $texto = Texto-Herramienta 'usar' @{ herramienta = 'compilar_unidad'; argumentos = @{} }
    if ($texto -match 'no está compilado') { Write-Output '3. ok: usar(compilar_unidad) dice que su grupo no está compilado.' }
    else { $fallos.Add('3. usar(compilar_unidad) no dice que su grupo no está compilado: ' + $texto.Substring(0, [Math]::Min(200, $texto.Length))) }

    # 4. Las instrucciones no nombran herramientas que este ejecutable no tiene.
    $r = Llamar-Rpc '/mcp' 'initialize' @{ protocolVersion = '2025-06-18'; capabilities = @{}; clientInfo = @{ name = 'prueba-basico'; version = '1' } }
    $instrucciones = [string]$r.result.instructions
    $nombradas = @('compilar_unidad', 'antes_de_cambiar', 'registrar_sesion' | Where-Object { $instrucciones -match "\b$_\b" })
    if ($instrucciones -eq '') { $fallos.Add('4. initialize no trae instrucciones.') }
    elseif ($nombradas.Count -gt 0) { $fallos.Add('4. Las instrucciones nombran herramientas no compiladas: ' + ($nombradas -join ', ')) }
    else { Write-Output '4. ok: las instrucciones no nombran compilar_unidad, antes_de_cambiar ni registrar_sesion.' }
}
catch {
    $fallos.Add('Error: ' + $_.Exception.Message)
}
finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    if (Test-Path -LiteralPath $temporal) { Remove-Item -Recurse -Force -LiteralPath $temporal -ErrorAction SilentlyContinue }
}

if ($fallos.Count -gt 0) {
    Write-Output "Prueba del perfil básico: $($fallos.Count) fallo(s)."
    $fallos | ForEach-Object { Write-Output "  $_" }
    exit 1
}
Write-Output 'Prueba del perfil básico: todo correcto.'
exit 0
