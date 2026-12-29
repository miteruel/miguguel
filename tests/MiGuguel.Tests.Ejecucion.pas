// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Ejecucion;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsEjecucion = class
  strict private
    FRaiz: string;
    function Esperar(AId: Integer): Boolean;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure RutaYLineaSeguras;
    [Test] procedure EjecutaYGuardaLaSalida;
    [Test] procedure NoEjecutaDosVecesEnLaMismaCarpeta;
  end;

implementation

uses
  System.IOUtils,
  Winapi.Windows,
  MiGuguel.Nucleo.Ejecucion;

const
  EsperaMaximaMs = 30000;

procedure TTestsEjecucion.Preparar;
begin
  FRaiz := TPath.Combine(TPath.GetTempPath, 'miguguel-ejec-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FRaiz);
end;

procedure TTestsEjecucion.Limpiar;
begin
  if TDirectory.Exists(FRaiz) then
    TDirectory.Delete(FRaiz, True);
end;

/// <summary>Espera a que termine el comando de la carpeta. False si no termina a tiempo.</summary>
function TTestsEjecucion.Esperar(AId: Integer): Boolean;
var
  LInicio: UInt64;
begin
  LInicio := GetTickCount64;
  while TEjecuciones.Estado(AId).Activa do
  begin
    if GetTickCount64 - LInicio > EsperaMaximaMs then
      Exit(False);
    Sleep(100);
  end;
  Result := True;
end;

procedure TTestsEjecucion.RutaYLineaSeguras;
begin
  Assert.IsTrue(TEjecuciones.RutaSegura(FRaiz), 'una carpeta existente');
  Assert.IsFalse(TEjecuciones.RutaSegura(TPath.Combine(FRaiz, 'no-existe')), 'una carpeta que no existe');
  Assert.IsFalse(TEjecuciones.RutaSegura(FRaiz + '\a&b'), 'un & en la ruta se rechaza');
  Assert.IsFalse(TEjecuciones.RutaSegura(FRaiz + '\a"b'), 'unas comillas en la ruta se rechazan');
  Assert.IsTrue(TEjecuciones.LineaSegura('msbuild "App.dproj" /t:Build /p:Config=Debug'),
    'las comillas de una línea de MSBuild son normales');
  Assert.IsFalse(TEjecuciones.LineaSegura('npm install & del x'), 'un & en la línea se rechaza');
  Assert.IsFalse(TEjecuciones.LineaSegura('echo a | more'), 'una tubería en la línea se rechaza');
end;

procedure TTestsEjecucion.EjecutaYGuardaLaSalida;
var
  LMotivo: string;
  LEstado: TEstadoEjecucion;
begin
  Assert.IsTrue(TEjecuciones.Iniciar(7001, FRaiz, 'echo hola-ejecucion', LMotivo), LMotivo);
  Assert.IsTrue(Esperar(7001), 'el comando debe terminar');
  LEstado := TEjecuciones.Estado(7001);
  Assert.AreEqual(0, LEstado.Codigo, 'código de salida');
  Assert.IsTrue(Pos('hola-ejecucion', LEstado.Salida) > 0, 'la salida se guarda');
  Assert.AreEqual('echo hola-ejecucion', LEstado.Linea);
end;

procedure TTestsEjecucion.NoEjecutaDosVecesEnLaMismaCarpeta;
var
  LMotivo: string;
begin
  Assert.IsTrue(TEjecuciones.Iniciar(7002, FRaiz, 'ping -n 3 127.0.0.1', LMotivo), LMotivo);
  Assert.IsFalse(TEjecuciones.Iniciar(7002, FRaiz, 'echo otra', LMotivo), 'segundo comando en la misma carpeta');
  Assert.IsTrue(Pos('en curso', LMotivo) > 0, 'el motivo explica el bloqueo');
  Assert.IsTrue(Esperar(7002), 'el primero debe terminar');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsEjecucion);

end.
