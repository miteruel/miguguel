// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Cancelacion;

// Llamadas HTTP que se pueden cancelar desde otro hilo. Cancelar un trabajo solo se notaba entre dos llamadas al modelo:
// si una duraba minutos, el trabajo seguía hasta que respondía. Aquí la llamada en curso de un hilo se registra, y
// cancelar ese hilo la aborta al momento.

interface

uses
  System.Classes,
  System.NetConsts,
  System.Net.HttpClient,
  System.Net.URLClient,
  System.SysUtils;

type
  /// <summary>La llamada se canceló a petición del usuario (no es un fallo de Ollama).</summary>
  EOperacionCancelada = class(Exception);

  TLlamadasCancelables = class sealed
  public
    /// <summary>
    /// POST de ACuerpo a AUrl con los tiempos dados. Si se cancela el hilo que llama (CancelarHilo) mientras espera, o
    /// antes de empezar, lanza EOperacionCancelada. Cualquier otro fallo se propaga tal cual.
    /// </summary>
    class function Post(const AUrl: string; ACuerpo: TStream; AConexionMs, ARespuestaMs: Integer): IHTTPResponse; static;
    /// <summary>
    /// Ejecuta AAccion (una llamada que no pasa por Post, como la de MakerAI) de modo que CancelarHilo del hilo que
    /// llama invoque AAbortar para interrumpirla. Si se cancela, lanza EOperacionCancelada tanto si AAccion vuelve como
    /// si falla; si el hilo ya estaba cancelado, ni siquiera empieza.
    /// </summary>
    class function Ejecutar(AAbortar: TProc; AAccion: TFunc<string>): string; static;
    /// <summary>
    /// Cancela la llamada en curso del hilo, si la hay. Si no hay ninguna, la próxima que haga ese hilo se cancelará al
    /// empezar (la cancelación puede llegar justo entre dos llamadas). Quien cancela un hilo debe llamar a Olvidar al acabar.
    /// </summary>
    class procedure CancelarHilo(AIdHilo: TThreadID); static;
    /// <summary>Borra lo que se sepa del hilo: hay que llamarla cuando el hilo termina, porque los ids de hilo se reutilizan.</summary>
    class procedure Olvidar(AIdHilo: TThreadID); static;
    /// <summary>True si el hilo tiene una llamada en curso. Para pruebas.</summary>
    class function EnCurso(AIdHilo: TThreadID): Boolean; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.SyncObjs;

var
  GCerrojo: TCriticalSection;
  GEnCurso: TDictionary<TThreadID, IHTTPRequest>;
  /// <summary>Hilos cancelados: la llamada que estaba en curso (o la próxima) se interrumpe.</summary>
  GCancelados: TDictionary<TThreadID, Boolean>;
  /// <summary>Cómo interrumpir la llamada en curso de un hilo que no usa HTTP directo (ver Ejecutar).</summary>
  GAbortos: TDictionary<TThreadID, TProc>;

class function TLlamadasCancelables.Post(const AUrl: string; ACuerpo: TStream; AConexionMs,
  ARespuestaMs: Integer): IHTTPResponse;
var
  LCliente: THTTPClient;
  LPeticion: IHTTPRequest;
  LId: TThreadID;
  LCancelada: Boolean;
