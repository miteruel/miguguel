// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.ProcesoExterno;

// Lanza un ejecutable de terceros (pastree, Atlas...) sin ventana, con la salida estándar y la de errores recogidas en archivos
// aparte y con un tiempo máximo. Lo comparten los plugins que ejecutan un programa externo.

interface

type
  TProcesoExterno = class sealed
  public const
    /// <summary>Código que devuelve Ejecutar si no se pudo lanzar el proceso.</summary>
    NoSeLanzo = -1;
    /// <summary>Código que devuelve Ejecutar si se agotó el tiempo (el proceso se corta).</summary>
    TiempoAgotado = -2;
  public
    /// <summary>
    /// Ejecuta AExe con la línea de argumentos dada, sin ventana, en la carpeta ACarpeta (vacía: la actual). Devuelve el código de salida,
    /// NoSeLanzo o TiempoAgotado. La entrada estándar es NUL, así que un programa que espera órdenes por ella termina enseguida.
    /// </summary>
    class function Ejecutar(const AExe, AArgumentos, ACarpeta: string; ATiempoMs: Integer;
      out ASalida, AErrores: string): Integer; static;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.SysUtils,
  Winapi.Windows,
  MiGuguel.Nucleo.Git,
  MiGuguel.Nucleo.LanzarProceso;

/// <summary>
/// Lee un archivo de salida aunque un proceso hijo lo siga teniendo abierto (acceso compartido) y lo borra si puede: un borrado que
/// falla porque lo usa un huérfano no debe romper la llamada.
/// </summary>
function LeerYBorrar(const ARuta: string): string;
var
  LFlujo: TFileStream;
  LBytes: TBytes;
begin
  Result := '';
  if not TFile.Exists(ARuta) then
    Exit;
  try
    LFlujo := TFileStream.Create(ARuta, fmOpenRead or fmShareDenyNone);
    try
      SetLength(LBytes, LFlujo.Size);
      if Length(LBytes) > 0 then
        LFlujo.ReadBuffer(LBytes[0], Length(LBytes));
    finally
      LFlujo.Free;
    end;
    Result := TEncoding.UTF8.GetString(LBytes);
  except
    on EInOutError do
      Result := '';
    on EFOpenError do
      Result := '';
  end;
  try
    TFile.Delete(ARuta);
  except
    on EInOutError do
      ;  // lo sigue usando un proceso huérfano: queda en la carpeta temporal
    on EFOpenError do
      ;
  end;
end;

class function TProcesoExterno.Ejecutar(const AExe, AArgumentos, ACarpeta: string; ATiempoMs: Integer;
  out ASalida, AErrores: string): Integer;
var
  LTmpSalida, LTmpErrores, LLinea: string;
  LSeguridad: TSecurityAttributes;
  LInfo: TStartupInfoW;
  LProceso: TProcessInformation;
  LSalida, LErrores, LEntrada: THandle;
  LCodigo: DWORD;
begin
  Result := NoSeLanzo;
  ASalida := '';
  AErrores := '';
  LTmpSalida := TPath.GetTempFileName;
  LTmpErrores := TPath.GetTempFileName;
  LSalida := INVALID_HANDLE_VALUE;
  LErrores := INVALID_HANDLE_VALUE;
  LEntrada := INVALID_HANDLE_VALUE;
  try
    FillChar(LSeguridad, SizeOf(LSeguridad), 0);
    LSeguridad.nLength := SizeOf(LSeguridad);
    LSeguridad.bInheritHandle := True;
    LSalida := CreateFileW(PChar(LTmpSalida), GENERIC_WRITE, FILE_SHARE_READ, @LSeguridad, CREATE_ALWAYS,
      FILE_ATTRIBUTE_NORMAL, 0);
    LErrores := CreateFileW(PChar(LTmpErrores), GENERIC_WRITE, FILE_SHARE_READ, @LSeguridad, CREATE_ALWAYS,
      FILE_ATTRIBUTE_NORMAL, 0);
    LEntrada := CreateFileW('NUL', GENERIC_READ, FILE_SHARE_READ or FILE_SHARE_WRITE, @LSeguridad, OPEN_EXISTING, 0, 0);

    LLinea := TGit.Comilla(AExe) + ' ' + AArgumentos;
    UniqueString(LLinea);
    FillChar(LInfo, SizeOf(LInfo), 0);
    LInfo.cb := SizeOf(LInfo);
    LInfo.dwFlags := STARTF_USESTDHANDLES;
    LInfo.hStdInput := LEntrada;
    LInfo.hStdOutput := LSalida;
    LInfo.hStdError := LErrores;
    FillChar(LProceso, SizeOf(LProceso), 0);
    if not TLanzarProceso.Crear(LLinea, CREATE_NO_WINDOW, nil, ACarpeta, LInfo, [LEntrada, LSalida, LErrores], LProceso) then
      Exit;
    try
      if WaitForSingleObject(LProceso.hProcess, Cardinal(ATiempoMs)) = WAIT_TIMEOUT then
      begin
        TerminateProcess(LProceso.hProcess, 1);
        Result := TiempoAgotado;
      end
      else
      begin
        GetExitCodeProcess(LProceso.hProcess, LCodigo);
        Result := Integer(LCodigo);
      end;
    finally
      CloseHandle(LProceso.hThread);
      CloseHandle(LProceso.hProcess);
    end;
  finally
    if LSalida <> INVALID_HANDLE_VALUE then
      CloseHandle(LSalida);
    if LErrores <> INVALID_HANDLE_VALUE then
      CloseHandle(LErrores);
    if LEntrada <> INVALID_HANDLE_VALUE then
      CloseHandle(LEntrada);
  end;
  ASalida := LeerYBorrar(LTmpSalida);
  AErrores := LeerYBorrar(LTmpErrores);
end;

end.
