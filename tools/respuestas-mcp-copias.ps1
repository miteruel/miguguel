# Copyright: Antonio Alcazar Ruiz 2026
# Guarda las respuestas de las herramientas MCP de un ejecutable en español y en inglés, para traducirlas sin cambiar lo
# que dicen (fase 6 de docs\PLAN_MULTILINGUE.md). Para cada idioma levanta una copia aislada (puerto 8142, nunca el
# 8080), le da de alta un proyecto de ejemplo pequeño y siempre igual, y llama a tools\respuestas-mcp.py.
#
# Uso:  powershell -File tools\respuestas-mcp-copias.ps1 -Ejecutable <MiGuguel.exe> -Salida <carpeta> [-Nombre antes]
# Deja <carpeta>\<Nombre>-es.json y <Nombre>-en.json. Después, para comparar dos ejecutables:
#       python tools\respuestas-mcp.py --comparar <carpeta>\antes-es.json <carpeta>\despues-es.json
# En español deben salir iguales; en inglés, distintas solo en el texto traducido (y con el mismo código de error).
param(
    [Parameter(Mandatory = $true)][string]$Ejecutable,
    [Parameter(Mandatory = $true)][string]$Salida,
    [string]$Nombre = 'respuestas',
    [string[]]$Idiomas = @('es', 'en'),
    [int]$Puerto = 8142
)
$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'copia-en-vivo.ps1')
. (Join-Path $PSScriptRoot 'proyecto-ejemplo.ps1')
New-Item -ItemType Directory -Force $Salida | Out-Null
# Siempre con nueve cifras: la longitud de la ruta sale en algunos recuentos de caracteres.
$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ('respuestas-mcp-' + (Get-Random -Minimum 100000000 -Maximum 999999999))
New-Item -ItemType Directory $tmp | Out-Null

# El proyecto de ejemplo, siempre igual: tools\proyecto-ejemplo.ps1.
$ejemplo = Join-Path $tmp 'ej'
Nuevo-ProyectoEjemplo -Carpeta $ejemplo

try {
    foreach ($idioma in $Idiomas) {
        # Idioma=auto y la cabecera Accept-Language en cada petición: el camino de un cliente de verdad, que incluye el
        # hilo aparte de cada herramienta (McpTiempoMaximoSeg).
        $extra = @('Idioma=auto')
        $c = Iniciar-CopiaEnVivo -Carpeta (Join-Path $tmp "copia-$idioma") -Ejecutable $Ejecutable -Puerto $Puerto -ExtraIni $extra
        try {
            Nuevo-TrabajoEnCopia -Copia $c -Nombre 'ej' -Raiz $ejemplo -Extensiones 'pas,dpr,dfm,csv' | Out-Null
            $destino = Join-Path $Salida "$Nombre-$idioma.json"
            & python (Join-Path $PSScriptRoot 'respuestas-mcp.py') --puerto $c.Puerto --root ej --idioma $idioma --raiz $tmp --salida $destino
            if ($LASTEXITCODE -ne 0) { throw "respuestas-mcp.py falló con $idioma" }
        } finally { Parar-CopiaEnVivo $c }
    }
} finally {
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
