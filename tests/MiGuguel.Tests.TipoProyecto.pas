// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.TipoProyecto;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsTipoProyecto = class
  strict private
    FRaiz: string;
    procedure Escribir(const ARelativa, AContenido: string);
    function Ruta(const ARelativa: string): string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure CarpetaInexistenteNoExiste;
    [Test] procedure CarpetaVaciaNoEsNada;
    [Test] procedure AplicacionDelphiPorElDpr;
    [Test] procedure PaqueteDelphiPorElDpk;
    [Test] procedure NodeAplicacionPorScriptStart;
    [Test] procedure NodeLibreriaSinStartNiBin;
    [Test] procedure UnProyectoPuedeTenerVariosTipos;
    [Test] procedure PythonPorRequirements;
    [Test] procedure ContenedorDeDosProyectos;
    [Test] procedure UnSoloProyectoNoEsContenedor;
    [Test] procedure LasCarpetasDeHerramientasNoCuentan;
    [Test] procedure RepositorioGitSeDetecta;
    [Test] procedure SitioEstaticoSoloSiNoHayOtroTipo;
  end;

implementation

uses
  System.IOUtils,
  MiGuguel.Nucleo.TipoProyecto;

procedure TTestsTipoProyecto.Preparar;
begin
  FRaiz := TPath.Combine(TPath.GetTempPath, 'miguguel-tipo-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FRaiz);
end;

procedure TTestsTipoProyecto.Limpiar;
begin
  if TDirectory.Exists(FRaiz) then
    TDirectory.Delete(FRaiz, True);
end;

function TTestsTipoProyecto.Ruta(const ARelativa: string): string;
begin
  Result := TPath.Combine(FRaiz, ARelativa);
end;

procedure TTestsTipoProyecto.Escribir(const ARelativa, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(Ruta(ARelativa)));
  TFile.WriteAllText(Ruta(ARelativa), AContenido, TEncoding.UTF8);
end;

procedure TTestsTipoProyecto.CarpetaInexistenteNoExiste;
var
  LDeteccion: TDeteccionProyecto;
begin
  LDeteccion := TDetectorProyectos.Detectar(Ruta('no-existe'));
  Assert.IsFalse(LDeteccion.Existe);
  Assert.IsFalse(LDeteccion.EsProyecto);
end;

procedure TTestsTipoProyecto.CarpetaVaciaNoEsNada;
var
  LDeteccion: TDeteccionProyecto;
begin
  LDeteccion := TDetectorProyectos.Detectar(FRaiz);
  Assert.IsTrue(LDeteccion.Existe);
  Assert.IsFalse(LDeteccion.EsProyecto);
  Assert.IsFalse(LDeteccion.EsContenedor);
  Assert.AreEqual('', LDeteccion.Tipo);
end;

procedure TTestsTipoProyecto.AplicacionDelphiPorElDpr;
var
  LDeteccion: TDeteccionProyecto;
begin
  Escribir('app\App.dpr', 'program App;');
  Escribir('app\App.dproj', '<Project/>');
  LDeteccion := TDetectorProyectos.Detectar(Ruta('app'));
  Assert.IsTrue(LDeteccion.EsProyecto);
  Assert.AreEqual('Aplicación Delphi', LDeteccion.Tipo);
  Assert.AreEqual(1, Integer(Length(LDeteccion.Tipos)), 'el .dpr y el .dproj son un solo tipo');
end;

procedure TTestsTipoProyecto.PaqueteDelphiPorElDpk;
var
  LDeteccion: TDeteccionProyecto;
begin
  Escribir('paquete\Paquete.dpk', 'package Paquete;');
  LDeteccion := TDetectorProyectos.Detectar(Ruta('paquete'));
  Assert.AreEqual('Paquete Delphi', LDeteccion.Tipo);
end;

procedure TTestsTipoProyecto.NodeAplicacionPorScriptStart;
var
  LDeteccion: TDeteccionProyecto;
begin
  Escribir('web\package.json', '{"name":"web","scripts":{"start":"node server.js"}}');
  LDeteccion := TDetectorProyectos.Detectar(Ruta('web'));
  Assert.AreEqual('Aplicación Node.js', LDeteccion.Tipo);
end;

procedure TTestsTipoProyecto.NodeLibreriaSinStartNiBin;
var
  LDeteccion: TDeteccionProyecto;
begin
  Escribir('lib\package.json', '{"name":"lib","main":"index.js","dependencies":{"x":"1.0.0"}}');
  LDeteccion := TDetectorProyectos.Detectar(Ruta('lib'));
  Assert.AreEqual('Paquete npm', LDeteccion.Tipo);
end;

procedure TTestsTipoProyecto.UnProyectoPuedeTenerVariosTipos;
var
  LDeteccion: TDeteccionProyecto;
begin
  Escribir('mixto\Mixto.dpr', 'program Mixto;');
  Escribir('mixto\package.json', '{"scripts":{"start":"x"}}');
  LDeteccion := TDetectorProyectos.Detectar(Ruta('mixto'));
  Assert.AreEqual(2, Integer(Length(LDeteccion.Tipos)));
  Assert.AreEqual('Aplicación Delphi', LDeteccion.Tipo, 'el primero por prioridad es el principal');
end;

procedure TTestsTipoProyecto.PythonPorRequirements;
var
  LDeteccion: TDeteccionProyecto;
begin
  Escribir('py\requirements.txt', 'requests==2.31.0');
  LDeteccion := TDetectorProyectos.Detectar(Ruta('py'));
  Assert.AreEqual('Proyecto Python', LDeteccion.Tipo);
end;

procedure TTestsTipoProyecto.ContenedorDeDosProyectos;
var
  LDeteccion: TDeteccionProyecto;
begin
  Escribir('comun\uno\package.json', '{"scripts":{"start":"x"}}');
  Escribir('comun\dos\App.dpr', 'program Dos;');
  LDeteccion := TDetectorProyectos.Detectar(Ruta('comun'));
  Assert.IsFalse(LDeteccion.EsProyecto, 'la carpeta en sí no tiene marcadores');
  Assert.IsTrue(LDeteccion.EsContenedor);
  Assert.AreEqual(2, LDeteccion.SubProyectos);
  Assert.AreEqual('Carpeta de proyectos', LDeteccion.Tipo);
end;

procedure TTestsTipoProyecto.UnSoloProyectoNoEsContenedor;
var
  LDeteccion: TDeteccionProyecto;
begin
  Escribir('solo\unico\App.dpr', 'program Unico;');
  Escribir('solo\docs\readme.txt', 'texto');
  LDeteccion := TDetectorProyectos.Detectar(Ruta('solo'));
  Assert.IsFalse(LDeteccion.EsContenedor, 'un proyecto dentro no basta para ser contenedor');
  Assert.AreEqual(1, LDeteccion.SubProyectos);
end;

procedure TTestsTipoProyecto.LasCarpetasDeHerramientasNoCuentan;
var
  LDeteccion: TDeteccionProyecto;
begin
  Escribir('ruido\node_modules\dep\package.json', '{"name":"dep"}');
  Escribir('ruido\dcu\Algo.dpr', 'program Algo;');
  Escribir('ruido\.oculto\App.dpr', 'program Oculto;');
  LDeteccion := TDetectorProyectos.Detectar(Ruta('ruido'));
  Assert.IsFalse(LDeteccion.EsContenedor);
  Assert.AreEqual(0, LDeteccion.SubProyectos);
end;

procedure TTestsTipoProyecto.RepositorioGitSeDetecta;
var
  LDeteccion: TDeteccionProyecto;
begin
  Escribir('repo\App.dpr', 'program Repo;');
  TDirectory.CreateDirectory(Ruta('repo\.git'));
  LDeteccion := TDetectorProyectos.Detectar(Ruta('repo'));
  Assert.IsTrue(LDeteccion.Repositorio);
  Assert.AreEqual('Aplicación Delphi', LDeteccion.Tipo, 'git no cambia el tipo');
end;

procedure TTestsTipoProyecto.SitioEstaticoSoloSiNoHayOtroTipo;
var
  LDeteccion: TDeteccionProyecto;
begin
  Escribir('sitio\index.html', '<html></html>');
  LDeteccion := TDetectorProyectos.Detectar(Ruta('sitio'));
  Assert.AreEqual('Sitio web estático', LDeteccion.Tipo);

  Escribir('sitio\App.dpr', 'program Sitio;');
  LDeteccion := TDetectorProyectos.Detectar(Ruta('sitio'));
  Assert.AreEqual('Aplicación Delphi', LDeteccion.Tipo, 'un index.html de ejemplo no gana a un proyecto');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsTipoProyecto);

end.
