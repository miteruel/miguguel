# Copyright: Antonio Alcazar Ruiz 2026
# Banco de definiciones: cuánto cuesta saber en qué archivo se declara un nombre. Método tomado de bench\codenav de PasClaw.
# Los nombres y el archivo que los define salen de evaluacion\definiciones.json (sacados con una expresión regular sobre
# src\, no con la herramienta medida). Cada nombre se busca de cuatro maneras y se mide cuántas llamadas hacen falta, cuántos
# bytes devuelven y si el archivo esperado aparece en lo devuelto:
#   grep-nombre : una búsqueda de texto del nombre suelto (devuelve todos los usos, con la definición entre ellos).
#   grep-def    : lo que haría un agente con grep: adivinar la palabra de la declaración (function, procedure, constructor,
#                 destructor, «= class», «= record») y probar la siguiente hasta que sale un archivo.
#   search_code : una llamada MCP con «sym:NOMBRE».
#   buscar_firma: una llamada MCP con el nombre como texto de la firma (rutinas) o tipo=clase (clases).
# Es una medida del coste de información de estrategias fijas, no de si un modelo elige la herramienta.
# Solo lee: levanta una copia aislada de MiGuguel (ejecutable, base y puerto propios; nunca el 8080), indexa src\ y la para.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\banco-definiciones.ps1 [-Grupo diagnostico|reserva|todos]
#        [-Ejecutable MiGuguel.exe] [-Puerto 8097] [-Salida tabla.md]
# La reserva se mide una vez al final; no retoques el banco para subir la nota.
param(
    [ValidateSet('diagnostico', 'reserva', 'todos')][string]$Grupo = 'diagnostico',
    [string]$Ejecutable = '',
    [int]$Puerto = 8097,
    [string]$Salida = ''
)

$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $raiz 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')

