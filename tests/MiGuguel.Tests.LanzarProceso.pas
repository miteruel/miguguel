// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.LanzarProceso;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsLanzarProceso = class
  public
    [Test] procedure LaSalidaLlegaPorElHandleDado;
    [Test] procedure UnHandleDeOtroHiloNoSeHereda;
  end;

implementation

uses
  Winapi.Windows,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Nucleo.LanzarProceso;

function Heredable: TSecurityAttributes;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.nLength := SizeOf(Result);
  Result.bInheritHandle := True;
end;

function Nulo: THandle;
var
  LSeguridad: TSecurityAttributes;
begin
  LSeguridad := Heredable;
  Result := CreateFileW('NUL', GENERIC_READ or GENERIC_WRITE, FILE_SHARE_READ or FILE_SHARE_WRITE, @LSeguridad,
    OPEN_EXISTING, 0, 0);
end;

function InfoCon(AEntrada, ASalida: THandle): TStartupInfoW;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.cb := SizeOf(Result);
  Result.dwFlags := STARTF_USESTDHANDLES;
  Result.hStdInput := AEntrada;
  Result.hStdOutput := ASalida;
  Result.hStdError := ASalida;
end;

procedure Cerrar(var AProceso: TProcessInformation; AMatar: Boolean);
begin
  if AProceso.hProcess = 0 then
    Exit;
  if AMatar then
    TerminateProcess(AProceso.hProcess, 1);
  WaitForSingleObject(AProceso.hProcess, 10000);
  CloseHandle(AProceso.hThread);
  CloseHandle(AProceso.hProcess);
  AProceso.hProcess := 0;
end;

/// <summary>True si el archivo se puede abrir sin compartir: nadie más tiene un handle suyo.</summary>
function LibreDelTodo(const ARuta: string): Boolean;
var
  LHandle: THandle;
begin
  LHandle := CreateFileW(PChar(ARuta), GENERIC_READ or GENERIC_WRITE, 0, nil, OPEN_EXISTING, 0, 0);
  Result := LHandle <> INVALID_HANDLE_VALUE;
  if Result then
    CloseHandle(LHandle);
end;

procedure TTestsLanzarProceso.LaSalidaLlegaPorElHandleDado;
var
  LTmp: string;
  LSeguridad: TSecurityAttributes;
  LSalida, LEntrada: THandle;
  LProceso: TProcessInformation;
  LLanzado: Boolean;
begin
  LTmp := TPath.GetTempFileName;
  try
    LSeguridad := Heredable;
    LSalida := CreateFileW(PChar(LTmp), GENERIC_WRITE, FILE_SHARE_READ, @LSeguridad, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
    LEntrada := Nulo;
    try
      LLanzado := TLanzarProceso.Crear('cmd.exe /d /c echo hola desde el hijo', CREATE_NO_WINDOW, nil, '',
        InfoCon(LEntrada, LSalida), [LEntrada, LSalida, LSalida], LProceso);
      Assert.IsTrue(LLanzado, 'no se lanzó: ' + SysErrorMessage(GetLastError));
      Cerrar(LProceso, False);
    finally
      CloseHandle(LSalida);
      CloseHandle(LEntrada);
    end;
    Assert.Contains(TFile.ReadAllText(LTmp), 'hola desde el hijo', 'la salida llega por el handle de la lista');
  finally
    TFile.Delete(LTmp);
  end;
end;

procedure TTestsLanzarProceso.UnHandleDeOtroHiloNoSeHereda;
var
  LTmp: string;
  LSeguridad: TSecurityAttributes;
  LAjeno, LEntrada, LSalida: THandle;
  LInfo: TStartupInfoW;
  LProceso: TProcessInformation;
  LLinea: string;
  LLibreConCreateProcess, LLibreConLanzar: Boolean;
begin
  // El .tmp de «otro hilo», abierto como heredable mientras se lanza un hijo que dura unos segundos.
  LTmp := TPath.GetTempFileName;
  try
    LEntrada := Nulo;
    LSalida := Nulo;
    LInfo := InfoCon(LEntrada, LSalida);
    try
      // Lo de antes: CreateProcess con herencia; el hijo se lleva también el .tmp ajeno.
      LSeguridad := Heredable;
      LAjeno := CreateFileW(PChar(LTmp), GENERIC_WRITE, FILE_SHARE_READ, @LSeguridad, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
      LLinea := 'cmd.exe /d /c ping -n 4 127.0.0.1';
      UniqueString(LLinea);
      FillChar(LProceso, SizeOf(LProceso), 0);
      Assert.IsTrue(CreateProcessW(nil, PChar(LLinea), nil, nil, True, CREATE_NO_WINDOW, nil, nil, LInfo, LProceso));
      CloseHandle(LAjeno);
      LLibreConCreateProcess := LibreDelTodo(LTmp);
      Cerrar(LProceso, True);

      // Con TLanzarProceso: el hijo solo hereda la entrada y la salida.
      LAjeno := CreateFileW(PChar(LTmp), GENERIC_WRITE, FILE_SHARE_READ, @LSeguridad, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
      Assert.IsTrue(TLanzarProceso.Crear('cmd.exe /d /c ping -n 4 127.0.0.1', CREATE_NO_WINDOW, nil, '', LInfo,
        [LEntrada, LSalida], LProceso), 'no se lanzó: ' + SysErrorMessage(GetLastError));
      CloseHandle(LAjeno);
      LLibreConLanzar := LibreDelTodo(LTmp);
      Cerrar(LProceso, True);
    finally
      CloseHandle(LEntrada);
      CloseHandle(LSalida);
    end;
  finally
    TFile.Delete(LTmp);
  end;
  Assert.IsFalse(LLibreConCreateProcess, 'la prueba reproduce el fallo: con CreateProcess el hijo se queda el .tmp ajeno');
  Assert.IsTrue(LLibreConLanzar, 'con TLanzarProceso el .tmp ajeno queda libre en cuanto su dueño lo cierra');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsLanzarProceso);

end.
