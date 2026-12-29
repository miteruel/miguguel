// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Sugerir;

interface

uses
  Web.HTTPApp;

type
  /// <summary>Sugerencias del buscador mientras se escribe (JSON). Solo atiende a Host local.</summary>
  TControladorSugerir = class sealed
  public
    /// <summary>GET /sugerir/simbolos?q=&lt;prefijo&gt;&amp;raiz=&lt;trabajo opcional&gt;. Devuelve {"sugerencias": [{"nombre", "tipo"}]}.</summary>
    class procedure Simbolos(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.JSON,
  System.SysUtils,
  MiGuguel.Busqueda.Sugerir,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Mcp,
  MiGuguel.Web.Parametros;

class procedure TControladorSugerir.Simbolos(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LSugerencias: TArray<TSugerenciaSimbolo>;
  LSugerencia: TSugerenciaSimbolo;
  LRaiz: TJSONObject;
  LLista: TJSONArray;
  LItem: TJSONObject;
  LTexto: string;
begin
  // Igual que MCP: un Host que no sea local se rechaza (defensa frente a DNS rebinding).
  if not TServidorMcp.HostLocal(ARequest.GetFieldByName('Host')) then
  begin
    AResponse.StatusCode := 403;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := Tr('Origen no permitido.');
    Exit;
  end;

  LSugerencias := TSugerirSimbolos.Sugerir(ParametroConsulta(ARequest, 'q'), ParametroConsulta(ARequest, 'raiz'));

  LRaiz := TJSONObject.Create;
  try
    LLista := TJSONArray.Create;
    LRaiz.AddPair('sugerencias', LLista);
    for LSugerencia in LSugerencias do
    begin
      LItem := TJSONObject.Create;
      LItem.AddPair('nombre', LSugerencia.Nombre);
      LItem.AddPair('tipo', LSugerencia.Tipo);
      LLista.AddElement(LItem);
    end;
    LTexto := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;

  AResponse.StatusCode := 200;
  AResponse.ContentType := 'application/json; charset=utf-8';
  AResponse.Content := LTexto;
end;

end.
