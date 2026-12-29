# Copyright: Antonio Alcazar Ruiz 2026
# Compila una sola unidad de src\ con dcc64, en su perfil (completo o basico), y muestra sus errores y avisos con línea.
#
# Para ello escribe un programa mínimo que solo usa esa unidad (en dcu\compilar-unidad\<perfil>\programa) y lo compila con
# las mismas rutas y símbolos que construir.cmd. Compila también las unidades de las que depende, así que sus avisos
# pueden venir de otras unidades: cada línea indica el archivo. No toca el ejecutable en marcha ni dcu\Win64.
#
# Uso:
#   powershell -NoProfile -ExecutionPolicy Bypass -File tools\compilar-unidad.ps1 -Unidad MiGuguel.Busqueda.Buscador
#   ... -Perfil basico     (símbolos SIN_* del perfil básico y sin MakerAI, como construir.cmd basico)
#
# Salida: una línea por error o aviso (sin los avisos de vendor\), el número de pistas y el resultado. El código de salida
# es el de dcc64: 0 si compila, distinto de 0 si no.

param(
    [Parameter(Mandatory = $true)][string]$Unidad,
    [ValidateSet('completo', 'basico')][string]$Perfil = 'completo',
    # El servidor lo pasa al lanzar el script como trabajo; por defecto, la raíz que contiene tools\.
    [string]$Raiz = ''
)

$ErrorActionPreference = 'Stop'
$raiz = if ($Raiz -ne '') { $Raiz } else { Split-Path -Parent $PSScriptRoot }
Set-Location -LiteralPath $raiz

if ($Unidad -notmatch '^[A-Za-z][A-Za-z0-9_.]*$') {
    throw "Nombre de unidad no válido: «$Unidad»."
}
$archivo = Get-ChildItem -LiteralPath (Join-Path $raiz 'src') -Recurse -Filter "$Unidad.pas" -File | Select-Object -First 1
if (-not $archivo) {
    throw "No encuentro $Unidad.pas en src\."
}

$bds = if ($env:BDS) { $env:BDS } else { 'C:\Program Files (x86)\Embarcadero\Studio\37.0' }
$dcc = Join-Path $bds 'bin\dcc64.exe'
if (-not (Test-Path -LiteralPath $dcc)) {
    throw "No encuentro dcc64.exe en $bds. Define la variable BDS con la carpeta de RAD Studio."
}

$rutasBase = 'src\Nucleo;src\Datos;src\Web;src\Indexador;src\Parsers;src\Busqueda;src\Semantica;src\Adaptadores;src\Estructuras'
$simbolosBasico = 'SIN_REVISION;SIN_CALIDAD;SIN_EQUIPO;SIN_COORDINACION;SIN_IA;SIN_DOCUMENTACION;SIN_GUGULLM;SIN_PASTREE;SIN_ATLAS;SIN_API;SIN_MAKERAI'
$vendor = ''
$incluir = @()
if ($Perfil -eq 'completo') {
    if (-not (Test-Path -LiteralPath 'vendor\MakerAi-13\Source\Agents\uMakerAi.Agents.pas')) {
        throw 'Falta MakerAI 4.1 en vendor\MakerAi-13: el perfil completo lo necesita (ver la sección MakerAI del README).'
    }
    $vendor = ';' + ((@('Agents', 'Chat', 'Core', 'Design', 'Embeddings', 'MCPClient', 'MCPServer', 'Memory', 'RAG', 'Tools', 'Utils') |
        ForEach-Object { "vendor\MakerAi-13\Source\$_" }) -join ';')
    # MakerAI 4.1 incluye uMakerAi.Version.inc (en Source\Core) desde unidades de otras carpetas.
    $incluir = @('-Ivendor\MakerAi-13\Source\Core')
    $defines = @('-DDEBUG')
    $carpetaDcu = 'dcu\compilar-unidad\completo\dcu'
    $carpetaSalida = 'dcu\compilar-unidad\completo\bin'
} else {
    $defines = @('-DDEBUG') + ($simbolosBasico -split ';' | ForEach-Object { "-D$_" })
    $carpetaDcu = 'dcu\compilar-unidad\basico\dcu'
    $carpetaSalida = 'dcu\compilar-unidad\basico\bin'
}

$carpetaPrograma = Join-Path $raiz "dcu\compilar-unidad\$Perfil\programa"
New-Item -ItemType Directory -Force -Path $carpetaPrograma, (Join-Path $raiz $carpetaDcu), (Join-Path $raiz $carpetaSalida) | Out-Null
$dpr = Join-Path $carpetaPrograma 'CompilarUnidad.dpr'
$programa = @(
    'program CompilarUnidad;',
    '',
    'uses',
    "  $Unidad in '$($archivo.FullName)';",
    '',
    'begin',
    'end.'
) -join "`r`n"
[System.IO.File]::WriteAllText($dpr, $programa + "`r`n", (New-Object System.Text.UTF8Encoding($false)))

$argumentos = @('-B', '-Q', '-W', '-H', '-GD') + $defines + $incluir +
    @("-NU$carpetaDcu", "-E$carpetaSalida", "-U$rutasBase$vendor", $dpr)
$salida = & $dcc @argumentos 2>&1
$codigo = $LASTEXITCODE

$errores = 0
$avisos = 0
$pistas = 0
foreach ($linea in $salida) {
    $texto = [string]$linea
    if ($texto -match 'vendor\\') {
        continue
    }
    if ($texto -match 'Error:|Fatal:') {
        $errores++
        Write-Output $texto
    } elseif ($texto -match 'Warning:') {
        $avisos++
        Write-Output $texto
    } elseif ($texto -match 'Hint:') {
        $pistas++
        Write-Output $texto
    }
}
Write-Output "Perfil $Perfil · unidad $Unidad · errores: $errores · avisos: $avisos · pistas: $pistas"
if ($codigo -eq 0) {
    Write-Output 'Resultado: correcto.'
} else {
    Write-Output "Resultado: FALLO (código $codigo)."
}
exit $codigo
