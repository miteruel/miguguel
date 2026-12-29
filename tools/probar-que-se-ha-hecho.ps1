# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo de "Como se llego aqui", "Buscar en todo" y los dialogos archivados en GuGu, sobre una copia aislada de MiGuguel
# (puerto 8174 por defecto; nunca el 8080), con un repositorio git temporal y los hooks de verdad, tambien como Codex. Comprueba:
#  - un encargo de Codex (turn_id, sin prompt_id) queda entero, y su Stop contesta {};
#  - el visor lleva el desplegable, y la historia del archivo da el commit con su encargo; por htmx llega solo el trozo;
#  - /buscar-todo pinta las seis fuentes sin esperarlas, y cada una encuentra lo suyo sin que el HTML ajeno se cuele;
#  - un encargo se archiva en GuGu, la copia sobrevive a borrarlo y /dialogos la llama capturada, no firmada;
#  - archivar desde otro origen recibe 403, y con GuGu apagado no hay boton ni pagina;
#  - instalar-hooks-codex.ps1 escribe un JSON valido, no pisa uno ajeno y se quita.
# Sale con 0 si todo sale como se espera y con 1 si no. Para la copia y borra lo temporal al acabar.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-que-se-ha-hecho.ps1 -Ejecutable <MiGuguel.exe> [-Puerto 8174]
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [string]$Ejecutable = '',
    [int]$Puerto = 8174
)
$ErrorActionPreference = 'Stop'
$proyecto = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $proyecto 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$url = "http://127.0.0.1:$Puerto"

$fallos = 0
function Comprobar([string]$Que, [bool]$Bien, [string]$Detalle = '') {
    if ($Bien) { Write-Host "OK    $Que" } else { $script:fallos++; Write-Host "FALLO $Que"; if ($Detalle) { Write-Host "      $Detalle" } }
}
function Hook([hashtable]$Datos) {
    $archivo = Join-Path $script:base ('evento-' + [guid]::NewGuid().ToString('N') + '.json')
    [IO.File]::WriteAllText($archivo, ($Datos | ConvertTo-Json), (New-Object System.Text.UTF8Encoding $false))
    return ((& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'hook-encargo.ps1') -Url $url -Cliente codex `
        -Entrada $archivo 2>&1 | ForEach-Object { "$_" }) -join "`n").Trim()
}
# La pagina como texto y su codigo, tambien si es de error.
function Pedir([string]$Ruta, [hashtable]$Cabeceras = @{}, [string]$Cuerpo = $null) {
    $p = @{ Uri = $url + $Ruta; Headers = $Cabeceras; UseBasicParsing = $true; TimeoutSec = 60 }
    if ($Cuerpo) { $p.Method = 'Post'; $p.Body = $Cuerpo }
    try {
        $r = Invoke-WebRequest @p
        return @{ Codigo = [int]$r.StatusCode; Texto = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()) }
    } catch {
        if (-not $_.Exception.Response) { throw }
        return @{ Codigo = [int]$_.Exception.Response.StatusCode; Texto = '' }
    }
}
function Instalar([string[]]$Mas) {
    $null = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'instalar-hooks-codex.ps1') @Mas 2>&1
    return $LASTEXITCODE
}

