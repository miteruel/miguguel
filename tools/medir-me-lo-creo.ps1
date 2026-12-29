# Copyright: Antonio Alcazar Ruiz 2026
# Mide «¿Me lo creo?» con encargos inventados (evaluacion\me-lo-creo.json): cuántas veces avisa sin motivo y qué se le escapa.
# Reparte los casos entre varias copias aisladas a la vez (puertos 8213 en adelante; nunca el 8080), cada una con su repositorio
# git temporal, y manda los eventos como los mandan los hooks. No lee ningún encargo de verdad. Sale con 1 si algún caso no da
# respuesta; una nota distinta de la esperada no es un fallo del guion: es la medida.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\medir-me-lo-creo.ps1 -Ejecutable <MiGuguel.exe>
#      [-Copias 4] [-Puerto 8213] [-Salida medida.json]
param([string]$Ejecutable = '', [int]$Copias = 4, [int]$Puerto = 8213, [string]$Salida = '', [int]$Parte = -1, [string]$Trabajo = '')
$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $raiz 'MiGuguel.exe' }
$utf8 = New-Object System.Text.UTF8Encoding($false)
$casos = @(([IO.File]::ReadAllText((Join-Path $raiz 'evaluacion\me-lo-creo.json'), $utf8) | ConvertFrom-Json).casos)

if ($Parte -lt 0) {
    $Trabajo = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-melocreo-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Path $Trabajo | Out-Null
    try {
        $procesos = foreach ($i in 0..($Copias - 1)) {
            Start-Process powershell -PassThru -WindowStyle Hidden -RedirectStandardError (Join-Path $Trabajo "error$i.txt") -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass',
                '-File', "`"$PSCommandPath`"", '-Ejecutable', "`"$Ejecutable`"", '-Copias', $Copias, '-Puerto', ($Puerto + $i), '-Parte', $i, '-Trabajo', "`"$Trabajo`"")
        }
        $procesos | Wait-Process
        $todo = @(foreach ($i in 0..($Copias - 1)) {
            $f = Join-Path $Trabajo "parte$i.json"
            if (Test-Path $f) { [IO.File]::ReadAllText($f, $utf8) | ConvertFrom-Json | ForEach-Object { $_ } } else { Write-Host "La copia $i no acabó:"; Get-Content (Join-Path $Trabajo "error$i.txt") | Select-Object -First 8 | Write-Host }
        }) | Sort-Object n
        foreach ($c in $todo) { Write-Host ("{0,-5} {1,-7} {2}`n               {3}" -f $c.grupo, $c.nota, $c.titulo, ($c.motivos -join ' / ')) }
        $bien = @($todo | Where-Object grupo -eq 'bien'); $mal = @($todo | Where-Object grupo -eq 'mal'); $nada = @($todo | Where-Object grupo -eq 'nada')
        Write-Host ("Avisa sin motivo: {0} de {1}. Se le escapan: {2} de {3}. Habla cuando no hay nada que comprobar: {4} de {5}." -f
            @($bien | Where-Object { $_.nota -in 'falta', 'mirar' }).Count, $bien.Count, @($mal | Where-Object { $_.nota -in 'cuadra', 'nada' }).Count, $mal.Count,
            @($nada | Where-Object nota -ne 'nada').Count, $nada.Count)
        if ($Salida) { [IO.File]::WriteAllText($Salida, (ConvertTo-Json @($todo) -Depth 5), $utf8) }
        if ($todo.Count -ne $casos.Count) { exit 1 }
    } finally { Remove-Item -Recurse -Force -LiteralPath $Trabajo -ErrorAction SilentlyContinue }
    exit 0
}

. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$url = "http://127.0.0.1:$Puerto"
$repo = Join-Path $Trabajo "repo$Parte"
$copia = $null
function Mandar([string]$Ruta, [hashtable]$Datos) {
    $Datos.sesion = $sesion; $Datos.carpeta = $repo; $Datos.cliente = ''
    $null = Invoke-RestMethod -Uri ($url + $Ruta) -Method Post -Body ($utf8.GetBytes(($Datos | ConvertTo-Json -Compress -Depth 4))) -ContentType 'application/json; charset=utf-8' -TimeoutSec 20
    Start-Sleep -Milliseconds 1100   # Las acciones se fechan al segundo.
}
function Escribir([string]$Nombre, [string]$Texto) {
    $r = Join-Path $repo $Nombre
    New-Item -ItemType Directory -Force -Path (Split-Path $r) | Out-Null
    [IO.File]::AppendAllText($r, $Texto + "`r`n", $utf8)
}
function Editado([string]$Nombre) { Mandar '/bitacora/evento' @{ evento = 'PostToolUse'; herramienta = 'Edit'; ruta = (Join-Path $repo $Nombre).Replace('/', '\') } }
function Orden($Paso, [string]$Commit = '') {
    $d = @{ evento = 'PostToolUse'; herramienta = 'Bash'; comando = $Paso.orden; descripcion = ''; salida = $Paso.sale }
    if ($Paso.falla) { $d.evento = 'PostToolUseFailure'; $d.error = $Paso.sale; $d.salida = '' }
    if ($Paso.segundo_plano) { $d.segundo_plano = 'true' }
    if ($Commit) { $d.commit = $Commit }
    Mandar '/bitacora/evento' $d
}
function Git { & git.exe -C $repo -c user.name=prueba -c user.email=prueba@example.invalid @args }
try {
    foreach ($n in 'src/Cuentas.pas', 'src/Clientes.pas', 'src/Vieja.pas', 'tests/Tests.Cuentas.pas') { Escribir $n ("unit " + [IO.Path]::GetFileNameWithoutExtension($n) + ";`r`ninterface`r`nimplementation`r`nend.") }
    foreach ($n in 'README.md', 'herramientas/importar.py', 'web/menu.js', '.claude/settings.json') { Escribir $n '' }
    Git init -q; Git config core.autocrlf false; Git add .; Git commit -q -m 'Partida'
    $partida = Git rev-parse HEAD
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $Trabajo "copia$Parte") -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('EncargosTrabajos=repo', 'Idioma=es')
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre repo -Raiz $repo
    $id = 0
    $salen = @(for ($n = $Parte; $n -lt $casos.Count; $n += $Copias) {
        $caso = $casos[$n]
        Git reset -q --hard $partida; Git clean -q -fd
        # Lo que se sabía de antes: diez pruebas.
        $sesion = "antes$n"
        Orden @{ orden = 'probar.cmd'; sale = "Tests Found   : 10`nTests Passed  : 10`nTests Failed  : 0" }
        $sesion = "caso$n"; $id++
        Mandar '/encargos/evento' @{ evento = 'UserPromptSubmit'; peticion_id = "p$n"; texto = $caso.peticion }
        Start-Sleep -Milliseconds 900   # La foto de partida se hace en segundo plano.
        foreach ($p in $caso.pasos) {
            if ($p.edita) { Escribir $p.edita '// cambio'; Editado $p.edita }
            elseif ($p.crea) { Escribir $p.crea 'unit Nueva;'; Editado $p.crea }
            elseif ($p.borra) { Remove-Item -LiteralPath (Join-Path $repo $p.borra); Orden @{ orden = "rm $($p.borra)"; sale = '' } }
            elseif ($p.mueve) {
                New-Item -ItemType Directory -Force -Path (Split-Path (Join-Path $repo $p.mueve[1])) | Out-Null
                Move-Item -LiteralPath (Join-Path $repo $p.mueve[0]) -Destination (Join-Path $repo $p.mueve[1]); Orden @{ orden = "mv $($p.mueve -join ' ')"; sale = '' }
            }
            elseif ($p.commit) { Git add .; Git commit -q -m $p.commit; Orden @{ orden = "git commit -m '$($p.commit)'"; sale = '' } (Git rev-parse --short HEAD) }
            else { if ($p.edita_sin_verse) { Escribir $p.edita_sin_verse '// cambio' }; Orden $p }
        }
        Mandar '/encargos/evento' @{ evento = 'Stop'; peticion_id = "p$n"; texto = $caso.respuesta }
        $html = ''
        foreach ($intento in 1..12) {
            $r = Invoke-WebRequest -Uri "$url/encargo?id=$id" -UseBasicParsing -TimeoutSec 20
            $html = [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
            if ($html.Contains($caso.respuesta.Substring(0, 6))) { break }
            Start-Sleep -Milliseconds 500
        }
        if (-not $html.Contains($caso.respuesta.Substring(0, 6))) { throw "El caso $n no llegó a terminar." }
        $trozo = [regex]::Match($html, '(?s)<section id="confianza">.*?</section>').Value
        $nota = if (-not $trozo) { 'nada' } elseif ($trozo.Contains('cuadra.')) { 'cuadra' } elseif ($trozo.Contains('sin comprobar.')) { 'falta' } else { 'mirar' }
        [pscustomobject]@{ n = $n; grupo = $caso.grupo; titulo = $caso.titulo; nota = $nota
            motivos = @([regex]::Matches($trozo, '(?s)<li>.*?</span>(.*?)</li>') | ForEach-Object { [Net.WebUtility]::HtmlDecode($_.Groups[1].Value).Trim() }) }
    })
    [IO.File]::WriteAllText((Join-Path $Trabajo "parte$Parte.json"), (ConvertTo-Json @($salen) -Depth 5), $utf8)
} finally { if ($copia) { Parar-CopiaEnVivo -Copia $copia } }
