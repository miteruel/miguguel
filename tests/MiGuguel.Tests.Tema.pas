// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Tema;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsTema = class
  strict private
    FCarpeta: string;
    function EscribirIni(const AContenido: string): string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure TemaPorDefectoEsAuto;
    [Test] procedure TemaSeLeeDeLaConfiguracion;
    [Test] procedure TemaInvalidoSeRechaza;
  end;

implementation

uses
  System.IOUtils,
  MiGuguel.Nucleo.Configuracion;

procedure TTestsTema.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-tema-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
end;

procedure TTestsTema.Limpiar;
begin
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsTema.EscribirIni(const AContenido: string): string;
begin
  Result := TPath.Combine(FCarpeta, 'MiGuguel.ini');
  TFile.WriteAllText(Result, AContenido, TEncoding.UTF8);
end;

procedure TTestsTema.TemaPorDefectoEsAuto;
var
  LConfiguracion: TConfiguracion;
begin
  // Sin la clave, el panel sigue al sistema, como antes.
  LConfiguracion := TConfiguracion.Create(EscribirIni('[General]' + sLineBreak + 'Puerto=8080' + sLineBreak));
  try
    Assert.AreEqual('auto', LConfiguracion.Tema);
  finally
    LConfiguracion.Free;
  end;
end;

procedure TTestsTema.TemaSeLeeDeLaConfiguracion;
var
  LConfiguracion: TConfiguracion;
begin
  LConfiguracion := TConfiguracion.Create(EscribirIni('[General]' + sLineBreak + 'Tema=Oscuro' + sLineBreak));
  try
    Assert.AreEqual('oscuro', LConfiguracion.Tema, 'se normaliza a minúsculas');
  finally
    LConfiguracion.Free;
  end;
end;

procedure TTestsTema.TemaInvalidoSeRechaza;
begin
  Assert.WillRaise(
    procedure
    var
      LConfiguracion: TConfiguracion;
    begin
      LConfiguracion := TConfiguracion.Create(EscribirIni('[General]' + sLineBreak + 'Tema=rojo' + sLineBreak));
      LConfiguracion.Free;
    end,
    EConfiguracionInvalida);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsTema);

end.
