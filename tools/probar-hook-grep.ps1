# Copyright: Antonio Alcazar Ruiz 2026
# Prueba en vivo de tools\hook-grep.ps1 sobre una copia aislada (puerto 8162 por defecto; nunca el 8080).
# Monta un proyecto minimo en una carpeta temporal nueva: uno.pas (TFormUno.BotonPulsado y CalcularTotal), uno.dfm en
# formato binario (TPF0) con OnClick = BotonPulsado, y dos.pas, que llama a "calculartotal" en minusculas. Lo indexa en
# la copia y pasa al hook lo que Grep habria devuelto (las lineas con el nombre escrito igual, sin los binarios):
#  - BotonPulsado: debe avisar del .dfm binario.
#  - CalcularTotal: debe avisar de dos.pas, escrito con otras mayusculas.
#  - CalcularTotal con glob *.dfm: debe decir que dos.pas queda fuera del filtro.
#  - Usar (solo declaraciones) y una expresion regular: debe callarse.
# Sale con 0 si todo sale como se espera y con 1 si no. Deja la copia parada y borra la carpeta temporal.
# Uso: powershell -NoProfile -ExecutionPolicy Bypass -File tools\probar-hook-grep.ps1 [-Ejecutable <MiGuguel.exe>] [-Puerto 8162]
# El ejecutable por defecto es el MiGuguel.exe del proyecto: solo se copia, el servidor en marcha no se toca.
# El script es solo ASCII a proposito: Windows PowerShell 5.1 lee mal el UTF-8 sin BOM.
param(
    [string]$Ejecutable = '',
    [int]$Puerto = 8162
)
$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
if (-not $Ejecutable) { $Ejecutable = Join-Path $raiz 'MiGuguel.exe' }
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')

$base = Join-Path ([IO.Path]::GetTempPath()) ('miguguel-hook-grep-' + [guid]::NewGuid().ToString('N').Substring(0, 8))
$proyecto = Join-Path $base 'proyecto'
New-Item -ItemType Directory -Force -Path $proyecto | Out-Null
$sinBom = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText((Join-Path $proyecto 'uno.pas'), (@(
    'unit uno;', '', 'interface', '', 'uses Classes, Controls, Forms, StdCtrls;', '', 'type',
    '  TFormUno = class(TForm)', '    Boton: TButton;', '    procedure BotonPulsado(Sender: TObject);', '  end;', '',
    'function CalcularTotal(A, B: Integer): Integer;', '', 'implementation', '', '{$R *.dfm}', '',
    'procedure TFormUno.BotonPulsado(Sender: TObject);', 'begin', 'end;', '',
    'function CalcularTotal(A, B: Integer): Integer;', 'begin', '  Result := A + B;', 'end;', '', 'end.') -join "`r`n"), $sinBom)
[IO.File]::WriteAllText((Join-Path $proyecto 'dos.pas'), (@(
    'unit dos;', '', 'interface', '', 'procedure Usar;', '', 'implementation', '', 'uses uno;', '',
    'procedure Usar;', 'begin', '  calculartotal(1, 2);', 'end;', '', 'end.') -join "`r`n"), $sinBom)
# .dfm binario: TPF0, clase y nombre (ShortString), propiedades (nombre, tipo de valor, valor) acabadas en 0, hijos y 0.
function Corta([string]$s) { $b = [Text.Encoding]::ASCII.GetBytes($s); return ,([byte[]](@([byte]$b.Length) + $b)) }
$dfm = New-Object System.Collections.Generic.List[byte]
$dfm.AddRange([Text.Encoding]::ASCII.GetBytes('TPF0'))
foreach ($parte in @((Corta 'TFormUno'), (Corta 'FormUno'), (Corta 'Caption'), [byte[]]@(6), (Corta 'Uno'), [byte[]]@(0),
        (Corta 'TButton'), (Corta 'Boton'), (Corta 'OnClick'), [byte[]]@(7), (Corta 'BotonPulsado'), [byte[]]@(0, 0, 0))) {
    $dfm.AddRange([byte[]]$parte)
}
[IO.File]::WriteAllBytes((Join-Path $proyecto 'uno.dfm'), $dfm.ToArray())

# Lo que Grep habria devuelto: lineas "ruta:linea:texto" con el nombre escrito igual, sin los binarios.
function Salida-Grep([string]$Nombre, [string]$Glob) {
    $lineas = @()
    foreach ($f in Get-ChildItem -LiteralPath $proyecto -File) {
        if ($Glob -and $f.Name -notlike $Glob) { continue }
        if ([IO.File]::ReadAllBytes($f.FullName) -contains 0) { continue }
        $n = 0
        foreach ($l in [IO.File]::ReadAllLines($f.FullName)) {
            $n++
            if ($l -cmatch ('\b' + $Nombre + '\b')) { $lineas += "$($f.FullName):$($n):$l" }
        }
    }
    return ($lineas -join "`n")
}

$fallos = 0
$hook = Join-Path $PSScriptRoot 'hook-grep.ps1'
function Probar([string]$Caso, [string]$Patron, [string]$Glob, [string]$Esperado) {
    $entrada = @{ session_id = 'probar-hook-grep-' + [guid]::NewGuid().ToString('N'); cwd = $proyecto; tool_name = 'Grep'
        tool_input = @{ pattern = $Patron; output_mode = 'content' }
        tool_response = @{ mode = 'content'; content = (Salida-Grep ($Patron -replace '\\b', '') $Glob) } }
    if ($Glob) { $entrada.tool_input.glob = $Glob }
    $archivo = Join-Path $base 'entrada.json'
    [IO.File]::WriteAllText($archivo, ($entrada | ConvertTo-Json -Depth 5), $sinBom)
    $salida = (& powershell -NoProfile -ExecutionPolicy Bypass -File $hook -Url "http://127.0.0.1:$Puerto/mcp" -Entrada $archivo) -join "`n"
    $texto = if ($salida.Trim()) { ($salida | ConvertFrom-Json).hookSpecificOutput.additionalContext } else { '' }
    $bien = if ($Esperado) { $texto -like "*$Esperado*" } else { $texto -eq '' }
    Write-Host ("{0} {1}" -f $(if ($bien) { 'ok   ' } else { 'FALLA' }), $Caso)
    if (-not $bien) { Write-Host "      esperado: $(if ($Esperado) { $Esperado } else { '(nada)' })`n      obtenido: $texto"; $script:fallos++ }
}

$copia = $null
try {
    $copia = Iniciar-CopiaEnVivo -Carpeta (Join-Path $base 'copia') -Ejecutable $Ejecutable -Puerto $Puerto
    Nuevo-TrabajoEnCopia -Copia $copia -Nombre hookgrep -Raiz $proyecto -Extensiones 'pas,dfm' | Out-Null
    Probar 'formulario binario' 'BotonPulsado' '' 'formulario binario: Grep no lo lee'
    Probar 'otras mayusculas' '\bCalcularTotal\b' '' 'escrito con otras mayusculas'
    Probar 'fuera del filtro' 'CalcularTotal' '*.dfm' 'fuera del filtro de la busqueda'
    Probar 'solo declaraciones: callado' 'Usar' '' ''
    Probar 'expresion regular: callado' 'Calcular.*Total' '' ''
} finally {
    if ($copia) { Parar-CopiaEnVivo -Copia $copia }
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fallos -gt 0) { Write-Host "$fallos caso(s) fallan."; exit 1 }
Write-Host 'Todos los casos salen como se espera.'
exit 0
