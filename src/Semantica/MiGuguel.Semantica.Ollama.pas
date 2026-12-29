// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.Ollama;

interface

uses
  System.SysUtils,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>Se lanza cuando Ollama no responde o devuelve un error.</summary>
  EProveedorOllama = class(Exception);

  /// <summary>
  /// Limita las llamadas simultáneas a Ollama (embeddings y chat juntas). Sin Inicializar no limita nada.
  /// Uso: var LPermiso: IInterface; ... LPermiso := TLimiteOllama.Permiso; (se libera al salir del método).
  /// </summary>
  TLimiteOllama = class sealed
  public
    /// <summary>Fija el número máximo de llamadas a la vez. Se llama una vez al arrancar.</summary>
    class procedure Inicializar(AMaximo: Integer); static;
    class function Permiso: IInterface; static;
  end;

/// <summary>
/// Texto de un fallo de red al llamar a Ollama. Distingue «no respondió a tiempo» (WinHTTP 12002: conectó, pero la
/// respuesta no llegó en ATiempoMs) y «cortó la conexión» (12030 y 12152: conectó y se rompió a medias) de «no se pudo
/// conectar», y dice qué hacer. AClaveTiempo es la clave de MiGuguel.ini que fija esa espera, o vacío si es fija (la de
/// los embeddings): entonces no hay nada que ajustar y se aconseja reiniciar Ollama.
/// </summary>
function MensajeFalloOllama(const AUrlBase, ADetalle: string; ATiempoMs: Integer; const AClaveTiempo: string): string;

type
  /// <summary>
  /// Proveedor de embeddings de Ollama. Desactivado por defecto: la configuración
  /// (SemanticaActiva) decide si se usa. Llama a POST {UrlBase}/api/embed con
  /// {"model": Modelo, "input": [textos]} y lee {"embeddings": [[...], ...]}.
  /// </summary>
  TProveedorOllama = class(TInterfacedObject, IProveedorEmbeddings)
  strict private
    FUrlBase: string;
    FModelo: string;
    FActivo: Boolean;
    FDimension: Integer;
  public
    constructor Create(const AUrlBase, AModelo: string; AActivo: Boolean);
    function NombreModelo: string;
    /// <summary>0 hasta la primera llamada con éxito; después, la dimensión que devuelve el modelo.</summary>
    function Dimension: Integer;
    function GenerarEmbeddings(const ATextos: TArray<string>): TArray<TArray<Single>>;
    property UrlBase: string read FUrlBase;
    property Activo: Boolean read FActivo;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Cancelacion,
  MiGuguel.Nucleo.Perfil,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  System.JSON,
  System.Net.HttpClient;

const
  TimeoutConexionMs = 5000;
  TimeoutRespuestaMs = 120000;

function MensajeFalloOllama(const AUrlBase, ADetalle: string; ATiempoMs: Integer; const AClaveTiempo: string): string;
var
  LDetalle: string;
begin
  LDetalle := LowerCase(ADetalle);
  if (Pos('12002', LDetalle) > 0) or (Pos('tiempo de espera', LDetalle) > 0) or (Pos('timed out', LDetalle) > 0) or
    (Pos('timeout', LDetalle) > 0) then
  begin
    Result := TrF('Ollama en %s no respondió en %d s.', [AUrlBase, ATiempoMs div 1000]);
    // Los embeddings tardan segundos: agotar su espera suele ser el modelo colgado dentro de Ollama, no falta de tiempo.
    if AClaveTiempo = '' then
      Exit(Result + ' ' + TrF('Los embeddings suelen tardar unos segundos, así que lo más probable es que el modelo se ' +
        'haya quedado colgado dentro de Ollama, aunque el de chat siga contestando. Reinicia Ollama y pulsa Reanudar ' +
        'si el trabajo está en pausa: lo ya hecho se conserva. Detalle: %s', [ADetalle]));
    Result := Result + ' ' + TrF('Para esperar más, sube %s en MiGuguel.ini.', [AClaveTiempo]);
    Result := Result + ' ' + TrF('Si hay varias tareas a la vez, Ollama puede atenderlas de una en una y la espera en su ' +
      'cola también cuenta: OllamaSimultaneas = 1 lo evita. Detalle: %s', [ADetalle]);
  end
  else if (Pos('12152', LDetalle) > 0) or (Pos('12030', LDetalle) > 0) then
    Result := TrF('Ollama en %s cortó la conexión sin terminar la respuesta. Suele pasar si se cierra o se reinicia, o ' +
      'si el modelo falla al cargarse. Comprueba que está en marcha y repite. Detalle: %s', [AUrlBase, ADetalle])
  else
    Result := TrF('No se pudo conectar con Ollama en %s: %s', [AUrlBase, ADetalle]);
end;

constructor TProveedorOllama.Create(const AUrlBase, AModelo: string; AActivo: Boolean);
begin
  inherited Create;
  FUrlBase := AUrlBase;
  FModelo := AModelo;
  FActivo := AActivo;
  FDimension := 0;
