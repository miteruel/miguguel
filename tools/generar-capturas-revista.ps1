# Copyright: Antonio Alcazar Ruiz 2026
# Capturas de la revista Lupa (numeros 14 a 20) sobre una copia aislada (puerto 8214; nunca el 8080), con un proyecto inventado:
#  - historia.png: "Como se llego aqui" de una unidad con commits de 2004 a 2019;
#  - hallazgos.png: /hallazgos con el triaje por detector, tras marcar cinco avisos;
#  - reglas.png: /reglas-arquitectura con una capa que sube; semantica.png y parecidos.png: el mapa de src\Nucleo y un archivo;
#  - bitacora.png: /bitacora con lo que dice un agente y lo que vio el hook, y auditoria.txt con lo que da auditoria_mcp.
# Para la copia y borra lo temporal al acabar. ASCII a proposito: PowerShell 5.1 lee mal el UTF-8 sin BOM.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\generar-capturas-revista.ps1 -Salida <carpeta>
param([Parameter(Mandatory = $true)][string]$Salida, [string]$Ejecutable = '', [int]$Puerto = 8214)
$ErrorActionPreference = 'Stop'
$proyecto = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $proyecto 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$base = Join-Path $env:TEMP ('miguguel-revista-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$repo = Join-Path $base 'almacen'
$utf8 = New-Object Text.UTF8Encoding($true)
$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") |
    Where-Object { Test-Path $_ } | Select-Object -First 1
New-Item -ItemType Directory -Force -Path $repo, $Salida | Out-Null
$copia = $null

function Guardar([string]$Nombre, [string]$Texto, [string]$Mensaje, [string]$Fecha) {
    [IO.File]::WriteAllText((Join-Path $repo $Nombre), $Texto, $utf8)
    $env:GIT_AUTHOR_DATE = $Fecha; $env:GIT_COMMITTER_DATE = $Fecha
    & git -C $repo add .
    & git -C $repo -c user.name=Ejemplo -c user.email=ejemplo@example.invalid commit -q -m $Mensaje
    Remove-Item Env:GIT_AUTHOR_DATE, Env:GIT_COMMITTER_DATE
}
function Unidad([string]$Extra, [int]$Vacios) {
    $t = "unit Tarifas;`r`n`r`ninterface`r`n`r`nuses`r`n  System.SysUtils, System.Math, System.Classes;`r`n`r`nfunction Precio(const A: string): Double;`r`n"
    $t += "`r`nimplementation`r`n`r`nfunction Precio(const A: string): Double;`r`nbegin`r`n  Result := StrToFloatDef(A, 0);`r`n$Extra" + "end;`r`n"
    for ($i = 1; $i -le $Vacios; $i++) {
        $t += "`r`nprocedure Cargar$i;`r`nbegin`r`n  try`r`n    Precio('$i');`r`n  except`r`n  end;`r`nend;`r`n"
    }
    return $t + "`r`nend.`r`n"
}
function Captura([string]$Nombre, [string]$Ruta, [int]$Alto) {
    $png = Join-Path $Salida "$Nombre.png"
    Start-Process -FilePath $edge -Wait -ArgumentList @('--headless', '--disable-gpu', '--hide-scrollbars', '--no-first-run',
        "--user-data-dir=$base\edge-$Nombre", '--virtual-time-budget=6000', "--window-size=1280,$Alto", "--screenshot=$png",
        "http://127.0.0.1:$Puerto$Ruta")
    if (Test-Path $png) { "OK    $Nombre" } else { "FALLO $Nombre" }
}

try {
    & git -C $repo init -q
    & git -C $repo config core.autocrlf false
    Guardar 'Tarifas.pas' (Unidad '' 0) 'Tarifas: primera version' '2004-03-12T10:00:00'
    Guardar 'Tarifas.pas' (Unidad "  Result := Result * 1.16;`r`n" 0) 'IVA al 16' '2004-11-02T10:00:00'
    Guardar 'Tarifas.pas' (Unidad "  Result := Result * 1.18;`r`n" 0) 'IVA al 18, y no tocar hasta enero' '2010-07-01T10:00:00'
    Guardar 'Tarifas.pas' (Unidad "  Result := Result * 1.21;`r`n" 3) 'IVA al 21. Cliente del puerto: ver correo' '2012-09-01T10:00:00'
    Guardar 'Tarifas.pas' (Unidad "  Result := RoundTo(Result * 1.21, -2);`r`n" 6) 'Redondeo, que faltaba un centimo' '2019-05-20T10:00:00'

    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'MiGuguel') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @('Idioma=es')
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre almacen -Raiz $repo -Extensiones 'pas'
    $r = Llamar-Mcp -Copia $copia -Herramienta 'analizar_hallazgos' -Argumentos @{ root = 'almacen'; modo = 'estatico' }
    "$r" | Out-Host
    $lista = "$(Llamar-Mcp -Copia $copia -Herramienta 'hallazgos' -Argumentos @{ root = 'almacen'; unidad = 'Tarifas' })"
    $lista | Out-Host
    $ids = @([regex]::Matches($lista, '#(\d+)') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique)
    $k = 0
    foreach ($id in ($ids | Select-Object -First 5)) {
        $estado = if ($k -lt 2) { 'confirmado' } else { 'falso_positivo' }
        $null = Llamar-Mcp -Copia $copia -Herramienta 'marcar_hallazgo' -Argumentos @{ id = $id; estado = $estado }
        $k++
    }
    Captura 'hallazgos' '/hallazgos?trabajo=1' 1100
    Captura 'historia' '/archivo/historia?id=1' 800

    # Numero 16: el hook de verdad ve fallar unas pruebas y pasar una compilacion; el agente dice que todo va bien.
    $n = 0
    foreach ($e in @(@{ hook_event_name = 'PostToolUse'; tool_name = 'Edit'; tool_input = @{ file_path = (Join-Path $repo 'Tarifas.pas') }; tool_response = @{} },
        @{ hook_event_name = 'PostToolUseFailure'; tool_name = 'Bash'; tool_input = @{ command = 'cmd /c probar.cmd'; description = 'Pasa las pruebas' }; error = 'Tests Failed : 2' })) {
        $n++; $e.session_id = 'ejemplo-1'; $e.cwd = $repo
        $archivo = Join-Path $base "evento-$n.json"
        [IO.File]::WriteAllText($archivo, ($e | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding($false)))
        $null = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'hook-bitacora.ps1') -Url "http://127.0.0.1:$Puerto" -Entrada $archivo
    }
    $null = Llamar-Mcp -Copia $copia -Herramienta 'registrar_accion' -Argumentos @{ tipo = 'prueba'; resultado = 'ok'; resumen = 'Pasan todas las pruebas'; root = 'almacen' }
    $null = Llamar-Mcp -Copia $copia -Herramienta 'search_code' -Argumentos @{ query = 'RoundTo'; root = 'almacen' }
    Captura 'bitacora' '/bitacora' 1000
    [IO.File]::WriteAllText((Join-Path $Salida 'auditoria.txt'), "$(Llamar-Mcp -Copia $copia -Herramienta 'auditoria_mcp' -Argumentos @{ limite = '6' })", $utf8)

    # Numeros 18 y 20: una tienda con capas y una regla rota, y el mapa del nucleo de MiGuguel.
    $tienda = Join-Path $base 'tienda'
    New-Item -ItemType Directory -Force -Path $tienda | Out-Null
    function Pas([string]$Nombre, [string]$Usa, [string]$Cuerpo, [string]$Interfaz = '') {
        $u = if ($Usa) { "uses`r`n  $Usa;`r`n`r`n" } else { '' }
        [IO.File]::WriteAllText((Join-Path $tienda "$Nombre.pas"), "unit $Nombre;`r`n`r`ninterface`r`n`r`n$u$Interfaz`r`nimplementation`r`n`r`n$Cuerpo`r`nend.`r`n", $utf8)
    }
    $total = "function {0}(const APrecio, AIva: Currency; AUnidades: SmallInt): Currency;"
    $cuerpo = "`r`nbegin`r`n  Result := APrecio * AUnidades;`r`n  Result := Result + Result * AIva / 100;`r`nend;`r`n"
    Pas 'Tienda.Nucleo.Precios' '' (($total -f 'TotalConIva') + $cuerpo) ($total -f 'TotalConIva')
    Pas 'Tienda.Datos.Facturas' '' (($total -f 'ImporteFactura') + $cuerpo) ($total -f 'ImporteFactura')
    Pas 'Tienda.Datos.Pedidos' 'Tienda.Nucleo.Precios, Tienda.Web.Carrito' "procedure GuardarPedido;`r`nbegin`r`n  VaciarCarrito;`r`nend;`r`n" 'procedure GuardarPedido;'
    Pas 'Tienda.Datos.Clientes' '' "function BuscarCliente(ANumero: SmallInt): string;`r`nbegin`r`n  Result := '';`r`nend;`r`n" 'function BuscarCliente(ANumero: SmallInt): string;'
    Pas 'Tienda.Web.Carrito' '' "procedure VaciarCarrito;`r`nbegin`r`nend;`r`n" 'procedure VaciarCarrito;'
    Pas 'Tienda.Web.Pagina' 'Tienda.Web.Carrito, Tienda.Datos.Pedidos, Tienda.Datos.Clientes' "procedure Pintar;`r`nbegin`r`n  GuardarPedido;`r`n  BuscarCliente(1);`r`n  VaciarCarrito;`r`nend;`r`n" 'procedure Pintar;'
    [IO.File]::WriteAllText((Join-Path $tienda 'reglas-arquitectura.txt'), "# Los datos no saben nada de la web`r`nDatos -> Web`r`n# El nucleo no usa nada de encima`r`nNucleo -> Datos`r`nNucleo -> Web`r`n", $utf8)
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre tienda -Raiz $tienda -Extensiones 'pas'
    Captura 'reglas' '/reglas-arquitectura?trabajo=2' 900
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre nucleo -Raiz (Join-Path $proyecto 'src\Nucleo') -Extensiones 'pas'
    Captura 'semantica' '/semantica?trabajo=3' 1500
    $mapa = (Invoke-WebRequest -UseBasicParsing "http://127.0.0.1:$Puerto/semantica?trabajo=3").Content
    $enlace = [regex]::Match($mapa, 'href="(/semantica\?[^"]*archivo=[^"]*)"[^>]*>[^<]*Recetas')
    if ($enlace.Success) { Captura 'parecidos' ($enlace.Groups[1].Value -replace '&amp;', '&') 1500 } else { 'FALLO parecidos: sin enlace' }
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    Start-Sleep -Milliseconds 500
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
