// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Git;

interface

uses
  System.SysUtils;

type
  /// <summary>Resultado de un comando git: código de salida y salida (stdout y stderr juntos).</summary>
  TResultadoGit = record
    /// <summary>Código de salida de git; -1 si no se pudo iniciar, -2 si se agotó el tiempo.</summary>
    Codigo: Integer;
    Salida: string;
    function Correcto: Boolean;
  end;

  /// <summary>
  /// Ejecuta git.exe directamente, con los argumentos separados (sin cmd.exe). La salida va a un fichero temporal.
  /// Nunca pide credenciales por consola (GIT_TERMINAL_PROMPT=0) y cada comando tiene TiempoMaximoMs.
  /// El llamador pasa siempre la carpeta desde la base de datos, nunca un valor del cliente.
  /// </summary>
  TGit = class sealed
  strict private
    /// <summary>Ejecuta git y devuelve su código (como TResultadoGit.Codigo). Sin AConErrores, stderr se pierde.</summary>
    class function Correr(const ARuta: string; const AArgumentos: array of string; AConErrores: Boolean; out ABytes: TBytes): Integer; static;
  public const
    TiempoMaximoMs = 120000;
  public
    /// <summary>Ejecuta git con AArgumentos en ARuta (git -C ruta ...).</summary>
    class function Ejecutar(const ARuta: string; const AArgumentos: array of string): TResultadoGit; static;
    /// <summary>Como Ejecutar, pero da la salida tal cual, sin leerla como texto y sin los avisos de git. Devuelve el código.</summary>
    class function EjecutarBytes(const ARuta: string; const AArgumentos: array of string; out ABytes: TBytes): Integer; static;
    /// <summary>True si git.exe responde a --version.</summary>
    class function Disponible: Boolean; static;
    /// <summary>Un argumento entre comillas, escapando las comillas interiores.</summary>
    class function Comilla(const AArgumento: string): string; static;
    /// <summary>
    /// Los bytes como texto UTF-8 o, si no lo son (un .pas antiguo con acentos), como ANSI. Así se lee la salida de git; quien
    /// compare un archivo del disco con ella tiene que leerlo igual.
    /// </summary>
    class function Texto(const ABytes: TBytes): string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.LanzarProceso,
  System.IOUtils,
  System.Classes,
  Winapi.Windows;

function TResultadoGit.Correcto: Boolean;
begin
  Result := Codigo = 0;
end;

class function TGit.Comilla(const AArgumento: string): string;
var
  LCaracter: Char;
  LBarras: Integer;
