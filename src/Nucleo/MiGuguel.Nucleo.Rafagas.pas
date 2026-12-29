// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Rafagas;

interface

uses
  System.SysUtils;

type
  /// <summary>
  /// Una ráfaga en curso: cuenta las llamadas seguidas al modelo y, al llegar al tamaño de la ráfaga, hace un descanso
  /// antes de la siguiente. Una por ejecución de una fase (resúmenes, embeddings...).
  /// </summary>
  IRafaga = interface
    ['{6F1D2B7A-4C0E-4B8E-9A52-3D7E8C1F0A64}']
    /// <summary>
    /// Se llama justo antes de cada llamada al modelo (ACantidad: cuántas peticiones incluye, para lotes). Si ya se
    /// han hecho tantas como una ráfaga, descansa primero y empieza otra. Devuelve False si se cancelaron las tareas
    /// durante el descanso: la fase debe parar. Sin ráfagas configuradas, no hace nada y devuelve True.
    /// </summary>
    function Turno(ACantidad: Integer = 1): Boolean;
    /// <summary>Cuántos descansos se han hecho.</summary>
    function Descansos: Integer;
  end;

  /// <summary>Un descanso que está ocurriendo ahora mismo: de qué ráfaga y cuánto queda.</summary>
  TDescansoActivo = record
    Etiqueta: string;
    RestanteMs: Integer;
  end;

  /// <summary>
  /// Ráfagas para repartir la carga de los procesos largos: unas cuantas llamadas seguidas al modelo y una pausa, para
  /// no saturar a Ollama ni la red. Hay dos ajustes: uno para el modelo de chat (resúmenes, ultraresúmenes, entidades)
  /// y otro para los embeddings. Con tamaño 0 no hay ráfagas: las llamadas van seguidas, como siempre.
  /// </summary>
  TRafagas = class sealed
  strict private
    class var FChatTamano: Integer;
    class var FChatDescansoMs: Integer;
    class var FEmbeddingsTamano: Integer;
    class var FEmbeddingsDescansoMs: Integer;
  public
    /// <summary>Fija los dos ajustes: tamaño de la ráfaga (0 = sin ráfagas) y descanso en milisegundos.</summary>
    class procedure Configurar(AChatTamano, AChatDescansoMs, AEmbeddingsTamano, AEmbeddingsDescansoMs: Integer); static;
    /// <summary>Ráfaga para las llamadas al modelo de chat. AContinuar: la comprobación de pausa/cancelación de la fase.</summary>
    class function Chat(AContinuar: TFunc<Boolean>): IRafaga; static;
    /// <summary>Ráfaga para las llamadas de embeddings.</summary>
    class function Embeddings(AContinuar: TFunc<Boolean>): IRafaga; static;
    /// <summary>Tamaño de la ráfaga del chat (0 = sin ráfagas) y su descanso, en milisegundos.</summary>
    class function ChatTamano: Integer; static;
    class function ChatDescansoMs: Integer; static;
    /// <summary>Tamaño de la ráfaga de embeddings (0 = sin ráfagas) y su descanso, en milisegundos.</summary>
    class function EmbeddingsTamano: Integer; static;
    class function EmbeddingsDescansoMs: Integer; static;
    /// <summary>Los descansos en curso en este momento, con lo que queda de cada uno. Vacío si ninguna fase descansa.</summary>
    class function DescansosActivos: TArray<TDescansoActivo>; static;
    /// <summary>Cuántos descansos se han hecho desde que arrancó el programa.</summary>
    class function DescansosTotales: Integer; static;
    /// <summary>Una ráfaga con los valores dados, sin pasar por la configuración (para pruebas).</summary>
    class function Nueva(ATamano, ADescansoMs: Integer; AContinuar: TFunc<Boolean>; const AEtiqueta: string): IRafaga; static;
  end;

implementation

uses
  System.Classes,
  System.DateUtils,
  System.Diagnostics,
  System.Generics.Collections,
  System.SyncObjs,
  MiGuguel.Nucleo.Registro;

type
  /// <summary>Un descanso registrado mientras dura: quién y cuándo acaba.</summary>
  TDescansoRegistrado = record
    Id: Integer;
    Etiqueta: string;
    Fin: TDateTime;
  end;

var
  GCerrojo: TCriticalSection;
  GDescansos: TList<TDescansoRegistrado>;
  GSiguienteId: Integer;
  GDescansosTotales: Integer;

type
  TRafaga = class(TInterfacedObject, IRafaga)
  strict private
    FTamano: Integer;
    FDescansoMs: Integer;
    FContinuar: TFunc<Boolean>;
    FEtiqueta: string;
    FLlamadas: Integer;
    FDescansos: Integer;
    /// <summary>Espera FDescansoMs en tramos cortos, para poder cancelar. False si se canceló.</summary>
    function Descansar: Boolean;
  public
    constructor Create(ATamano, ADescansoMs: Integer; AContinuar: TFunc<Boolean>; const AEtiqueta: string);
    function Turno(ACantidad: Integer = 1): Boolean;
    function Descansos: Integer;
  end;

const
  /// <summary>Cada cuánto se mira, durante un descanso, si se ha pausado o cancelado la tarea.</summary>
  TramoMs = 200;

constructor TRafaga.Create(ATamano, ADescansoMs: Integer; AContinuar: TFunc<Boolean>; const AEtiqueta: string);
begin
  inherited Create;
  FTamano := ATamano;
  FDescansoMs := ADescansoMs;
  FContinuar := AContinuar;
  FEtiqueta := AEtiqueta;
