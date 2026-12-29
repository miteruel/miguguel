// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Exportar;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Descarga de los resultados de una búsqueda como Markdown (GET /exportar). Recibe los mismos parámetros que
  /// /buscar (q, modo, raiz, carpeta) y usa las mismas consultas, sin paginar la página que se ve.
  /// </summary>
  TControladorExportar = class sealed
  public
    class procedure Exportar(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Busqueda.Exportacion,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Semantica.Buscador,
  MiGuguel.Semantica.Interfaces,
  MiGuguel.Semantica.Ollama,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros;

const
  ModoContenido = 'contenido';
  ModoArchivos = 'archivos';
  ModoCarpetas = 'carpetas';
  ModoSemantica = 'semantica';
  NombreFichero = 'busqueda.md';

procedure ResponderTexto(AResponse: TWebResponse; ACodigo: Integer; const ATexto: string);
begin
  AResponse.StatusCode := ACodigo;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  AResponse.Content := ATexto;
end;

/// <summary>Reúne páginas de contenido hasta el máximo de exportación. ATotal es el total de la búsqueda.</summary>
function RecogerContenido(const AConsulta: TConsulta; out ATotal: Integer): TArray<TArchivoEncontrado>;
var
  LPagina: Integer;
  LLote: TArray<TArchivoEncontrado>;
begin
  Result := nil;
  ATotal := 0;
  LPagina := 1;
  while Length(Result) < MaximoResultadosExportacion do
  begin
    LLote := TBuscador.Contenido(AConsulta, LPagina, ATotal);
    if Length(LLote) = 0 then
      Break;
    Result := Result + LLote;
    if LPagina * TamanoPagina >= ATotal then
      Break;
    Inc(LPagina);
  end;
  if Length(Result) > MaximoResultadosExportacion then
    SetLength(Result, MaximoResultadosExportacion);
end;

function RecogerArchivos(const AConsulta: TConsulta; out ATotal: Integer): TArray<TArchivoEncontrado>;
var
  LPagina: Integer;
  LLote: TArray<TArchivoEncontrado>;
begin
  Result := nil;
  ATotal := 0;
  LPagina := 1;
  while Length(Result) < MaximoResultadosExportacion do
  begin
    LLote := TBuscador.Archivos(AConsulta, LPagina, ATotal);
    if Length(LLote) = 0 then
      Break;
    Result := Result + LLote;
    if LPagina * TamanoPagina >= ATotal then
      Break;
    Inc(LPagina);
  end;
  if Length(Result) > MaximoResultadosExportacion then
    SetLength(Result, MaximoResultadosExportacion);
end;

function RecogerCarpetas(const AConsulta: TConsulta; out ATotal: Integer): TArray<TCarpetaEncontrada>;
var
  LPagina: Integer;
  LLote: TArray<TCarpetaEncontrada>;
begin
  Result := nil;
  ATotal := 0;
  LPagina := 1;
  while Length(Result) < MaximoResultadosExportacion do
  begin
    LLote := TBuscador.Carpetas(AConsulta, LPagina, ATotal);
    if Length(LLote) = 0 then
      Break;
    Result := Result + LLote;
    if LPagina * TamanoPagina >= ATotal then
      Break;
    Inc(LPagina);
  end;
  if Length(Result) > MaximoResultadosExportacion then
    SetLength(Result, MaximoResultadosExportacion);
end;

class procedure TControladorExportar.Exportar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LQ, LModo, LRaiz, LCarpeta, LMarkdown: string;
  LConsulta: TConsulta;
  LAmbito: TAmbitoBusqueda;
  LBuscador: IBuscadorSemantico;
  LArchivos: TArray<TArchivoEncontrado>;
  LCarpetas: TArray<TCarpetaEncontrada>;
  LSemanticos: TArray<TResultadoSemantico>;
  LTotal: Integer;
begin
  LQ := Trim(ParametroConsulta(ARequest, 'q'));
  LModo := Trim(ParametroConsulta(ARequest, 'modo'));
  LRaiz := Trim(ParametroConsulta(ARequest, 'raiz'));
  LCarpeta := Trim(ParametroConsulta(ARequest, 'carpeta'));
  if LModo = '' then
    LModo := ModoContenido;

  if (LQ = '') and (LRaiz = '') and (LCarpeta = '') then
  begin
    ResponderTexto(AResponse, 400, Tr('Falta la búsqueda: indica el parámetro q.'));
    Exit;
  end;
  if not ((LModo = ModoContenido) or (LModo = ModoArchivos) or (LModo = ModoCarpetas) or
    (LModo = ModoSemantica)) then
  begin
    ResponderTexto(AResponse, 400, Tr('Modo no exportable. Valores válidos: contenido, archivos, carpetas, semantica.'));
    Exit;
  end;

  if LModo = ModoSemantica then
  begin
    if not TAplicacion.Configuracion.SemanticaActiva then
    begin
      ResponderTexto(AResponse, 404, Tr('La búsqueda semántica está desactivada. Pon SemanticaActiva=1 en ' +
        'MiGuguel.ini y reinicia el servidor para exportar estos resultados.'));
      Exit;
    end;
    LAmbito.Raiz := LRaiz;
    LAmbito.Dentro := LCarpeta;
    LBuscador := TBuscadorSemantico.Create(TAplicacion.Proveedor);
    try
      LSemanticos := LBuscador.Buscar(LQ, LAmbito, 0, MaximoResultadosExportacion, LTotal);
    except
      on E: EProveedorOllama do
      begin
        ResponderTexto(AResponse, 503, TrF('No se pudo consultar Ollama: %s', [E.Message]));
        Exit;
      end;
    end;
    LMarkdown := ExportarSemanticoMarkdown(LQ, LSemanticos, LTotal);
  end
  else
  begin
    LConsulta := TParserConsulta.Analizar(LQ);
    LConsulta.AplicarAmbito(LRaiz, LCarpeta);
    if LModo = ModoContenido then
    begin
      LArchivos := RecogerContenido(LConsulta, LTotal);
      LMarkdown := ExportarContenidoMarkdown(LQ, LArchivos, LTotal);
    end
    else if LModo = ModoArchivos then
    begin
      LArchivos := RecogerArchivos(LConsulta, LTotal);
      LMarkdown := ExportarArchivosMarkdown(LQ, LArchivos, LTotal);
    end
    else
    begin
      LCarpetas := RecogerCarpetas(LConsulta, LTotal);
      LMarkdown := ExportarCarpetasMarkdown(LQ, LCarpetas, LTotal);
    end;
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := 'text/markdown; charset=utf-8';
  AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="' + NombreFichero + '"');
  AResponse.Content := LMarkdown;
end;

end.
