// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.CopiaAislada;

// copia_aislada: crear, validar y describir copias. No arranca ningún proceso: eso se prueba en vivo.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsCopiaAislada = class
  strict private
    FRutaBase: string;
    FPrefijo: string;
    function NombreUnico: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure SoloNombresDeMinusculasCifrasYGuion;
    [Test] procedure CrearDejaLaCopiaDentroDeDatosCopiasPruebaConSuIni;
    [Test] procedure CrearNoSaleDeLaCarpetaDePruebas;
    [Test] procedure CrearRechazaUnaCarpetaYaExistente;
    [Test] procedure CrearRechazaSinEjecutableOSinSqlite;
    [Test] procedure ElPuertoNuncaEsElDelServidorDelUsuario;
    [Test] procedure UnaCopiaDesconocidaNoSeArrancaNiSePara;
    [Test] procedure EstadoDeUnaCopiaCreadaPeroParadaLoDice;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Nucleo.CopiaAislada;

procedure TTestsCopiaAislada.Preparar;
begin
  FPrefijo := LowerCase(Copy(StringReplace(TGUID.NewGuid.ToString, '{', '', [rfReplaceAll]), 1, 8));
  FRutaBase := TPath.Combine(TPath.GetTempPath, 'miguguel-copia-' + FPrefijo);
  TDirectory.CreateDirectory(FRutaBase);
  TFile.WriteAllText(TPath.Combine(FRutaBase, 'MiGuguel.exe'), 'no es un ejecutable: solo se copia', TEncoding.UTF8);
  TFile.WriteAllText(TPath.Combine(FRutaBase, 'sqlite3.dll'), 'tampoco', TEncoding.UTF8);
  TDirectory.CreateDirectory(TPath.Combine(FRutaBase, 'plantillas'));
  TFile.WriteAllText(TPath.Combine(FRutaBase, 'plantillas\estado.html'), '<p>x</p>', TEncoding.UTF8);
end;

procedure TTestsCopiaAislada.Limpiar;
begin
  if TDirectory.Exists(FRutaBase) then
    TDirectory.Delete(FRutaBase, True);
end;

function TTestsCopiaAislada.NombreUnico: string;
begin
  // Los nombres de copia son únicos dentro de este proceso: cada prueba usa el suyo.
  Result := 'p' + FPrefijo + '-' + IntToStr(Random(9999));
end;

procedure TTestsCopiaAislada.SoloNombresDeMinusculasCifrasYGuion;
begin
  Assert.IsTrue(TCopiasAisladas.NombreValido('prueba-1'));
  Assert.IsTrue(TCopiasAisladas.NombreValido('a'));
  Assert.IsFalse(TCopiasAisladas.NombreValido(''), 'vacío');
  Assert.IsFalse(TCopiasAisladas.NombreValido('Mayuscula'), 'mayúscula');
  Assert.IsFalse(TCopiasAisladas.NombreValido('con_guion_bajo'), 'guion bajo');
  Assert.IsFalse(TCopiasAisladas.NombreValido('..\fuera'), 'una ruta');
  Assert.IsFalse(TCopiasAisladas.NombreValido('con espacio'), 'espacio');
  Assert.IsFalse(TCopiasAisladas.NombreValido(StringOfChar('a', 31)), 'más de 30');
end;

procedure TTestsCopiaAislada.CrearDejaLaCopiaDentroDeDatosCopiasPruebaConSuIni;
var
  LNombre, LCarpeta, LIni: string;
  LPuerto: Integer;
  LMotivo: string;
begin
  LNombre := NombreUnico;
  Assert.IsTrue(TCopiasAisladas.Crear(FRutaBase, LNombre, LPuerto, LMotivo), LMotivo);
  LCarpeta := TPath.Combine(FRutaBase, TPath.Combine('datos', TPath.Combine('copias-prueba', LNombre)));
  Assert.IsTrue(TFile.Exists(TPath.Combine(LCarpeta, 'MiGuguel.exe')), 'copia el ejecutable');
  Assert.IsTrue(TFile.Exists(TPath.Combine(LCarpeta, 'sqlite3.dll')), 'copia la DLL');
  Assert.IsTrue(TFile.Exists(TPath.Combine(LCarpeta, 'plantillas\estado.html')), 'copia las plantillas');
  LIni := TFile.ReadAllText(TPath.Combine(LCarpeta, 'MiGuguel.ini'), TEncoding.UTF8);
  Assert.IsTrue(Pos('Puerto=' + IntToStr(LPuerto) + sLineBreak, LIni) > 0, 'el ini lleva su puerto');
  Assert.IsTrue(Pos('Bandeja=0', LIni) > 0, 'sin bandeja: consola');
  Assert.IsTrue(Pos('BuzonTokens=0', LIni) > 0);
  Assert.IsTrue(Pos('RutaBaseDatos=' + LCarpeta, LIni) > 0, 'su base queda dentro de su carpeta');
  Assert.IsTrue(Pos('SemanticaActiva=0', LIni) > 0, 'sin modelos por defecto');
