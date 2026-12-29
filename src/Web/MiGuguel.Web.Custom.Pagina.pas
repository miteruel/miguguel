// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Custom.Pagina;

// Maquetación común de las páginas de los proyectos web mínimos de TuGuguel: cabecera con navegación, contenedor,
// tarjetas, insignias de estado y las hojas de estilo (app.css, tema.css y minimo.css). Solo genera HTML; no lee datos.

interface

/// <summary>Escapa un texto para ponerlo dentro de HTML.</summary>
function EscaparHtml(const ATexto: string): string;

/// <summary>
/// Página completa. ACuerpo es el HTML del contenido y AActiva la ruta de la navegación que se marca (por ejemplo /buscar).
/// </summary>
function PaginaMinima(const ATitulo, ACuerpo, AActiva: string): string;

/// <summary>Tarjeta con título y texto; si AEnlace no está vacío, añade un enlace para abrir esa página.</summary>
function Tarjeta(const ATitulo, ATexto, AEnlace: string): string;

/// <summary>Insignia de estado. AClase: ok, en-curso, error o neutra.</summary>
function Insignia(const ATexto, AClase: string): string;

implementation

uses
  System.SysUtils,
  MiGuguel.Web.Rutas;

function EscaparHtml(const ATexto: string): string;
begin
  Result := ATexto.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;')
    .Replace('''', '&#39;');
end;

function EnlaceNavegacion(const ARuta, ATexto, AActiva: string): string;
begin
  if ARuta = AActiva then
    Result := '<a href="' + ARuta + '" aria-current="page">' + ATexto + '</a>'
  else
    Result := '<a href="' + ARuta + '">' + ATexto + '</a>';
end;

/// <summary>True si algún grupo o unidad del proyecto ha registrado esa página (GET).</summary>
function Registrada(const APatron: string): Boolean;
var
  LDefinicion: TDefinicionRuta;
begin
  Result := False;
  for LDefinicion in TRegistroRutas.Definiciones do
    if SameText(LDefinicion.Metodo, 'GET') and (LDefinicion.Patron = APatron) then
      Exit(True);
end;

/// <summary>Enlace de la navegación solo si la página existe en este proyecto (la web mínima no tiene /buscar).</summary>
function EnlaceSiExiste(const ARuta, ATexto, AActiva: string): string;
begin
  if Registrada(ARuta) then
    Result := EnlaceNavegacion(ARuta, ATexto, AActiva)
  else
    Result := '';
end;

function PaginaMinima(const ATitulo, ACuerpo, AActiva: string): string;
begin
  Result := '<!doctype html><html lang="es"><head><meta charset="utf-8">' +
    '<meta name="viewport" content="width=device-width, initial-scale=1">' +
    '<title>' + EscaparHtml(ATitulo) + ' · Proyecto web</title>' +
    '<link rel="icon" href="/estaticos/logo.svg" type="image/svg+xml">' +
    '<link rel="stylesheet" href="/estaticos/app.css"><link rel="stylesheet" href="/estaticos/tema.css">' +
    '<link rel="stylesheet" href="/estaticos/minimo.css"></head><body>' +
    '<header class="cabecera-minima"><a class="marca-minima" href="/">' +
    '<img src="/estaticos/logo.svg" alt="" width="26" height="26"> Proyecto web</a><nav class="navegacion-minima">' +
    EnlaceNavegacion('/', 'Inicio', AActiva) + EnlaceSiExiste('/buscar', 'Buscar', AActiva) +
    EnlaceSiExiste('/dependencias', 'Dependencias', AActiva) + EnlaceSiExiste('/utilidades', 'Utilidades', AActiva) +
    EnlaceNavegacion('/estado', 'Estado', AActiva) +
    '</nav></header>' +
    '<main class="contenido-minimo"><h1>' + EscaparHtml(ATitulo) + '</h1>' + ACuerpo + '</main>' +
    '<footer class="pie-minimo">Generado con TuGuguel</footer></body></html>';
end;

function Tarjeta(const ATitulo, ATexto, AEnlace: string): string;
begin
  Result := '<article class="tarjeta-minima"><h2>' + EscaparHtml(ATitulo) + '</h2><p>' + EscaparHtml(ATexto) + '</p>';
  if AEnlace <> '' then
    Result := Result + '<a class="tarjeta-enlace" href="' + EscaparHtml(AEnlace) + '">Abrir</a>';
  Result := Result + '</article>';
end;

function Insignia(const ATexto, AClase: string): string;
begin
  Result := '<span class="insignia-minima insignia-' + AClase + '">' + EscaparHtml(ATexto) + '</span>';
end;

end.