begin
  // Reglas de argv de Windows: las barras antes de una comilla (o al final, antes de la de cierre) se duplican.
  Result := '"';
  LBarras := 0;
  for LCaracter in AArgumento do
    if LCaracter = '\' then
      Inc(LBarras)
    else if LCaracter = '"' then
    begin
      Result := Result + StringOfChar('\', LBarras * 2 + 1) + '"';
      LBarras := 0;
    end
    else
    begin
      Result := Result + StringOfChar('\', LBarras) + LCaracter;
      LBarras := 0;
    end;
  Result := Result + StringOfChar('\', LBarras * 2) + '"';
end;

class function TGit.Texto(const ABytes: TBytes): string;
begin
  try
    Result := TEncoding.UTF8.GetString(ABytes);
  except
    on EEncodingError do
      Result := TEncoding.ANSI.GetString(ABytes);
  end;
end;

class function TGit.Ejecutar(const ARuta: string; const AArgumentos: array of string): TResultadoGit;
var
  LBytes: TBytes;
begin
  Result.Codigo := Correr(ARuta, AArgumentos, True, LBytes);
  Result.Salida := Texto(LBytes);
  if Result.Codigo = -1 then
    Result.Salida := Tr('No se pudo ejecutar git. Comprueba que está instalado y en el PATH.')
  else if Result.Codigo = -2 then
    Result.Salida := Result.Salida + sLineBreak + Tr('Se agotó el tiempo de espera.');
end;

class function TGit.EjecutarBytes(const ARuta: string; const AArgumentos: array of string; out ABytes: TBytes): Integer;
begin
  Result := Correr(ARuta, AArgumentos, False, ABytes);
end;

class function TGit.Correr(const ARuta: string; const AArgumentos: array of string; AConErrores: Boolean; out ABytes: TBytes): Integer;
var
  LLinea, LTmp: string;
  LSeguridad: TSecurityAttributes;
  LInfo: TStartupInfoW;
  LProceso: TProcessInformation;
  LHeredados: TArray<THandle>;
  LSalida, LEntrada, LErrores: THandle;
  LEspera, LCodigo: DWORD;
  I: Integer;
begin
  Result := -1;
  ABytes := nil;
  SetEnvironmentVariable('GIT_TERMINAL_PROMPT', '0');
  LTmp := TPath.GetTempFileName;
  LSalida := INVALID_HANDLE_VALUE;
  LEntrada := INVALID_HANDLE_VALUE;
  LErrores := INVALID_HANDLE_VALUE;
  try
    FillChar(LSeguridad, SizeOf(LSeguridad), 0);
    LSeguridad.nLength := SizeOf(LSeguridad);
    LSeguridad.bInheritHandle := True;
    LSalida := CreateFileW(PChar(LTmp), GENERIC_WRITE, FILE_SHARE_READ, @LSeguridad, CREATE_ALWAYS,
      FILE_ATTRIBUTE_NORMAL, 0);
    LEntrada := CreateFileW('NUL', GENERIC_READ, FILE_SHARE_READ or FILE_SHARE_WRITE, @LSeguridad, OPEN_EXISTING, 0, 0);
    if not AConErrores then
      LErrores := CreateFileW('NUL', GENERIC_WRITE, FILE_SHARE_READ or FILE_SHARE_WRITE, @LSeguridad, OPEN_EXISTING, 0, 0);

    LLinea := 'git.exe -c core.quotepath=off -C ' + Comilla(ARuta);
    for I := 0 to Integer(High(AArgumentos)) do
      LLinea := LLinea + ' ' + Comilla(AArgumentos[I]);
    UniqueString(LLinea);

    FillChar(LInfo, SizeOf(LInfo), 0);
    LInfo.cb := SizeOf(LInfo);
    LInfo.dwFlags := STARTF_USESTDHANDLES;
    LInfo.hStdInput := LEntrada;
    LInfo.hStdOutput := LSalida;
    LInfo.hStdError := LSalida;
    LHeredados := [LEntrada, LSalida];
    if LErrores <> INVALID_HANDLE_VALUE then
    begin
      LInfo.hStdError := LErrores;
      LHeredados := LHeredados + [LErrores];
    end;
    FillChar(LProceso, SizeOf(LProceso), 0);
    // Solo hereda su entrada y su salida: si heredara el .tmp de otro git que corre a la vez, ese no podría leerlo.
    if not TLanzarProceso.Crear(LLinea, CREATE_NO_WINDOW, nil, '', LInfo, LHeredados, LProceso) then
      Exit;
    try
      LEspera := WaitForSingleObject(LProceso.hProcess, TiempoMaximoMs);
      if LEspera = WAIT_TIMEOUT then
      begin
        TerminateProcess(LProceso.hProcess, 1);
        Result := -2;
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
    if LEntrada <> INVALID_HANDLE_VALUE then
      CloseHandle(LEntrada);
    if LErrores <> INVALID_HANDLE_VALUE then
      CloseHandle(LErrores);
  end;

  if TFile.Exists(LTmp) then
  begin
    ABytes := TFile.ReadAllBytes(LTmp);
    TFile.Delete(LTmp);
  end;
end;

class function TGit.Disponible: Boolean;
begin
  Result := Ejecutar(TPath.GetTempPath, ['--version']).Correcto;
end;

end.
