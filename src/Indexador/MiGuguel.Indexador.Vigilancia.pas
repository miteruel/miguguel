// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Indexador.Vigilancia;

interface

uses
  System.Classes,
  System.Generics.Collections,
  System.SyncObjs,
  System.SysUtils,
  FireDAC.Comp.Client;

type
  /// <summary>
  /// Se llama cuando una carpeta vigilada ha dejado de cambiar. Devuelve True si el trabajo se puso en cola; si
  /// devuelve False (por ejemplo, porque ya está indexando) el vigilante lo vuelve a intentar pasado el tiempo de espera.
  /// </summary>
  TAlCambiarCarpeta = reference to function(ATrabajoId: Integer): Boolean;

  /// <summary>Decide si un cambio en el sistema de archivos merece reindexar el trabajo.</summary>
  TFiltroCambios = class sealed
  public
    /// <summary>
    /// ARutaRelativa es la ruta del cambio dentro de la raíz. Es relevante si ninguna carpeta del camino está excluida
    /// y el archivo tiene una de las extensiones del trabajo. Un nombre sin extensión puede ser una carpeta que se
    /// crea, se borra o se mueve con archivos dentro, así que también cuenta.
    /// </summary>
    class function Relevante(const ARutaRelativa: string; const AExtensiones, AExclusiones: TArray<string>): Boolean; static;
  end;

  /// <summary>
  /// Vigila una carpeta (con sus subcarpetas) con ReadDirectoryChangesW. Los cambios relevantes se agrupan: cuando
  /// pasa AEsperaMs sin cambios nuevos (o 10 veces ese tiempo desde el primero) se llama a AAlCambiar una vez.
  /// </summary>
  THiloVigilante = class(TThread)
  strict private
    FRuta: string;
    FTrabajoId: Integer;
    FExtensiones: TArray<string>;
    FExclusiones: TArray<string>;
    FEsperaMs: Cardinal;
    FAlCambiar: TAlCambiarCarpeta;
    FParada: TEvent;
    FError: string;
    function ProcesarBloque(const ABuffer; ABytes: Cardinal): Boolean;
  protected
    procedure Execute; override;
  public
    constructor Create(const ARuta: string; ATrabajoId: Integer; const AExtensiones, AExclusiones: TArray<string>;
      AEsperaMs: Cardinal; AAlCambiar: TAlCambiarCarpeta);
    destructor Destroy; override;
    /// <summary>Pide parar y espera a que el hilo termine.</summary>
    procedure Detener;
    /// <summary>Motivo por el que no se pudo vigilar (carpeta inaccesible), o vacío.</summary>
    property Error: string read FError;
  end;

  /// <summary>
  /// Mantiene un vigilante por cada trabajo con «vigilar» activado. Sincronizar lee la base y arranca, para o
  /// reinicia los vigilantes según haya cambiado la configuración de los trabajos.
  /// </summary>
  TVigilancia = class
  strict private type
    TEntrada = record
      Hilo: THiloVigilante;
      Huella: string;
    end;
  strict private
    FCerrojo: TCriticalSection;
    FEntradas: TDictionary<Integer, TEntrada>;
    FEsperaMs: Cardinal;
    FAlCambiar: TAlCambiarCarpeta;
  public
    constructor Create(AEsperaSegundos: Integer; AAlCambiar: TAlCambiarCarpeta);
    destructor Destroy; override;
    /// <summary>
    /// Alinea los vigilantes con los trabajos de la base. Con APonerseAlDia, los trabajos vigilados ya terminados se
    /// reindexan una vez (barato: solo se leen los archivos que cambiaron) para recoger lo que cambió con MiGuguel cerrado.
    /// </summary>
    procedure Sincronizar(AConexion: TFDConnection; APonerseAlDia: Boolean = False);
    function EstaVigilado(ATrabajoId: Integer): Boolean;
    function Cantidad: Integer;
    /// <summary>Para todos los vigilantes.</summary>
    procedure DetenerTodo;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  Winapi.Windows,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Exclusiones;

const
  TamanoBuffer = 64 * 1024;
  // Cambios de nombre, de tamaño y de fecha de escritura; también la creación y el borrado.
  FiltroNotificacion = FILE_NOTIFY_CHANGE_FILE_NAME or FILE_NOTIFY_CHANGE_DIR_NAME or FILE_NOTIFY_CHANGE_SIZE or
    FILE_NOTIFY_CHANGE_LAST_WRITE or FILE_NOTIFY_CHANGE_CREATION;

type
  /// <summary>Cabecera de FILE_NOTIFY_INFORMATION; el nombre (UTF-16, sin terminador) sigue a continuación.</summary>
  TNotificacion = record
    SiguienteDesplazamiento: Cardinal;
    Accion: Cardinal;
    LongitudNombre: Cardinal;
  end;
  PNotificacion = ^TNotificacion;

{ TFiltroCambios }

class function TFiltroCambios.Relevante(const ARutaRelativa: string; const AExtensiones, AExclusiones: TArray<string>): Boolean;
var
  LPartes: TArray<string>;
  LParte, LExtension, LCandidata: string;
  I: Integer;
