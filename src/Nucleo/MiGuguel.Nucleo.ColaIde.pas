// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.ColaIde;

interface

type
  /// <summary>
  /// Los «abre este archivo en esta línea» que la extensión de Delphi (carpeta ide\) recoge preguntando cada segundo. El
  /// IDE no abre ningún puerto. Vive en memoria: lo que nadie recoge a tiempo se retira, y quien lo pidió abre el archivo como
  /// siempre. Con varios Delphi abiertos, lo recoge el primero que pregunte.
  /// </summary>
  TColaIde = class sealed
  public const
    /// <summary>Sin preguntar en este tiempo, se da por cerrado el IDE (o la extensión).</summary>
    PresenciaMs = 3500;
    EsperaMs = 2500;
  public
    /// <summary>
    /// True si la extensión puede abrirlo: solo .pas e .inc. Un .dpr o un .dpk cerraría el proyecto abierto para abrir el suyo, y
    /// un .dfm se abre con su unidad.
    /// </summary>
    class function Vale(const ARuta: string): Boolean; static;
    class function Presente: Boolean; static;
    /// <summary>Deja el pedido y espera a que el IDE lo recoja. False si no hay IDE o no lo recogió: el pedido se retira.</summary>
    class function Abrir(const ARuta: string; ALinea: Integer; AEsperaMs: Cardinal = EsperaMs): Boolean; static;
    /// <summary>Lo llama la extensión: cuenta como señal de vida y devuelve el pedido más antiguo, si hay.</summary>
    class function Recoger(out ARuta: string; out ALinea: Integer): Boolean; static;
    /// <summary>Olvida la señal de vida (pruebas).</summary>
    class procedure Olvidar; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.StrUtils,
  System.SyncObjs,
  System.SysUtils,
  Winapi.Windows;

type
  TPedido = class
    Ruta: string;
    Linea: Integer;
    Recogido: TEvent;
    constructor Create(const ARuta: string; ALinea: Integer);
    destructor Destroy; override;
  end;

var
  GCerrojo: TCriticalSection;
  GPedidos: TList<TPedido>;
  // 0: nunca ha preguntado.
  GUltima: UInt64;

constructor TPedido.Create(const ARuta: string; ALinea: Integer);
begin
  inherited Create;
  Ruta := ARuta;
  Linea := ALinea;
  Recogido := TEvent.Create(nil, True, False, '');
end;

destructor TPedido.Destroy;
begin
  Recogido.Free;
  inherited;
end;

class function TColaIde.Vale(const ARuta: string): Boolean;
begin
  Result := MatchText(TPath.GetExtension(ARuta), ['.pas', '.inc']);
end;

class function TColaIde.Presente: Boolean;
begin
  GCerrojo.Enter;
  try
    Result := (GUltima <> 0) and (GetTickCount64 - GUltima <= PresenciaMs);
  finally
    GCerrojo.Leave;
  end;
end;

class function TColaIde.Abrir(const ARuta: string; ALinea: Integer; AEsperaMs: Cardinal): Boolean;
var
  LPedido: TPedido;
begin
  if not Vale(ARuta) or not Presente then
    Exit(False);
  LPedido := TPedido.Create(ARuta, ALinea);
  try
    GCerrojo.Enter;
    try
      GPedidos.Add(LPedido);
    finally
      GCerrojo.Leave;
    end;
    LPedido.Recogido.WaitFor(AEsperaMs);
    GCerrojo.Enter;
    try
      // Se mira con el cerrojo: si sigue en la lista, nadie lo recogió ni lo recogerá.
      Result := GPedidos.Remove(LPedido) < 0;
    finally
      GCerrojo.Leave;
    end;
  finally
    LPedido.Free;
  end;
end;

class function TColaIde.Recoger(out ARuta: string; out ALinea: Integer): Boolean;
var
  LPedido: TPedido;
begin
  ARuta := '';
  ALinea := 0;
  GCerrojo.Enter;
  try
    GUltima := GetTickCount64;
    Result := GPedidos.Count > 0;
    if not Result then
      Exit;
    LPedido := GPedidos[0];
    GPedidos.Delete(0);
    ARuta := LPedido.Ruta;
    ALinea := LPedido.Linea;
    LPedido.Recogido.SetEvent;
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TColaIde.Olvidar;
begin
  GCerrojo.Enter;
  try
    GUltima := 0;
  finally
    GCerrojo.Leave;
  end;
end;

initialization
  GCerrojo := TCriticalSection.Create;
  GPedidos := TList<TPedido>.Create;

finalization
  GPedidos.Free;
  GCerrojo.Free;

end.