$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-hecho-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$repo = Join-Path $base 'repo'
$copia = $null
try {
    New-Item -ItemType Directory -Force -Path (Join-Path $repo 'docs') | Out-Null
    [IO.File]::WriteAllText((Join-Path $repo 'Zorro.pas'), "unit Zorro;`r`ninterface`r`nimplementation`r`nend.`r`n")
    [IO.File]::WriteAllText((Join-Path $repo 'docs\EXPERIMENTOS_FALLIDOS.md'), "# X`n`n## Correr mas`n`nEn ``Zorro.pas`` no mejoro.`n")
    $ErrorActionPreference = 'Continue'
    git -C $repo init -q; git -C $repo config user.name prueba; git -C $repo config user.email prueba@example.com
    git -C $repo config core.autocrlf false; git -C $repo add -A; git -C $repo commit -q -m Primero
    $ErrorActionPreference = 'Stop'
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('EncargosTrabajos=repo', 'GuguLlm=1')
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'repo' -Raiz $repo -Extensiones 'pas'

    # Las fechas de git van por segundos: sin esperar, el primer commit caeria dentro del encargo.
    Start-Sleep -Seconds 2
    $null = Hook @{ hook_event_name = 'UserPromptSubmit'; session_id = 'cx'; turn_id = 't1'; cwd = $repo; prompt = 'Haz que el zorro corra <b>mas</b>' }
    [IO.File]::AppendAllText((Join-Path $repo 'Zorro.pas'), '// corre')
    $ErrorActionPreference = 'Continue'
    git -C $repo commit -q -a -m 'El zorro corre'
    $ErrorActionPreference = 'Stop'
    $salida = Hook @{ hook_event_name = 'Stop'; session_id = 'cx'; turn_id = 't1'; cwd = $repo; stop_hook_active = $false; last_assistant_message = 'Ya corre <script>alert(1)</script>' }
    Comprobar 'Codex: el Stop contesta {}' ($salida -eq '{}') $salida
    $lista = (Pedir '/encargos').Texto
    $id = [regex]::Match($lista, '/encargo\?id=(\d+)').Groups[1].Value
    $detalle = (Pedir "/encargo?id=$id").Texto
    Comprobar 'Codex: peticion y respuesta en el mismo encargo' ($detalle.Contains('Haz que el zorro') -and $detalle.Contains('Ya corre') -and $detalle.Contains('codex'))

    # Como se llego aqui.
    $archivo = [regex]::Match($detalle, '/archivo/ver\?id=(\d+)').Groups[1].Value
    $visor = (Pedir "/archivo/ver?id=$archivo").Texto
    Comprobar 'el visor lleva el desplegable' $visor.Contains("hx-get=""/archivo/historia?id=$archivo""")
    $trozo = (Pedir "/archivo/historia?id=$archivo" @{ 'HX-Request' = 'true' }).Texto
    Comprobar 'la historia da los dos commits, el encargo y el experimento' ($trozo.Contains('El zorro corre') -and $trozo.Contains('Primero') -and
        $trozo.Contains('Haz que el zorro') -and $trozo.Contains('Correr mas')) $trozo
    Comprobar 'el commit es de ese encargo, y el primero de ninguno' (([regex]::Matches($trozo, 'Este encargo:').Count -eq 1) -and
        ([regex]::Matches($trozo, 'Solo el commit:').Count -eq 1)) $trozo
    Comprobar 'el HTML de la peticion sale escapado' (-not $trozo.Contains('<b>mas</b>'))
    $pagina = (Pedir "/archivo/historia?id=$archivo").Texto
    Comprobar 'por htmx llega solo el trozo; suelta, la pagina entera' (($trozo -notmatch '<html') -and ($pagina -match '<html'))
    Comprobar 'un archivo que no existe da 404' ((Pedir '/archivo/historia?id=999999').Codigo -eq 404)

    # Buscar en todo.
    $r = Pedir '/buscar-todo?q=zorro'
    Comprobar 'la pagina pide las seis fuentes por separado' ([regex]::Matches($r.Texto, 'hx-get="/buscar-todo/fuente').Count -eq 6)
    $esperado = @{ encargos = 'Haz que el zorro'; decisiones = 'Correr mas'; commits = 'El zorro corre'; codigo = 'Zorro.pas' }
    foreach ($f in $esperado.Keys) {
        $r = Pedir "/buscar-todo/fuente?q=zorro&fuente=$f"
        Comprobar "fuente $f" (($r.Codigo -eq 200) -and $r.Texto.Contains($esperado[$f])) $r.Texto
    }
    foreach ($f in 'bitacora', 'dialogos') { Comprobar "fuente $f contesta" ((Pedir "/buscar-todo/fuente?q=zorro&fuente=$f").Codigo -eq 200) }
    Comprobar 'lo buscado y lo encontrado salen escapados' (-not (Pedir '/buscar-todo?q=%3Cscript%3Ealert(1)&fuente=encargos').Texto.Contains('<script>alert(1)'))
    Comprobar 'una fuente inventada da 400' ((Pedir '/buscar-todo/fuente?q=x&fuente=nada').Codigo -eq 400)

    # Dialogos.
    Comprobar 'el encargo ofrece archivarlo' $detalle.Contains('/dialogos/archivar')
    Comprobar 'archivar desde otro origen recibe 403' ((Pedir '/dialogos/archivar' @{ Origin = 'http://otro.example' } "id=$id").Codigo -eq 403)
    $copiaDialogo = Pedir '/dialogos/archivar' @{} "id=$id"
    Comprobar 'archivado: lleva a la copia, sin cambios y escapada' ($copiaDialogo.Texto.Contains('No ha cambiado desde que se archiv') -and
        $copiaDialogo.Texto.Contains('&lt;script&gt;alert(1)') -and -not $copiaDialogo.Texto.Contains('<script>alert(1)')) $copiaDialogo.Texto
    $null = Pedir '/encargos/borrar' @{} "id=$id"
    $dialogos = (Pedir '/dialogos?q=zorro').Texto
    Comprobar 'borrado el encargo, la copia sigue, y como capturada' (($dialogos -match '<td>Capturado</td>') -and ($dialogos -notmatch '<td>Firmado</td>')) $dialogos
    Comprobar 'al buscar en dialogos sale la copia' ((Pedir '/buscar-todo/fuente?q=zorro&fuente=dialogos').Texto.Contains('/dialogo?id=cap_'))
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
}
$copia = $null
try {
    # Con GuGu apagado, como viene de fabrica.
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia2') -Ejecutable $Ejecutable -Puerto $Puerto
    Comprobar 'con GuGu apagado, /dialogos dice como encenderlo' ((Pedir '/dialogos').Texto.Contains('GuguLlm=1'))
    Comprobar 'con GuGu apagado, buscar en dialogos no falla' ((Pedir '/buscar-todo/fuente?q=zorro&fuente=dialogos').Codigo -eq 200)

    # El instalador de Codex.
    $hooks = Join-Path $repo '.codex\hooks.json'
    $codigo = Instalar @('-Carpeta', $repo)
    $json = [IO.File]::ReadAllText($hooks) | ConvertFrom-Json
    Comprobar 'el instalador de Codex escribe los tres hooks' (($codigo -eq 0) -and $json.hooks.Stop[0].hooks[0].command.Contains('-Cliente codex') -and
        $json.hooks.UserPromptSubmit[0].hooks[0].command -and ($json.hooks.PostToolUse[0].matcher -eq '^(Bash|apply_patch)$'))
    $codigo = Instalar @('-Carpeta', $repo, '-Quitar')
    Comprobar 'y se quita' (($codigo -eq 0) -and -not (Test-Path -LiteralPath $hooks))
    [IO.File]::WriteAllText($hooks, '{"hooks":{}}')
    $codigo = Instalar @('-Carpeta', $repo)
    Comprobar 'uno ajeno no se toca' (($codigo -eq 1) -and ([IO.File]::ReadAllText($hooks) -eq '{"hooks":{}}'))
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fallos -gt 0) { Write-Host "$fallos comprobacion(es) fallaron."; exit 1 }
Write-Host 'Todo correcto.'
exit 0
