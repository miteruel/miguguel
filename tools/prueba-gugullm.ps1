# Copyright: Antonio Alcazar Ruiz 2026
# Prueba de extremo a extremo de GuGu-LLM con DOS MiGuguel aislados en este equipo, emparejados por HTTP de verdad.
# Compila un MiGuguel aparte (o usa -Exe), levanta dos copias con puertos y bases propios, y recorre el flujo de una persona
# en el panel y el de una IA por MCP: crear sesion y ver la clave, unirse, enviar y entregar a la pareja, tokens, una entrega
# que falla y se reintenta (llegan desordenados), y la auditoria de los dos lados. No toca el MiGuguel que tengas en marcha.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\prueba-gugullm.ps1 [-Puerto 8201] [-Exe ruta\MiGuguel.exe] [-Cifrado]
# -Cifrado: los dos con GuguLlmCifrado=1 (nivel 2). Comprueba ademas que el sobre se guarda cifrado (ni el texto ni su resumen
# quedan en la base del emisor) y que el receptor lo lee en claro en su panel y por MCP.
# Sale con 0 si todo pasa y con 1 si algo falla. El script es solo ASCII a proposito (Windows PowerShell 5.1 lee mal UTF-8 sin BOM).
param(
    [int]$Puerto = 8201,
    [string]$Exe = '',
    [string]$Raiz = (Split-Path -Parent $PSScriptRoot),
    [switch]$Cifrado
)

$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-gugullm-' + [Guid]::NewGuid().ToString('N'))
$puertoA = $Puerto
$puertoB = $Puerto + 10
$fallos = New-Object System.Collections.Generic.List[string]
$procesos = @{}

function Comprobar([bool]$condicion, [string]$texto) {
    if ($condicion) { Write-Host "  ok     $texto" } else { Write-Host "  FALLA  $texto" -ForegroundColor Red; $fallos.Add($texto) }
}

function Preparar($carpeta, $puerto, $nombre) {
    foreach ($c in @('sqlite3.dll', 'plantillas', 'estaticos')) {
        Copy-Item -Recurse -Force -LiteralPath (Join-Path $Raiz $c) -Destination $carpeta
    }
    $ini = "[General]`r`nPuerto=$puerto`r`nGuguPuerto=$($puerto + 1)`r`nNombreGugu=$nombre`r`nRutaBaseDatos=datos\prueba.db`r`n" +
        "RutaSQLite=sqlite3.dll`r`nBandeja=0`r`nSemanticaActiva=0`r`nTrazado=0`r`nGuguLlm=1`r`nGuguLlmClaveEnMcp=0`r`n" +
        $(if ($Cifrado) { "GuguLlmCifrado=1`r`n" } else { '' })
    [IO.File]::WriteAllText((Join-Path $carpeta 'MiGuguel.ini'), $ini, $utf8)
}

function Arrancar($nombre, $carpeta, $puerto) {
    $info = New-Object Diagnostics.ProcessStartInfo
    $info.FileName = Join-Path $carpeta 'MiGuguel.exe'
    $info.WorkingDirectory = $carpeta
    $info.UseShellExecute = $false
    $info.RedirectStandardInput = $true
    $info.CreateNoWindow = $true
    $p = [Diagnostics.Process]::Start($info)
    $procesos[$nombre] = $p
    for ($i = 0; $i -lt 60; $i++) {
        Start-Sleep -Milliseconds 500
        try { $null = Invoke-WebRequest -Uri "http://127.0.0.1:$puerto/trabajos" -UseBasicParsing -TimeoutSec 5; return }
        catch { }
    }
    throw "MiGuguel $nombre no responde en el puerto $puerto"
}

function Parar($nombre) {
    $p = $procesos[$nombre]
    if ($null -eq $p) { return }
    try { $p.StandardInput.Close(); if (-not $p.WaitForExit(8000)) { $p.Kill() } } catch { }
    $procesos.Remove($nombre)
}

# Una persona en el panel: POST con el Origin del propio panel (la regla anti-CSRF lo exige).
function Panel($puerto, $ruta, $campos) {
    $h = @{ Origin = "http://127.0.0.1:$puerto" }
    return (Invoke-WebRequest -Uri "http://127.0.0.1:$puerto$ruta" -Method Post -UseBasicParsing -Headers $h -Body $campos).Content
}
function Pagina($puerto, $ruta) {
    return (Invoke-WebRequest -Uri "http://127.0.0.1:$puerto$ruta" -UseBasicParsing).Content
}

