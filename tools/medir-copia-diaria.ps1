# Copyright: Antonio Alcazar Ruiz 2026
# Mide la copia diaria en una copia aislada (puerto 8213; nunca el 8080) con src\ y tests\ de este repositorio indexados y
# datos inventados: cuanto ocupa el zip frente a la base, cuanto tarda, cuanto recuperarlo y cuanto rehacer el indice.
# Es tambien un ensayo de recuperacion: comprueba que lo guardado vuelve. Sale con 1 si no. Dos minutos.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\medir-copia-diaria.ps1 -Ejecutable <MiGuguel.exe> [-Veces 5]
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param([string]$Ejecutable = '', [int]$Puerto = 8213, [int]$Veces = 5, [int]$Anotaciones = 200)
$ErrorActionPreference = 'Stop'
$proyecto = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $proyecto 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
$url = "http://127.0.0.1:$Puerto"
$base = Join-Path ([IO.Path]::GetTempPath()) ('mg-medir-copia-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
$destino = Join-Path $base 'destino'; $codigo = Join-Path $base 'codigo'
function Enviar([string]$Ruta, [string]$Cuerpo) {
    $r = Invoke-WebRequest -Uri "$url$Ruta" -Method Post -Body $Cuerpo -ContentType 'application/x-www-form-urlencoded' -UseBasicParsing -TimeoutSec 170
    return [Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
}
function Segundos([scriptblock]$Que) { return (Measure-Command $Que).TotalSeconds }
function Tamano([string]$Ruta) { return (Get-ChildItem -Path "$Ruta*" -File | Measure-Object Length -Sum).Sum }
function Indexar([string]$Nombre) {
    # Cada cuarto de segundo: Esperar-TrabajoEnCopia mira cada dos.
    for ($i = 0; $i -lt 640; $i++) {
        if ((Llamar-Mcp -Copia $copia -Herramienta 'estado_indice' -Argumentos @{ root = $Nombre }) -match "- ${Nombre}: terminado") { return }
        Start-Sleep -Milliseconds 250
    }
    throw 'El indexado no termina.'
}
$copia = $null; $mal = 0
try {
    $null = New-Item -ItemType Directory $base, $codigo
    Copy-Item (Join-Path $proyecto 'src'), (Join-Path $proyecto 'tests') $codigo -Recurse
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'a') -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni @("CopiaDiariaCarpeta=$destino")
    $t = Segundos { Nuevo-TrabajoEnCopia -Copia $copia -Nombre 'propio' -Raiz $codigo -SinEsperar | Out-Null; Indexar 'propio' }
    '{0:N1} s en indexar {1} archivos .pas' -f $t, @(Get-ChildItem $codigo -Recurse -Filter *.pas).Count
    foreach ($i in 1..$Anotaciones) {
        $null = Llamar-Mcp -Copia $copia -Herramienta 'registrar_accion' -Argumentos @{ root = 'propio'; tipo = 'nota'; resultado = 'ok'
            resumen = "Anotacion inventada $i"; detalle = "Por que se hizo el cambio $i, contado en una frase de prueba con algo de texto: $([Guid]::NewGuid())" }
    }
    $null = Enviar '/recetas/guardar' ('id=0&version=0&nombre=Centinela&descripcion=&definicion=' + [uri]::EscapeDataString('{"pasos":[{"herramienta":"estado_indice"}]}'))
    $tiempos = @(foreach ($i in 1..$Veces) { Segundos { $null = Enviar '/copias/diaria' 'x=1' }; Start-Sleep -Milliseconds 1100 }) | Sort-Object
    $zip = Get-ChildItem $destino -Filter *.zip | Sort-Object Name | Select-Object -Last 1
    $db = Get-ChildItem (Join-Path $base 'a\datos') -Filter *.db | Sort-Object Length | Select-Object -Last 1
    '{0:N0} KB la base (con su -wal), {1:N0} KB el zip' -f ((Tamano $db.FullName) / 1KB), ($zip.Length / 1KB)
    '{0:N2} s la copia (mediana de {1}; de {2:N2} a {3:N2})' -f $tiempos[[int][Math]::Floor($Veces / 2)], $Veces, $tiempos[0], $tiempos[-1]
    $null = Enviar '/recetas/borrar' 'id=1'
    '{0:N2} s en recuperarla en una base nueva' -f (Segundos { $null = Enviar '/copias/diaria/recuperar' "nombre=$($zip.Name)&base=vuelta" })
    '{0:N2} s en cambiar a ella' -f (Segundos { $null = Enviar '/bases/cambiar' 'clave=datos%5Cbases%5Cvuelta.db' })
    $t = Segundos { $null = Llamar-Mcp -Copia $copia -Herramienta 'reindexar_trabajo' -Argumentos @{ root = 'propio' }; Indexar 'propio' }
    '{0:N1} s en rehacer el indice' -f $t
    $recetas = (Invoke-WebRequest "$url/recetas" -UseBasicParsing).Content
    $bitacora = Llamar-Mcp -Copia $copia -Herramienta 'bitacora' -Argumentos @{ root = 'propio'; texto = 'inventada' }
    $usos = Llamar-Mcp -Copia $copia -Herramienta 'find_usages' -Argumentos @{ root = 'propio'; name = 'TPlantillas' }
    foreach ($x in @(@('la receta borrada ha vuelto', $recetas.Contains('Centinela')), @('las anotaciones estan', $bitacora.Contains('Anotacion inventada')), @('el indice responde', $usos.Contains('archivos usan')))) {
        if ($x[1]) { "OK    $($x[0])" } else { $mal++; "FALLO $($x[0])" }
    }
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
exit [int]($mal -gt 0)