$banco = Get-Content -LiteralPath (Join-Path $raiz 'evaluacion\definiciones.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$casos = @()
if ($Grupo -in 'diagnostico', 'todos') { $casos += @($banco.diagnostico) }
if ($Grupo -in 'reserva', 'todos') { $casos += @($banco.reserva) }

$carpetaSrc = Join-Path $raiz 'src'
$archivosPas = @(Get-ChildItem -LiteralPath $carpetaSrc -Recurse -Filter *.pas)

function Buscar-Texto {
    param([string]$Patron)
    $lineas = New-Object System.Collections.Generic.List[string]
    foreach ($m in ($archivosPas | Select-String -Pattern $Patron)) {
        $lineas.Add(('{0}:{1}:{2}' -f $m.Path.Substring($raiz.Length + 1), $m.LineNumber, $m.Line.Trim()))
    }
    return ($lineas -join "`n")
}

function Medir {
    param([string]$Texto, [string[]]$Esperado)
    $bytes = [System.Text.Encoding]::UTF8.GetByteCount($Texto)
    $acierta = $false
    foreach ($e in $Esperado) { if ($Texto -match [regex]::Escape($e)) { $acierta = $true } }
    return @{ Bytes = $bytes; Acierta = $acierta }
}

$carpetaCopia = Join-Path $env:TEMP ('banco-definiciones-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
$copia = $null
$filas = @()
try {
    $copia = Iniciar-CopiaEnVivo -Carpeta $carpetaCopia -Ejecutable $Ejecutable -Puerto $Puerto
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre fuentes -Raiz $carpetaSrc -SegundosDeEspera 600

    foreach ($caso in $casos) {
        $n = $caso.nombre
        $esperado = @($caso.esperado)
        $nom = [regex]::Escape($n)

        # grep-nombre
        $t = Buscar-Texto -Patron ('\b' + $nom + '\b')
        $r = Medir -Texto $t -Esperado $esperado
        $filas += [pscustomobject]@{ Nombre = $n; Estrategia = 'grep-nombre'; Llamadas = 1; Bytes = $r.Bytes; Acierta = $r.Acierta }

        # grep-def: se prueba cada palabra hasta que sale un archivo con el nombre declarado
        # Cada patrón entre paréntesis: la coma pesa más que el + y, sin ellos, el array sale mal armado.
        $intentos = @(
            ('^\s*(class\s+)?function\s+(T\w+\.)?' + $nom + '\b'),
            ('^\s*(class\s+)?procedure\s+(T\w+\.)?' + $nom + '\b'),
            ('^\s*constructor\s+(T\w+\.)?' + $nom + '\b'),
            ('^\s*destructor\s+(T\w+\.)?' + $nom + '\b'),
            ('^\s*' + $nom + '\s*=\s*(class|record|interface)\b'))
        $llamadas = 0; $bytes = 0; $acierta = $false
        foreach ($p in $intentos) {
            $llamadas++
            $t = Buscar-Texto -Patron $p
            $bytes += [System.Text.Encoding]::UTF8.GetByteCount($t)
            if ($t) { $acierta = (Medir -Texto $t -Esperado $esperado).Acierta; break }
        }
        $filas += [pscustomobject]@{ Nombre = $n; Estrategia = 'grep-def'; Llamadas = $llamadas; Bytes = $bytes; Acierta = $acierta }

        # search_code sym:
        $t = [string](Llamar-Mcp -Copia $copia -Herramienta 'search_code' -Argumentos @{ query = "sym:$n"; root = 'fuentes'; limit = 20 })
        $r = Medir -Texto $t -Esperado $esperado
        $filas += [pscustomobject]@{ Nombre = $n; Estrategia = 'search_code'; Llamadas = 1; Bytes = $r.Bytes; Acierta = $r.Acierta }

        # buscar_firma
        $args = @{ root = 'fuentes'; texto = $n; limit = 20 }
        if ($caso.tipo -eq 'clase') { $args.tipo = 'clase' }
        $t = [string](Llamar-Mcp -Copia $copia -Herramienta 'buscar_firma' -Argumentos $args)
        $r = Medir -Texto $t -Esperado $esperado
        $filas += [pscustomobject]@{ Nombre = $n; Estrategia = 'buscar_firma'; Llamadas = 1; Bytes = $r.Bytes; Acierta = $r.Acierta }
    }
}
finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
}

$resumen = @()
foreach ($g in ($filas | Group-Object Estrategia)) {
    $resumen += [pscustomobject]@{
        Estrategia = $g.Name
        Contestadas = ('{0}/{1}' -f @($g.Group | Where-Object Acierta).Count, $g.Count)
        Llamadas = ($g.Group | Measure-Object Llamadas -Sum).Sum
        Bytes = ($g.Group | Measure-Object Bytes -Sum).Sum
    }
}
$orden = 'grep-nombre', 'grep-def', 'search_code', 'buscar_firma'
$resumen = $resumen | Sort-Object { [array]::IndexOf($orden, $_.Estrategia) }

$texto = New-Object System.Text.StringBuilder
[void]$texto.AppendLine("Banco de definiciones ($Grupo, $($casos.Count) nombres) - " + (Get-Date -Format 'yyyy-MM-dd'))
[void]$texto.AppendLine('')
[void]$texto.AppendLine('| estrategia | contestadas | llamadas | bytes devueltos |')
[void]$texto.AppendLine('|---|---|---|---|')
foreach ($f in $resumen) { [void]$texto.AppendLine(('| {0} | {1} | {2} | {3:N0} |' -f $f.Estrategia, $f.Contestadas, $f.Llamadas, $f.Bytes)) }
[void]$texto.AppendLine('')
$fallos = @($filas | Where-Object { -not $_.Acierta })
if ($fallos.Count) {
    [void]$texto.AppendLine('No contestadas:')
    foreach ($f in $fallos) { [void]$texto.AppendLine(('- {0}: {1}' -f $f.Estrategia, $f.Nombre)) }
}
$texto.ToString() | Write-Host
if ($Salida) { [System.IO.File]::WriteAllText($Salida, $texto.ToString(), (New-Object System.Text.UTF8Encoding($true))) }
exit 0
