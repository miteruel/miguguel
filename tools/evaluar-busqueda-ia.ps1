# Copyright: Antonio Alcazar Ruiz 2026
# Mide si ampliar la consulta con un modelo local (expandir) o reordenar los candidatos (reordenar) mejora buscar_por_intencion.
# Usa evaluacion\busqueda-ia.json (consultas en lenguaje natural sobre el propio código y el archivo que debe salir) contra una
# COPIA AISLADA de MiGuguel ya en marcha (ver tools\copia-en-vivo.ps1) con SemanticaActiva=1, un modelo de chat y el trabajo
# indexado con embeddings. Nunca contra el servidor del usuario (8080). Las muestras «diagnostico» sirven para ajustar los
# prompts; «reserva» se mide una vez y es la nota que vale: no retoques las consultas para subirla.
#
# Uso:
#   . .\tools\copia-en-vivo.ps1
#   $c = Iniciar-CopiaEnVivo ... (con SemanticaActiva=1, OllamaModelo, OllamaModeloChat) ; Nuevo-TrabajoEnCopia ... ; embeddings generados
#   .\tools\evaluar-busqueda-ia.ps1 -Puerto 8097 -Trabajo mg -Conjunto reserva
param(
    [Parameter(Mandatory = $true)][int]$Puerto,
    [Parameter(Mandatory = $true)][string]$Trabajo,
    [ValidateSet('diagnostico', 'reserva', 'ambos')][string]$Conjunto = 'ambos',
    [string[]]$Variantes = @('base', 'expandir', 'reordenar', 'ambas'),
    [int]$Limite = 10,
    # Archivo JSON donde dejar el resultado detallado (opcional).
    [string]$Salida = ''
)
$ErrorActionPreference = 'Stop'
if ($Puerto -eq 8080) { throw 'El 8080 es el servidor del usuario: usa una copia aislada.' }
$raiz = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$copia = [pscustomobject]@{ Carpeta = ''; Puerto = $Puerto }
$datos = Get-Content -Raw -Encoding UTF8 (Join-Path $raiz 'evaluacion\busqueda-ia.json') | ConvertFrom-Json
$nombres = if ($Conjunto -eq 'ambos') { @('diagnostico', 'reserva') } else { @($Conjunto) }

function Argumentos-De([string]$variante, [string]$consulta) {
    $a = @{ query = $consulta; root = $Trabajo; limit = $Limite }
    if ($variante -eq 'expandir' -or $variante -eq 'ambas') { $a.expandir = 1 }
    if ($variante -eq 'reordenar' -or $variante -eq 'ambas') { $a.reordenar = 1 }
    return $a
}

$detalle = @()
$resumen = @()
foreach ($nombre in $nombres) {
    $casos = @($datos.conjuntos.$nombre)
    foreach ($v in $Variantes) {
        $puestos = @()
        $segundos = 0.0
        foreach ($caso in $casos) {
            $reloj = [Diagnostics.Stopwatch]::StartNew()
            $texto = Llamar-Mcp -Copia $copia -Herramienta 'buscar_por_intencion' -Argumentos (Argumentos-De $v $caso.consulta)
            $segundos += $reloj.Elapsed.TotalSeconds
            $archivos = @(($texto -split "`n") | Where-Object { $_ -match '^- ' } | ForEach-Object { ($_ -replace '^- ', '') -replace '\s+\[.*$', '' })
            $puesto = 0
            for ($i = 0; $i -lt $archivos.Count -and $puesto -eq 0; $i++) {
                foreach ($e in $caso.esperado) { if ($archivos[$i] -like "*$e*") { $puesto = $i + 1; break } }
            }
            $puestos += $puesto
            $nota = (($texto -split "`n") | Where-Object { $_ -notmatch '^- ' -and $_.Trim() } | Select-Object -First 1)
            $detalle += [pscustomobject]@{ conjunto = $nombre; variante = $v; consulta = $caso.consulta; puesto = $puesto
                primero = if ($archivos.Count) { Split-Path -Leaf $archivos[0] } else { '' }; nota = $nota }
        }
        $n = $puestos.Count
        $a1 = @($puestos | Where-Object { $_ -eq 1 }).Count
        $a5 = @($puestos | Where-Object { $_ -ge 1 -and $_ -le 5 }).Count
        $a10 = @($puestos | Where-Object { $_ -ge 1 }).Count
        $mrr = 0.0; foreach ($p in $puestos) { if ($p -gt 0) { $mrr += 1.0 / $p } }
        $resumen += [pscustomobject]@{ Conjunto = $nombre; Variante = $v; Casos = $n; 'Top1' = "$a1/$n"; 'Top5' = "$a5/$n"; "Top$Limite" = "$a10/$n"
            MRR = [math]::Round($mrr / $n, 3); 'Seg/consulta' = [math]::Round($segundos / $n, 1) }
    }
}
$resumen | Format-Table -AutoSize | Out-String | Write-Host
if ($Salida) {
    [pscustomobject]@{ fecha = (Get-Date).ToString('s'); resumen = $resumen; detalle = $detalle } | ConvertTo-Json -Depth 5 |
        Set-Content -Encoding UTF8 -LiteralPath $Salida
}
return $detalle