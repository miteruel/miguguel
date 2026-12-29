# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo de la portada de atencion (/atencion), sobre una copia aislada de MiGuguel (puerto 8176 por defecto; nunca el
# 8080), con repositorios git temporales y eventos como los de los hooks. Comprueba:
#  - la pagina llega sin esperar a git y pide el contenido; por htmx llega solo el trozo;
#  - salen el archivo sin commit con su encargo, el commit sin subir, el repositorio sin remoto, las pruebas que fallan, la
#    pregunta sin contestar y el codigo cambiado despues de las ultimas pruebas, y el HTML ajeno sale escapado;
#  - Revisado quita el encargo, desde otro origen da 403, y con todo atendido queda una linea;
#  - con los encargos apagados lo dice, y en ingles la pagina sale traducida.
# Sale con 0 si todo sale como se espera y con 1 si no. Para la copia y borra lo temporal al acabar. Medio minuto.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-atencion.ps1 -Ejecutable <MiGuguel.exe> [-Puerto 8176] [-Salida pagina.html]
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [string]$Ejecutable = '',
    [int]$Puerto = 8176,
    [string]$Salida = ''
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
function Contenido { return (Pedir '/atencion/contenido' @{ 'HX-Request' = 'true' }).Texto }
function Encargo([string]$Evento, [string]$Sesion, [string]$Texto) {
    $null = Pedir '/encargos/evento' @{} (@{ evento = $Evento; sesion = $Sesion; peticion_id = 'p1'; cliente = 'prueba'; carpeta = $script:repo; texto = $Texto } | ConvertTo-Json)
}
function Pruebas([string]$Sesion, [string]$Evento) {
    $null = Pedir '/bitacora/evento' @{} (@{ evento = $Evento; sesion = $Sesion; herramienta = 'Bash'; comando = 'probar.cmd'; carpeta = $script:repo } | ConvertTo-Json)
}
function EnGit([string]$Donde, [string[]]$Mas) {
    $ErrorActionPreference = 'Continue'
    $null = & git.exe -C $Donde @Mas 2>&1
    if ($LASTEXITCODE -ne 0) { throw "git $Mas fallo en $Donde" }
}
function Nuevo-Repo([string]$Carpeta) {
    New-Item -ItemType Directory -Force -Path $Carpeta | Out-Null
    [IO.File]::WriteAllText((Join-Path $Carpeta 'Uno.pas'), "unit Uno;`r`ninterface`r`nimplementation`r`nend.`r`n")
    EnGit $Carpeta @('init', '-q'); EnGit $Carpeta @('config', 'user.name', 'prueba'); EnGit $Carpeta @('config', 'user.email', 'prueba@example.com')
    EnGit $Carpeta @('config', 'core.autocrlf', 'false'); EnGit $Carpeta @('add', '-A'); EnGit $Carpeta @('commit', '-q', '-m', 'Primero')
}