begin
  Result := False;
  if ARutaRelativa = '' then
    Exit;
  LPartes := ARutaRelativa.Split(['\', '/']);
  for LParte in LPartes do
    if (LParte <> '') and TExclusiones.EsExcluido(LParte, AExclusiones) then
      Exit;

  LExtension := LowerCase(Copy(ExtractFileExt(LPartes[High(LPartes)]), 2, MaxInt));
  if LExtension = '' then
    Exit(True);
  for I := 0 to Integer(Length(AExtensiones)) - 1 do
  begin
    LCandidata := LowerCase(AExtensiones[I]);
    if LCandidata.StartsWith('.') then
      LCandidata := Copy(LCandidata, 2, MaxInt);
    if LCandidata = LExtension then
      Exit(True);
  end;
end;

{ THiloVigilante }

constructor THiloVigilante.Create(const ARuta: string; ATrabajoId: Integer; const AExtensiones,
  AExclusiones: TArray<string>; AEsperaMs: Cardinal; AAlCambiar: TAlCambiarCarpeta);
begin
  inherited Create(True);
  FreeOnTerminate := False;
  FRuta := ARuta;
  FTrabajoId := ATrabajoId;
  FExtensiones := AExtensiones;
  FExclusiones := AExclusiones;
  FEsperaMs := AEsperaMs;
  FAlCambiar := AAlCambiar;
  FParada := TEvent.Create(nil, True, False, '');
end;

destructor THiloVigilante.Destroy;
begin
  FParada.Free;
  inherited;
end;

procedure THiloVigilante.Detener;
begin
  FParada.SetEvent;
  if not Finished and Started then
    WaitFor;
end;

function THiloVigilante.ProcesarBloque(const ABuffer; ABytes: Cardinal): Boolean;
var
  LPuntero: PByte;
  LNotificacion: PNotificacion;
  LNombre: string;
begin
  // Cero bytes: el buffer del sistema se desbordó y no se sabe qué cambió. Se asume que algo relevante.
  if ABytes = 0 then
    Exit(True);
  Result := False;
  LPuntero := @ABuffer;
  while True do
  begin
    LNotificacion := PNotificacion(LPuntero);
    SetString(LNombre, PWideChar(LPuntero + SizeOf(TNotificacion)), LNotificacion^.LongitudNombre div SizeOf(WideChar));
    if TFiltroCambios.Relevante(LNombre, FExtensiones, FExclusiones) then
      Result := True;
    if LNotificacion^.SiguienteDesplazamiento = 0 then
      Break;
    Inc(LPuntero, LNotificacion^.SiguienteDesplazamiento);
  end;
end;

procedure THiloVigilante.Execute;
var
  LDirectorio, LEventoLectura: THandle;
  LBuffer: array of Byte;
  LSolape: TOverlapped;
  LManejadores: array[0..1] of THandle;
  LBytes: Cardinal;
  LEspera: Cardinal;
  LResultado: DWORD;
  LLeyendo, LPendiente: Boolean;
  LUltimo, LPrimero, LAhora: UInt64;
begin
  LDirectorio := CreateFile(PChar(FRuta), FILE_LIST_DIRECTORY, FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE,
    nil, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS or FILE_FLAG_OVERLAPPED, 0);
  if LDirectorio = INVALID_HANDLE_VALUE then
  begin
    FError := TrF('No se puede vigilar la carpeta: %s', [SysErrorMessage(GetLastError)]);
    Exit;
  end;
  LEventoLectura := CreateEvent(nil, True, False, nil);
  SetLength(LBuffer, TamanoBuffer);
  LLeyendo := False;
  LPendiente := False;
  LUltimo := 0;
  LPrimero := 0;
  try
    LManejadores[0] := LEventoLectura;
    LManejadores[1] := FParada.Handle;
    while not Terminated do
    begin
      if not LLeyendo then
      begin
        ResetEvent(LEventoLectura);
        FillChar(LSolape, SizeOf(LSolape), 0);
        LSolape.hEvent := LEventoLectura;
        if not ReadDirectoryChangesW(LDirectorio, @LBuffer[0], TamanoBuffer, True, FiltroNotificacion, nil, @LSolape,
          nil) then
        begin
          FError := 'ReadDirectoryChangesW: ' + SysErrorMessage(GetLastError);
          Break;
        end;
        LLeyendo := True;
      end;

      if LPendiente then
      begin
        LAhora := GetTickCount64;
        // Se dispara al pasar FEsperaMs sin cambios nuevos, o a los 10 FEsperaMs del primero (cambios continuos).
        if LAhora >= LUltimo + FEsperaMs then
          LEspera := 0
        else
          LEspera := Cardinal(LUltimo + FEsperaMs - LAhora);
        if (LAhora - LPrimero) >= UInt64(FEsperaMs) * 10 then
          LEspera := 0;
      end
      else
        LEspera := INFINITE;

      LResultado := WaitForMultipleObjects(2, @LManejadores, False, LEspera);
      if LResultado = WAIT_OBJECT_0 then
      begin
        LLeyendo := False;
        if not GetOverlappedResult(LDirectorio, LSolape, LBytes, False) then
        begin
          FError := 'GetOverlappedResult: ' + SysErrorMessage(GetLastError);
          Break;
        end;
        if ProcesarBloque(LBuffer[0], LBytes) then
        begin
          LAhora := GetTickCount64;
          if not LPendiente then
            LPrimero := LAhora;
          LPendiente := True;
          LUltimo := LAhora;
        end;
      end
      else if LResultado = WAIT_TIMEOUT then
      begin
        // Silencio suficiente: se avisa. Si el trabajo no se pudo poner en cola, se reintenta tras otra espera.
        if Assigned(FAlCambiar) and FAlCambiar(FTrabajoId) then
          LPendiente := False
        else
        begin
          LUltimo := GetTickCount64;
          LPrimero := LUltimo;
        end;
      end
      else
        Break;
    end;
  finally
    if LLeyendo then
    begin
      CancelIoEx(LDirectorio, @LSolape);
      GetOverlappedResult(LDirectorio, LSolape, LBytes, True);
    end;
    CloseHandle(LEventoLectura);
    CloseHandle(LDirectorio);
  end;
end;

{ TVigilancia }

constructor TVigilancia.Create(AEsperaSegundos: Integer; AAlCambiar: TAlCambiarCarpeta);
begin
  inherited Create;
  FCerrojo := TCriticalSection.Create;
  FEntradas := TDictionary<Integer, TEntrada>.Create;
  if AEsperaSegundos < 1 then
    AEsperaSegundos := 1;
  FEsperaMs := Cardinal(AEsperaSegundos) * 1000;
  FAlCambiar := AAlCambiar;
end;

destructor TVigilancia.Destroy;
begin
  DetenerTodo;
  FEntradas.Free;
  FCerrojo.Free;
  inherited;
end;

procedure TVigilancia.DetenerTodo;
var
  LEntrada: TEntrada;
begin
  FCerrojo.Enter;
  try
    for LEntrada in FEntradas.Values do
    begin
      LEntrada.Hilo.Detener;
      LEntrada.Hilo.Free;
    end;
    FEntradas.Clear;
  finally
    FCerrojo.Leave;
  end;
end;

function TVigilancia.EstaVigilado(ATrabajoId: Integer): Boolean;
begin
  FCerrojo.Enter;
  try
    Result := FEntradas.ContainsKey(ATrabajoId);
  finally
    FCerrojo.Leave;
  end;
end;

function TVigilancia.Cantidad: Integer;
begin
  FCerrojo.Enter;
  try
    Result := Integer(FEntradas.Count);
  finally
    FCerrojo.Leave;
  end;
end;

procedure TVigilancia.Sincronizar(AConexion: TFDConnection; APonerseAlDia: Boolean);
var
  LTrabajos: TArray<TTrabajo>;
  LTrabajo: TTrabajo;
  LEntrada: TEntrada;
  LVigilados: TDictionary<Integer, string>;
  LParar: TList<Integer>;
  LId: Integer;
  LHuella: string;
begin
  // Se lee la base antes de tomar el cerrojo propio: los repositorios toman el de la conexión.
  LTrabajos := TRepositorioTrabajos.Listar(AConexion);
  LVigilados := TDictionary<Integer, string>.Create;
  LParar := TList<Integer>.Create;
  FCerrojo.Enter;
  try
    for LTrabajo in LTrabajos do
      if LTrabajo.Vigilar then
        LVigilados.Add(LTrabajo.Id, LTrabajo.RutaRaiz + '|' + string.Join(',', LTrabajo.Extensiones) + '|' +
          string.Join(',', LTrabajo.Exclusiones));

    // Se paran los vigilantes de trabajos eliminados, sin vigilancia o con otra configuración.
    for LId in FEntradas.Keys do
      if (not LVigilados.TryGetValue(LId, LHuella)) or (LHuella <> FEntradas[LId].Huella) then
        LParar.Add(LId);
    for LId in LParar do
    begin
      LEntrada := FEntradas[LId];
      LEntrada.Hilo.Detener;
      LEntrada.Hilo.Free;
      FEntradas.Remove(LId);
    end;

    for LTrabajo in LTrabajos do
      if LTrabajo.Vigilar and not FEntradas.ContainsKey(LTrabajo.Id) then
      begin
        LEntrada.Huella := LVigilados[LTrabajo.Id];
        LEntrada.Hilo := THiloVigilante.Create(LTrabajo.RutaRaiz, LTrabajo.Id, LTrabajo.Extensiones,
          LTrabajo.Exclusiones, FEsperaMs, FAlCambiar);
        LEntrada.Hilo.Start;
        FEntradas.Add(LTrabajo.Id, LEntrada);
      end;
  finally
    FCerrojo.Leave;
    LParar.Free;
    LVigilados.Free;
  end;

  // Fuera del cerrojo: encolar toma otros cerrojos.
  if APonerseAlDia and Assigned(FAlCambiar) then
    for LTrabajo in LTrabajos do
      if LTrabajo.Vigilar and (LTrabajo.Estado = EstadoTerminado) then
        FAlCambiar(LTrabajo.Id);
end;

end.
