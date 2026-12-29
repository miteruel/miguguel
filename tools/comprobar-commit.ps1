# Copyright: Antonio Alcazar Ruiz 2026
# Comprueba lo que está en un commit, no lo que hay en la carpeta: lo saca a una carpeta temporal limpia y pasa allí
# comprobar-todo.ps1 (las pruebas, los dos perfiles, la extensión de Delphi y las demás comprobaciones). Encuentra lo que
# aquí no se nota y falla en otro equipo: un archivo nuevo sin añadir a Git, o un cambio que se quedó fuera del commit.
# No toca la carpeta de trabajo, el repositorio ni el servidor en marcha. Tarda lo mismo que comprobar-todo.ps1.
#
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\comprobar-commit.ps1 [-Ref HEAD] [-Conservar]
#   -Ref        el commit, la rama o la etiqueta que se comprueba (HEAD por defecto).
#   -Conservar  deja la carpeta temporal para mirarla (y dice cuál es). Sin él se borra siempre.
# Sale con 0 si todo pasa y con 1 si algo falla.
#
# Git no guarda lo que hace falta para compilar y no es nuestro: sqlite3.dll, vec0.dll, MiGuguel.res y MakerAI
# (vendor\MakerAi-13) se toman de la carpeta de trabajo, y se dice. La revista (docs\revista) no se saca: no se compila.
param([string]$Ref = 'HEAD', [switch]$Conservar)

$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
$prestados = 'sqlite3.dll', 'vec0.dll', 'MiGuguel.res'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-commit-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$copia = Join-Path $tmp 'mg'
$enlace = Join-Path $copia 'vendor\MakerAi-13'
$codigo = 1

$commit = & git -C $raiz rev-parse --verify --quiet --end-of-options "$Ref^{commit}"
if ($LASTEXITCODE -ne 0 -or -not $commit) { Write-Host "No existe el commit «$Ref»."; exit 1 }
Write-Host ('Commit: ' + (& git -C $raiz log -1 --format='%h %s' $commit))
$fuera = @(& git -C $raiz status --porcelain)
if ($fuera.Count -gt 0) { Write-Host "En la carpeta hay $($fuera.Count) cambio(s) sin commit: no se comprueban." }

try {
    New-Item -ItemType Directory -Path $copia | Out-Null
    $tar = Join-Path $tmp 'commit.tar'
    & git -C $raiz archive --format=tar --output $tar $commit -- . ':(exclude)docs/revista'
    if ($LASTEXITCODE -ne 0) { throw 'git archive ha fallado.' }
    # El tar de Windows, no el de Git Bash: ese toma «C:» por el nombre de un equipo.
    & (Join-Path $env:SystemRoot 'System32\tar.exe') -xf $tar -C $copia
    if ($LASTEXITCODE -ne 0) { throw 'no se ha podido extraer el commit.' }
    Remove-Item -LiteralPath $tar

    $puestos = @()
    foreach ($p in $prestados) {
        $origen = Join-Path $raiz $p
        if ((Test-Path -LiteralPath $origen) -and -not (Test-Path -LiteralPath (Join-Path $copia $p))) {
            Copy-Item -LiteralPath $origen -Destination $copia; $puestos += $p
        }
    }
    $makerai = Join-Path $raiz 'vendor\MakerAi-13'
    if (Test-Path -LiteralPath $makerai) {
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $enlace) | Out-Null
        New-Item -ItemType Junction -Path $enlace -Target $makerai | Out-Null
        $puestos += 'vendor\MakerAi-13'
    }
    Write-Host ('De la carpeta de trabajo, porque no van en Git: ' + ($puestos -join ', '))

    # El comprobar-todo.ps1 del propio commit; con -SoloVerificar no regenera nada.
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $copia 'tools\comprobar-todo.ps1') -SoloVerificar |
        ForEach-Object { if ("$_" -like 'Todo correcto*') { Write-Host 'Todo correcto en el commit.' } else { Write-Host $_ } }
    $codigo = if ($LASTEXITCODE -eq 0) { 0 } else { 1 }
}
catch { Write-Host "FALLA: $($_.Exception.Message)"; $codigo = 1 }
finally {
    if ($Conservar) { Write-Host "Carpeta: $copia (vendor\MakerAi-13 es un enlace: quítalo con rmdir antes de borrarla)" }
    else {
        # Primero el enlace, y sin entrar en él: borrar la carpeta con él puesto podría llevarse el MakerAI de verdad.
        if (Test-Path -LiteralPath $enlace) { [IO.Directory]::Delete($enlace, $false) }
        if (Test-Path -LiteralPath $enlace) { Write-Host "No se ha podido quitar el enlace: $tmp se queda sin borrar." }
        elseif (Test-Path -LiteralPath $tmp) {
            Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
            if (Test-Path -LiteralPath $tmp) { Write-Host "No se ha podido borrar del todo $tmp." }
        }
    }
}
exit $codigo
