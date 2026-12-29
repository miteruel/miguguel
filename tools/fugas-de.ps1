# Copyright: Antonio Alcazar Ruiz 2026
# Busca qué prueba de una fixture de DUnitX deja memoria sin liberar. Ejecuta la fixture entera con el ejecutable de pruebas YA
# compilado (tests\*Tests.exe, en depuración) y, si DUnitX cuenta fugas («Tests Leaked»), bisecta por mitades con la lista de
# métodos de la fixture hasta aislar cada método que fuga. No compila nada.
# Lo lanza la herramienta MCP fugas_de: el nombre de la fixture sale del propio proyecto, nunca del cliente.
#
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\fugas-de.ps1 -Raiz <raiz> -Fixture Unidad.Clase
#   -Ejecutable <exe> y -Fuente <unidad.pas> sustituyen al *Tests.exe de tests\ y al tests\<Unidad>.pas (para probar otro proyecto).
# Cada ejecución lleva un tiempo máximo (-SegundosPorEjecucion): si el aviso de fuga abre un cuadro de diálogo que nadie pulsa, se
# mata el proceso y se cuenta como fuga.
# Sale con 0 si la fixture no deja fugas, con 1 si las deja, y con 2 si no se puede ejecutar (nombre no válido, sin ejecutable...).
param(
    [string]$Raiz = (Split-Path -Parent $PSScriptRoot),
    [Parameter(Mandatory = $true)][string]$Fixture,
    [string]$Ejecutable = '',
    [string]$Fuente = '',
    [int]$SegundosPorEjecucion = 120,
    [int]$MaxEjecuciones = 40
)

$ErrorActionPreference = 'Continue'

# Solo nombres de DUnitX: letras, cifras, guion bajo y puntos. Nada más llega a la línea de comandos.
if ($Fixture -notmatch '^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$') {
    Write-Host "El nombre de la fixture no es válido: $Fixture (debe ser Unidad.Clase)."
    exit 2
}
$carpeta = Join-Path $Raiz 'tests'
if ($Ejecutable -eq '') {
    $encontrado = Get-ChildItem -LiteralPath $carpeta -Filter '*Tests.exe' -File -ErrorAction SilentlyContinue |
        Sort-Object -Property Name | Select-Object -First 1
    if ($null -eq $encontrado) {
        Write-Host "No hay ningún *Tests.exe en $carpeta. Compila las pruebas antes (probar.cmd)."
        exit 2
    }
    $Ejecutable = $encontrado.FullName
}
if (-not (Test-Path -LiteralPath $Ejecutable)) {
    Write-Host "No existe el ejecutable de pruebas: $Ejecutable"
    exit 2
}
$ultimoPunto = $Fixture.LastIndexOf('.')
$unidad = $Fixture.Substring(0, $ultimoPunto)
$clase = $Fixture.Substring($ultimoPunto + 1)
if ($Fuente -eq '') { $Fuente = Join-Path $carpeta "$unidad.pas" }
if (-not (Test-Path -LiteralPath $Fuente)) {
    Write-Host "No encuentro el fuente de la fixture: $Fuente"
    exit 2
}

# Los métodos de prueba de la clase: los [Test] (con o sin argumentos) y el procedimiento que les sigue, hasta el «end;» de la clase.
$lineas = Get-Content -LiteralPath $Fuente -Encoding UTF8
$dentro = $false
$metodos = New-Object System.Collections.Generic.List[string]
for ($i = 0; $i -lt $lineas.Count; $i++) {
    $linea = $lineas[$i]
    if (-not $dentro) {
        if ($linea -match "^\s*$([regex]::Escape($clase))\s*=\s*class\b") { $dentro = $true }
        continue
    }
    if ($linea -match '^\s*end;\s*$') { break }
    if ($linea -match '\[Test(Case)?(\(.*\))?\]\s*procedure\s+(\w+)') {
        if (-not $metodos.Contains($Matches[3])) { $metodos.Add($Matches[3]) }
    } elseif ($linea -match '^\s*\[Test(Case)?(\(.*\))?\]\s*$' -and ($i + 1) -lt $lineas.Count -and $lineas[$i + 1] -match '^\s*procedure\s+(\w+)') {
        if (-not $metodos.Contains($Matches[1])) { $metodos.Add($Matches[1]) }
    }
}
if (-not $dentro -or $metodos.Count -eq 0) {
    Write-Host "No encuentro la clase $clase con métodos [Test] en $Fuente."
    exit 2
}

$script:Ejecuciones = 0
$script:Detalles = @{}

