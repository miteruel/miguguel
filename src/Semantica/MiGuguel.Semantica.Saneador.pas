// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.Saneador;

// Saneado del texto que entra al modelo. Ese texto son datos no fiables (páginas web, archivos, mensajes de otras
// sesiones), no instrucciones. La implementación real es la de MakerAI (CrearSaneadorMakerAi) y solo existe en el perfil
// completo; en el básico, TSaneadorSinFiltro devuelve el texto igual. TProveedorSaneado envuelve cualquier proveedor de
// chat: el saneado se aplica a la pregunta (APregunta), nunca al prompt de sistema, que es nuestro.

interface

uses
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>Mock del perfil básico: devuelve el texto tal cual.</summary>
  TSaneadorSinFiltro = class(TInterfacedObject, ISaneadorTexto)
  public
    function Sanear(const ATexto, AOrigen: string): string;
  end;

  /// <summary>
  /// Proveedor de chat que sanea la pregunta antes de cada llamada y reenvía lo demás al proveedor que envuelve. Así
  /// todos los puntos que llaman a Responder quedan cubiertos sin tocarlos.
  /// </summary>
  TProveedorSaneado = class(TInterfacedObject, IProveedorChat, IProveedorChatJson)
  strict private
    FInterno: IProveedorChat;
    FSaneador: ISaneadorTexto;
  public
    constructor Create(const AInterno: IProveedorChat; const ASaneador: ISaneadorTexto);
    function NombreModelo: string;
    function Responder(const ASistema, APregunta: string): string;
    function ResponderJson(const ASistema, APregunta, AEsquemaJson: string): string;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.SysUtils;

function TSaneadorSinFiltro.Sanear(const ATexto, AOrigen: string): string;
begin
  Result := ATexto;
end;

constructor TProveedorSaneado.Create(const AInterno: IProveedorChat; const ASaneador: ISaneadorTexto);
begin
  inherited Create;
  FInterno := AInterno;
  FSaneador := ASaneador;
end;

function TProveedorSaneado.NombreModelo: string;
begin
  Result := FInterno.NombreModelo;
end;

function TProveedorSaneado.ResponderJson(const ASistema, APregunta, AEsquemaJson: string): string;
var
  LJson: IProveedorChatJson;
begin
  if not Supports(FInterno, IProveedorChatJson, LJson) then
    raise EChatSinJson.Create(Tr('Las preguntas con IA sobre CSV requieren el proveedor Ollama (ProveedorChat=ollama).'));
  Result := LJson.ResponderJson(ASistema, FSaneador.Sanear(APregunta, 'texto de MiGuguel'), AEsquemaJson);
end;

function TProveedorSaneado.Responder(const ASistema, APregunta: string): string;
begin
  Result := FInterno.Responder(ASistema, FSaneador.Sanear(APregunta, 'texto de MiGuguel'));
end;

end.
