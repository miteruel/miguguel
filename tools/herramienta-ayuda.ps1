# Copyright: Antonio Alcazar Ruiz 2026
# Ayudas para añadir una herramienta MCP al módulo Revision de MiGuguel sin equivocarse en las ediciones repetidas: cambia texto
# conservando BOM y finales de línea (falla si el texto a cambiar no aparece exactamente una vez), registra unidades en
# MiGuguel.dpr, MiGuguel.dproj y tests\MiGuguel.Tests.dpr, cablea la herramienta (función, registro, despacho y ficha) y compila.
# Complementa a tools\nueva-herramienta-mcp.ps1 (que crea el esqueleto en el módulo Calidad) y a tools\editar-pas.ps1.
#
# Uso (se carga con un punto, no se ejecuta):
#   . tools\herramienta-ayuda.ps1
#   Normalizar "$Raiz\src\Busqueda\MiGuguel.Busqueda.Algo.pas"       # BOM y CRLF a un archivo nuevo
#   RegistrarUnidad 'Algo'                                          # en MiGuguel.dpr y MiGuguel.dproj
#   RegistrarPrueba 'Algo'                                          # en tests\MiGuguel.Tests.dpr
#   RegistrarEnRevision -Funcion HerramientaAlgo -Nombre algo -Handler $texto -Registro $texto -Ficha $texto -Unidades @('MiGuguel.Busqueda.Algo')
#   Construir                                                       # los dos perfiles y las pruebas, solo lo que importa
#
# Cuidado con PowerShell: en @(a, b + c) el + une arrays ((a, b) + c). Pasa los textos ya construidos, como hacen estas funciones.

$script:Raiz = Split-Path -Parent $PSScriptRoot
# Las compilaciones de Construir van a una carpeta aparte, para no tocar el MiGuguel.exe que esté en marcha.
$script:Salida = Join-Path $script:Raiz 'dcu\ayuda-herramienta'

function Cambiar([string]$Ruta, [string]$Viejo, [string]$Nuevo) {
    $bytes = [System.IO.File]::ReadAllBytes($Ruta)
    $bom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
    $t = [System.IO.File]::ReadAllText($Ruta, [System.Text.Encoding]::UTF8).TrimStart([char]0xFEFF)
    $nl = if ($t.Contains("`r`n")) { "`r`n" } else { "`n" }
    $v = $Viejo.Replace("`r`n", "`n").Replace("`n", $nl)
    $n = $Nuevo.Replace("`r`n", "`n").Replace("`n", $nl)
    $veces = ([regex]::Matches($t, [regex]::Escape($v))).Count
    if ($veces -ne 1) { throw "El texto aparece $veces veces en $(Split-Path $Ruta -Leaf): $($v.Substring(0, [Math]::Min(70, $v.Length)))" }
    $t = $t.Replace($v, $n)
    [System.IO.File]::WriteAllText($Ruta, $t, (New-Object System.Text.UTF8Encoding($bom)))
}

function Normalizar([string]$Ruta) {
    $t = [System.IO.File]::ReadAllText($Ruta, [System.Text.Encoding]::UTF8).TrimStart([char]0xFEFF)
    [System.IO.File]::WriteAllText($Ruta, $t.Replace("`r`n", "`n").Replace("`n", "`r`n"), (New-Object System.Text.UTF8Encoding($true)))
}

function RegistrarUnidad([string]$Nombre, [string]$Capa = 'Busqueda') {
    $ref = 'MiGuguel.Busqueda.FalsosPositivos'
    $nueva = "MiGuguel.$Capa.$Nombre in 'src\$Capa\MiGuguel.$Capa.$Nombre.pas',"
    Cambiar "$Raiz\MiGuguel.dpr" "$ref in 'src" ($nueva + "`n  $ref in 'src")
    $anclaProj = '<DCCReference Include="src\Busqueda\MiGuguel.Busqueda.FalsosPositivos.pas"/>'
    $nuevaProj = "<DCCReference Include=`"src\$Capa\MiGuguel.$Capa.$Nombre.pas`"/>"
    Cambiar "$Raiz\MiGuguel.dproj" $anclaProj ($nuevaProj + "`n        " + $anclaProj)
}

function RegistrarPrueba([string]$Nombre) {
    $ref = "MiGuguel.Tests.FalsosPositivos in 'MiGuguel.Tests.FalsosPositivos.pas',"
    $nueva = "MiGuguel.Tests.$Nombre in 'MiGuguel.Tests.$Nombre.pas',"
    Cambiar "$Raiz\tests\MiGuguel.Tests.dpr" $ref ($nueva + "`n  " + $ref)
}

function RegistrarEnRevision([string]$Funcion, [string]$Nombre, [string]$Handler, [string]$Registro, [string]$Ficha, [string[]]$Unidades) {
    $rev = "$Raiz\src\Web\MiGuguel.Web.Mcp.Revision.pas"
    $anclaF = 'function HerramientaGlosario(AArgumentos: TJSONObject): TJSONObject;'
    Cambiar $rev $anclaF ($Handler.TrimEnd() + "`n`n" + $anclaF)
    $anclaR = "  ALista.AddElement(Herramienta('glosario',"
    Cambiar $rev $anclaR ($Registro.TrimEnd() + "`n" + $anclaR)
    $anclaD = "  else if ANombre = 'glosario' then"
    Cambiar $rev $anclaD ("  else if ANombre = '$Nombre' then`n    Result := $Funcion(AArgumentos)`n" + $anclaD)
    foreach ($u in $Unidades) {
        $anclaU = '  MiGuguel.Busqueda.Buscador,'
        Cambiar $rev $anclaU ("  $u,`n" + $anclaU)
    }
    $herr = "$Raiz\src\Nucleo\MiGuguel.Nucleo.Herramientas.pas"
    $anclaFi = "  Ficha('glosario', 'revision', [],"
    Cambiar $herr $anclaFi ($Ficha.TrimEnd() + "`n" + $anclaFi)
}

function Construir([switch]$SoloPruebas) {
    Set-Location $Raiz
    if (-not $SoloPruebas) {
        '--- completo'; powershell -NoProfile -ExecutionPolicy Bypass -File tools\resumen-compilacion.ps1 -Carpeta "$Salida\completo" 2>&1 | Select-Object -Last 6
        '--- basico'; powershell -NoProfile -ExecutionPolicy Bypass -File tools\resumen-compilacion.ps1 -Carpeta "$Salida\basico" -Perfil basico 2>&1 | Select-Object -Last 4
    }
    '--- pruebas'; powershell -NoProfile -ExecutionPolicy Bypass -File tools\resumen-compilacion.ps1 -Probar 2>&1 | Select-Object -Last 14
}