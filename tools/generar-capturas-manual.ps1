# Copyright: Antonio Alcazar Ruiz 2026
# Hace las capturas de docs\MANUAL_PANTALLA.md (estaticos\manual\pantallas\*.png) sobre una copia aislada, con el proyecto de
# demostración «Tienda» del libro (docs\libro\demo) en un repositorio git temporal y unos encargos inventados que manda el hook
# de verdad. Nunca toca el servidor del 8080 ni sus datos.
# Trabaja en <unidad>:\miguguel-manual-tmp, para que en las capturas salgan rutas cortas y no la carpeta del usuario. Si esa
# carpeta ya existe, no sigue: no borra nada que no haya creado.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\generar-capturas-manual.ps1 -Ejecutable <MiGuguel.exe>
#      [-Puerto 8211] [-Salida <carpeta>] [-Solo inicio,estado]
param([string]$Ejecutable = '', [int]$Puerto = 8211, [string]$Salida = '', [string[]]$Solo = @())
$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $raiz 'MiGuguel.exe' }
if (-not $Salida) { $Salida = Join-Path $raiz 'estaticos\manual\pantallas' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$url = "http://127.0.0.1:$Puerto"
$utf8 = New-Object System.Text.UTF8Encoding($false)
$base = Join-Path ([IO.Path]::GetPathRoot($raiz)) 'miguguel-manual-tmp'
if (Test-Path -LiteralPath $base) { throw "Ya existe $base. Mira qué es y quítala tú." }
$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") |
    Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $edge) { throw 'No hay Edge.' }
$repo = Join-Path $base 'Tienda'
$redondeo = Join-Path $repo 'src\Redondeo.pas'
$clientes = Join-Path $repo 'src\Clientes.pas'
$copia = $null

# Nombre del archivo, ruta de la página y alto de la ventana.
$paginas = @(
    @('inicio', '/', 700), @('trabajos', '/trabajos', 700), @('buscar_vacia', '/buscar', 900),
    @('buscar_resultados', '/buscar?q=Redondear', 1000), @('dependencias', '/dependencias', 900),
    @('dependencias_detalle', '/dependencias?unidad=Pedidos', 1000), @('duplicados', '/duplicados', 700),
    @('analisis', '/analisis', 1000), @('herramientas', '/herramientas', 1300), @('estado', '/estado', 1300),
    @('manual', '/manual', 900), @('notas', '/notas', 700), @('pendientes', '/pendientes', 800), @('explorar', '/explorar', 700),
    @('copias', '/copias', 900), @('muertas', '/muertas', 900), @('salud', '/salud', 900), @('cambios', '/cambios', 800),
    @('proyectos', '/proyectos', 800), @('calibracion', '/calibracion', 800), @('swagger', '/estaticos/swagger/index.html', 1000),
    @('procesos', '/procesos', 700), @('atencion', '/atencion', 1000), @('mi_dia', '/mi-dia', 900), @('encargos', '/encargos', 900),
    @('encargo', '/encargo?id=1', 1100), @('deshacer', '/encargo/deshacer?id=1', 800), @('bitacora', '/bitacora', 900),
    @('buscar_todo', '/buscar-todo?q=redondeo', 1000), @('asistente', '/asistente', 1000), @('recetas', '/recetas', 800),
    @('mis_reglas', '/mis-reglas', 800), @('registrar_agentes', '/registrar-agentes?trabajo=tienda', 900))

function Hook([string]$Script, [hashtable]$Datos) {
    $Datos.session_id = 'demo'; $Datos.cwd = $repo
    $archivo = Join-Path $base 'evento.json'
    [IO.File]::WriteAllText($archivo, ($Datos | ConvertTo-Json -Depth 5), $utf8)
    & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot $Script) -Url $url -Entrada $archivo | Out-Null
}
function Pedir([string]$Id, [string]$Texto) { Hook 'hook-encargo.ps1' @{ hook_event_name = 'UserPromptSubmit'; prompt_id = $Id; prompt = $Texto } }
function Acabar([string]$Id, [string]$Texto) { Hook 'hook-encargo.ps1' @{ hook_event_name = 'Stop'; prompt_id = $Id; last_assistant_message = $Texto } }
function Orden([string]$Texto, [string]$Que, [string]$Sale, [switch]$Falla) {
    $d = @{ hook_event_name = 'PostToolUse'; tool_name = 'Bash'; tool_input = @{ command = $Texto; description = $Que } }
    if ($Falla) { $d.hook_event_name = 'PostToolUseFailure'; $d.error = $Sale } else { $d.tool_response = @{ stdout = $Sale; stderr = ''; interrupted = $false } }
    Hook 'hook-bitacora.ps1' $d
}
function Editado([string]$Ruta) { Hook 'hook-bitacora.ps1' @{ hook_event_name = 'PostToolUse'; tool_name = 'Edit'; tool_input = @{ file_path = $Ruta }; tool_response = @{} } }
function Cambiar([string]$Ruta, [string]$De, [string]$A) {
    $t = [IO.File]::ReadAllText($Ruta, $utf8)
    if (-not $t.Contains($De)) { throw "No está «$De» en $Ruta" }
    [IO.File]::WriteAllText($Ruta, $t.Replace($De, $A), $utf8)
}
function Confirmar([string]$Mensaje) {
    & git -C $repo add .
    & git -C $repo -c user.name=Ejemplo -c user.email=ejemplo@example.invalid commit -q -m $Mensaje
}

