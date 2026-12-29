// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Avance;

// El avance real de una tarea larga y su cancelación, por hilo. Quien atiende una llamada MCP crea un IAvance y lo fija en su
// hilo (TAvance.Fijar); quien hace el trabajo, en cualquier capa, llama a TAvance.Informar con lo que lleva hecho y a
// TAvance.ComprobarCancelado entre paso y paso. Sin avance fijado, las dos cosas no hacen nada: el código de siempre (la web, el
// indexador, las pruebas) no cambia.
//
// Tramos: una tarea que hace otras (auditoria_completa hace siete informes) reparte su 0..1 entre ellas con Entrar/Salir, y lo
// que informe cada una se encaja en su tramo. Así el avance no retrocede nunca, como exige MCP para notifications/progress.
//
// Cancelación: notifications/cancelled llega en otra petición, a otro hilo. Por eso cada llamada se registra con su id
// (Registrar/Olvidar) y CancelarPeticion la encuentra. La tarea lo nota en su siguiente ComprobarCancelado.

interface

uses
  System.SysUtils;

type
  /// <summary>La tarea se canceló a petición del cliente (notifications/cancelled). No es un fallo.</summary>
  EAvanceCancelado = class(Exception);

  IAvance = interface
    ['{6B0D3A51-0C2F-4E7B-9A63-2D1E5C8F7A40}']
    /// <summary>Avance en milésimas (0..1000) y qué se está haciendo. No retrocede: un valor menor solo cambia el mensaje.</summary>
    procedure Informar(AMilesimas: Integer; const AMensaje: string);
    procedure Cancelar;
    function Cancelado: Boolean;
    /// <summary>El último avance. True si cambió desde la última vez que se leyó.</summary>
    function Leer(out AMilesimas: Integer; out AMensaje: string): Boolean;
  end;

  /// <summary>Un avance que se puede leer desde otro hilo (el que manda las notificaciones).</summary>
  TAvanceCompartido = class(TInterfacedObject, IAvance)
  strict private
    FCerrojo: TObject;
    FMilesimas: Integer;
    FMensaje: string;
    FCambiado: Boolean;
    FCancelado: Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Informar(AMilesimas: Integer; const AMensaje: string);
    procedure Cancelar;
    function Cancelado: Boolean;
    function Leer(out AMilesimas: Integer; out AMensaje: string): Boolean;
  end;

  TAvance = class sealed
  public const
    /// <summary>Tramos anidados como mucho (Entrar dentro de Entrar). Más allá, el avance se queda en el último tramo.</summary>
    MaxNivel = 8;
  public
    /// <summary>
    /// Fija el avance del hilo que llama (nil: ninguno). Quien lo fija debe mantener su referencia mientras el hilo lo use y
    /// fijar nil al acabar: el hilo solo guarda el puntero.
    /// </summary>
    class procedure Fijar(const AAvance: IAvance); static;
    class function Actual: IAvance; static;
    /// <summary>Lleva AHecho de ATotal (dentro del tramo actual) y qué hace. Sin avance fijado no hace nada.</summary>
    class procedure Informar(AHecho, ATotal: Int64; const AMensaje: string); static;
    /// <summary>Empieza la parte AIndice (desde 0) de ATotal partes del tramo actual, que pasa a ser el de esa parte.</summary>
    class procedure Entrar(AIndice, ATotal: Integer; const AMensaje: string); static;
    /// <summary>Vuelve al tramo de antes de Entrar.</summary>
    class procedure Salir; static;
    class function Cancelado: Boolean; static;
    /// <summary>Lanza EAvanceCancelado si se pidió cancelar la tarea del hilo.</summary>
    class procedure ComprobarCancelado; static;
    /// <summary>Anota la llamada AId (el id JSON-RPC tal cual) para que notifications/cancelled la encuentre.</summary>
    class procedure Registrar(const AId: string; const AAvance: IAvance); static;
    class procedure Olvidar(const AId: string); static;
    /// <summary>Cancela la llamada AId si sigue en marcha. False si no hay ninguna con ese id.</summary>
    class function CancelarPeticion(const AId: string): Boolean; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.Math,
  System.SyncObjs;

type
  TTramo = record
    Base: Double;
    Ancho: Double;
  end;

threadvar
  GActual: Pointer;
  GNivel: Integer;
  GTramos: array[0..TAvance.MaxNivel] of TTramo;

var
  GCerrojo: TCriticalSection;
  GPeticiones: TDictionary<string, IAvance>;

{ TAvanceCompartido }