# Ejecuta un filtro de DUnitX y dice cuántas pruebas dejan fugas. -1 si no se pudo ejecutar; el tiempo agotado cuenta como fuga.
function Ejecutar([string]$Filtro) {
    $script:Ejecuciones++
    $inicio = New-Object System.Diagnostics.ProcessStartInfo
    $inicio.FileName = $Ejecutable
    $inicio.Arguments = "--run:$Filtro -b"
    $inicio.WorkingDirectory = $carpeta
    $inicio.RedirectStandardOutput = $true
    $inicio.RedirectStandardError = $true
    $inicio.UseShellExecute = $false
    $inicio.CreateNoWindow = $true
    $proceso = [System.Diagnostics.Process]::Start($inicio)
    $lectura = $proceso.StandardOutput.ReadToEndAsync()
    $error_ = $proceso.StandardError.ReadToEndAsync()
    $colgado = $false
    if (-not $proceso.WaitForExit($SegundosPorEjecucion * 1000)) {
        $colgado = $true
        try { $proceso.Kill() } catch { }
        $proceso.WaitForExit(5000) | Out-Null
    }
    # El aviso de fuga del gestor de memoria sale por el error estándar: se analizan las dos salidas juntas.
    $salida = ''
    try { $salida = $lectura.Result } catch { }
    try { $salida = $salida + [Environment]::NewLine + $error_.Result } catch { }
    # Dos señales: el contador de DUnitX («Tests Leaked»), que solo cuenta si su monitor está activo, y el aviso que imprime el
    # gestor de memoria al cerrar el proceso («An unexpected memory leak has occurred»), con las clases que quedan vivas.
    $fugas = 0
    if ($salida -match 'Tests Leaked\s*:\s*(\d+)') { $fugas = [int]$Matches[1] }
    $detalle = @()
    if ($salida -match '(?i)unexpected memory leak') {
        $fugas = [Math]::Max($fugas, 1)
        $detalle = @($salida -split "`r?`n" | Where-Object { $_ -match '^\d+ - \d+ bytes:' } | ForEach-Object { $_.Trim() })
    }
    if ($colgado) { $fugas = [Math]::Max($fugas, 1) }
    $encontradas = 0
    if ($salida -match 'Tests Found\s*:\s*(\d+)') { $encontradas = [int]$Matches[1] }
    return [pscustomobject]@{ Fugas = $fugas; Encontradas = $encontradas; Colgado = $colgado; Detalle = $detalle }
}

# Bisecta una lista de métodos que, juntos, dejan fugas: devuelve los que fugan solos.
function Buscar([string[]]$Lista) {
    if ($script:Ejecuciones -ge $MaxEjecuciones) { return @() }
    $filtro = ($Lista | ForEach-Object { "$Fixture.$_" }) -join ','
    $r = Ejecutar $filtro
    if ($r.Fugas -le 0) { return @() }
    if ($Lista.Count -eq 1) {
        $script:Detalles[$Lista[0]] = $r.Detalle
        return @($Lista[0])
    }
    $mitad = [int][Math]::Ceiling($Lista.Count / 2)
    $izquierda = @($Lista[0..($mitad - 1)])
    $derecha = @($Lista[$mitad..($Lista.Count - 1)])
    return @(Buscar $izquierda) + @(Buscar $derecha)
}

Write-Host "Ejecutable: $Ejecutable"
Write-Host "Fixture: $Fixture ($($metodos.Count) pruebas)"
$completa = Ejecutar $Fixture
if ($completa.Encontradas -eq 0 -and -not $completa.Colgado) {
    Write-Host 'DUnitX no encontró ninguna prueba con ese nombre: ¿está la fixture en el ejecutable compilado?'
    exit 2
}
if ($completa.Fugas -le 0) {
    Write-Host "Sin fugas: la fixture entera no deja memoria sin liberar ($($script:Ejecuciones) ejecución)."
    exit 0
}
if ($completa.Colgado) { Write-Host "La ejecución completa no terminó en $SegundosPorEjecucion s (posible cuadro de aviso de fuga); se cuenta como fuga." }
Write-Host "La fixture deja fugas. Bisectando..."
foreach ($linea in @($completa.Detalle)) { if ($linea) { Write-Host "  al cerrar quedan vivos: $linea" } }
$culpables = @(Buscar ($metodos.ToArray()))
Write-Host ''
if ($culpables.Count -eq 0) {
    Write-Host "Ningún método deja la fuga por separado tras $($script:Ejecuciones) ejecuciones: aparece solo al ejecutar la fixture entera (o se agotó el tope de $MaxEjecuciones ejecuciones)."
} else {
    Write-Host "Métodos que dejan fugas ($($culpables.Count)):"
    foreach ($c in $culpables) {
        Write-Host "  $Fixture.$c"
        foreach ($linea in @($script:Detalles[$c])) { if ($linea) { Write-Host "      queda vivo: $linea" } }
    }
}
Write-Host "Ejecuciones hechas: $($script:Ejecuciones)."
exit 1