# Una IA por MCP.
function Herramienta($puerto, $nombre, $argumentos) {
    $cuerpo = @{ jsonrpc = '2.0'; id = 1; method = 'tools/call'; params = @{ name = $nombre; arguments = $argumentos } } |
        ConvertTo-Json -Depth 8 -Compress
    $r = Invoke-RestMethod -Uri "http://127.0.0.1:$puerto/mcp" -Method Post -ContentType 'application/json; charset=utf-8' `
        -Body ([Text.Encoding]::UTF8.GetBytes($cuerpo))
    $texto = $r.result.content[0].text
    if ($r.result.isError) { return "[ERROR] $texto" }
    return $texto
}

try {
    New-Item -ItemType Directory -Force -Path $base | Out-Null
    $carpetaA = Join-Path $base 'a'
    $carpetaB = Join-Path $base 'b'
    New-Item -ItemType Directory -Force -Path $carpetaA | Out-Null
    if ($Exe -eq '') {
        Write-Host 'Compilando un MiGuguel aparte...'
        & (Join-Path $Raiz 'construir.cmd') $carpetaA | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'No compila.' }
    } else {
        Copy-Item -LiteralPath $Exe -Destination (Join-Path $carpetaA 'MiGuguel.exe')
    }
    Copy-Item -Recurse -Force $carpetaA $carpetaB
    Preparar $carpetaA $puertoA 'a'
    Preparar $carpetaB $puertoB 'b'
    Arrancar 'a' $carpetaA $puertoA
    Arrancar 'b' $carpetaB $puertoB

    Write-Host '1. Emparejar a con b'
    $html = Panel $puertoB '/parejas/codigo' @{}
    $codigo = [regex]::Match($html, 'codigo-gugu">([^<]+)<').Groups[1].Value
    $r = Panel $puertoA '/parejas/nueva' @{ url = "http://127.0.0.1:$($puertoB + 1)"; codigo = $codigo }
    Comprobar ($r -match 'Emparejado') 'emparejados'

    Write-Host '2. Una persona crea la sesion en el panel de a y ve la clave'
    $r = Panel $puertoA '/sobres-gugu/crear' @{ yo = 'claude'; con = 'codex'; titulo = 'prueba' }
    $id = [regex]::Match($r, 'ses_[0-9a-f]{32}').Value
    $clave = [regex]::Match($r, '<code>([0-9a-f]{64})</code>').Groups[1].Value
    Comprobar ($id -ne '' -and $clave.Length -eq 64) 'el panel muestra el id y la clave'

    Write-Host '3. Otra persona se une en el panel de b con el id y la clave'
    $r = Panel $puertoB '/sobres-gugu/unirse' @{ id = $id; clave = $clave; yo = 'codex'; con = 'claude'; titulo = 'prueba' }
    Comprobar ($r -match [regex]::Escape($id)) 'b tiene la sesion'
    $huellaA = [regex]::Match((Pagina $puertoA "/sobres-gugu/sesion?id=$id"), 'sha256:[0-9a-f]{16}').Value
    $huellaB = [regex]::Match((Pagina $puertoB "/sobres-gugu/sesion?id=$id"), 'sha256:[0-9a-f]{16}').Value
    Comprobar ($huellaA -ne '' -and $huellaA -eq $huellaB) 'las dos huellas coinciden'

    Write-Host '4. La clave no sale por MCP'
    $s = Herramienta $puertoA 'gugu_abrir_sesion' @{ yo = 'claude'; con = 'codex' }
    $token = [regex]::Match($s, 'token de .{1,8}claude.{1,8}: ([0-9a-f]{64})').Groups[1].Value
    $idMcp = [regex]::Match($s, 'ses_[0-9a-f]{32}').Value
    $secretos = @([regex]::Matches($s, '[0-9a-f]{64}') | ForEach-Object { $_.Value } | Select-Object -Unique)
    Comprobar ($secretos.Count -eq 1 -and $secretos[0] -eq $token) 'en la respuesta solo hay un secreto de 64 caracteres: el token, no la clave'
    Comprobar ($s -notmatch 'clave: ') 'no hay linea clave:'
    Comprobar ($token.Length -eq 64) 'el creador por MCP recibe su token'
    $j = Herramienta $puertoB 'gugu_abrir_sesion' @{ yo = 'codex'; con = 'claude'; id = $idMcp; clave = $clave }
    Comprobar ($j -match 'ERROR' -and $j -match 'GuguLlmClaveEnMcp') 'unirse con la clave por MCP se niega'

    Write-Host '5. Enviar de a a b y entregarlo'
    $texto = 'hola desde a: ni' + [char]0xF1 + 'o ' + [char]0xBF + 'que tal? ' + [char]0x20AC
    $r = Panel $puertoA '/sobres-gugu/enviar' @{ id = $id; de = 'claude'; intencion = 'QUERY'; texto = $texto; pareja = 'b' }
    Comprobar ($r -match 'entregado a b') 'enviado y entregado a b'
    $paginaB = Pagina $puertoB "/sobres-gugu/sesion?id=$id"
    Comprobar ($paginaB.Contains($texto)) 'b lo ve en su panel, con acentos y euro'
    $m = Herramienta $puertoB 'gugu_recibir_sobres' @{ sesion = $id; yo = 'codex' }
    Comprobar ($m.Contains($texto)) 'una IA en b lo lee por MCP'
    if ($Cifrado) {
        # Lo guardado en a: el JSON del sobre enviado y su resumen. Python lee la base (sqlite3 de su biblioteca estandar).
        $consulta = Join-Path $base 'consulta.py'
        [IO.File]::WriteAllText($consulta, "import sqlite3, sys`nc = sqlite3.connect(sys.argv[1])`n" +
            "for j, r in c.execute(""SELECT sobre_json, resumen FROM gugu_sobres WHERE sentido = 'enviado'""):`n" +
            "    print(('CIFRADO' if 'AES-256-GCM' in j else 'CLARO') + ('|TEXTO' if 'hola desde a' in j else '') + '|' + r)`n", $utf8)
        $filas = @(& python -I $consulta (Join-Path $base 'a\datos\prueba.db'))
        Comprobar ($filas.Count -ge 1 -and ($filas | Where-Object { $_ -notmatch '^CIFRADO\|\(cifrado' }).Count -eq 0) "en a el sobre se guarda cifrado y su resumen no lleva el texto ($($filas -join ' / '))"
    }
    $buzon = Herramienta $puertoB 'leer_buzon' @{ name = 'codex' }
    Comprobar ($buzon -match 'gugu-llm') 'b dejo un aviso en el buzon de codex'

    Write-Host '6. Tokens por parte'
    $r = Panel $puertoB '/sobres-gugu/token' @{ id = $id; parte = 'codex' }
    $tokenCodex = [regex]::Match($r, '<code>([0-9a-f]{64})</code>').Groups[1].Value
    Comprobar ($tokenCodex.Length -eq 64) 'el panel emite el token de codex'
    $m = Herramienta $puertoB 'gugu_recibir_sobres' @{ sesion = $id; yo = 'codex' }
    Comprobar ($m -match 'ERROR' -and $m -match 'tiene token') 'sin token, codex ya no puede leer'
    $m = Herramienta $puertoB 'gugu_recibir_sobres' @{ sesion = $id; yo = 'codex'; token = $tokenCodex }
    Comprobar ($m -notmatch 'ERROR') 'con su token si'
    $e = Herramienta $puertoB 'gugu_enviar_sobre' @{ sesion = $id; de = 'codex'; a = 'claude'; texto = 'respuesta'; pareja = 'a'; token = 'x' }
    Comprobar ($e -match 'ERROR') 'con un token equivocado no envia'
    $e = Herramienta $puertoB 'gugu_enviar_sobre' @{ sesion = $id; de = 'codex'; a = 'claude'; texto = 'respuesta'; pareja = 'a'; token = $tokenCodex }
    Comprobar ($e -match 'Entregado') 'con su token envia y entrega a a'
    $m = Herramienta $puertoA 'gugu_recibir_sobres' @{ sesion = $id; yo = 'claude' }
    Comprobar ($m.Contains('respuesta')) 'a lo recibe'

    Write-Host '7. Una entrega que falla y se reintenta: llegan desordenados'
    Parar 'b'
    $r = Panel $puertoA '/sobres-gugu/enviar' @{ id = $id; de = 'claude'; intencion = 'QUERY'; texto = 'primero (b apagado)'; pareja = 'b' }
    Comprobar ($r -match 'NO se pudo entregar') 'con b apagado la entrega falla y lo dice'
    Arrancar 'b' $carpetaB $puertoB
    $r = Panel $puertoA '/sobres-gugu/enviar' @{ id = $id; de = 'claude'; intencion = 'QUERY'; texto = 'segundo'; pareja = 'b' }
    Comprobar ($r -match 'entregado a b') 'el siguiente si llega'
    # El sobre atrasado es el que se envio con b apagado: el de menor secuencia sin entrega.
    $auditoria = Herramienta $puertoA 'gugu_auditoria' @{ limit = 50; formato = 'ndjson' }
    $enviados = @($auditoria -split "`n" | Where-Object { $_ -match '"evento":"enviado"' } | ForEach-Object { $_ | ConvertFrom-Json })
    $entregados = @($auditoria -split "`n" | Where-Object { $_ -match '"evento":"entregado"' } | ForEach-Object { ($_ | ConvertFrom-Json).sobreId })
    $atrasado = $enviados | Where-Object { $entregados -notcontains $_.sobreId } | Select-Object -First 1
    Comprobar ($null -ne $atrasado) 'hay un sobre enviado sin entregar'
    $r = Herramienta $puertoA 'gugu_entregar_sobre' @{ id = $atrasado.sobreId; pareja = 'b'; token = $token }
    Comprobar ($r -match 'entregado' -and $r -notmatch 'ERROR') 'se reintenta con gugu_entregar_sobre y esta vez entra (desordenado)'
    $r = Herramienta $puertoA 'gugu_entregar_sobre' @{ id = $atrasado.sobreId; pareja = 'b'; token = $token }
    Comprobar ($r -notmatch 'ERROR') 'reentregarlo otra vez cuenta como entregado (b ya lo tenia)'
    $s = Herramienta $puertoB 'gugu_sesiones' @{}
    Comprobar ($s -notmatch 'faltan') 'en b no falta ninguno'
    $paginaB = Pagina $puertoB "/sobres-gugu/sesion?id=$id"
    Comprobar ($paginaB.Contains('primero (b apagado)') -and $paginaB.Contains('segundo')) 'b tiene los dos'

    Write-Host '8. Auditoria de los dos lados'
    foreach ($par in @(@('a', $puertoA), @('b', $puertoB))) {
        $auditoriaJson = (Invoke-WebRequest -Uri "http://127.0.0.1:$($par[1])/auditoria-gugu/exportar?formato=json" -UseBasicParsing).Content
        $objeto = $auditoriaJson | ConvertFrom-Json
        Comprobar ($objeto.cadenaIntegra -eq $true -and $objeto.registros.Count -gt 5) "la cadena de $($par[0]) esta integra ($($objeto.registros.Count) registros)"
    }
    $nd = Invoke-WebRequest -Uri "http://127.0.0.1:$puertoA/auditoria-gugu/exportar?formato=ndjson" -UseBasicParsing
    $lineas = @([Text.Encoding]::UTF8.GetString($nd.Content) -split "`n" | Where-Object { $_ })
    Comprobar ($lineas.Count -gt 5 -and (($lineas[0] | ConvertFrom-Json).id -eq 1)) 'el NDJSON sale en orden cronologico'
    Comprobar ((Pagina $puertoA '/auditoria-gugu') -match 'ntegra') 'la pagina de auditoria dice que esta integra'
}
catch {
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    $fallos.Add($_.Exception.Message)
}
finally {
    foreach ($n in @($procesos.Keys)) { Parar $n }
    Start-Sleep -Milliseconds 300
    try { Remove-Item -Recurse -Force $base -ErrorAction SilentlyContinue } catch { }
}

if ($fallos.Count -eq 0) {
    Write-Host 'GuGu-LLM extremo a extremo: todo correcto.' -ForegroundColor Green
    exit 0
}
Write-Host "GuGu-LLM extremo a extremo: $($fallos.Count) fallo(s)." -ForegroundColor Red
exit 1