constructor TAvanceCompartido.Create;
begin
  inherited Create;
  FCerrojo := TObject.Create;
end;

destructor TAvanceCompartido.Destroy;
begin
  FCerrojo.Free;
  inherited;
end;

procedure TAvanceCompartido.Informar(AMilesimas: Integer; const AMensaje: string);
begin
  TMonitor.Enter(FCerrojo);
  try
    AMilesimas := EnsureRange(AMilesimas, 0, 1000);
    if (AMilesimas > FMilesimas) or (AMensaje <> FMensaje) then
      FCambiado := True;
    FMilesimas := Max(FMilesimas, AMilesimas);
    FMensaje := AMensaje;
  finally
    TMonitor.Exit(FCerrojo);
  end;
end;

procedure TAvanceCompartido.Cancelar;
begin
  TMonitor.Enter(FCerrojo);
  try
    FCancelado := True;
  finally
    TMonitor.Exit(FCerrojo);
  end;
end;

function TAvanceCompartido.Cancelado: Boolean;
begin
  TMonitor.Enter(FCerrojo);
  try
    Result := FCancelado;
  finally
    TMonitor.Exit(FCerrojo);
  end;
end;

function TAvanceCompartido.Leer(out AMilesimas: Integer; out AMensaje: string): Boolean;
begin
  TMonitor.Enter(FCerrojo);
  try
    AMilesimas := FMilesimas;
    AMensaje := FMensaje;
    Result := FCambiado;
    FCambiado := False;
  finally
    TMonitor.Exit(FCerrojo);
  end;
end;

{ TAvance }

class procedure TAvance.Fijar(const AAvance: IAvance);
begin
  GActual := Pointer(AAvance);
  GNivel := 0;
  GTramos[0].Base := 0;
  GTramos[0].Ancho := 1;
end;

class function TAvance.Actual: IAvance;
begin
  Result := IAvance(GActual);
end;

class procedure TAvance.Informar(AHecho, ATotal: Int64; const AMensaje: string);
var
  LFraccion: Double;
begin
  if GActual = nil then
    Exit;
  if ATotal > 0 then
    LFraccion := EnsureRange(AHecho / ATotal, 0, 1)
  else
    LFraccion := 0;
  IAvance(GActual).Informar(Integer(Round((GTramos[GNivel].Base + GTramos[GNivel].Ancho * LFraccion) * 1000)), AMensaje);
end;

class procedure TAvance.Entrar(AIndice, ATotal: Integer; const AMensaje: string);
var
  LTramo: TTramo;
begin
  if GActual = nil then
    Exit;
  LTramo := GTramos[GNivel];
  if ATotal > 0 then
  begin
    LTramo.Base := LTramo.Base + LTramo.Ancho * EnsureRange(AIndice, 0, ATotal) / ATotal;
    LTramo.Ancho := LTramo.Ancho / ATotal;
  end;
  if GNivel < MaxNivel then
    Inc(GNivel);
  GTramos[GNivel] := LTramo;
  Informar(0, 1, AMensaje);
end;

class procedure TAvance.Salir;
begin
  if (GActual <> nil) and (GNivel > 0) then
    Dec(GNivel);
end;

class function TAvance.Cancelado: Boolean;
begin
  Result := (GActual <> nil) and IAvance(GActual).Cancelado;
end;

class procedure TAvance.ComprobarCancelado;
begin
  if Cancelado then
    raise EAvanceCancelado.Create(Tr('Cancelada a petición del cliente (notifications/cancelled).'));
end;

class procedure TAvance.Registrar(const AId: string; const AAvance: IAvance);
begin
  if (AId = '') or (AAvance = nil) then
    Exit;
  GCerrojo.Enter;
  try
    GPeticiones.AddOrSetValue(AId, AAvance);
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TAvance.Olvidar(const AId: string);
begin
  GCerrojo.Enter;
  try
    GPeticiones.Remove(AId);
  finally
    GCerrojo.Leave;
  end;
end;

class function TAvance.CancelarPeticion(const AId: string): Boolean;
var
  LAvance: IAvance;
begin
  GCerrojo.Enter;
  try
    Result := GPeticiones.TryGetValue(AId, LAvance);
  finally
    GCerrojo.Leave;
  end;
  if Result then
    LAvance.Cancelar;
end;

initialization
  GCerrojo := TCriticalSection.Create;
  GPeticiones := TDictionary<string, IAvance>.Create;

finalization
  FreeAndNil(GPeticiones);
  FreeAndNil(GCerrojo);

end.
