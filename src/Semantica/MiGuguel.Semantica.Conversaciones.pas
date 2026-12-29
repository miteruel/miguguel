// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.Conversaciones;

interface

uses
  System.SyncObjs,
  System.SysUtils,
  System.Generics.Collections,
  MiGuguel.Semantica.Preguntas;

type
  /// <summary>
  /// Conversaciones de «Preguntar al código», en memoria. Cada una se identifica con un id que genera el servidor
  /// al abrir la pestaña y que el formulario devuelve en cada pregunta. No se guardan en disco: se pierden al
  /// cerrar MiGuguel. Hay un máximo de conversaciones y de turnos por conversación, y caducan por inactividad.
  /// </summary>
  TAlmacenConversaciones = class sealed
  public const
    MaxConversaciones = 50;
    MaxTurnosPorConversacion = 20;
    /// <summary>Minutos sin actividad tras los que una conversación se descarta.</summary>
    MinutosCaducidad = 120;
  strict private type
    TConversacion = class
      Turnos: TList<TTurnoPregunta>;
      UltimaActividad: TDateTime;
      constructor Create;
      destructor Destroy; override;
    end;
  strict private
    FCerrojo: TCriticalSection;
    FConversaciones: TObjectDictionary<string, TConversacion>;
    procedure Podar(AAhora: TDateTime);
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>Id nuevo e imposible de adivinar para una conversación.</summary>
    class function NuevoId: string; static;
    /// <summary>True si el id tiene el formato de los que genera NuevoId (se valida lo que llega del cliente).</summary>
    class function IdValido(const AId: string): Boolean; static;
    /// <summary>Turnos de la conversación, del más antiguo al más reciente. Vacío si no existe.</summary>
    function Historial(const AId: string): TArray<TTurnoPregunta>;
    procedure Agregar(const AId: string; const ATurno: TTurnoPregunta);
    procedure Olvidar(const AId: string);
    function Cantidad: Integer;
  end;

implementation

uses
  System.DateUtils;

constructor TAlmacenConversaciones.TConversacion.Create;
begin
  inherited Create;
  Turnos := TList<TTurnoPregunta>.Create;
end;

destructor TAlmacenConversaciones.TConversacion.Destroy;
begin
  Turnos.Free;
  inherited;
end;

constructor TAlmacenConversaciones.Create;
begin
  inherited Create;
  FCerrojo := TCriticalSection.Create;
  FConversaciones := TObjectDictionary<string, TConversacion>.Create([doOwnsValues]);
end;

destructor TAlmacenConversaciones.Destroy;
begin
  FConversaciones.Free;
  FCerrojo.Free;
  inherited;
end;

class function TAlmacenConversaciones.NuevoId: string;
begin
  Result := LowerCase(TGUID.NewGuid.ToString.Replace('{', '').Replace('}', '').Replace('-', ''));
end;

class function TAlmacenConversaciones.IdValido(const AId: string): Boolean;
var
  C: Char;
begin
  Result := Length(AId) = 32;
  if Result then
    for C in AId do
      if not CharInSet(C, ['0'..'9', 'a'..'f']) then
        Exit(False);
end;

procedure TAlmacenConversaciones.Podar(AAhora: TDateTime);
var
  LClave, LMasAntigua: string;
  LAntigua: TDateTime;
  LCaducadas: TList<string>;
  LPar: TPair<string, TConversacion>;
begin
  LCaducadas := TList<string>.Create;
  try
    for LPar in FConversaciones do
      if MinutesBetween(AAhora, LPar.Value.UltimaActividad) >= MinutosCaducidad then
        LCaducadas.Add(LPar.Key);
    for LClave in LCaducadas do
      FConversaciones.Remove(LClave);
  finally
    LCaducadas.Free;
  end;
  // Si aún hay demasiadas, se descarta la más antigua.
  while FConversaciones.Count >= MaxConversaciones do
  begin
    LMasAntigua := '';
    LAntigua := AAhora;
    for LPar in FConversaciones do
      if (LMasAntigua = '') or (LPar.Value.UltimaActividad < LAntigua) then
      begin
        LMasAntigua := LPar.Key;
        LAntigua := LPar.Value.UltimaActividad;
      end;
    FConversaciones.Remove(LMasAntigua);
  end;
end;

function TAlmacenConversaciones.Historial(const AId: string): TArray<TTurnoPregunta>;
var
  LConversacion: TConversacion;
begin
  Result := nil;
  if not IdValido(AId) then
    Exit;
  FCerrojo.Enter;
  try
    if FConversaciones.TryGetValue(AId, LConversacion) then
    begin
      if MinutesBetween(Now, LConversacion.UltimaActividad) >= MinutosCaducidad then
        FConversaciones.Remove(AId)
      else
        Result := LConversacion.Turnos.ToArray;
    end;
  finally
    FCerrojo.Leave;
  end;
end;

procedure TAlmacenConversaciones.Agregar(const AId: string; const ATurno: TTurnoPregunta);
var
  LConversacion: TConversacion;
begin
  if not IdValido(AId) then
    Exit;
  FCerrojo.Enter;
  try
    if not FConversaciones.TryGetValue(AId, LConversacion) then
    begin
      Podar(Now);
      LConversacion := TConversacion.Create;
      FConversaciones.Add(AId, LConversacion);
    end;
    LConversacion.Turnos.Add(ATurno);
    // Se conservan solo los últimos turnos.
    while LConversacion.Turnos.Count > MaxTurnosPorConversacion do
      LConversacion.Turnos.Delete(0);
    LConversacion.UltimaActividad := Now;
  finally
    FCerrojo.Leave;
  end;
end;

procedure TAlmacenConversaciones.Olvidar(const AId: string);
begin
  FCerrojo.Enter;
  try
    FConversaciones.Remove(AId);
  finally
    FCerrojo.Leave;
  end;
end;

function TAlmacenConversaciones.Cantidad: Integer;
begin
  FCerrojo.Enter;
  try
    Result := Integer(FConversaciones.Count);
  finally
    FCerrojo.Leave;
  end;
end;

end.
