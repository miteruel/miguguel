// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.Decision;

// Modelos de decisión de Ollama (d1, tev1, nimble...). No generan texto: responden preguntas tipadas con probabilidades en un solo
// paso. Se llaman con POST {UrlBase}/v1/systemone (el contrato System One), no con /api/chat ni /api/generate, que esos modelos
// rechazan. Desactivado por defecto: sin SemanticaActiva=1 y DecisionActiva=1 no se hace ninguna petición.

interface

uses
  System.SysUtils,
  MiGuguel.Semantica.Interfaces;

type
  TProveedorDecisionOllama = class(TInterfacedObject, IProveedorDecision)
  strict private
    FUrlBase: string;
    FModelo: string;
    FActivo: Boolean;
    FTiempoRespuestaMs: Integer;
  public
    constructor Create(const AUrlBase, AModelo: string; AActivo: Boolean; ATiempoRespuestaMs: Integer = 120000);
    function NombreModelo: string;
    /// <summary>Hace una pregunta de tipo choice. Lanza EProveedorDesactivado si está apagado y EProveedorOllama si Ollama falla.</summary>
    function Elegir(const AEstado, AInstrucciones: string; const AOpciones: TArray<TOpcionDecision>): TEleccionDecision;
    /// <summary>Cuerpo JSON de la petición: una sola pregunta de tipo choice, llamada «eleccion».</summary>
    class function CuerpoPeticion(const AModelo, AEstado, AInstrucciones: string;
      const AOpciones: TArray<TOpcionDecision>): string; static;
    /// <summary>Lee la opción elegida y su confianza de la respuesta de /v1/systemone. Lanza EProveedorOllama si no la trae.</summary>
    class function LeerEleccion(const ARespuesta: string): TEleccionDecision; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.JSON,
  System.Net.HttpClient,
  MiGuguel.Nucleo.Cancelacion,
  MiGuguel.Nucleo.Perfil,
  MiGuguel.Semantica.Ollama;

const
  TimeoutConexionMs = 5000;
  NombrePregunta = 'eleccion';

constructor TProveedorDecisionOllama.Create(const AUrlBase, AModelo: string; AActivo: Boolean; ATiempoRespuestaMs: Integer);
begin
  inherited Create;
  FUrlBase := AUrlBase;
  FModelo := AModelo;
  FActivo := AActivo;
  FTiempoRespuestaMs := ATiempoRespuestaMs;
end;

function TProveedorDecisionOllama.NombreModelo: string;
begin
  Result := FModelo;
end;

class function TProveedorDecisionOllama.CuerpoPeticion(const AModelo, AEstado, AInstrucciones: string;
  const AOpciones: TArray<TOpcionDecision>): string;
var
  LCuerpo, LPreguntas, LPregunta, LCriterios: TJSONObject;
  LOpcion: TOpcionDecision;
begin
  LCuerpo := TJSONObject.Create;
  try
    LCuerpo.AddPair('model', AModelo);
    LCuerpo.AddPair('state', AEstado);
    // Cada objeto se cuelga de su padre nada más crearlo: así lo libera LCuerpo pase lo que pase.
    LPreguntas := TJSONObject.Create;
    LCuerpo.AddPair('questions', LPreguntas);
    LPregunta := TJSONObject.Create;
    LPreguntas.AddPair(NombrePregunta, LPregunta);
    LPregunta.AddPair('type', 'choice');
    LPregunta.AddPair('instructions', AInstrucciones);
    LCriterios := TJSONObject.Create;
    LPregunta.AddPair('criteria', LCriterios);
    for LOpcion in AOpciones do
      LCriterios.AddPair(LOpcion.Id, LOpcion.Descripcion);
    Result := LCuerpo.ToJSON;
  finally
    LCuerpo.Free;
  end;
end;

class function TProveedorDecisionOllama.LeerEleccion(const ARespuesta: string): TEleccionDecision;
var
  LJson, LRespuestas, LEleccion, LValor: TJSONValue;
begin
  Result := Default(TEleccionDecision);
  LJson := TJSONObject.ParseJSONValue(ARespuesta);
  try
    if not (LJson is TJSONObject) then
      raise EProveedorOllama.Create(Tr('La respuesta del modelo de decisión no es JSON válido.'));
    LRespuestas := TJSONObject(LJson).GetValue('answers');
    if not (LRespuestas is TJSONObject) then
      raise EProveedorOllama.Create(Tr('La respuesta del modelo de decisión no trae «answers».'));
    LEleccion := TJSONObject(LRespuestas).GetValue(NombrePregunta);
    if not (LEleccion is TJSONObject) then
      raise EProveedorOllama.Create(TrF('La respuesta del modelo de decisión no trae la pregunta «%s».', [NombrePregunta]));
    LValor := TJSONObject(LEleccion).GetValue('choice');
    if (LValor = nil) or (Trim(LValor.Value) = '') then
      raise EProveedorOllama.Create(Tr('El modelo de decisión no eligió ninguna opción.'));
    Result.Opcion := Trim(LValor.Value);
    LValor := TJSONObject(LEleccion).GetValue('confidence');
    if LValor is TJSONNumber then
      Result.Confianza := TJSONNumber(LValor).AsDouble;
  finally
    LJson.Free;
  end;
end;

function TProveedorDecisionOllama.Elegir(const AEstado, AInstrucciones: string;
  const AOpciones: TArray<TOpcionDecision>): TEleccionDecision;
var
  LCuerpo: TStringStream;
  LRespuesta: IHTTPResponse;
  LPermiso: IInterface;
  LMedida: IMedida;
  LModelo: string;
begin
  LModelo := NombreModelo;
  if not FActivo then
    raise EProveedorDesactivado.Create(Tr('Los modelos de decisión están desactivados: hace falta SemanticaActiva=1 y ' +
      'DecisionActiva=1 en MiGuguel.ini.'));
  if Length(AOpciones) < 2 then
    raise EArgumentException.Create(Tr('Una elección necesita al menos dos opciones.'));
  LPermiso := TLimiteOllama.Permiso;
  LMedida := TPerfil.Medir('ollama.decision ' + LModelo);
  LCuerpo := TStringStream.Create(CuerpoPeticion(LModelo, AEstado, AInstrucciones, AOpciones), TEncoding.UTF8);
  try
    try
      LRespuesta := TLlamadasCancelables.Post(FUrlBase + '/v1/systemone', LCuerpo, TimeoutConexionMs, FTiempoRespuestaMs);
    except
      on EOperacionCancelada do
        raise;
      on E: Exception do
        raise EProveedorOllama.Create(MensajeFalloOllama(FUrlBase, E.Message, FTiempoRespuestaMs, 'OllamaTiempoChatSegundos'));
    end;
  finally
    LCuerpo.Free;
  end;
  if LRespuesta.StatusCode <> 200 then
    raise EProveedorOllama.Create(TrF('El modelo de decisión %s respondió %d: %s',
      [LModelo, LRespuesta.StatusCode, LRespuesta.ContentAsString]));
  Result := LeerEleccion(LRespuesta.ContentAsString);
end;

end.
