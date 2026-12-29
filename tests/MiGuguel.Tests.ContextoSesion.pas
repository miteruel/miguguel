// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.ContextoSesion;

// contexto_de_sesion: la parte del repositorio. Usa carpetas temporales con git de verdad; sin base de datos.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsContextoSesion = class
  strict private
    FCarpeta: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure UnaCarpetaSinRepositorioLoDice;
    [Test] procedure UnRepositorioNuevoDiceRamaYSinCambios;
    [Test] procedure UnArchivoNuevoSeCuentaSinSeguimiento;
    [Test] procedure UnCommitSaleEnLosUltimos;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.ContextoSesion,
  MiGuguel.Nucleo.Git;

procedure TTestsContextoSesion.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-contexto-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
end;

procedure TTestsContextoSesion.Limpiar;
begin
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsContextoSesion.UnaCarpetaSinRepositorioLoDice;
begin
  if not TGit.Disponible then
    Assert.Pass('git no está disponible en este equipo');
  Assert.IsTrue(Pos('No hay un repositorio', TContextoSesion.Repositorio(FCarpeta, 3)) > 0);
end;

procedure TTestsContextoSesion.UnRepositorioNuevoDiceRamaYSinCambios;
var
  LTexto: string;
begin
  if not TGit.Disponible then
    Assert.Pass('git no está disponible en este equipo');
  Assert.IsTrue(TGit.Ejecutar(FCarpeta, ['init', '-q']).Correcto, 'git init');
  LTexto := TContextoSesion.Repositorio(FCarpeta, 3);
  Assert.IsTrue(Pos('Rama ', LTexto) = 1, 'empieza por la rama: ' + LTexto);
  Assert.IsTrue(Pos('Cambios sin confirmar: 0', LTexto) > 0, 'sin cambios: ' + LTexto);
  Assert.IsTrue(Pos('sin seguimiento: 0', LTexto) > 0, 'nada sin seguimiento: ' + LTexto);
end;

procedure TTestsContextoSesion.UnArchivoNuevoSeCuentaSinSeguimiento;
var
  LTexto: string;
begin
  if not TGit.Disponible then
    Assert.Pass('git no está disponible en este equipo');
  Assert.IsTrue(TGit.Ejecutar(FCarpeta, ['init', '-q']).Correcto, 'git init');
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'nuevo.txt'), 'hola');
  LTexto := TContextoSesion.Repositorio(FCarpeta, 3);
  Assert.IsTrue(Pos('sin seguimiento: 1', LTexto) > 0, 'un archivo sin seguimiento: ' + LTexto);
  Assert.IsTrue(Pos('nuevo.txt', LTexto) > 0, 'el archivo aparece en la lista: ' + LTexto);
end;

procedure TTestsContextoSesion.UnCommitSaleEnLosUltimos;
var
  LTexto: string;
begin
  if not TGit.Disponible then
    Assert.Pass('git no está disponible en este equipo');
  Assert.IsTrue(TGit.Ejecutar(FCarpeta, ['init', '-q']).Correcto, 'git init');
  Assert.IsTrue(TGit.Ejecutar(FCarpeta, ['-c', 'user.name=Prueba', '-c', 'user.email=prueba@example.com', 'commit',
    '--allow-empty', '-q', '-m', 'commit de prueba']).Correcto, 'git commit');
  LTexto := TContextoSesion.Repositorio(FCarpeta, 3);
  Assert.IsTrue(Pos('Últimos commits:', LTexto) > 0, 'hay lista de commits: ' + LTexto);
  Assert.IsTrue(Pos('commit de prueba', LTexto) > 0, 'el asunto aparece: ' + LTexto);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsContextoSesion);

end.