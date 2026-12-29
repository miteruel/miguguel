// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Repos;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>Repositorios git: análisis del estado, condiciones para actualizar y ejecución de git.</summary>
  [TestFixture]
  TTestsRepos = class
  public
    [Test] procedure ParseaEstadoConRamaAdelantosYCambios;
    [Test] procedure QuitaCredencialesDeLaUrl;
    [Test] procedure SoloActualizaRamaLimpiaYAtrasada;
    [Test] procedure GitInitCreaUnRepositorio;
    [Test] procedure ComillaEscapaBarrasYComillas;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Repos,
  MiGuguel.Nucleo.Git;

procedure TTestsRepos.ParseaEstadoConRamaAdelantosYCambios;
const
  Salida =
    '# branch.oid 1234567890abcdef1234567890abcdef12345678'#10 +
    '# branch.head main'#10 +
    '# branch.upstream origin/main'#10 +
    '# branch.ab +2 -3'#10 +
    '1 .M N... 100644 100644 100644 abc def src/a.pas'#10 +
    '? nuevo.txt'#10;
var
  LInfo: TRepositorio;
begin
  LInfo := Default(TRepositorio);
  TRepos.ParsearEstado(Salida, LInfo);
  Assert.AreEqual('1234567', LInfo.Commit);
  Assert.AreEqual('main', LInfo.Rama);
  Assert.AreEqual('origin/main', LInfo.Upstream);
  Assert.AreEqual(2, LInfo.Adelantados);
  Assert.AreEqual(3, LInfo.Retrasados);
  Assert.AreEqual(1, LInfo.Cambios);
  Assert.AreEqual(1, LInfo.SinSeguimiento);
end;

procedure TTestsRepos.QuitaCredencialesDeLaUrl;
begin
  Assert.AreEqual('https://github.com/x/y.git', TRepos.SinCredenciales('https://usuario:clave@github.com/x/y.git'));
  Assert.AreEqual('https://github.com/x/y.git', TRepos.SinCredenciales('https://github.com/x/y.git'));
  Assert.AreEqual('git@github.com:x/y.git', TRepos.SinCredenciales('git@github.com:x/y.git'));
  // Una @ después de la primera barra pertenece a la ruta, no al usuario.
  Assert.AreEqual('https://host/x@y/z.git', TRepos.SinCredenciales('https://host/x@y/z.git'));
end;

procedure TTestsRepos.SoloActualizaRamaLimpiaYAtrasada;
var
  LInfo: TRepositorio;
  LMotivo: string;
begin
  LInfo := Default(TRepositorio);
  LInfo.Rama := 'main';
  LInfo.Upstream := 'origin/main';
  LInfo.Retrasados := 2;
  Assert.IsTrue(TRepos.PuedeActualizar(LInfo, LMotivo), LMotivo);

  LInfo.Retrasados := 0;
  Assert.IsFalse(TRepos.PuedeActualizar(LInfo, LMotivo), 'Al día: no hay nada que traer');

  LInfo.Retrasados := 2;
  LInfo.Cambios := 1;
  Assert.IsFalse(TRepos.PuedeActualizar(LInfo, LMotivo), 'Cambios sin confirmar');

  LInfo.Cambios := 0;
  LInfo.Adelantados := 1;
  Assert.IsFalse(TRepos.PuedeActualizar(LInfo, LMotivo), 'Commits locales: avanzar exigiría fusionar');

  LInfo.Adelantados := 0;
  LInfo.Rama := '(detached)';
  Assert.IsFalse(TRepos.PuedeActualizar(LInfo, LMotivo), 'HEAD separado');

  LInfo.Rama := 'main';
  LInfo.Upstream := '';
  Assert.IsFalse(TRepos.PuedeActualizar(LInfo, LMotivo), 'Sin rama remota');
end;

procedure TTestsRepos.GitInitCreaUnRepositorio;
var
  LCarpeta: string;
  LResultado: TResultadoGit;
begin
  Assert.IsTrue(TGit.Disponible, 'git.exe debe estar en el PATH para esta prueba');
  LCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-git-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(LCarpeta);
  try
    Assert.IsFalse(TRepos.EsRepositorio(LCarpeta));
    LResultado := TGit.Ejecutar(LCarpeta, ['init', '-q']);
    Assert.IsTrue(LResultado.Correcto, LResultado.Salida);
    Assert.IsTrue(TRepos.EsRepositorio(LCarpeta));
    LResultado := TGit.Ejecutar(LCarpeta, ['status', '--porcelain=v2', '--branch']);
    Assert.IsTrue(LResultado.Correcto, LResultado.Salida);
  finally
    TDirectory.Delete(LCarpeta, True);
  end;
end;

procedure TTestsRepos.ComillaEscapaBarrasYComillas;
begin
  // Una barra final se duplica para que la comilla de cierre no quede escapada.
  Assert.AreEqual('"C:\a\\"', TGit.Comilla('C:\a\'));
  Assert.AreEqual('"C:\Mis Carpetas\x"', TGit.Comilla('C:\Mis Carpetas\x'));
  Assert.AreEqual('"x\"y"', TGit.Comilla('x"y'));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsRepos);

end.
