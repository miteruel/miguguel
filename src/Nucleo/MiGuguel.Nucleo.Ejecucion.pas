// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Ejecucion;

interface

uses
  System.SysUtils;

type
  /// <summary>Estado de la última ejecución de una carpeta.</summary>
  TEstadoEjecucion = record
    /// <summary>True mientras el comando está en marcha.</summary>
    Activa: Boolean;
    Linea: string;
    /// <summary>Código de salida; -1 mientras corre, -2 si se agotó el tiempo.</summary>
    Codigo: Integer;
    /// <summary>Final de la salida (como mucho MaximoSalida caracteres).</summary>
    Salida: string;
    Inicio: TDateTime;
  end;

  /// <summary>
  /// Ejecuta comandos de instalación, compilación o arranque de un proyecto, en segundo plano. Solo se llama con
  /// líneas que la ficha ha leído del disco (el controlador comprueba que coinciden). Hay como máximo
  /// MaxSimultaneas comandos a la vez y uno por carpeta. Cada uno tiene TiempoMaximoMs; si se agota, se termina.
  /// </summary>
  TEjecuciones = class sealed
  public const
    MaxSimultaneas = 2;
    TiempoMaximoMs = 300000;
    MaximoSalida = 20000;
  public
    /// <summary>True si la ruta existe y no contiene caracteres que cmd.exe interpretaría.</summary>
    class function RutaSegura(const ARuta: string): Boolean; static;
    /// <summary>True si la línea no contiene caracteres de control de cmd.exe (la línea sí puede llevar comillas).</summary>
    class function LineaSegura(const ALinea: string): Boolean; static;
    /// <summary>
    /// Empieza el comando en segundo plano. False con AMotivo si ya hay uno en la carpeta o demasiados en marcha.
    /// </summary>
    class function Iniciar(AId: Integer; const ARuta, ALinea: string; out AMotivo: string): Boolean; static;
    /// <summary>Estado de la última ejecución de la carpeta. Vacío si nunca se ha ejecutado nada.</summary>
    class function Estado(AId: Integer): TEstadoEjecucion; static;
  end;

/// <summary>Ejecuta la línea con cmd.exe en la carpeta y devuelve el código de salida y la salida. El llamador no tiene el lock.</summary>
function EjecutarLinea(const ARuta, ALinea: string; out ACodigo: Integer; out ASalida: string): Boolean;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.Generics.Collections,
  System.IOUtils,
  System.SyncObjs,
  Winapi.Windows;

type
  /// <summary>Hilo que ejecuta el comando y guarda el resultado en el estado de la carpeta.</summary>
  THiloEjecucion = class(TThread)
  strict private
    FId: Integer;
    FRuta: string;
    FLinea: string;
  protected
    procedure Execute; override;
  public
    constructor Crear(AId: Integer; const ARuta, ALinea: string);
  end;

var
  GBloqueo: TCriticalSection;
  GEstados: TDictionary<Integer, TEstadoEjecucion>;
  GActivas: Integer;

/// <summary>Ejecuta la línea con cmd.exe en la carpeta y devuelve el código de salida y la salida. El llamador no tiene el lock.</summary>
function EjecutarLinea(const ARuta, ALinea: string; out ACodigo: Integer; out ASalida: string): Boolean;
var
  LTmp, LComando: string;
  LInfo: TStartupInfo;
  LProceso: TProcessInformation;
  LEspera, LCodigo: DWORD;
  LBytes: TBytes;
  LCodificacion: TEncoding;
begin
  Result := False;
  ACodigo := -1;
  ASalida := '';
  LTmp := TPath.GetTempFileName;
  try
    LComando := 'cmd.exe /d /s /c "cd /d "' + ARuta + '" && ' + ALinea + ' > "' + LTmp + '" 2>&1"';
    UniqueString(LComando);
    FillChar(LInfo, SizeOf(LInfo), 0);
    LInfo.cb := SizeOf(LInfo);
    FillChar(LProceso, SizeOf(LProceso), 0);
    if not CreateProcessW(nil, PChar(LComando), nil, nil, False, CREATE_NO_WINDOW, nil, nil, LInfo, LProceso) then
    begin
      ASalida := Tr('No se pudo iniciar el proceso.');
      Exit;
    end;
    Result := True;
    try
      LEspera := WaitForSingleObject(LProceso.hProcess, TEjecuciones.TiempoMaximoMs);
      if LEspera = WAIT_TIMEOUT then
      begin
        TerminateProcess(LProceso.hProcess, 1);
        ACodigo := -2;
      end
      else
      begin
        GetExitCodeProcess(LProceso.hProcess, LCodigo);
        ACodigo := Integer(LCodigo);
      end;
    finally
      CloseHandle(LProceso.hThread);
      CloseHandle(LProceso.hProcess);
    end;

    // La salida de cmd.exe va en la página de códigos de la consola, no en UTF-8.
    if TFile.Exists(LTmp) then
    begin
      LBytes := TFile.ReadAllBytes(LTmp);
      // GetEncoding devuelve una instancia nueva: hay que liberarla.
      LCodificacion := TEncoding.GetEncoding(Integer(GetOEMCP));
      try
        ASalida := LCodificacion.GetString(LBytes);
      finally
        LCodificacion.Free;
      end;
      if Length(ASalida) > TEjecuciones.MaximoSalida then
        ASalida := '...' + Copy(ASalida, Length(ASalida) - TEjecuciones.MaximoSalida + 1, MaxInt);
    end;
    if ACodigo = -2 then
      ASalida := ASalida + sLineBreak + Tr('Tiempo agotado; proceso terminado.');
  finally
    if TFile.Exists(LTmp) then
      TFile.Delete(LTmp);
  end;
