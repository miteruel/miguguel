# Copyright: Antonio Alcazar Ruiz 2026
# Busca ciclos de dependencias entre las unidades de src\ (cláusulas uses de interface e implementation).
# Uso: powershell -ExecutionPolicy Bypass -File tools\comprobar-ciclos.ps1
# Sale con código 0 si no hay ciclos, y 1 si hay alguno (y los lista).
param([string]$Raiz = (Split-Path -Parent $PSScriptRoot))

$ficheros = Get-ChildItem (Join-Path $Raiz 'src') -Recurse -Filter '*.pas'
$unidades = @{}
foreach ($f in $ficheros) {
    $texto = [IO.File]::ReadAllText($f.FullName)
    $nombre = [regex]::Match($texto, '(?im)^\s*unit\s+([\w\.]+)\s*;').Groups[1].Value
    if ($nombre) { $unidades[$nombre.ToLower()] = @{ Nombre = $nombre; Texto = $texto } }
}

# Aristas: unidad -> unidades nombradas en cualquier cláusula uses suya (las de MiGuguel).
$aristas = @{}
foreach ($clave in $unidades.Keys) {
    $texto = $unidades[$clave].Texto
    $usos = [regex]::Matches($texto, '(?is)\buses\b(.*?);') | ForEach-Object { $_.Groups[1].Value }
    $dep = [regex]::Matches(($usos -join ' '), 'MiGuguel\.[\w\.]+') | ForEach-Object { $_.Value.ToLower() } | Select-Object -Unique
    $aristas[$clave] = @($dep | Where-Object { $unidades.ContainsKey($_) })
}

# Tarjan: componentes fuertemente conexos (un grupo de más de una unidad es un ciclo).
$indice = @{}; $bajo = @{}; $enPila = @{}; $pila = New-Object System.Collections.Stack; $contador = 0; $grupos = @()
function Visitar([string]$v) {
    $script:contador++
    $script:indice[$v] = $script:contador; $script:bajo[$v] = $script:contador
    $script:pila.Push($v); $script:enPila[$v] = $true
    foreach ($w in $script:aristas[$v]) {
        if (-not $script:indice.ContainsKey($w)) { Visitar $w; $script:bajo[$v] = [Math]::Min($script:bajo[$v], $script:bajo[$w]) }
        elseif ($script:enPila[$w]) { $script:bajo[$v] = [Math]::Min($script:bajo[$v], $script:indice[$w]) }
    }
    if ($script:bajo[$v] -eq $script:indice[$v]) {
        $grupo = @()
        do { $w = $script:pila.Pop(); $script:enPila[$w] = $false; $grupo += $w } while ($w -ne $v)
        $esCiclo = ($grupo.Count -gt 1) -or ($script:aristas[$v] -contains $v)
        if ($esCiclo) { $script:grupos += ,@($grupo | ForEach-Object { $script:unidades[$_].Nombre }) }
    }
}
foreach ($v in $aristas.Keys) { if (-not $indice.ContainsKey($v)) { Visitar $v } }

if ($grupos.Count -eq 0) {
    Write-Host "Ciclos de dependencias: ninguno ($($unidades.Count) unidades)."
    exit 0
}
Write-Host "Ciclos de dependencias: $($grupos.Count) grupo(s):"
foreach ($g in $grupos) { Write-Host ("  - " + ($g -join ' -> ')) }
exit 1
