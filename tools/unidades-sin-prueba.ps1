# Copyright: Antonio Alcazar Ruiz 2026
# Lista las units de src\ (MiGuguel.*.pas) que ningún fichero de tests\ menciona por su nombre.
# Es una aproximación de «units sin tests»: busca el nombre completo de la unit (p. ej. MiGuguel.Datos.Conexion)
# en las cláusulas uses o en el texto de tests\*.pas. Informativo: sale con código 0 siempre.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\unidades-sin-prueba.ps1 [-Raiz <carpeta>]
param([string]$Raiz = (Split-Path -Parent $PSScriptRoot))

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)

$textoTests = (Get-ChildItem -Path (Join-Path $Raiz 'tests') -Filter '*.pas' -Recurse |
    ForEach-Object { [IO.File]::ReadAllText($_.FullName, $utf8) }) -join "`n"

$unidades = @(Get-ChildItem -Path (Join-Path $Raiz 'src') -Filter 'MiGuguel.*.pas' -Recurse)
$sinPrueba = @(foreach ($fichero in $unidades) {
    $nombre = [IO.Path]::GetFileNameWithoutExtension($fichero.Name)
    if ($textoTests -notmatch ('(?<![\w.])' + [regex]::Escape($nombre) + '(?![\w.])')) {
        [pscustomobject]@{
            Nombre = $nombre
            Bytes  = $fichero.Length
            Lineas = @([IO.File]::ReadAllLines($fichero.FullName, $utf8)).Count
        }
    }
})

Write-Host "Units en src: $($unidades.Count); sin mención en tests: $($sinPrueba.Count)"
$sinPrueba | Sort-Object -Property Bytes -Descending | Select-Object Nombre, Lineas | Format-Table -AutoSize | Out-String -Width 200 | Write-Host
exit 0
