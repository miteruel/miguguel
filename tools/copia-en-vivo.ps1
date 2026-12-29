# Copyright: Antonio Alcazar Ruiz 2026
# Funciones para probar una herramienta MCP en vivo sobre una copia aislada de MiGuguel: ejecutable, base de datos, puerto y
# carpeta propios. Nunca toca el servidor del usuario (8080) ni su base de datos, y rechaza cualquier carpeta que no sea nueva.
#
# Uso (se carga con un punto, no se ejecuta):
#   . tools\copia-en-vivo.ps1
#   $copia = Iniciar-CopiaEnVivo -Carpeta "$env:TEMP\mi-copia" -Ejecutable "<carpeta de salida>\MiGuguel.exe" -Puerto 8095
#   Nuevo-TrabajoEnCopia -Copia $copia -Nombre prueba -Raiz "<carpeta con código>"
#   Llamar-Mcp -Copia $copia -Herramienta verificar_afirmacion -Argumentos @{ root = 'prueba'; afirmacion = 'A llama a B' }
#   Parar-CopiaEnVivo -Copia $copia
#
# Con una raíz grande, no esperar a que indexe y recuperar la copia en otra llamada (otro proceso de PowerShell):
#   Nuevo-TrabajoEnCopia -Copia $copia -Nombre grande -Raiz "<carpeta>" -SinEsperar
#   ...más tarde...
#   . tools\copia-en-vivo.ps1
#   $copia = Abrir-CopiaEnVivo -Carpeta "$env:TEMP\mi-copia"     # lee copia.json, que deja Iniciar-CopiaEnVivo
#   Esperar-TrabajoEnCopia -Copia $copia -Nombre grande -SegundosDeEspera 900
#
# Notas aprendidas al hacerlo a mano:
# - El ejecutable busca plantillas\ y estaticos\ junto a él: se copian de la raíz del proyecto, igual que sqlite3.dll y vec0.dll.
# - Con Bandeja=0 el servidor lee la entrada estándar: si llega a fin de fichero se para solo. El lanzador la mantiene abierta
#   con «ping -t». Al parar solo se matan ese proceso y el ping que cuelga de su lanzador, nunca otros.
# - dar de alta un trabajo por el formulario no lo indexa: hace falta reindexar_trabajo, y esperar a que termine.
# - Los detectores estáticos de hallazgos no corren al indexar: se lanzan con analizar_hallazgos modo=estatico.
# - El alta sin visible=1 deja el trabajo oculto, y la búsqueda no mira los trabajos ocultos: Nuevo-TrabajoEnCopia lo envía.
# - Si el puerto o la carpeta ya existen, se corta en vez de mezclarse con otra copia.

$script:RaizProyecto = Split-Path -Parent $PSScriptRoot

