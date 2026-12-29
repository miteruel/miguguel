unit MiGuguel.Nucleo.ResultadosPendientes;

// Copyright: Antonio Alcazar Ruiz 2026

/// <summary>
/// Resultados de herramientas MCP que pasaron del límite de tiempo (McpTiempoMaximoSeg). La petición responde con un
/// identificador y el cálculo sigue en su hilo; al acabar, su resultado queda aquí hasta que el cliente lo pide con
/// resultado_pendiente o caduca (MinutosDeVida). Antes el resultado se perdía: el agente solo podía volver a lanzar la
/// herramienta y esperar otra vez. Guarda el JSON del resultado como texto: no depende de quién lo creó.
/// </summary>

interface

type
  TEstadoPendiente = (epDesconocido, epEnMarcha, epTerminado);

  TResultadosPendientes = class
  public const
    MinutosDeVida = 60;
    MaxGuardados = 50;
  public
    /// <summary>
    /// Apunta una llamada que sigue en marcha y lleva ya ASegundosYa. Devuelve su identificador (mayor que 0).
    /// </summary>
    class function Registrar(const AHerramienta: string; ASegundosYa: Integer = 0): Integer; static;
    /// <summary>Guarda el resultado (JSON como texto) de una llamada apuntada.</summary>
    class procedure Completar(AId: Integer; const AResultadoJson: string); static;
    /// <summary>
    /// Estado de una llamada. Si está terminada, da su resultado y la olvida (se entrega una vez). ASegundos son los que
    /// lleva en marcha, o los que tardó.
    /// </summary>
    /// <remarks>Con ASolo, uno de otra herramienta es como si no existiera, y no se entrega.</remarks>
    class function Consultar(AId: Integer; out AHerramienta, AResultadoJson: string; out ASegundos: Integer;
      const ASolo: string = ''): TEstadoPendiente; static;
    /// <summary>
    /// True si AId sigue apuntado: en marcha, o terminado y sin entregar. No lo entrega. Sirve para saber si una llamada sigue
    /// pendiente sin leer el texto de la respuesta, que cambia con el idioma.
    /// </summary>
    class function Apuntado(AId: Integer): Boolean; static;
    /// <summary>Olvida todo (pruebas).</summary>
    class procedure Vaciar; static;
  end;

implementation

uses
  System.DateUtils, System.Generics.Collections, System.SyncObjs, System.SysUtils;

type
  TPendiente = record
    Herramienta: string;
    Inicio: TDateTime;
    Fin: TDateTime;
    Terminado: Boolean;
    Json: string;
  end;

var
  GCerrojo: TCriticalSection;
  GPendientes: TDictionary<Integer, TPendiente>;
  GSiguiente: Integer;

/// <summary>Quita las caducadas y, si sobran, las más antiguas. Con el cerrojo tomado.</summary>
procedure Podar;
var
  LId, LMasAntigua: Integer;
  LPendiente: TPendiente;
  LLimite: TDateTime;
begin
  LLimite := IncMinute(Now, -TResultadosPendientes.MinutosDeVida);
  for LId in GPendientes.Keys.ToArray do
    if GPendientes[LId].Terminado and (GPendientes[LId].Fin < LLimite) then
      GPendientes.Remove(LId);
  while GPendientes.Count > TResultadosPendientes.MaxGuardados do
  begin
    LMasAntigua := -1;
    for LId in GPendientes.Keys do
    begin
      LPendiente := GPendientes[LId];
      if (LMasAntigua < 0) or (LPendiente.Inicio < GPendientes[LMasAntigua].Inicio) then
        LMasAntigua := LId;
    end;
    GPendientes.Remove(LMasAntigua);
  end;
end;

class function TResultadosPendientes.Registrar(const AHerramienta: string; ASegundosYa: Integer): Integer;
var
  LPendiente: TPendiente;
begin
  LPendiente := Default(TPendiente);
  LPendiente.Herramienta := AHerramienta;
  LPendiente.Inicio := IncSecond(Now, -ASegundosYa);
  GCerrojo.Enter;
  try
    Inc(GSiguiente);
    Result := GSiguiente;
    GPendientes.Add(Result, LPendiente);
    Podar;
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TResultadosPendientes.Completar(AId: Integer; const AResultadoJson: string);
var
  LPendiente: TPendiente;
begin
  GCerrojo.Enter;
  try
    if not GPendientes.TryGetValue(AId, LPendiente) then
      Exit;
    LPendiente.Terminado := True;
    LPendiente.Fin := Now;
    LPendiente.Json := AResultadoJson;
    GPendientes[AId] := LPendiente;
  finally
    GCerrojo.Leave;
  end;
end;

class function TResultadosPendientes.Consultar(AId: Integer; out AHerramienta, AResultadoJson: string;
  out ASegundos: Integer; const ASolo: string): TEstadoPendiente;
var
  LPendiente: TPendiente;
begin
  AHerramienta := '';
  AResultadoJson := '';
  ASegundos := 0;
  GCerrojo.Enter;
  try
    Podar;
    if not GPendientes.TryGetValue(AId, LPendiente) then
      Exit(epDesconocido);
    if (ASolo <> '') and (LPendiente.Herramienta <> ASolo) then
      Exit(epDesconocido);
    AHerramienta := LPendiente.Herramienta;
    if not LPendiente.Terminado then
    begin
      ASegundos := Integer(SecondsBetween(Now, LPendiente.Inicio));
      Exit(epEnMarcha);
    end;
    ASegundos := Integer(SecondsBetween(LPendiente.Fin, LPendiente.Inicio));
    AResultadoJson := LPendiente.Json;
    GPendientes.Remove(AId);
    Result := epTerminado;
  finally
    GCerrojo.Leave;
  end;
end;

class function TResultadosPendientes.Apuntado(AId: Integer): Boolean;
begin
  GCerrojo.Enter;
  try
    Podar;
    Result := GPendientes.ContainsKey(AId);
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TResultadosPendientes.Vaciar;
begin
  GCerrojo.Enter;
  try
    GPendientes.Clear;
  finally
    GCerrojo.Leave;
  end;
end;

initialization
  GCerrojo := TCriticalSection.Create;
  GPendientes := TDictionary<Integer, TPendiente>.Create;

finalization
  GPendientes.Free;
  GCerrojo.Free;

end.