$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-atencion-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$repo = Join-Path $base 'repo'
$solo = Join-Path $base 'solitario'
$copia = $null
try {
    Nuevo-Repo $repo
    Nuevo-Repo $solo
    $remoto = Join-Path $base 'remoto.git'
    EnGit $repo @('init', '-q', '--bare', $remoto)
    EnGit $repo @('remote', 'add', 'origin', $remoto)
    EnGit $repo @('push', '-q', '-u', 'origin', 'HEAD')
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('EncargosTrabajos=repo', 'GuguLlm=1')
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'repo' -Raiz $repo -Extensiones 'pas'
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'solitario' -Raiz $solo -Extensiones 'pas'

    $r = Contenido
    Comprobar 'sin nada pendiente, una linea y la nota del que no tiene remoto' ($r.Contains('Nada que atender.') -and
        ($r -match 'Sin remoto[^<]*<a [^>]*>solitario</a>') -and -not $r.Contains('<table')) $r

    Pruebas 'a' 'PostToolUse'
    Start-Sleep -Seconds 1
    Encargo 'UserPromptSubmit' 'a' 'Cambia Uno <b>ya</b>'
    [IO.File]::AppendAllText((Join-Path $repo 'Uno.pas'), '// uno')
    EnGit $repo @('commit', '-q', '-a', '-m', 'Sin subir')
    [IO.File]::AppendAllText((Join-Path $repo 'Uno.pas'), '// dos')
    Pruebas 'a' 'PostToolUseFailure'
    Encargo 'Stop' 'a' 'Hecho.'
    Encargo 'UserPromptSubmit' 'b' 'Otra cosa'
    Encargo 'Stop' 'b' 'Listo. **Lo confirmo?**'
    # La lista de repositorios se guarda 5 s.
    Start-Sleep -Seconds 6

    $pagina = Pedir '/atencion'
    Comprobar 'la pagina pide el contenido aparte' (($pagina.Codigo -eq 200) -and $pagina.Texto.Contains('hx-get="/atencion/contenido"') -and -not $pagina.Texto.Contains('Cambios sin commit'))
    $r = Contenido
    if ($Salida) { [IO.File]::WriteAllText($Salida, (Pedir '/atencion/contenido').Texto, (New-Object Text.UTF8Encoding $false)) }
    Comprobar 'por htmx, solo el trozo; suelta, la pagina entera' (($r -notmatch '<html') -and ((Pedir '/atencion/contenido').Texto -match '<html'))
    Comprobar 'cambios sin commit, con su archivo y su encargo' ($r -match 'Cambios sin commit</h3>.*<code>Uno\.pas</code></td><td><a href="/encargo\?id=1">1</a>') $r
    Comprobar 'un commit solo en este disco' ($r -match 'solo est[^<]*en este disco</h3>.*>repo</a></td><td>1</td>') $r
    Comprobar 'las pruebas que fallan' ($r -match 'fallando: [^<]*probar\.cmd') $r
    Comprobar 'la pregunta sin contestar' ($r.Contains('Espera tu respuesta')) $r
    Comprobar 'el codigo cambiado tras las ultimas pruebas buenas' ($r -match 'ltimas pruebas</h3>.*Uno\.pas') $r
    Comprobar 'el HTML de la peticion sale escapado' ($r.Contains('&lt;b&gt;ya') -and -not $r.Contains('<b>ya'))
    Comprobar 'van por dias, el ultimo primero' (($r -match '<h4>Hoy</h4>') -and ($r.IndexOf('/encargo?id=2">') -lt $r.IndexOf('/encargo?id=1">'))) $r
    Comprobar 'dice cuantos hubo hoy y enlaza Mi dia' ($r -match 'Encargos de hoy: 2\. Por revisar: 2\. Ya revisados: 0\.[^<]*<a href="/mi-dia">') $r
    Comprobar 'cada fila deja archivar, aqui y en Mi dia' ((([regex]::Matches($r, 'action="/dialogos/archivar"')).Count -eq 2) -and
        (([regex]::Matches((Pedir '/mi-dia').Texto, 'action="/dialogos/archivar"')).Count -eq 2)) $r
    $x = (Pedir '/dialogos/archivar' @{} 'id=2&volver=%2Fatencion').Texto
    Comprobar 'archivar vuelve a la portada, y el encargo sigue por revisar' ($x.Contains('hx-get="/atencion/contenido"') -and
        ((Contenido) -match '/encargo\?id=2">.*<a href="/dialogo\?id=[^"]+">Archivado</a>'))
    $x = (Pedir '/dialogos/archivar' @{} 'id=2&volver=%2F%2Fmalo.example').Texto
    Comprobar 'una vuelta a otro sitio no se sigue' ($x.Contains('No ha cambiado desde que se archiv')) $x
    # El inicio y el menu: los numeros, sin esperar a git.
    $inicio = (Pedir '/').Texto
    Comprobar 'el inicio pide el resumen y enlaza la portada' ($inicio.Contains('hx-get="/atencion/resumen"') -and $inicio.Contains('href="/atencion"'))
    $x = (Pedir '/atencion/resumen').Texto
    Comprobar 'resumen: lo que falla, lo que espera y el total' ($x -match '<strong>1</strong> acabaron' -and $x -match '<strong>1</strong> esperan' -and
        $x -match '<strong>2</strong> encargos' -and $x.Contains('git=1')) $x
    $x = (Pedir '/atencion/resumen?git=1').Texto
    Comprobar 'resumen de git: cambios y commits sin subir' ($x -match '<strong>1</strong> repositorios con cambios' -and $x -match '<strong>1</strong> repositorios con commits') $x
    $x = (Pedir '/atencion/numero').Texto
    Comprobar 'el numero del menu' ($x -match 'class="insignia"[^>]*>2<') $x
    $sin = @('/herramientas', '/estado', '/bitacora', '/trabajos', '/buscar') | Where-Object { -not (Pedir $_).Texto.Contains('hx-get="/atencion/numero"') }
    Comprobar 'Atencion esta en el menu de las demas paginas' (-not $sin) "$sin"

    Comprobar 'el encargo tambien lleva el boton' ((Pedir '/encargo?id=1').Texto.Contains('action="/encargos/revisado"'))

    $fin = [regex]::Match($r, 'name="id" value="1"><input type="hidden" name="fin" value="([^"]+)"').Groups[1].Value
    $cuerpo = 'id=1&fin=' + [uri]::EscapeDataString($fin)
    Comprobar 'revisado desde otro origen da 403' ((Pedir '/encargos/revisado' @{ Origin = 'http://otro.example' } $cuerpo).Codigo -eq 403)
    Comprobar 'y no cambia nada' ((Contenido).Contains('/encargo?id=1">Cambia'))
    $null = Pedir '/encargos/revisado' @{} $cuerpo
    $r = Contenido
    Comprobar 'revisado: ese se va y el otro sigue' (-not $r.Contains('/encargo?id=1">Cambia') -and $r.Contains('/encargo?id=2">Otra')) $r
    $hasta = [regex]::Match($r, 'name="hasta" value="([^"]+)"').Groups[1].Value
    $null = Pedir '/encargos/revisado' @{} ('hasta=' + [uri]::EscapeDataString($hasta))
    EnGit $repo @('checkout', '-q', '--', 'Uno.pas')
    EnGit $repo @('push', '-q', 'origin', 'HEAD')
    Start-Sleep -Seconds 1
    Pruebas 'c' 'PostToolUse'
    Start-Sleep -Seconds 5
    $r = Contenido
    Comprobar 'sin encargos, el menu no lleva numero' ((Pedir '/atencion/numero').Texto -eq '<span hidden></span>')
    Comprobar 'con todo atendido, otra vez una linea' ($r.Contains('Nada que atender.') -and -not $r.Contains('<table')) $r
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
}
$copia = $null
try {
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia2') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('Idioma=en')
    $r = Contenido
    Comprobar 'apagados los encargos, lo dice, y en ingles' ($r.Contains('Request capture is off') -and $r.Contains('Nothing needs your attention.')) $r
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fallos -gt 0) { Write-Host "$fallos comprobacion(es) fallaron."; exit 1 }
Write-Host 'Todo correcto.'