begin
  LId := TThread.CurrentThread.ThreadID;
  LCliente := THTTPClient.Create;
  try
    LCliente.ContentType := 'application/json';
    LCliente.ConnectionTimeout := AConexionMs;
    LCliente.ResponseTimeout := ARespuestaMs;
    LPeticion := LCliente.GetRequest('POST', AUrl);
    LPeticion.SourceStream := ACuerpo;

    GCerrojo.Enter;
    try
      // Cancelado antes de empezar: ni se lanza.
      if GCancelados.ContainsKey(LId) then
        raise EOperacionCancelada.Create(Tr('Cancelado antes de llamar a Ollama.'));
      GEnCurso.AddOrSetValue(LId, LPeticion);
    finally
      GCerrojo.Leave;
    end;
    try
      try
        Result := LCliente.Execute(LPeticion);
        // Cancelar puede dejar que Execute vuelva sin error, con una respuesta vacía: también es una cancelación.
        GCerrojo.Enter;
        try
          LCancelada := GCancelados.ContainsKey(LId);
        finally
          GCerrojo.Leave;
        end;
        if LCancelada or LPeticion.IsCancelled then
          raise EOperacionCancelada.Create(Tr('La llamada a Ollama se canceló.'));
      except
        on EOperacionCancelada do
          raise;
        on E: Exception do
        begin
          GCerrojo.Enter;
          try
            LCancelada := GCancelados.ContainsKey(LId);
          finally
            GCerrojo.Leave;
          end;
          if LCancelada then
            raise EOperacionCancelada.Create(Tr('La llamada a Ollama se canceló.'));
          raise;
        end;
      end;
    finally
      GCerrojo.Enter;
      try
        GEnCurso.Remove(LId);
      finally
        GCerrojo.Leave;
      end;
    end;
  finally
    LCliente.Free;
  end;
end;

class function TLlamadasCancelables.Ejecutar(AAbortar: TProc; AAccion: TFunc<string>): string;
var
  LId: TThreadID;

  function Cancelado: Boolean;
  begin
    GCerrojo.Enter;
    try
      Result := GCancelados.ContainsKey(LId);
    finally
      GCerrojo.Leave;
    end;
  end;

begin
  LId := TThread.CurrentThread.ThreadID;
  GCerrojo.Enter;
  try
    if GCancelados.ContainsKey(LId) then
      raise EOperacionCancelada.Create(Tr('Cancelado antes de llamar al modelo.'));
    GAbortos.AddOrSetValue(LId, AAbortar);
  finally
    GCerrojo.Leave;
  end;
  try
    try
      Result := AAccion();
    except
      on EOperacionCancelada do
        raise;
      on Exception do
      begin
        if Cancelado then
          raise EOperacionCancelada.Create(Tr('La llamada al modelo se canceló.'));
        raise;
      end;
    end;
    if Cancelado then
      raise EOperacionCancelada.Create(Tr('La llamada al modelo se canceló.'));
  finally
    GCerrojo.Enter;
    try
      GAbortos.Remove(LId);
    finally
      GCerrojo.Leave;
    end;
  end;
end;

class procedure TLlamadasCancelables.CancelarHilo(AIdHilo: TThreadID);
var
  LPeticion: IHTTPRequest;
  LAbortar: TProc;
begin
  LPeticion := nil;
  LAbortar := nil;
  GCerrojo.Enter;
  try
    GCancelados.AddOrSetValue(AIdHilo, True);
    GEnCurso.TryGetValue(AIdHilo, LPeticion);
    GAbortos.TryGetValue(AIdHilo, LAbortar);
  finally
    GCerrojo.Leave;
  end;
  // Se cancela fuera del cerrojo: puede tardar un poco en cerrar la conexión.
  if LPeticion <> nil then
    LPeticion.Cancel;
  if Assigned(LAbortar) then
    LAbortar();
end;

class procedure TLlamadasCancelables.Olvidar(AIdHilo: TThreadID);
begin
  GCerrojo.Enter;
  try
    GCancelados.Remove(AIdHilo);
    GEnCurso.Remove(AIdHilo);
    GAbortos.Remove(AIdHilo);
  finally
    GCerrojo.Leave;
  end;
end;

class function TLlamadasCancelables.EnCurso(AIdHilo: TThreadID): Boolean;
begin
  GCerrojo.Enter;
  try
    Result := GEnCurso.ContainsKey(AIdHilo) or GAbortos.ContainsKey(AIdHilo);
  finally
    GCerrojo.Leave;
  end;
end;

initialization
  GCerrojo := TCriticalSection.Create;
  GEnCurso := TDictionary<TThreadID, IHTTPRequest>.Create;
  GCancelados := TDictionary<TThreadID, Boolean>.Create;
  GAbortos := TDictionary<TThreadID, TProc>.Create;

finalization
  GAbortos.Free;
  GCancelados.Free;
  GEnCurso.Free;
  GCerrojo.Free;

end.
