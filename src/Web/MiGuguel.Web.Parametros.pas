// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Parametros;

interface

uses
  Web.HTTPApp;

const
  /// <summary>Cabecera Content-Type de las páginas y fragmentos HTML que devuelve la web.</summary>
  TipoHtml = 'text/html; charset=utf-8';

/// <summary>Busca ANombre entre pares clave=valor (x-www-form-urlencoded) y devuelve el valor decodificado.</summary>
function BuscarEnPares(const ATexto, ANombre: string): string;

/// <summary>Valor de un campo del cuerpo x-www-form-urlencoded (los POST).</summary>
function ParametroCuerpo(ARequest: TWebRequest; const ANombre: string): string;

/// <summary>Todos los valores de un campo repetido del cuerpo (por ejemplo, casillas marcadas con el mismo nombre).</summary>
function ParametrosCuerpo(ARequest: TWebRequest; const ANombre: string): TArray<string>;

/// <summary>Valor de un parámetro de la URL (?clave=valor).</summary>
function ParametroConsulta(ARequest: TWebRequest; const ANombre: string): string;

implementation

uses
  System.NetEncoding,
  System.SysUtils;

/// <summary>Busca ANombre entre pares clave=valor separados por '&amp;' y decodifica el valor.</summary>
function BuscarEnPares(const ATexto, ANombre: string): string;
var
  LPar: string;
  LPosicion: Integer;
begin
  Result := '';
  for LPar in ATexto.Split(['&']) do
  begin
    LPosicion := LPar.IndexOf('=');
    if (LPosicion >= 0) and SameText(TNetEncoding.URL.Decode(LPar.Substring(0, LPosicion)), ANombre) then
      Result := TNetEncoding.URL.Decode(LPar.Substring(LPosicion + 1).Replace('+', ' '));
  end;
end;

function ParametroCuerpo(ARequest: TWebRequest; const ANombre: string): string;
begin
  // En el servidor WebBroker ContentFields es nil en los POST: se decodifica el cuerpo a mano.
  Result := BuscarEnPares(ARequest.Content, ANombre);
end;

function ParametrosCuerpo(ARequest: TWebRequest; const ANombre: string): TArray<string>;
var
  LPar: string;
  LPosicion: Integer;
  LLista: TArray<string>;
begin
  LLista := nil;
  for LPar in ARequest.Content.Split(['&']) do
  begin
    LPosicion := LPar.IndexOf('=');
    if (LPosicion >= 0) and SameText(TNetEncoding.URL.Decode(LPar.Substring(0, LPosicion)), ANombre) then
    begin
      SetLength(LLista, Length(LLista) + 1);
      LLista[High(LLista)] := TNetEncoding.URL.Decode(LPar.Substring(LPosicion + 1).Replace('+', ' '));
    end;
  end;
  Result := LLista;
end;

function ParametroConsulta(ARequest: TWebRequest; const ANombre: string): string;
begin
  Result := BuscarEnPares(ARequest.Query, ANombre);
end;

end.