end;

constructor THiloEjecucion.Crear(AId: Integer; const ARuta, ALinea: string);
begin
  inherited Create(False);
  FreeOnTerminate := True;
  FId := AId;
  FRuta := ARuta;
  FLinea := ALinea;
end;

procedure THiloEjecucion.Execute;
var
  LCodigo: Integer;
  LSalida: string;
  LEstado: TEstadoEjecucion;
begin
  try
    if not EjecutarLinea(FRuta, FLinea, LCodigo, LSalida) then
      LCodigo := -3;
  except
    on E: Exception do
    begin
      LCodigo := -3;
      LSalida := TrF('Error al ejecutar: %s', [E.Message]);
    end;
  end;

  GBloqueo.Enter;
  try
    LEstado := GEstados[FId];
    LEstado.Activa := False;
    LEstado.Codigo := LCodigo;
    LEstado.Salida := LSalida;
    GEstados[FId] := LEstado;
    Dec(GActivas);
  finally
    GBloqueo.Leave;
  end;
end;

/// <summary>Caracteres que no pueden aparecer en la ruta: cmd.exe los interpreta o rompen la comilla.</summary>
const
  CaracteresRutaProhibidos = '"&|<>^%!';
  CaracteresLineaProhibidos = '&|<>^%!';

class function TEjecuciones.RutaSegura(const ARuta: string): Boolean;
var
  LCaracter: Char;
begin
  Result := (ARuta <> '') and TDirectory.Exists(ARuta);
  if not Result then
    Exit;
  for LCaracter in ARuta do
    if (Pos(LCaracter, CaracteresRutaProhibidos) > 0) or (Ord(LCaracter) < 32) then
      Exit(False);
end;

class function TEjecuciones.LineaSegura(const ALinea: string): Boolean;
var
  LCaracter: Char;
begin
  Result := ALinea <> '';
  for LCaracter in ALinea do
    if (Pos(LCaracter, CaracteresLineaProhibidos) > 0) or (Ord(LCaracter) < 32) then
      Exit(False);
end;

class function TEjecuciones.Iniciar(AId: Integer; const ARuta, ALinea: string; out AMotivo: string): Boolean;
var
  LEstado: TEstadoEjecucion;
begin
  Result := False;
  AMotivo := '';
  if not RutaSegura(ARuta) then
  begin
    AMotivo := Tr('La carpeta no existe o su ruta no se puede usar para ejecutar comandos.');
    Exit;
  end;
  if not LineaSegura(ALinea) then
  begin
    AMotivo := Tr('El comando contiene caracteres no permitidos.');
    Exit;
  end;

  GBloqueo.Enter;
  try
    if GEstados.TryGetValue(AId, LEstado) and LEstado.Activa then
    begin
      AMotivo := Tr('Ya hay un comando en curso en esta carpeta.');
      Exit;
    end;
    if GActivas >= MaxSimultaneas then
    begin
      AMotivo := TrF('Hay demasiados comandos en curso (máximo %d). Espera a que terminen.', [MaxSimultaneas]);
      Exit;
    end;
    LEstado := Default(TEstadoEjecucion);
    LEstado.Activa := True;
    LEstado.Linea := ALinea;
    LEstado.Codigo := -1;
    LEstado.Inicio := Now;
    GEstados.AddOrSetValue(AId, LEstado);
    Inc(GActivas);
  finally
    GBloqueo.Leave;
  end;

  // El hilo se libera solo al terminar; su estado ya está marcado como activo.
  THiloEjecucion.Crear(AId, ARuta, ALinea);
  Result := True;
end;

class function TEjecuciones.Estado(AId: Integer): TEstadoEjecucion;
begin
  GBloqueo.Enter;
  try
    if not GEstados.TryGetValue(AId, Result) then
      Result := Default(TEstadoEjecucion);
  finally
    GBloqueo.Leave;
  end;
end;

initialization
  GBloqueo := TCriticalSection.Create;
  GEstados := TDictionary<Integer, TEstadoEjecucion>.Create;

finalization
  // Los hilos en marcha terminan con el proceso; aquí solo se liberan las estructuras.
  GEstados.Free;
  GBloqueo.Free;

end.