end;

/// <summary>Anota que empieza un descanso que acabará en AFin. Devuelve su id para quitarlo después.</summary>
function RegistrarDescanso(const AEtiqueta: string; AFin: TDateTime): Integer;
var
  LDescanso: TDescansoRegistrado;
begin
  GCerrojo.Enter;
  try
    Inc(GSiguienteId);
    Inc(GDescansosTotales);
    LDescanso.Id := GSiguienteId;
    LDescanso.Etiqueta := AEtiqueta;
    LDescanso.Fin := AFin;
    GDescansos.Add(LDescanso);
    Result := LDescanso.Id;
  finally
    GCerrojo.Leave;
  end;
end;

procedure QuitarDescanso(AId: Integer);
var
  I: Integer;
begin
  GCerrojo.Enter;
  try
    for I := Integer(GDescansos.Count) - 1 downto 0 do
      if GDescansos[I].Id = AId then
        GDescansos.Delete(I);
  finally
    GCerrojo.Leave;
  end;
end;

function TRafaga.Descansar: Boolean;
var
  LReloj: TStopwatch;
  LRestante: Int64;
  LId: Integer;
begin
  Result := True;
  LReloj := TStopwatch.StartNew;
  LId := RegistrarDescanso(FEtiqueta, IncMilliSecond(Now, FDescansoMs));
  try
    repeat
      // Pausar bloquea FContinuar hasta reanudar; cancelar lo hace devolver False.
      if Assigned(FContinuar) and not FContinuar() then
        Exit(False);
      LRestante := FDescansoMs - LReloj.ElapsedMilliseconds;
      if LRestante <= 0 then
        Break;
      if LRestante > TramoMs then
        TThread.Sleep(TramoMs)
      else
        TThread.Sleep(Integer(LRestante));
    until False;
  finally
    QuitarDescanso(LId);
  end;
end;

function TRafaga.Turno(ACantidad: Integer): Boolean;
begin
  Result := True;
  if FTamano <= 0 then
    Exit;
  if FLlamadas >= FTamano then
  begin
    Inc(FDescansos);
    TRegistro.Info(Format('Ráfaga %s: descanso de %.1f s tras %d llamada(s) seguidas.',
      [FEtiqueta, FDescansoMs / 1000, FLlamadas]));
    FLlamadas := 0;
    if not Descansar then
      Exit(False);
  end;
  Inc(FLlamadas, ACantidad);
end;

function TRafaga.Descansos: Integer;
begin
  Result := FDescansos;
end;

class procedure TRafagas.Configurar(AChatTamano, AChatDescansoMs, AEmbeddingsTamano, AEmbeddingsDescansoMs: Integer);
begin
  FChatTamano := AChatTamano;
  FChatDescansoMs := AChatDescansoMs;
  FEmbeddingsTamano := AEmbeddingsTamano;
  FEmbeddingsDescansoMs := AEmbeddingsDescansoMs;
end;

class function TRafagas.Chat(AContinuar: TFunc<Boolean>): IRafaga;
begin
  Result := TRafaga.Create(FChatTamano, FChatDescansoMs, AContinuar, 'del modelo de chat');
end;

class function TRafagas.Embeddings(AContinuar: TFunc<Boolean>): IRafaga;
begin
  Result := TRafaga.Create(FEmbeddingsTamano, FEmbeddingsDescansoMs, AContinuar, 'de embeddings');
end;

class function TRafagas.ChatTamano: Integer;
begin
  Result := FChatTamano;
end;

class function TRafagas.ChatDescansoMs: Integer;
begin
  Result := FChatDescansoMs;
end;

class function TRafagas.EmbeddingsTamano: Integer;
begin
  Result := FEmbeddingsTamano;
end;

class function TRafagas.EmbeddingsDescansoMs: Integer;
begin
  Result := FEmbeddingsDescansoMs;
end;

class function TRafagas.DescansosActivos: TArray<TDescansoActivo>;
var
  LLista: TList<TDescansoActivo>;
  LDescanso: TDescansoRegistrado;
  LActivo: TDescansoActivo;
  LRestante: Int64;
begin
  LLista := TList<TDescansoActivo>.Create;
  try
    GCerrojo.Enter;
    try
      for LDescanso in GDescansos do
      begin
        LRestante := MilliSecondsBetween(LDescanso.Fin, Now);
        if LDescanso.Fin < Now then
          LRestante := 0;
        LActivo.Etiqueta := LDescanso.Etiqueta;
        LActivo.RestanteMs := Integer(LRestante);
        LLista.Add(LActivo);
      end;
    finally
      GCerrojo.Leave;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TRafagas.DescansosTotales: Integer;
begin
  GCerrojo.Enter;
  try
    Result := GDescansosTotales;
  finally
    GCerrojo.Leave;
  end;
end;

class function TRafagas.Nueva(ATamano, ADescansoMs: Integer; AContinuar: TFunc<Boolean>;
  const AEtiqueta: string): IRafaga;
begin
  Result := TRafaga.Create(ATamano, ADescansoMs, AContinuar, AEtiqueta);
end;

initialization
  GCerrojo := TCriticalSection.Create;
  GDescansos := TList<TDescansoRegistrado>.Create;

finalization
  GDescansos.Free;
  GCerrojo.Free;

end.