end;

type
  /// <summary>Un permiso del limitador: ocupa un hueco al crearse y lo devuelve al liberarse.</summary>
  TPermisoOllama = class(TInterfacedObject)
  private
    FSemaforo: TSemaphore;
  public
    constructor Create(ASemaforo: TSemaphore);
    destructor Destroy; override;
  end;

var
  GLimiteOllama: TSemaphore;

constructor TPermisoOllama.Create(ASemaforo: TSemaphore);
begin
  inherited Create;
  FSemaforo := ASemaforo;
  FSemaforo.Acquire;
end;

destructor TPermisoOllama.Destroy;
begin
  FSemaforo.Release;
  inherited;
end;

class procedure TLimiteOllama.Inicializar(AMaximo: Integer);
begin
  FreeAndNil(GLimiteOllama);
  GLimiteOllama := TSemaphore.Create(nil, AMaximo, AMaximo, '');
end;

class function TLimiteOllama.Permiso: IInterface;
begin
  if GLimiteOllama = nil then
    Exit(nil);
  Result := TPermisoOllama.Create(GLimiteOllama);
end;

function TProveedorOllama.NombreModelo: string;
begin
  Result := FModelo;
end;

function TProveedorOllama.Dimension: Integer;
begin
  Result := FDimension;
end;

function TProveedorOllama.GenerarEmbeddings(const ATextos: TArray<string>): TArray<TArray<Single>>;
var
  LCuerpoJson: TJSONObject;
  LEntrada: TJSONArray;
  LTexto: string;
  LCuerpo: TStringStream;
  LRespuesta: IHTTPResponse;
  LJson: TJSONValue;
  LVectores: TJSONArray;
  LVector: TJSONArray;
  I, J: Integer;
  LMedida: IMedida;
  LPermiso: IInterface;
begin
  // Por modelo y por tamaño de lote: así se ve qué combinación cuesta más.
  LMedida := TPerfil.Medir('ollama.embeddings ' + FModelo + ' textos=' + IntToStr(Length(ATextos)));
  LPermiso := TLimiteOllama.Permiso;
  if not FActivo then
    raise EProveedorDesactivado.Create(Tr('El proveedor de Ollama está desactivado en MiGuguel.ini (SemanticaActiva=0).'));

  SetLength(Result, 0);
  if Length(ATextos) = 0 then
    Exit;

  LCuerpoJson := TJSONObject.Create;
  try
    LCuerpoJson.AddPair('model', FModelo);
    LEntrada := TJSONArray.Create;
    for LTexto in ATextos do
      LEntrada.Add(LTexto);
    LCuerpoJson.AddPair('input', LEntrada);

    LCuerpo := TStringStream.Create(LCuerpoJson.ToJSON, TEncoding.UTF8);
  finally
    LCuerpoJson.Free;
  end;

  try
    try
      // Cancelable: si se cancela el trabajo mientras espera, la llamada se aborta al momento.
      LRespuesta := TLlamadasCancelables.Post(FUrlBase + '/api/embed', LCuerpo, TimeoutConexionMs, TimeoutRespuestaMs);
    except
      on EOperacionCancelada do
        raise;
      on E: Exception do
        raise EProveedorOllama.Create(MensajeFalloOllama(FUrlBase, E.Message, TimeoutRespuestaMs, ''));
    end;
  finally
    LCuerpo.Free;
  end;

  if LRespuesta.StatusCode <> 200 then
    raise EProveedorOllama.Create(TrF('Ollama respondió %d: %s',
      [LRespuesta.StatusCode, LRespuesta.ContentAsString]));

  LJson := TJSONObject.ParseJSONValue(LRespuesta.ContentAsString);
  try
    if not (LJson is TJSONObject) then
      raise EProveedorOllama.Create(Tr('Respuesta de Ollama no válida.'));
    LVectores := TJSONObject(LJson).GetValue('embeddings') as TJSONArray;
    if (LVectores = nil) or (LVectores.Count <> Integer(Length(ATextos))) then
      raise EProveedorOllama.Create(Tr('Ollama devolvió un número de vectores distinto al pedido.'));

    SetLength(Result, LVectores.Count);
    for I := 0 to LVectores.Count - 1 do
    begin
      LVector := LVectores.Items[I] as TJSONArray;
      SetLength(Result[I], LVector.Count);
      for J := 0 to LVector.Count - 1 do
        Result[I][J] := (LVector.Items[J] as TJSONNumber).AsDouble;
    end;
  finally
    LJson.Free;
  end;

  if (Length(Result) > 0) and (Length(Result[0]) > 0) then
    FDimension := Integer(Length(Result[0]));
end;

initialization

finalization
  // El semáforo se crea en Inicializar al arrancar; sin esto quedaba sin liberar al cerrar el programa.
  FreeAndNil(GLimiteOllama);

end.