function Iniciar-CopiaEnVivo {
    param(
        [Parameter(Mandatory = $true)][string]$Carpeta,
        [Parameter(Mandatory = $true)][string]$Ejecutable,
        [int]$Puerto = 8095,
        # Nombres de trabajo en los que las herramientas que lanzan procesos (compilar_unidad, pruebas_de...) pueden actuar.
        [string]$ComprobacionTrabajos = '',
        # Líneas más para el MiGuguel.ini de la copia, por ejemplo @('McpRegistro=1').
        [string[]]$ExtraIni = @(),
        [int]$SegundosDeEspera = 60
    )
    if ($Puerto -eq 8080) { throw 'El puerto 8080 es el del servidor del usuario: usa otro.' }
    if (Test-Path -LiteralPath $Carpeta) { throw "La carpeta ya existe: $Carpeta (usa una nueva)." }
    if (-not (Test-Path -LiteralPath $Ejecutable)) { throw "No existe el ejecutable: $Ejecutable" }
    $carpetaCompleta = [System.IO.Path]::GetFullPath($Carpeta)
    if ($carpetaCompleta.TrimEnd('\') -eq $script:RaizProyecto.TrimEnd('\')) { throw 'La copia no puede ser la raíz del proyecto.' }
    try {
        $r = Invoke-WebRequest -Uri "http://127.0.0.1:$Puerto/estado" -UseBasicParsing -TimeoutSec 3
        throw "El puerto $Puerto ya responde: elige otro."
    } catch [System.Net.WebException] { }

    New-Item -ItemType Directory -Path $carpetaCompleta, (Join-Path $carpetaCompleta 'datos'), (Join-Path $carpetaCompleta 'codigo') | Out-Null
    Copy-Item -LiteralPath $Ejecutable -Destination $carpetaCompleta
    Copy-Item -LiteralPath (Join-Path $script:RaizProyecto 'sqlite3.dll'), (Join-Path $script:RaizProyecto 'vec0.dll') -Destination $carpetaCompleta
    Copy-Item -Recurse -LiteralPath (Join-Path $script:RaizProyecto 'plantillas'), (Join-Path $script:RaizProyecto 'estaticos'), (Join-Path $script:RaizProyecto 'idioma') -Destination $carpetaCompleta
    # Las líneas de ExtraIni mandan sobre las de por defecto (una clave repetida: gana la primera del archivo).
    $porDefecto = @(('Puerto=' + $Puerto), 'GuguPuerto=0', 'Bandeja=0', "RutaBaseDatos=$carpetaCompleta\datos\copia.db", 'SemanticaActiva=0', 'BuzonTokens=0', "ComprobacionTrabajos=$ComprobacionTrabajos",
        # Los proyectos de TuGuguel, dentro de la copia (sin esto, tuguguel_crear escribía en E:\proyectos-tuguguel).
        "TuGuguelCarpeta=$carpetaCompleta\tuguguel")
    $clavesExtra = @($ExtraIni | ForEach-Object { ($_ -split '=', 2)[0].Trim().ToLower() })
    $lineas = @($porDefecto | Where-Object { $clavesExtra -notcontains (($_ -split '=', 2)[0].Trim().ToLower()) }) + @($ExtraIni)
    $ini = "[General]`r`n" + (($lineas | ForEach-Object { $_ + "`r`n" }) -join '')
    [System.IO.File]::WriteAllText((Join-Path $carpetaCompleta 'MiGuguel.ini'), $ini, (New-Object System.Text.UTF8Encoding($false)))
    $lanzador = Join-Path $carpetaCompleta 'lanzar.cmd'
    [System.IO.File]::WriteAllText($lanzador, "@ping -t 127.0.0.1 > NUL | `"%~dp0MiGuguel.exe`"`r`n", [System.Text.Encoding]::ASCII)
    Start-Process -FilePath cmd.exe -ArgumentList '/c', "`"$lanzador`"" -WorkingDirectory $carpetaCompleta -WindowStyle Hidden

    $listo = $false
    for ($i = 0; $i -lt ($SegundosDeEspera / 2) -and -not $listo; $i++) {
        Start-Sleep -Seconds 2
        try { $listo = ((Invoke-WebRequest -Uri "http://127.0.0.1:$Puerto/estado" -UseBasicParsing -TimeoutSec 5).StatusCode -eq 200) } catch { }
    }
    $copia = [pscustomobject]@{ Carpeta = $carpetaCompleta; Puerto = $Puerto; Codigo = (Join-Path $carpetaCompleta 'codigo') }
    if (-not $listo) {
        Parar-CopiaEnVivo -Copia $copia
        throw "La copia no respondió en $SegundosDeEspera s."
    }
    # Estado de la copia en su carpeta, para recuperarla desde otra llamada con Abrir-CopiaEnVivo.
    $json = $copia | ConvertTo-Json
    [System.IO.File]::WriteAllText((Join-Path $carpetaCompleta 'copia.json'), $json, (New-Object System.Text.UTF8Encoding($false)))
    return $copia
}

# Recupera una copia ya en marcha a partir de su carpeta (el copia.json que escribe Iniciar-CopiaEnVivo) y comprueba que responde.
function Abrir-CopiaEnVivo {
    param([Parameter(Mandatory = $true)][string]$Carpeta)
    $ruta = Join-Path ([System.IO.Path]::GetFullPath($Carpeta)) 'copia.json'
    if (-not (Test-Path -LiteralPath $ruta)) { throw "No hay copia.json en ${Carpeta}: no es una copia de Iniciar-CopiaEnVivo." }
    $copia = [System.IO.File]::ReadAllText($ruta) | ConvertFrom-Json
    if ($copia.Puerto -eq 8080) { throw 'copia.json apunta al puerto 8080, el del servidor del usuario.' }
    try { $null = Invoke-WebRequest -Uri "http://127.0.0.1:$($copia.Puerto)/estado" -UseBasicParsing -TimeoutSec 10 }
    catch { throw "La copia de $Carpeta no responde en el puerto $($copia.Puerto). Párala con Parar-CopiaEnVivo -Copia (Abrir-CopiaEnVivo no vale): borra la carpeta a mano si hace falta." }
    return $copia
}

function Llamar-Mcp {
    param(
        [Parameter(Mandatory = $true)]$Copia,
        [Parameter(Mandatory = $true)][string]$Herramienta,
        [hashtable]$Argumentos = @{}
    )
    $cuerpo = @{ jsonrpc = '2.0'; id = 1; method = 'tools/call'; params = @{ name = $Herramienta; arguments = $Argumentos } } | ConvertTo-Json -Depth 8
    $r = Invoke-RestMethod -Uri "http://127.0.0.1:$($Copia.Puerto)/mcp" -Method Post -Body ([System.Text.Encoding]::UTF8.GetBytes($cuerpo)) -ContentType 'application/json' -TimeoutSec 180
    if ($r.error) { return "ERROR MCP: $($r.error.message)" }
    return $r.result.content[0].text
}

function Nuevo-TrabajoEnCopia {
    param(
        [Parameter(Mandatory = $true)]$Copia,
        [Parameter(Mandatory = $true)][string]$Nombre,
        [Parameter(Mandatory = $true)][string]$Raiz,
        [string]$Extensiones = 'pas',
        # Nombres de carpeta que no se indexan, separados por comas (por ejemplo vendor,dcu).
        [string]$Exclusiones = '',
        [int]$SegundosDeEspera = 90,
        # Da de alta y pide el indexado, pero no espera: para raíces grandes. Después, Esperar-TrabajoEnCopia.
        [switch]$SinEsperar
    )
    $cuerpo = 'nombre=' + [uri]::EscapeDataString($Nombre) + '&raiz=' + [uri]::EscapeDataString($Raiz) + '&extensiones=' + [uri]::EscapeDataString($Extensiones) + '&exclusiones=' + [uri]::EscapeDataString($Exclusiones) + '&tamano=1&tipo=&visible=1'
    $alta = Invoke-WebRequest -Uri "http://127.0.0.1:$($Copia.Puerto)/trabajos" -Method Post -Body $cuerpo -ContentType 'application/x-www-form-urlencoded' -UseBasicParsing -TimeoutSec 60
    if ($alta.StatusCode -ne 200) { throw "El alta devolvió HTTP $($alta.StatusCode)" }
    # El alta no indexa: se pide y se espera a que el trabajo quede terminado.
    $null = Llamar-Mcp -Copia $Copia -Herramienta 'reindexar_trabajo' -Argumentos @{ root = $Nombre; confirmar = '1' }
    if ($SinEsperar) { return }
    Esperar-TrabajoEnCopia -Copia $Copia -Nombre $Nombre -SegundosDeEspera $SegundosDeEspera
}

# Espera a que un trabajo de la copia quede indexado. Si no termina a tiempo, el error dice el último estado que vio.
function Esperar-TrabajoEnCopia {
    param(
        [Parameter(Mandatory = $true)]$Copia,
        [Parameter(Mandatory = $true)][string]$Nombre,
        [int]$SegundosDeEspera = 90
    )
    $estado = ''
    for ($i = 0; $i -lt ($SegundosDeEspera / 2); $i++) {
        Start-Sleep -Seconds 2
        $estado = Llamar-Mcp -Copia $Copia -Herramienta 'estado_indice' -Argumentos @{ root = $Nombre }
        if ($estado -match [regex]::Escape("- ${Nombre}: terminado")) { return }
    }
    $linea = @($estado -split "`n" | Where-Object { $_ -match [regex]::Escape("- ${Nombre}:") }) | Select-Object -First 1
    if (-not $linea) { $linea = '(estado_indice no lo nombra)' }
    throw "El trabajo $Nombre no terminó de indexarse en $SegundosDeEspera s. Último estado: $($linea.Trim()). La copia sigue en marcha: Esperar-TrabajoEnCopia otra vez o Parar-CopiaEnVivo."
}

function Parar-CopiaEnVivo {
    param([Parameter(Mandatory = $true)]$Copia, [switch]$ConservarCarpeta)
    $carpeta = $Copia.Carpeta
    $lanzador = Join-Path $carpeta 'lanzar.cmd'
    # El servidor de la copia, por su ruta; y el cmd que lo lanzó con el ping que cuelga de él.
    Get-Process -Name MiGuguel -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$carpeta*" } |
        ForEach-Object { Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue }
    $procesos = @(Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -and $_.CommandLine -like "*$lanzador*" })
    foreach ($p in $procesos) {
        Get-CimInstance Win32_Process -Filter "ParentProcessId=$($p.ProcessId)" | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
        Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
    }
    Start-Sleep -Seconds 2
    if (-not $ConservarCarpeta -and (Test-Path -LiteralPath $carpeta)) { Remove-Item -Recurse -Force -LiteralPath $carpeta -ErrorAction SilentlyContinue }
}