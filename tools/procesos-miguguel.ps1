# Copyright: Antonio Alcazar Ruiz 2026
# Lista los procesos de MiGuguel que están en marcha: el servidor, el puente MCP y los tests, con su ruta, su hora de arranque,
# su proceso padre y si el depurador del IDE está enganchado. Solo lee: no para ningún proceso.
# Para parar el servidor, usa el icono de la bandeja (ver AGENTS.md, «Pruebas de interfaz»), no Stop-Process.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\procesos-miguguel.ps1

$ErrorActionPreference = 'Stop'

$raiz = Split-Path -Parent $PSScriptRoot
$nombres = @('MiGuguel.exe', 'MiguguelPuente.exe', 'MiGuguel.Tests.exe')
$todos = @(Get-CimInstance -ClassName Win32_Process)
$mios = @($todos | Where-Object { $nombres -contains $_.Name })
$depuradores = @($todos | Where-Object { $_.Name -like 'dbkw*' })

if ($mios.Count -eq 0) {
    Write-Output 'No hay procesos de MiGuguel en marcha.'
}

foreach ($proceso in $mios) {
    $padre = $todos | Where-Object { $_.ProcessId -eq $proceso.ParentProcessId } | Select-Object -First 1
    $nombrePadre = if ($null -ne $padre) { $padre.Name } else { '(no existe)' }
    $bajoDepurador = ($null -ne $padre) -and ($padre.Name -like 'dbkw*')
    $enProyecto = ($null -ne $proceso.ExecutablePath) -and
        $proceso.ExecutablePath.StartsWith($raiz, [System.StringComparison]::OrdinalIgnoreCase)

    Write-Output ("PID {0}  {1}" -f $proceso.ProcessId, $proceso.Name)
    Write-Output ("   ruta:      {0}" -f $proceso.ExecutablePath)
    Write-Output ("   arranque:  {0}" -f $proceso.CreationDate)
    Write-Output ("   padre:     {0} (PID {1})" -f $nombrePadre, $proceso.ParentProcessId)
    Write-Output ("   proyecto:  {0}" -f $(if ($enProyecto) { 'sí, es la copia de esta carpeta' } else { 'no' }))
    Write-Output ("   depurador: {0}" -f $(if ($bajoDepurador) { 'sí: el IDE está enganchado y va ~100 ms más lento por petición' } else { 'no' }))
}

if ($depuradores.Count -gt 0) {
    Write-Output ("Procesos del depurador del IDE en marcha: {0} (dbkw*)." -f $depuradores.Count)
}

Write-Output 'Solo lectura: no se ha parado ningún proceso.'
exit 0
