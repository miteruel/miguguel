# Copyright: Antonio Alcazar Ruiz 2026
# Mide la herramienta MCP plan_de_cambio contra el historial de git: para cada uno de los últimos commits que tocan src\*.pas toma
# su asunto como «tarea» y mira cuántas de las unidades que el commit tocó de verdad aparecen entre las unidades que el plan propone
# (por defecto las 8 primeras). La propuesta pide que las unidades propuestas incluyan las que se tocaron.
#
# Uso:
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\evaluar-plan-de-cambio.ps1 [-Commits 8] [-Max 8] [-Ejecutable <MiGuguel.exe>]
# Por defecto usa dcu\ayuda-herramienta\completo\MiGuguel.exe (lo deja tools\herramienta-ayuda.ps1, función Construir). No toca el
# servidor del usuario: usa una copia con puerto, base y carpeta propios (tools\copia-en-vivo.ps1).
#
# Ojo con lo que mide: el asunto de un commit suele describir el porqué con otras palabras que los nombres del código, y el índice
# es el de hoy (una unidad que ya no existe no cuenta). Es una medida honesta de lo que la herramienta hace con una frase, no una
# nota que haya que subir retocando el algoritmo para estos commits.
param(
    [int]$Commits = 8,
    [int]$Max = 8,
    [string]$Ejecutable = '',
    [int]$Puerto = 8085
)

$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
if ($Ejecutable -eq '') { $Ejecutable = Join-Path $raiz 'dcu\ayuda-herramienta\completo\MiGuguel.exe' }
if (-not (Test-Path -LiteralPath $Ejecutable)) { throw "No existe $Ejecutable. Compila antes (herramienta-ayuda.ps1, Construir) o pasa -Ejecutable." }

# Los commits recientes con cambios en src\*.pas y las unidades que tocaron (las que siguen existiendo).
$muestras = @()
$hashes = git -C $raiz log --no-merges --format=%h -n 60
foreach ($h in $hashes) {
    $asunto = (git -C $raiz log -1 --format=%s $h).Trim()
    $tocadas = @(git -C $raiz show --name-only --format= $h -- 'src/*.pas' | Where-Object { $_ } |
        ForEach-Object { [System.IO.Path]::GetFileNameWithoutExtension($_) } | Where-Object { Test-Path -LiteralPath (Join-Path $raiz "src") } |
        Where-Object { Get-ChildItem -LiteralPath (Join-Path $raiz 'src') -Recurse -Filter "$_.pas" -File -ErrorAction SilentlyContinue | Select-Object -First 1 } |
        Select-Object -Unique)
    if ($tocadas.Count -gt 0) { $muestras += [pscustomobject]@{ Hash = $h; Tarea = $asunto; Tocadas = $tocadas } }
    if ($muestras.Count -ge $Commits) { break }
}
if ($muestras.Count -eq 0) { throw 'No encuentro commits recientes que toquen src\*.pas.' }

$carpeta = Join-Path $env:TEMP ('copia-pc-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$copia = Iniciar-CopiaEnVivo -Carpeta $carpeta -Ejecutable $Ejecutable -Puerto $Puerto
try {
    $excl = 'vendor,dcu,datos,__history,Win32,Win64,.git,docs,paquete,dist,analizotodo,salida,salida-instalador,salida-minimo,agentes,docker,instalador,prueba,descargas,puente,evaluacion,_Archivados,plantillas,estaticos'
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'repo' -Raiz $raiz -Exclusiones $excl -SegundosDeEspera 300
    $sumaRecall = 0.0
    $completos = 0
    foreach ($m in $muestras) {
        $texto = Llamar-Mcp -Copia $copia -Herramienta 'plan_de_cambio' -Argumentos @{ root = 'repo'; tarea = $m.Tarea; max = "$Max" }
        $propuestas = @([regex]::Matches($texto, '(?m)^\d+\. (\S+) ·') | ForEach-Object { $_.Groups[1].Value })
        $acertadas = @($m.Tocadas | Where-Object { $propuestas -contains $_ })
        $recall = $acertadas.Count / $m.Tocadas.Count
        $sumaRecall += $recall
        if ($acertadas.Count -eq $m.Tocadas.Count) { $completos++ }
        '{0} {1,4:P0} ({2}/{3}) {4}' -f $m.Hash, $recall, $acertadas.Count, $m.Tocadas.Count, $m.Tarea
    }
    'Recall medio: {0:P0}. Commits con todas sus unidades propuestas: {1} de {2}.' -f ($sumaRecall / $muestras.Count), $completos, $muestras.Count
} finally {
    Parar-CopiaEnVivo -Copia $copia
}