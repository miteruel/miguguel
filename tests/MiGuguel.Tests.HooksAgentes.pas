// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.HooksAgentes;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsHooksAgentes = class
  private
    FRaiz: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure LaCarpetaTieneQueEstarDentro;
    [Test] procedure SalenLasQueTienenGitOAgente;
    [Test] procedure VerNoEscribeYPonerYQuitarSi;
    [Test] procedure UnAgenteDesconocidoNoLanzaNada;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.HooksAgentes;

function RutaBase: string;
begin
  Result := TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), '..\'));
end;

procedure TTestsHooksAgentes.Preparar;
begin
  FRaiz := TPath.Combine(TPath.GetTempPath, 'miguguel-hooks-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'uno\dos con espacio\.git'));
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'node_modules\paquete\.git'));
  TDirectory.CreateDirectory(FRaiz + '-vecina');
end;

procedure TTestsHooksAgentes.Limpiar;
begin
  TDirectory.Delete(FRaiz, True);
  TDirectory.Delete(FRaiz + '-vecina', True);
end;

procedure TTestsHooksAgentes.LaCarpetaTieneQueEstarDentro;
begin
  Assert.AreEqual(FRaiz, THooksAgentes.CarpetaValida(FRaiz + '\', ''));
  Assert.AreEqual(FRaiz + '\uno', THooksAgentes.CarpetaValida(FRaiz, 'uno/'));
  Assert.AreEqual(FRaiz + '\uno', THooksAgentes.CarpetaValida(FRaiz, FRaiz + '\uno'));
  Assert.AreEqual('', THooksAgentes.CarpetaValida(FRaiz, 'uno\..\..'));
  Assert.AreEqual('', THooksAgentes.CarpetaValida(FRaiz, FRaiz + '-vecina'));
  Assert.AreEqual('', THooksAgentes.CarpetaValida(FRaiz, 'no existe'));
  Assert.AreEqual('', THooksAgentes.CarpetaValida(FRaiz, 'uno" -Quitar "'));
end;

procedure TTestsHooksAgentes.SalenLasQueTienenGitOAgente;
var
  LCarpetas: TArray<string>;
begin
  LCarpetas := THooksAgentes.Carpetas(FRaiz);
  Assert.AreEqual(2, Integer(Length(LCarpetas)));
  Assert.AreEqual(FRaiz, LCarpetas[0]);
  Assert.AreEqual(FRaiz + '\uno\dos con espacio', LCarpetas[1]);
end;

procedure TTestsHooksAgentes.VerNoEscribeYPonerYQuitarSi;
var
  LCarpeta, LSalida, LAgente: string;

  procedure Lanzar(AQuitar, ASoloVer: Boolean);
  begin
    Assert.IsTrue(THooksAgentes.Instalar(RutaBase, LAgente, LCarpeta, 'http://127.0.0.1:8199', AQuitar, ASoloVer, LSalida), LSalida);
  end;

  function Puestos: Boolean;
  begin
    if LAgente = THooksAgentes.Claude then
      Result := THooksAgentes.Estado(LCarpeta).Claude = 'settings.local.json'
    else
      Result := THooksAgentes.Estado(LCarpeta).Codex = 'hooks.json';
  end;

begin
  LCarpeta := TPath.Combine(FRaiz, 'uno\dos con espacio');
  for LAgente in TArray<string>.Create(THooksAgentes.Claude, THooksAgentes.Codex) do
  begin
    Lanzar(False, True);
    Assert.Contains(LSalida, 'hook-encargo.ps1');
    Assert.Contains(LSalida, 'http://127.0.0.1:8199');
    Assert.IsFalse(TDirectory.Exists(LCarpeta + '\.' + LAgente), 'ver no escribe');
    Lanzar(False, False);
    Assert.IsTrue(Puestos, LAgente);
    Lanzar(True, True);
    Assert.IsTrue(Puestos, 'ver no quita');
    Lanzar(True, False);
    Assert.IsFalse(Puestos, LAgente);
  end;
end;

procedure TTestsHooksAgentes.UnAgenteDesconocidoNoLanzaNada;
var
  LSalida: string;
begin
  Assert.IsFalse(THooksAgentes.Instalar(RutaBase, '..\otro', FRaiz, 'http://127.0.0.1:8199', False, False, LSalida));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsHooksAgentes);

end.
