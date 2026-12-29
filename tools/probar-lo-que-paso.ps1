# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo, sobre una copia aislada de MiGuguel (puerto 8178 por defecto; nunca el 8080), con un repositorio git temporal y
# eventos como los de los hooks, de:
#  - lo que el agente dijo frente a lo que se vio (/encargo y /atencion);
#  - Mi dia (/mi-dia) y su descarga en Markdown, entera y solo con lo hecho;
#  - Lo que siempre falla (/fallos-repetidos) y Archivos conflictivos (/archivos-conflictivos);
#  - el motivo de una linea (/archivo/linea), con commit y sin el, y lo que necesita el visor para pedirlo.
# Sale con 0 si todo sale como se espera y con 1 si no. Para la copia y borra lo temporal al acabar. Medio minuto.
# -Capturas <carpeta> guarda ademas una imagen de cada pagina, con Edge.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-lo-que-paso.ps1 -Ejecutable <MiGuguel.exe> [-Puerto 8178]
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [string]$Ejecutable = '',
    [int]$Puerto = 8178,
    [string]$Capturas = ''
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
    if ($Cuerpo) { $p.Method = 'Post'; $p.Body = [Text.Encoding]::UTF8.GetBytes($Cuerpo) }
    try {
        $r = Invoke-WebRequest @p
        return @{ Codigo = [int]$r.StatusCode; Texto = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray()); Cabeceras = $r.Headers }
    } catch {
        if (-not $_.Exception.Response) { throw }
        return @{ Codigo = [int]$_.Exception.Response.StatusCode; Texto = ''; Cabeceras = @{} }
    }
}
function Encargo([string]$Evento, [string]$Sesion, [string]$Texto) {
    $null = Pedir '/encargos/evento' @{} (@{ evento = $Evento; sesion = $Sesion; peticion_id = 'p1'; cliente = 'claude-code'; carpeta = $script:repo; texto = $Texto } | ConvertTo-Json)
}
function Accion([string]$Sesion, [string]$Comando, [string]$Fallo = '') {
    $e = @{ evento = 'PostToolUse'; sesion = $Sesion; herramienta = 'Bash'; comando = $Comando; carpeta = $script:repo }
    if ($Fallo) { $e.evento = 'PostToolUseFailure'; $e.error = $Fallo }
    $null = Pedir '/bitacora/evento' @{} ($e | ConvertTo-Json)
}
function Edicion([string]$Sesion, [string]$Texto) {
    [IO.File]::AppendAllText($script:archivo, "// $Texto`r`n")
    $null = Pedir '/bitacora/evento' @{} (@{ evento = 'PostToolUse'; sesion = $Sesion; herramienta = 'Edit'; ruta = $script:archivo; carpeta = $script:repo } | ConvertTo-Json)
}
function EnGit([string[]]$Mas) {
    $ErrorActionPreference = 'Continue'
    $null = & git.exe -C $script:repo @Mas 2>&1
    if ($LASTEXITCODE -ne 0) { throw "git $Mas fallo" }
}
function Foto([string]$Nombre, [string]$Ruta, [string]$Tamano = '1200,1000') {
    if (-not $Capturas) { return }
    $edge = "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe"
    $p = Start-Process $edge -PassThru -WindowStyle Hidden -ArgumentList @('--headless', '--disable-gpu', '--hide-scrollbars', '--virtual-time-budget=6000',
        "--user-data-dir=$script:base\edge", "--window-size=$Tamano", "--screenshot=$Capturas\$Nombre.png", "$url$Ruta")
    if (-not $p.WaitForExit(30000)) { $p.Kill() }
}

