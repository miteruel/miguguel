// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Docker;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsDocker = class
  public
    [Test] procedure EstadoEsCoherenteConLaVersion;
    [Test] procedure ResumenDiceSiNoEstaInstalado;
    [Test] procedure ResumenDiceSiEstaInstalado;
  end;

implementation

uses
  MiGuguel.Nucleo.Docker;

procedure TTestsDocker.EstadoEsCoherenteConLaVersion;
var
  LEstado: TEstadoDocker;
begin
  // No depende de si Docker está en este ordenador: sólo exige que Instalado y Version digan lo mismo.
  LEstado := TDocker.Estado;
  Assert.AreEqual(LEstado.Instalado, LEstado.Version <> '', 'instalado sólo si hay versión');
  if not LEstado.Instalado then
    Assert.IsTrue(LEstado.Detalle <> '', 'sin Docker, el detalle explica por qué');
end;

procedure TTestsDocker.ResumenDiceSiNoEstaInstalado;
var
  LEstado: TEstadoDocker;
begin
  LEstado := Default(TEstadoDocker);
  Assert.IsTrue(Pos('no está instalado', TDocker.Resumen(LEstado)) > 0);
end;

procedure TTestsDocker.ResumenDiceSiEstaInstalado;
var
  LEstado: TEstadoDocker;
begin
  LEstado := Default(TEstadoDocker);
  LEstado.Instalado := True;
  LEstado.Version := 'Docker version 27.0.1, build abc';
  LEstado.Compose := True;
  Assert.IsTrue(Pos('Docker version 27.0.1', TDocker.Resumen(LEstado)) > 0);
  Assert.IsTrue(Pos('compose disponible', TDocker.Resumen(LEstado)) > 0);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsDocker);

end.
