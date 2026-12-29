// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Docker;

// Comprueba si Docker está instalado en este ordenador. Solo ejecuta órdenes fijas de consulta (docker --version y
// docker compose version); nunca recibe texto de nadie para el sistema.

interface

type
  TEstadoDocker = record
    Instalado: Boolean;
    Version: string;
    Compose: Boolean;
    Detalle: string;
  end;

  TDocker = class sealed
  public const
    TiempoMaximoMs = 10000;
  public
    /// <summary>Estado de Docker en este ordenador. No lanza excepciones: si no está, Instalado es False.</summary>
    class function Estado: TEstadoDocker; static;
    /// <summary>Resumen de una línea, para el panel, las parejas y el MCP.</summary>
    class function Resumen(const AEstado: TEstadoDocker): string; static;
    /// <summary>Contenedores cuyo nombre empieza por «docker-» (los del compose de MiGuguel): nombre, estado y puertos.</summary>
    class function Contenedores: string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.LanzarProceso,
  System.StrUtils,
  System.SysUtils,
  System.IOUtils,
  Winapi.Windows;

/// <summary>Ejecuta una orden de consola y devuelve su salida y su código. False si no se pudo lanzar.</summary>
function Lanzar(const ALinea: string; out ASalida: string; out ACodigo: Integer): Boolean;
var
  LTmp, LOrden: string;
  LSeguridad: TSecurityAttributes;
  LInfo: TStartupInfoW;
  LProceso: TProcessInformation;
  LSalida, LEntrada: THandle;
  LCodigo: DWORD;
begin
  ASalida := '';
  ACodigo := -1;
  Result := False;
  LTmp := TPath.GetTempFileName;
  LSalida := INVALID_HANDLE_VALUE;
  LEntrada := INVALID_HANDLE_VALUE;
  try
    FillChar(LSeguridad, SizeOf(LSeguridad), 0);
    LSeguridad.nLength := SizeOf(LSeguridad);
    LSeguridad.bInheritHandle := True;
    LSalida := CreateFileW(PChar(LTmp), GENERIC_WRITE, FILE_SHARE_READ, @LSeguridad, CREATE_ALWAYS,
      FILE_ATTRIBUTE_NORMAL, 0);
    LEntrada := CreateFileW('NUL', GENERIC_READ, FILE_SHARE_READ or FILE_SHARE_WRITE, @LSeguridad, OPEN_EXISTING, 0, 0);
    LOrden := 'cmd.exe /d /c ' + ALinea;
    UniqueString(LOrden);

    FillChar(LInfo, SizeOf(LInfo), 0);
    LInfo.cb := SizeOf(LInfo);
    LInfo.dwFlags := STARTF_USESTDHANDLES;
    LInfo.hStdInput := LEntrada;
    LInfo.hStdOutput := LSalida;
    LInfo.hStdError := LSalida;
    FillChar(LProceso, SizeOf(LProceso), 0);
    if not TLanzarProceso.Crear(LOrden, CREATE_NO_WINDOW, nil, '', LInfo, [LEntrada, LSalida], LProceso) then
      Exit;
    Result := True;
    try
      if WaitForSingleObject(LProceso.hProcess, TDocker.TiempoMaximoMs) = WAIT_TIMEOUT then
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
  finally
    if LSalida <> INVALID_HANDLE_VALUE then
      CloseHandle(LSalida);
    if LEntrada <> INVALID_HANDLE_VALUE then
      CloseHandle(LEntrada);
  end;

  if TFile.Exists(LTmp) then
  begin
    ASalida := TEncoding.UTF8.GetString(TFile.ReadAllBytes(LTmp)).Trim;
    TFile.Delete(LTmp);
  end;
end;

class function TDocker.Estado: TEstadoDocker;
var
  LSalida: string;
  LCodigo: Integer;
begin
  Result := Default(TEstadoDocker);
  if Lanzar('docker --version', LSalida, LCodigo) and (LCodigo = 0) and LSalida.StartsWith('Docker') then
  begin
    Result.Instalado := True;
    Result.Version := LSalida;
    if Lanzar('docker compose version', LSalida, LCodigo) and (LCodigo = 0) then
      Result.Compose := True;
  end
  else
    Result.Detalle := TrF('docker no responde en este ordenador (código %d).', [LCodigo]);
end;

class function TDocker.Resumen(const AEstado: TEstadoDocker): string;
begin
  if AEstado.Instalado then
  begin
    if AEstado.Compose then
      Result := TrF('Docker instalado: %s · compose disponible', [AEstado.Version])
    else
      Result := TrF('Docker instalado: %s · sin compose', [AEstado.Version]);
  end
  else
    Result := Tr('Docker no está instalado en este ordenador.');
end;

class function TDocker.Contenedores: string;
var
  LSalida: string;
  LCodigo: Integer;
begin
  // Orden fija de consulta: solo lista contenedores, no cambia nada.
  if not Lanzar('docker ps -a --filter "name=docker-" --format "{{.Names}} · {{.Status}} · {{.Ports}}"', LSalida, LCodigo) then
    Exit(Tr('No se puede ejecutar docker ps.'));
  if LCodigo <> 0 then
    Exit(TrF('docker ps ha fallado (código %d): %s', [LCodigo, Trim(LSalida)]));
  Result := Trim(LSalida);
  if Result = '' then
    Result := Tr('Ningún contenedor de MiGuguel (nombre «docker-...»).');
end;

end.
