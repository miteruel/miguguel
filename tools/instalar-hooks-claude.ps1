# Copyright: Antonio Alcazar Ruiz 2026
# Prepara Claude Code para que lo que hace en otro proyecto quede en MiGuguel: anade a <Carpeta>\.claude\settings.local.json los
# hooks que registran, y conserva todo lo demas que haya en ese archivo:
#  - UserPromptSubmit y Stop: hook-encargo.ps1 (la peticion y la respuesta; se guardan solo en los trabajos de EncargosTrabajos);
#  - PostToolUse y PostToolUseFailure: hook-bitacora.ps1 (cada edicion y cada comando).
# Solo registran: no frenan ni hablan al agente. settings.local.json es la configuracion de esta persona en ese proyecto; con
# -Compartido se escribe settings.json, que suele ir en git (lleva una ruta de este equipo: en otro no serviria).
# Si el otro archivo del proyecto ya los tiene, no los repite: cada accion se anotaria dos veces. No mira la configuracion general
# de Claude Code (%USERPROFILE%\.claude). Antes de cambiar un archivo que ya existe deja una copia en %TEMP% y dice
# donde (al lado no: puede llevar claves y acabar en git).
# Se puede lanzar otra vez (por ejemplo, con otra -Url): sustituye los suyos. Si el JSON no se entiende, no lo toca.
# Parametros: -Carpeta donde se abre Claude Code, -Url del servidor, -Compartido, -Quitar, -Ver (dice que haria y no escribe nada)
# y -Utf8 (la salida en UTF-8, para la pagina /registrar-agentes).
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\instalar-hooks-claude.ps1 -Carpeta E:\mi\proyecto
# Sale con 0 si queda hecho (o ya no habia nada que quitar) y con 1 si no ha cambiado nada por algun problema.
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [Parameter(Mandatory = $true)][string]$Carpeta,
    [string]$Url = 'http://127.0.0.1:8080',
    [switch]$Compartido,
    [switch]$Quitar,
    [switch]$Ver,
    [switch]$Utf8
)
$ErrorActionPreference = 'Stop'
if ($Utf8) { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false }
$suyos = 'hook-(encargo|bitacora)\.ps1'
if (-not (Test-Path -LiteralPath $Carpeta -PathType Container)) { Write-Host "No existe la carpeta $Carpeta"; exit 1 }
if ($Url -notmatch '^https?://[A-Za-z0-9.\-]+(:\d+)?/?$') { Write-Host "La direccion no vale: $Url"; exit 1 }
$raiz = (Resolve-Path -LiteralPath $Carpeta).ProviderPath
$nombres = @('settings.local.json', 'settings.json')
if ($Compartido) { [array]::Reverse($nombres) }
$archivo = Join-Path $raiz ('.claude\' + $nombres[0])
$otro = Join-Path $raiz ('.claude\' + $nombres[1])

# El JSON como objeto, o $null si no hay archivo o esta vacio. Si no se entiende, corta.
function Leer([string]$Ruta) {
    if (-not (Test-Path -LiteralPath $Ruta)) { return $null }
    $texto = [IO.File]::ReadAllText($Ruta, [Text.Encoding]::UTF8)
    if (-not $texto.Trim()) { return $null }
    try { $datos = $texto | ConvertFrom-Json } catch { $datos = $null }
    if ($datos -isnot [Management.Automation.PSCustomObject]) { Write-Host "No entiendo ${Ruta}: no se toca."; exit 1 }
    return $datos
}
function Tiene($Datos) {
    if (-not $Datos -or -not $Datos.hooks) { return $false }
    foreach ($evento in $Datos.hooks.PSObject.Properties) {
        foreach ($grupo in @($evento.Value)) { foreach ($h in @($grupo.hooks)) { if ("$($h.command)" -match $suyos) { return $true } } }
    }
    return $false
}
# Quita solo los de MiGuguel; un grupo o un evento que se queda vacio, tambien.
function Limpiar($Datos) {
    if (-not $Datos.hooks) { return }
    foreach ($evento in @($Datos.hooks.PSObject.Properties)) {
        $grupos = @()
        foreach ($grupo in @($evento.Value)) {
            $antes = @($grupo.hooks)
            $quedan = @($antes | Where-Object { "$($_.command)" -notmatch $suyos })
            if ($quedan.Count -eq $antes.Count) { $grupos += $grupo }
            elseif ($quedan.Count -gt 0) { $grupo.hooks = $quedan; $grupos += $grupo }
        }
        if ($grupos.Count -gt 0) { $Datos.hooks.($evento.Name) = $grupos } else { $Datos.hooks.PSObject.Properties.Remove($evento.Name) }
    }
    if (@($Datos.hooks.PSObject.Properties).Count -eq 0) { $Datos.PSObject.Properties.Remove('hooks') }
}
function Escribir($Datos) {
    if (Test-Path -LiteralPath $archivo) {
        $copia = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-hooks-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '.json')
        Copy-Item -LiteralPath $archivo -Destination $copia
        Write-Host "Como estaba antes: $copia"
    }
    $null = New-Item -ItemType Directory -Force -Path (Split-Path -Parent $archivo)
    [IO.File]::WriteAllText($archivo, ($Datos | ConvertTo-Json -Depth 100), (New-Object Text.UTF8Encoding $false))
}

$datos = Leer $archivo
if ($Quitar) {
    if (-not (Tiene $datos)) { Write-Host "En $archivo no hay hooks de MiGuguel."; exit 0 }
    if ($Ver) { Write-Host "Se quitarian los hooks de MiGuguel de $archivo. Lo demas seguiria igual."; exit 0 }
    Limpiar $datos
    Escribir $datos
    Write-Host "Quitados de $archivo. Lo demas sigue igual."
    exit 0
}
if (Tiene (Leer $otro)) {
    Write-Host "Ya estan en ${otro}: no se repiten, porque cada accion se anotaria dos veces."
    exit 1
}
if (-not $datos) { $datos = New-Object PSObject }
Limpiar $datos
if (-not $datos.hooks) { $datos | Add-Member -NotePropertyName hooks -NotePropertyValue (New-Object PSObject) -Force }

$scripts = $PSScriptRoot.Replace('\', '/')
function Orden([string]$Script) { return "powershell -NoProfile -ExecutionPolicy Bypass -File `"$scripts/$Script`" -Url $($Url.TrimEnd('/'))" }
function Anadir([string]$Evento, [string]$Filtro, $Hook) {
    $grupo = [ordered]@{}
    if ($Filtro) { $grupo.matcher = $Filtro }
    $grupo.hooks = @($Hook)
    $lista = @()
    if ($datos.hooks.$Evento) { $lista = @($datos.hooks.$Evento) }
    $datos.hooks | Add-Member -NotePropertyName $Evento -NotePropertyValue @($lista + [pscustomobject]$grupo) -Force
}
$filtro = 'Edit|Write|MultiEdit|NotebookEdit|Bash|PowerShell'
Anadir 'UserPromptSubmit' '' ([ordered]@{ type = 'command'; command = (Orden 'hook-encargo.ps1'); async = $true; timeout = 15 })
Anadir 'Stop' '' ([ordered]@{ type = 'command'; command = (Orden 'hook-encargo.ps1'); timeout = 15 })
Anadir 'PostToolUse' $filtro ([ordered]@{ type = 'command'; command = (Orden 'hook-bitacora.ps1'); async = $true; timeout = 10 })
Anadir 'PostToolUseFailure' $filtro ([ordered]@{ type = 'command'; command = (Orden 'hook-bitacora.ps1'); async = $true; timeout = 10 })
if ($Ver) {
    # Solo lo que se anade: el resto del archivo puede llevar claves.
    Write-Host "Se anadirian a ${archivo}:"
    foreach ($e in 'UserPromptSubmit', 'Stop', 'PostToolUse', 'PostToolUseFailure') {
        $h = @(@($datos.hooks.$e)[-1].hooks)[0]
        Write-Host "  ${e}: $($h.command)"
    }
    exit 0
}
Escribir $datos

Write-Host "Escritos en $archivo."
Write-Host 'Ahora:'
Write-Host '  1. Abre una sesion nueva de Claude Code en esa carpeta. Con /hooks se ven.'
Write-Host '  2. Para guardar tambien las peticiones, el proyecto tiene que ser un trabajo de MiGuguel y estar en EncargosTrabajos.'
if (-not $Compartido) {
    $ErrorActionPreference = 'Continue'
    $null = git -C $raiz check-ignore -q -- '.claude/settings.local.json' 2>&1
    if ($LASTEXITCODE -eq 1) { Write-Host '  3. Git no ignora .claude/settings.local.json en ese proyecto: anadelo a su .gitignore, es solo de este equipo.' }
}
exit 0