try {
    $origen = Join-Path $raiz 'docs\libro\demo\Tienda'
    foreach ($f in Get-ChildItem $origen -Recurse -File -Filter '*.demo') {
        $destino = Join-Path $repo ($f.FullName.Substring($origen.Length + 1) -replace '\.demo$', '')
        New-Item -ItemType Directory -Force -Path (Split-Path $destino) | Out-Null
        Copy-Item -LiteralPath $f.FullName -Destination $destino
    }
    & git -C $repo init -q
    & git -C $repo config core.autocrlf false
    Confirmar 'La tienda, como estaba'

    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'MiGuguel') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @(
        'EncargosTrabajos=tienda', 'EncargosFotosDias=30', "CopiaDiariaCarpeta=$base\copias", 'Idioma=es')
    # El panel lee los manuales de docs\ junto al programa.
    Copy-Item -Recurse -LiteralPath (Join-Path $raiz 'docs') -Destination $copia.Carpeta
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre tienda -Raiz $repo -Extensiones 'pas,dpr,dfm'

    Pedir 'p1' 'Redondear tiene que redondear siempre hacia arriba en el medio céntimo.'
    Cambiar $redondeo 'Result := RoundTo(AValor, -ADecimales);' 'Result := SimpleRoundTo(AValor, -ADecimales);'
    Editado $redondeo
    Orden 'cmd /c probar.cmd' 'Pasa las pruebas' "Tests Found : 12`nTests Failed : 1`nPruebasPedidos.TotalConDescuento: esperaba 10,01 y salió 10,00" -Falla
    Orden 'cmd /c probar.cmd' 'Pasa las pruebas otra vez' "Tests Found : 12`nTests Passed : 12"
    Acabar 'p1' 'He cambiado el redondeo a SimpleRoundTo. Las pruebas pasan.'
    Confirmar 'Redondeo: el medio céntimo sube'

    Pedir 'p2' 'Documenta la unidad de clientes.'
    Cambiar $clientes 'interface' "// Clientes de la tienda y sus datos de contacto.`r`n// TODO: comprobar que el correo es válido.`r`ninterface"
    Editado $clientes
    Orden 'cmd /c construir.cmd' 'Compila' 'Clientes.pas(12): E2003 Undeclared identifier: TClienteVip' -Falla
    Acabar 'p2' 'He documentado la unidad. ¿Quieres que documente también Pedidos?'

    $null = Llamar-Mcp -Copia $copia -Herramienta 'anotar' -Argumentos @{ root = 'tienda'; ruta = 'src\Pedidos.pas'; simbolo = 'AnadirLinea'
        texto = 'Demasiada sangría: dividir en dos rutinas cuando se toque.'; etiquetas = 'refactor, pendiente' }
    $null = Llamar-Mcp -Copia $copia -Herramienta 'registrar_decision' -Argumentos @{ path = $redondeo; text = 'Se redondea a dos decimales por una norma contable.' }
    $null = Llamar-Mcp -Copia $copia -Herramienta 'reindexar_trabajo' -Argumentos @{ root = 'tienda'; confirmar = '1' }
    Esperar-TrabajoEnCopia -Copia $copia -Nombre tienda

    New-Item -ItemType Directory -Force -Path $Salida | Out-Null
    $fallos = 0
    $elegidas = @($paginas | Where-Object { $Solo.Count -eq 0 -or $Solo -contains $_[0] })
    # De cuatro en cuatro, cada una con su perfil de Edge: con el mismo perfil, la segunda no hace nada.
    for ($i = 0; $i -lt $elegidas.Count; $i += 4) {
        $tanda = @($elegidas[$i..([Math]::Min($i + 3, $elegidas.Count - 1))])
        $procesos = foreach ($p in $tanda) {
            $png = Join-Path $Salida ($p[0] + '.png')
            if (Test-Path -LiteralPath $png) { Remove-Item -LiteralPath $png }
            Start-Process -FilePath $edge -PassThru -WindowStyle Hidden -ArgumentList @('--headless=new', '--disable-gpu', '--hide-scrollbars',
                '--no-first-run', "--user-data-dir=$base\edge-$($p[0])", '--virtual-time-budget=6000', "--window-size=1280,$($p[2])", "--screenshot=$png", ($url + $p[1]))
        }
        foreach ($q in $procesos) { if (-not $q.WaitForExit(60000)) { $q.Kill() } }
        foreach ($p in $tanda) {
            if (Test-Path -LiteralPath (Join-Path $Salida ($p[0] + '.png'))) { Write-Host "OK    $($p[0]).png" } else { $fallos++; Write-Host "FALLO $($p[0]).png" }
        }
    }
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    if (Test-Path -LiteralPath $base) { Remove-Item -Recurse -Force -LiteralPath $base -ErrorAction SilentlyContinue }
}
if ($fallos) { exit 1 }