end;

procedure TTestsCopiaAislada.CrearNoSaleDeLaCarpetaDePruebas;
var
  LPuerto: Integer;
  LMotivo: string;
begin
  // Un nombre con ruta ya no pasa la validación: la carpeta no puede escapar.
  Assert.IsFalse(TCopiasAisladas.Crear(FRutaBase, '..\..\algo', LPuerto, LMotivo));
  Assert.IsFalse(TDirectory.Exists(TPath.Combine(FRutaBase, 'algo')));
end;

procedure TTestsCopiaAislada.CrearRechazaUnaCarpetaYaExistente;
var
  LNombre: string;
  LPuerto: Integer;
  LMotivo: string;
begin
  LNombre := NombreUnico;
  Assert.IsTrue(TCopiasAisladas.Crear(FRutaBase, LNombre, LPuerto, LMotivo), LMotivo);
  Assert.IsFalse(TCopiasAisladas.Crear(FRutaBase, LNombre, LPuerto, LMotivo));
  Assert.IsTrue(Pos('Ya existe', LMotivo) > 0, LMotivo);
end;

procedure TTestsCopiaAislada.CrearRechazaSinEjecutableOSinSqlite;
var
  LPuerto: Integer;
  LMotivo: string;
begin
  TFile.Delete(TPath.Combine(FRutaBase, 'MiGuguel.exe'));
  Assert.IsFalse(TCopiasAisladas.Crear(FRutaBase, NombreUnico, LPuerto, LMotivo));
  Assert.IsTrue(Pos('MiGuguel.exe', LMotivo) > 0, LMotivo);
  TFile.WriteAllText(TPath.Combine(FRutaBase, 'MiGuguel.exe'), 'x', TEncoding.UTF8);
  TFile.Delete(TPath.Combine(FRutaBase, 'sqlite3.dll'));
  Assert.IsFalse(TCopiasAisladas.Crear(FRutaBase, NombreUnico, LPuerto, LMotivo));
  Assert.IsTrue(Pos('sqlite3.dll', LMotivo) > 0, LMotivo);
end;

procedure TTestsCopiaAislada.ElPuertoNuncaEsElDelServidorDelUsuario;
var
  LPuerto: Integer;
  LMotivo: string;
begin
  Assert.IsTrue(TCopiasAisladas.Crear(FRutaBase, NombreUnico, LPuerto, LMotivo), LMotivo);
  Assert.IsTrue((LPuerto >= TCopiasAisladas.PuertoMinimo) and (LPuerto <= TCopiasAisladas.PuertoMaximo),
    'dentro del rango de pruebas');
  Assert.AreNotEqual(8080, LPuerto, 'nunca el del usuario');
end;

procedure TTestsCopiaAislada.UnaCopiaDesconocidaNoSeArrancaNiSePara;
var
  LMotivo: string;
begin
  Assert.IsFalse(TCopiasAisladas.Arrancar(FRutaBase, 'nunca-creada', LMotivo));
  Assert.IsTrue(Pos('No hay una copia', LMotivo) > 0, LMotivo);
  Assert.IsFalse(TCopiasAisladas.Parar('nunca-creada', LMotivo));
  Assert.IsTrue(Pos('No hay una copia', LMotivo) > 0, LMotivo);
end;

procedure TTestsCopiaAislada.EstadoDeUnaCopiaCreadaPeroParadaLoDice;
var
  LNombre: string;
  LPuerto: Integer;
  LMotivo: string;
begin
  LNombre := NombreUnico;
  Assert.IsTrue(TCopiasAisladas.Crear(FRutaBase, LNombre, LPuerto, LMotivo), LMotivo);
  Assert.IsTrue(Pos('parada', TCopiasAisladas.Estado(LNombre)) > 0);
  Assert.IsTrue(Pos('No hay una copia', TCopiasAisladas.Estado('no-existe')) > 0);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsCopiaAislada);

end.
