// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Custom.Busqueda;

// Página de búsqueda de los proyectos custom: busca texto en el índice del proyecto y muestra las líneas que casan.
// Se registra sola en el enrutador mínimo (TRegistroRutas).

interface

uses
  Web.HTTPApp,
  MiGuguel.Web.Rutas;

function DefinicionesBusqueda: TArray<TDefinicionRuta>;
function DespacharBusqueda(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Datos.Conexion,
  MiGuguel.Web.Custom.Pagina,
  MiGuguel.Web.Parametros;

procedure PaginaBuscar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LTexto, LCuerpo: string;
  LConsulta: TConsulta;
  LArchivos: TArray<TArchivoEncontrado>;
  LArchivo: TArchivoEncontrado;
  LLinea: TLineaEncontrada;
  LTotal: Integer;
begin
  LTexto := Trim(ParametroConsulta(ARequest, 'q'));
  LCuerpo := '<section class="panel-minimo"><form class="formulario-minimo" method="get" action="/buscar">' +
    '<label>Qué buscas<input type="search" name="q" value="' + EscaparHtml(LTexto) + '" autofocus ' +
    'placeholder="Una palabra, un nombre de rutina o una frase"></label>' +
    '<button class="boton-minimo" type="submit">Buscar</button></form>' +
    '<p class="ayuda">Busca en el texto de los archivos del índice.</p></section>';

  if LTexto = '' then
    LCuerpo := LCuerpo + '<p class="vacio-minimo">Escribe algo arriba para buscar en el código indexado.</p>'
  else
  begin
    LConsulta := TParserConsulta.Analizar(LTexto);
    TFabricaConexiones.BloquearLectura;
    try
      LArchivos := TBuscador.Contenido(LConsulta, 1, LTotal);
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    LCuerpo := LCuerpo + '<p class="ayuda">' + IntToStr(LTotal) + ' coincidencias para «' + EscaparHtml(LTexto) + '»</p>';
    if LTotal = 0 then
      LCuerpo := LCuerpo + '<p class="vacio-minimo">Prueba con otra palabra o con menos texto.</p>'
    else
      for LArchivo in LArchivos do
      begin
        LCuerpo := LCuerpo + '<article class="resultado-minimo"><h3><a href="/archivo?id=' + IntToStr(LArchivo.Id) +
          '"><code>' + EscaparHtml(LArchivo.Ruta) + '</code></a></h3><ol class="lineas-minimas">';
        for LLinea in LArchivo.Lineas do
          LCuerpo := LCuerpo + '<li><a class="numero-linea" href="/archivo?id=' + IntToStr(LArchivo.Id) + '&amp;linea=' +
            IntToStr(LLinea.Numero) + '#l' + IntToStr(LLinea.Numero) + '">' + IntToStr(LLinea.Numero) + '</a><code>' +
            EscaparHtml(LLinea.Texto) + '</code></li>';
        LCuerpo := LCuerpo + '</ol></article>';
      end;
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := PaginaMinima('Buscar', LCuerpo, '/buscar');
end;

function DefinicionesBusqueda: TArray<TDefinicionRuta>;
begin
  Result := [Definir('GET', '/buscar', rwCustomBuscar)];
end;

function DespacharBusqueda(ARuta: TRutaWeb; ARequest: TWebRequest; AResponse: TWebResponse): Boolean;
begin
  Result := True;
  case ARuta of
    rwCustomBuscar: PaginaBuscar(ARequest, AResponse);
  else
    Result := False;
  end;
end;

initialization
  TRegistroRutas.Registrar(DefinicionesBusqueda, DespacharBusqueda);

end.
