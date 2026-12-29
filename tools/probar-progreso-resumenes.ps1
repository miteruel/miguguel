# Copyright: Antonio Alcazar Ruiz 2026
# Comprueba en vivo que la página de progreso del trabajo dice qué unidad (y qué tramo) está resumiendo el modelo. Levanta una copia
# aislada (ejecutable, base y puerto propios; nunca el 8080) con ResumenesActivos y resumen por tramos, indexa una carpeta temporal
# con una unidad grande y otra pequeña, lanza la fase de resúmenes y mira cada pocos segundos la columna «Elemento actual» de la
# fila de Resúmenes. Al final enseña, en orden, los valores distintos que vio. Necesita Ollama y un modelo de chat.
# Uso: powershell -File tools\probar-progreso-resumenes.ps1 [-Modelo granite4.1:3b] [-Ejecutable <MiGuguel.exe>]
param(
    [string]$Modelo = 'granite4.1:3b',
    [string]$Ejecutable = '',
    [string]$OllamaUrl = 'http://localhost:11434',
    [int]$Puerto = 8103,
    [int]$MinutosMaximos = 15
)
$ErrorActionPreference = 'Stop'
if ($Puerto -eq 8080) { throw 'El 8080 es el servidor del usuario.' }
$raiz = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
if (-not $Ejecutable) { $Ejecutable = Join-Path $raiz 'dcu\ayuda-herramienta\progreso\MiGuguel.exe' }
if (-not (Test-Path -LiteralPath $Ejecutable)) { throw "No existe ${Ejecutable}: compila antes." }
try { $null = Invoke-RestMethod -Uri "$OllamaUrl/api/tags" -TimeoutSec 5 } catch { throw "Ollama no responde en $OllamaUrl." }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-prog-' + (Get-Date -Format 'yyyyMMddHHmmss'))
$codigo = Join-Path $tmp 'codigo'
New-Item -ItemType Directory -Path $codigo | Out-Null
# Una unidad grande (se parte en tramos) y una pequeña (una sola llamada).
Copy-Item (Join-Path $raiz 'src\Busqueda\MiGuguel.Busqueda.Consulta.pas') (Join-Path $codigo 'Grande.pas')
Set-Content -Path (Join-Path $codigo 'Pequena.pas') -Value "unit Pequena;`r`ninterface`r`nfunction Doble(A: Integer): Integer;`r`nimplementation`r`nfunction Doble(A: Integer): Integer;`r`nbegin`r`n  Result := A * 2;`r`nend;`r`nend." -Encoding UTF8
$copia = $null
try {
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $tmp 'copia') -Ejecutable $Ejecutable -Puerto $Puerto -SegundosDeEspera 90 -ExtraIni @(
        'SemanticaActiva=1', "OllamaUrl=$OllamaUrl", 'OllamaModelo=nomic-embed-text', "OllamaModeloChat=$Modelo", 'ProveedorChat=ollama',
        'ResumenesActivos=1', 'ResumenesPorTramos=1', 'ResumenesMaxTramos=3', 'ResumenesTamanoTramo=1500', 'DecisionActiva=0')
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre prog -Raiz $codigo -SegundosDeEspera 120
    $id = (Invoke-RestMethod "http://127.0.0.1:$Puerto/api/trabajos").trabajos[0].id
    $cuerpo = 'nombre=prog&raiz=' + [uri]::EscapeDataString($codigo) + '&extensiones=pas&exclusiones=&tamano=1&tipo=&visible=1&resumenes=1'
    $null = Invoke-WebRequest "http://127.0.0.1:$Puerto/trabajos/$id/guardar" -Method Post -Body $cuerpo -ContentType 'application/x-www-form-urlencoded' -UseBasicParsing
    $null = Invoke-WebRequest "http://127.0.0.1:$Puerto/trabajos/$id/indexar" -Method Post -Body '' -UseBasicParsing
    Write-Host 'Fase de resúmenes lanzada; mirando la columna «Elemento actual»...'
    $vistos = New-Object System.Collections.Generic.List[string]
    $limite = (Get-Date).AddMinutes($MinutosMaximos)
    while ((Get-Date) -lt $limite) {
        $html = (Invoke-WebRequest "http://127.0.0.1:$Puerto/trabajos/progreso/fragmento?id=$id" -UseBasicParsing).Content
        $celdas = [regex]::Matches($html, '<td class="ruta">([^<]*)</td>') | ForEach-Object { [System.Net.WebUtility]::HtmlDecode($_.Groups[1].Value) }
        # Filas en orden: indexado, resúmenes, entidades, embeddings.
        if ($celdas.Count -ge 2) {
            $actual = $celdas[1]
            if ($actual -and ($vistos.Count -eq 0 -or $vistos[$vistos.Count - 1] -ne $actual)) { $vistos.Add($actual); Write-Host "  $actual" }
        }
        $estado = (Invoke-RestMethod "http://127.0.0.1:$Puerto/api/trabajos").trabajos[0].estado
        if ($estado -ne 'ejecutando' -and $estado -ne 'en_cola') { break }
        Start-Sleep -Seconds 2
    }
    Write-Host ''
    Write-Host ("Valores distintos de «Elemento actual» durante los resúmenes: {0}" -f $vistos.Count)
    $conTramo = @($vistos | Where-Object { $_ -match ' · tramo \d+ de \d+ \(líneas \d+-\d+\)' }).Count
    $conFinal = @($vistos | Where-Object { $_ -match ' · resumen final' }).Count
    $unidades = @($vistos | Where-Object { $_ -match '^(Grande|Pequena)' } | ForEach-Object { ($_ -split ' · ')[0] } | Select-Object -Unique)
    Write-Host ("  unidades vistas: {0}; con tramo: {1}; con resumen final: {2}" -f ($unidades -join ', '), $conTramo, $conFinal)
    if ($conTramo -ge 1 -and $conFinal -ge 1 -and $unidades.Count -ge 1) { Write-Host 'OK: se ve la unidad, el tramo y el resumen final.' }
    else { Write-Host 'FALLA: no se vio todo lo esperado.' -ForegroundColor Red; exit 1 }
}
finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}