$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-paso-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$repo = Join-Path $base 'repo'
$archivo = Join-Path $repo 'Uno.pas'
$e2003 = "Uno.pas({0}) Error: E2003 Undeclared identifier: 'TCosa'"
$copia = $null
try {
    New-Item -ItemType Directory -Force -Path $repo | Out-Null
    [IO.File]::WriteAllText($archivo, "unit Uno;`r`ninterface`r`nimplementation`r`nend.`r`n")
    EnGit @('init', '-q'); EnGit @('config', 'user.name', 'prueba'); EnGit @('config', 'user.email', 'prueba@example.com')
    EnGit @('config', 'core.autocrlf', 'false'); EnGit @('add', '-A'); EnGit @('commit', '-q', '-m', 'Primero')
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('EncargosTrabajos=repo', 'GuguLlm=1')
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'repo' -Raiz $repo -Extensiones 'pas'
    $vacio = (Pedir '/mi-dia').Texto
    Comprobar 'sin nada, las tres paginas lo dicen' ($vacio.Contains('class="vacio"') -and (Pedir '/fallos-repetidos').Texto.Contains('class="vacio"') -and
        (Pedir '/archivos-conflictivos').Texto.Contains('class="vacio"'))

    # Uno bueno: falla, lo arregla, prueba y hace el commit.
    Encargo 'UserPromptSubmit' 'aaaa' 'Cambia Uno <b>ya</b>'
    Accion 'aaaa' 'construir.cmd' ($e2003 -f 12)
    Start-Sleep -Milliseconds 1100
    Edicion 'aaaa' 'del primero'
    Accion 'aaaa' 'construir.cmd'
    Accion 'aaaa' 'probar.cmd'
    EnGit @('commit', '-q', '-a', '-m', 'Cambia Uno')
    Encargo 'Stop' 'aaaa' 'El proyecto compila sin avisos, las pruebas pasan. He hecho el commit.'
    Start-Sleep -Milliseconds 1100
    # Uno que dice lo que no se vio, y acaba con el mismo error.
    Encargo 'UserPromptSubmit' 'bbbb' 'Otra vuelta a Uno'
    Edicion 'bbbb' 'del segundo'
    Accion 'bbbb' 'construir.cmd' ($e2003 -f 40)
    Encargo 'Stop' 'bbbb' 'Listo. Todas las pruebas pasan.'
    Encargo 'UserPromptSubmit' 'cccc' 'Y otra mas'
    Edicion 'cccc' 'del tercero'
    Encargo 'Stop' 'cccc' 'Hecho.'

    $x = (Pedir '/encargo?id=1').Texto
    $trozo = [regex]::Match($x, '(?s)id="contraste".*?</table>').Value
    Comprobar 'lo que dijo y se vio: las tres cosas, bien' (([regex]::Matches($trozo, '<td class="ok">')).Count -eq 3) $trozo
    $x = (Pedir '/encargo?id=2').Texto
    Comprobar 'dijo que las pruebas pasan y no se vieron' ($x -match 'Las pruebas pasan<br>.*?<td class="aviso">No se vio') ([regex]::Match($x, '(?s)id="contraste".*?</table>').Value)
    Comprobar 'el que no dice nada comprobable no lleva el apartado' (-not (Pedir '/encargo?id=3').Texto.Contains('id="contraste"'))
    function Nota([int]$Id) { return [regex]::Match((Pedir "/encargo?id=$Id").Texto, '(?s)<section id="confianza">.*?</section>').Value }
    $n = Nota 1
    Comprobar 'me lo creo: el que probo despues de editar, cuadra' ($n.Contains('<p class="ok">') -and -not $n.Contains('>?</span>') -and -not $n.Contains('>!</span>')) $n
    $n = Nota 2
    Comprobar 'me lo creo: el que cambio codigo y acabo fallando, para mirarlo' ($n.Contains('<p class="error">') -and $n.Contains('>!</span>')) $n
    $n = Nota 3
    Comprobar 'me lo creo: el que no dijo nada tambien lleva nota si no probo' ($n.Contains('<p class="aviso">') -and $n.Contains('>?</span>')) $n
    $x = (Pedir '/encargo?id=1').Texto
    $f = [regex]::Match($x, '(?s)<details id="decidir".*?</details>').Value
    $casilla = [regex]::Match($f, 'name="archivo" value="([^"]*)" checked')
    Comprobar 'la decision viene escrita con la peticion y el commit, no con lo que dijo el agente' ($f.Contains('Cambia Uno &lt;b&gt;ya') -and $f.Contains('- Cambia Uno') -and
        -not $f.Contains('compila sin avisos') -and $casilla.Success) $f
    function Decidir([string]$Texto, [string]$Ruta) { return Pedir '/encargo/decision' @{} ('id=1&autor=Ana&texto=' + [uri]::EscapeDataString($Texto) + '&archivo=' + [uri]::EscapeDataString($Ruta)) }
    $ruta = [Net.WebUtility]::HtmlDecode($casilla.Groups[1].Value)
    Comprobar 'sin texto o con un archivo ajeno no se guarda' ((Decidir ' ' $ruta).Codigo -eq 400 -and (Decidir 'x' 'C:\Windows\win.ini').Codigo -eq 400 -and
        -not (Pedir '/encargo?id=1').Texto.Contains('id="decisiones"'))
    $null = Decidir "Motivo: <i>pruebas</i>`r`notra linea" $ruta
    $x = (Decidir "Motivo: <i>pruebas</i>`r`notra linea" $ruta).Texto
    Comprobar 'se guarda, una vez aunque se mande dos, y escapada' ($x.Contains('id="decisiones"') -and ([regex]::Matches($x, '&lt;i&gt;pruebas')).Count -eq 1) $x
    Comprobar 'el diario la ensena con su encargo' ((Pedir '/decisiones').Texto.Contains('/encargo?id=1"'))
    Foto 'encargo-decision' '/encargo?id=1#decidir-texto' '1200,1100'
    $x = (Pedir '/atencion/contenido' @{ 'HX-Request' = 'true' }).Texto
    Comprobar 'la portada de atencion tambien lo avisa, una vez' (([regex]::Matches($x, 'Dijo ')).Count -eq 1)

    $x = (Pedir '/mi-dia').Texto
    Comprobar 'mi dia: los tres, con sus totales y lo que quedo a medias' ($x -match 'Encargos <strong>3</strong>' -and $x -match 'Archivos <strong>1</strong>' -and
        $x -match 'Commits <strong>1</strong>' -and $x -match 'A medias <strong>1</strong>' -and $x -match 'fallando: construir\.cmd') $x
    Comprobar 'mi dia: el HTML de la peticion sale escapado' ($x.Contains('&lt;b&gt;ya') -and -not $x.Contains('<b>ya'))
    $ayer = (Get-Date).AddDays(-1).ToString('yyyy-MM-dd')
    Comprobar 'mi dia: ayer no hay nada, y la semana que acaba hoy lo tiene' ((Pedir "/mi-dia?fecha=$ayer").Texto.Contains('class="vacio"') -and
        (Pedir '/mi-dia?dias=7').Texto -match 'Encargos <strong>3</strong>')
    Comprobar 'mi dia: una fecha mala o futura es hoy' ((Pedir '/mi-dia?fecha=nada').Texto -match 'Encargos <strong>3</strong>' -and
        (Pedir '/mi-dia?fecha=2999-01-01').Texto -match 'Encargos <strong>3</strong>')
    $r = Pedir '/mi-dia/exportar'
    $s = (Pedir '/mi-dia/exportar?solo=hecho').Texto
    Comprobar 'el Markdown se descarga y lleva las dudas' ($r.Cabeceras['Content-Disposition'] -match 'mi-dia-.*\.md' -and $r.Texto.Contains('fallando') -and $r.Texto.Contains('No se vio')) $r.Texto
    Comprobar 'solo lo hecho: el commit si, los fallos no' ($s.Contains('Cambia Uno') -and -not $s.Contains('fallando') -and -not $s.Contains('No se vio')) $s

    $x = (Pedir '/fallos-repetidos').Texto
    Comprobar 'el mismo error en dos sesiones, con lo que vino despues' ($x -match "E2003 Undeclared identifier: (&#39;|')TCosa(&#39;|')</code>" -and
        $x -match '<td>2</td><td>2</td>' -and $x.Contains('Edit Uno.pas')) $x
    Comprobar 'filtrado por otro trabajo, nada' ((Pedir '/fallos-repetidos?trabajo=otro').Texto.Contains('class="vacio"'))
    $x = (Pedir '/archivos-conflictivos').Texto
    Comprobar 'el archivo de los tres encargos, que volvio a fallar' ($x -match 'Uno\.pas</a></td><td>repo</td><td class="error">1</td><td>3</td><td>2</td>') $x

    $id = [regex]::Match($x, '/archivo/ver\?id=(\d+)').Groups[1].Value
    $x = (Pedir "/archivo/ver?id=$id").Texto
    Comprobar 'el visor lleva lo que necesita para pedir el motivo' ($x.Contains("data-archivo=""$id""") -and $x.Contains('/estaticos/visor.js') -and
        $x.Contains('action="/archivo/linea"') -and (Pedir '/estaticos/visor.js').Codigo -eq 200)
    $h = @{ 'HX-Request' = 'true' }
    $x = (Pedir "/archivo/linea?id=$id&linea=1" $h).Texto
    Comprobar 'linea 1: el commit de antes de los encargos' ($x.Contains('Primero') -and -not $x.Contains('/encargo?id=') -and $x -notmatch '<html') $x
    $x = (Pedir "/archivo/linea?id=$id&linea=5" $h).Texto
    Comprobar 'linea 5: el commit del primer encargo, y su peticion' ($x.Contains('Cambia Uno') -and $x.Contains('Este encargo') -and $x.Contains('/encargo?id=1')) $x
    $x = (Pedir "/archivo/linea?id=$id&linea=6" $h).Texto
    Comprobar 'linea 6: sin commit, salen los dos que la dejaron asi' ($x.Contains('/encargo?id=2') -and $x.Contains('/encargo?id=3') -and -not $x.Contains('/encargo?id=1')) $x
    Comprobar 'una linea que no existe no rompe nada, y suelta es una pagina' ((Pedir "/archivo/linea?id=$id&linea=999" $h).Texto.Contains('class="aviso"') -and
        (Pedir "/archivo/linea?id=$id&linea=5").Texto -match '<html')
    Comprobar 'un archivo que no existe da 404' ((Pedir '/archivo/linea?id=999999&linea=1').Codigo -eq 404)
    Comprobar 'las tres paginas estan en Herramientas' (-not (@('/mi-dia', '/fallos-repetidos', '/archivos-conflictivos') | Where-Object { -not (Pedir '/herramientas').Texto.Contains("href=""$_""") }))

    Foto 'atencion' '/atencion' '1200,1000'; Foto 'bitacora' '/bitacora' '1200,1100'
    Foto 'dia' '/mi-dia' '1200,700'; Foto 'dia-movil' '/mi-dia' '500,900'; Foto 'fallos' '/fallos-repetidos' '1200,600'
    Foto 'archivos' '/archivos-conflictivos' '1200,600'; Foto 'encargo' '/encargo?id=2' '1200,1100'; Foto 'linea' "/archivo/linea?id=$id&linea=6" '1200,500'
    if ($Capturas) {
        # Edge no puede pulsar desde la linea de ordenes: una copia del guion se pulsa sola.
        $js = Join-Path $base 'copia\estaticos\visor.js'
        if (Test-Path $js) {
            $antes = [IO.File]::ReadAllText($js)
            [IO.File]::WriteAllText($js, $antes + "`nwindow.addEventListener('load', function () { document.querySelector('#L5 .num').click(); document.querySelector('#L6 .num').click(); });")
            Foto 'visor' "/archivo/ver?id=$id" '1200,700'
        } else { Write-Host 'Sin captura del visor: la copia no tiene sus propios estaticos.' }
    }
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    Get-ChildItem -LiteralPath $base -Recurse -Force -File -ErrorAction SilentlyContinue | ForEach-Object { $_.Attributes = 'Normal' }
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fallos -gt 0) { Write-Host "$fallos comprobacion(es) fallaron."; exit 1 }
Write-Host 'Todo correcto.'
