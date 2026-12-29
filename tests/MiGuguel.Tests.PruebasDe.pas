// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.PruebasDe;

// pruebas_de: qué fixtures de DUnitX ejercitan una unidad. La lógica es pura (texto y carpetas): sin base de datos.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsPruebasDe = class
  strict private
    FCarpeta: string;
    procedure Escribir(const ANombre, ATexto: string);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure MencionaElNombreCompletoYNoUnaParteDeOtro;
    [Test] procedure LasFixturesSonLasClasesConTestFixture;
    [Test] procedure UnaClaseSinTestFixtureNoCuenta;
    [Test] procedure SinClausulaUnitVaLaDelNombreDelArchivo;
    [Test] procedure SoloLosNombresValidosVanAlFiltro;
    [Test] procedure UnNombreDeFixtureTieneLaFormaUnidadClase;
    [Test] procedure SeReconoceLaDeclaracionDeUnaClase;
    [Test] procedure BuscarDevuelveSoloLosArchivosConFixtureQueMencionanLaUnidad;
    [Test] procedure ElEjecutableEsElPrimerTestsExePorNombre;
    [Test] procedure UnArchivoMasNuevoQueElEjecutableSeAvisa;
    [Test] procedure EnElProyectoRealLaUnidadDelBuscadorTieneSuFixture;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.PruebasDe;

procedure TTestsPruebasDe.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-pruebasde-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
end;

procedure TTestsPruebasDe.Limpiar;
begin
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsPruebasDe.Escribir(const ANombre, ATexto: string);
begin
  TFile.WriteAllText(TPath.Combine(FCarpeta, ANombre), ATexto, TEncoding.UTF8);
end;

procedure TTestsPruebasDe.MencionaElNombreCompletoYNoUnaParteDeOtro;
begin
  Assert.IsTrue(TPruebasDe.Menciona('uses MiGuguel.Busqueda.Buscador;', 'MiGuguel.Busqueda.Buscador'));
  Assert.IsTrue(TPruebasDe.Menciona('uses Foo, miguguel.busqueda.buscador;', 'MiGuguel.Busqueda.Buscador'),
    'no distingue mayusculas');
  Assert.IsFalse(TPruebasDe.Menciona('uses MiGuguel.Busqueda.BuscadorX;', 'MiGuguel.Busqueda.Buscador'),
    'otro nombre que empieza igual');
  Assert.IsFalse(TPruebasDe.Menciona('uses OtroMiGuguel.Busqueda.Buscador;', 'MiGuguel.Busqueda.Buscador'),
    'otro nombre que acaba igual');
  Assert.IsFalse(TPruebasDe.Menciona('', 'MiGuguel.Busqueda.Buscador'));
  Assert.IsFalse(TPruebasDe.Menciona('texto', ''), 'sin unidad no hay nada que buscar');
end;

procedure TTestsPruebasDe.LasFixturesSonLasClasesConTestFixture;
var
  LTexto: string;
  LFixtures: TArray<TFixturePrueba>;
begin
  LTexto := 'unit MiGuguel.Tests.Uno;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
    '  [TestFixture]' + sLineBreak + '  TTestsUno = class' + sLineBreak + '  public' + sLineBreak +
    '    [Test] procedure Algo;' + sLineBreak + '  end;' + sLineBreak + sLineBreak +
    '  [TestFixture(''con nombre'')]' + sLineBreak + '  // un comentario entre el atributo y la clase' + sLineBreak +
    '  TTestsDos = class' + sLineBreak + '  end;' + sLineBreak;
  LFixtures := TPruebasDe.Fixtures(LTexto, 'MiGuguel.Tests.Uno.pas');
  Assert.AreEqual(2, Integer(Length(LFixtures)));
  Assert.AreEqual('MiGuguel.Tests.Uno.TTestsUno', LFixtures[0].NombreCompleto);
  Assert.AreEqual('MiGuguel.Tests.Uno.TTestsDos', LFixtures[1].NombreCompleto);
end;

procedure TTestsPruebasDe.UnaClaseSinTestFixtureNoCuenta;
var
  LTexto: string;
  LFixtures: TArray<TFixturePrueba>;
begin
  LTexto := 'unit MiGuguel.Tests.Dos;' + sLineBreak + 'type' + sLineBreak + '  TAyuda = class' + sLineBreak +
    '  end;' + sLineBreak + '  [TestFixture]' + sLineBreak + '  TTestsReal = class' + sLineBreak + '  end;' + sLineBreak;
  LFixtures := TPruebasDe.Fixtures(LTexto, 'MiGuguel.Tests.Dos.pas');
  Assert.AreEqual(1, Integer(Length(LFixtures)), 'solo la que lleva [TestFixture]');
  Assert.AreEqual('TTestsReal', LFixtures[0].Clase);
end;

procedure TTestsPruebasDe.SinClausulaUnitVaLaDelNombreDelArchivo;
var
  LFixtures: TArray<TFixturePrueba>;
begin
  LFixtures := TPruebasDe.Fixtures('[TestFixture]' + sLineBreak + 'TTestsSuelta = class' + sLineBreak + 'end;',
    'Archivo.Raro.pas');
  Assert.AreEqual(1, Integer(Length(LFixtures)));
  Assert.AreEqual('Archivo.Raro.TTestsSuelta', LFixtures[0].NombreCompleto);
end;

procedure TTestsPruebasDe.SoloLosNombresValidosVanAlFiltro;
var
  LFixtures: TArray<TFixturePrueba>;
begin
  Assert.IsTrue(TPruebasDe.NombreValido('MiGuguel.Tests.Uno.TTestsUno'));
  Assert.IsFalse(TPruebasDe.NombreValido(''));
  Assert.IsFalse(TPruebasDe.NombreValido('A B'), 'un espacio no es un nombre');
  Assert.IsFalse(TPruebasDe.NombreValido('A;calc'), 'ni un punto y coma');
  Assert.IsFalse(TPruebasDe.NombreValido('A"B'), 'ni unas comillas');

  SetLength(LFixtures, 3);
  LFixtures[0].Unidad := 'A.B';
  LFixtures[0].Clase := 'TUno';
  LFixtures[1].Unidad := 'A B';
  LFixtures[1].Clase := 'TMala';
  LFixtures[2].Unidad := 'A.C';
  LFixtures[2].Clase := 'TTres';
  Assert.AreEqual('A.B.TUno,A.C.TTres', TPruebasDe.Filtro(LFixtures), 'salta el nombre no valido');
end;

procedure TTestsPruebasDe.UnNombreDeFixtureTieneLaFormaUnidadClase;
begin
  Assert.IsTrue(TPruebasDe.EsNombreDeFixture('MiGuguel.Tests.Busqueda.TTestsBuscador'));
  Assert.IsTrue(TPruebasDe.EsNombreDeFixture('Unidad.Clase'));
  Assert.IsFalse(TPruebasDe.EsNombreDeFixture('SinPunto'), 'hace falta unidad y clase');
  Assert.IsFalse(TPruebasDe.EsNombreDeFixture('Unidad.Clase; calc'), 'nada de espacios ni signos');
  Assert.IsFalse(TPruebasDe.EsNombreDeFixture('Unidad..Clase'));
  Assert.IsFalse(TPruebasDe.EsNombreDeFixture('--run:x.y'), 'una opción no es un nombre');
  Assert.IsFalse(TPruebasDe.EsNombreDeFixture(''));
end;

procedure TTestsPruebasDe.SeReconoceLaDeclaracionDeUnaClase;
begin
  Assert.IsTrue(TPruebasDe.DeclaraLaClase('type' + sLineBreak + '  TTestsUno = class' + sLineBreak + '  public', 'TTestsUno'));
  Assert.IsTrue(TPruebasDe.DeclaraLaClase('  TTestsUno=class(TBase)', 'TTestsUno'), 'sin espacios y con padre');
  Assert.IsFalse(TPruebasDe.DeclaraLaClase('  TTestsUno = class', 'TTests'), 'otro nombre que empieza igual');
  Assert.IsFalse(TPruebasDe.DeclaraLaClase('// TTestsUno = class en un comentario más largo', 'TTestsUno'), 'no al principio de línea');
  Assert.IsFalse(TPruebasDe.DeclaraLaClase('', 'TTestsUno'));
end;

procedure TTestsPruebasDe.BuscarDevuelveSoloLosArchivosConFixtureQueMencionanLaUnidad;
var
  LEncontrados: TArray<TArchivoDePruebas>;
begin
  Escribir('MiGuguel.Tests.Uno.pas', 'unit MiGuguel.Tests.Uno;' + sLineBreak + 'uses MiGuguel.Foo.Bar;' + sLineBreak +
    '[TestFixture]' + sLineBreak + 'TTestsUno = class' + sLineBreak + 'end;');
  Escribir('MiGuguel.Tests.Dos.pas', 'unit MiGuguel.Tests.Dos;' + sLineBreak + 'uses MiGuguel.Foo.Bar;' + sLineBreak +
    '[TestFixture]' + sLineBreak + 'TTestsDos = class' + sLineBreak + 'end;');
  Escribir('Ayuda.pas', 'unit Ayuda;' + sLineBreak + 'uses MiGuguel.Foo.Bar;' + sLineBreak + 'TAyuda = class' + sLineBreak +
    'end;');
  Escribir('Otra.pas', 'unit Otra;' + sLineBreak + '[TestFixture]' + sLineBreak + 'TTestsOtra = class' + sLineBreak + 'end;');
  Escribir('NoEsPascal.txt', 'MiGuguel.Foo.Bar');

  LEncontrados := TPruebasDe.Buscar(FCarpeta, 'MiGuguel.Foo.Bar');
  Assert.AreEqual(2, Integer(Length(LEncontrados)), 'solo los que mencionan la unidad y tienen fixture');
  Assert.AreEqual('MiGuguel.Tests.Dos.pas', ExtractFileName(LEncontrados[0].Ruta), 'por orden de nombre');
  Assert.AreEqual('MiGuguel.Tests.Uno.pas', ExtractFileName(LEncontrados[1].Ruta));
  Assert.AreEqual('MiGuguel.Tests.Dos.TTestsDos', LEncontrados[0].Fixtures[0].NombreCompleto);

  Assert.AreEqual(0, Integer(Length(TPruebasDe.Buscar(TPath.Combine(FCarpeta, 'no existe'), 'MiGuguel.Foo.Bar'))),
    'una carpeta que no existe no da nada');
end;

procedure TTestsPruebasDe.ElEjecutableEsElPrimerTestsExePorNombre;
begin
  Assert.AreEqual('', TPruebasDe.Ejecutable(FCarpeta), 'sin ejecutable');
  Escribir('B.Tests.exe', '');
  Escribir('A.Tests.exe', '');
  Escribir('Otro.exe', '');
  Assert.AreEqual('A.Tests.exe', ExtractFileName(TPruebasDe.Ejecutable(FCarpeta)));
  Assert.AreEqual('', TPruebasDe.Ejecutable(TPath.Combine(FCarpeta, 'no existe')));
end;

procedure TTestsPruebasDe.UnArchivoMasNuevoQueElEjecutableSeAvisa;
var
  LEjecutable, LViejo, LNuevo: string;
  LAvisados: TArray<string>;
begin
  LEjecutable := TPath.Combine(FCarpeta, 'X.Tests.exe');
  LViejo := TPath.Combine(FCarpeta, 'viejo.pas');
  LNuevo := TPath.Combine(FCarpeta, 'nuevo.pas');
  Escribir('X.Tests.exe', '');
  Escribir('viejo.pas', 'x');
  Escribir('nuevo.pas', 'x');
  TFile.SetLastWriteTime(LEjecutable, Now - 1 / 24);
  TFile.SetLastWriteTime(LViejo, Now - 2 / 24);
  TFile.SetLastWriteTime(LNuevo, Now);
  LAvisados := TPruebasDe.MasNuevosQueElEjecutable(LEjecutable, [LViejo, LNuevo, TPath.Combine(FCarpeta, 'noexiste.pas')]);
  Assert.AreEqual(1, Integer(Length(LAvisados)), 'solo el que es posterior al ejecutable');
  Assert.AreEqual('nuevo.pas', ExtractFileName(LAvisados[0]));
  Assert.AreEqual(0, Integer(Length(TPruebasDe.MasNuevosQueElEjecutable('', [LNuevo]))), 'sin ejecutable no hay nada que comparar');
end;

procedure TTestsPruebasDe.EnElProyectoRealLaUnidadDelBuscadorTieneSuFixture;
var
  LCarpeta: string;
  LEncontrados: TArray<TArchivoDePruebas>;
  LEncontrado: TArchivoDePruebas;
  LFixture: TFixturePrueba;
  LHallado: Boolean;
begin
  // Los tests se ejecutan desde la carpeta tests\: es la del proyecto real.
  LCarpeta := ExtractFilePath(ParamStr(0));
  if not TFile.Exists(TPath.Combine(LCarpeta, 'MiGuguel.Tests.Busqueda.pas')) then
  begin
    Assert.Pass('no se ejecuta desde la carpeta de pruebas del proyecto');
    Exit;
  end;
  LEncontrados := TPruebasDe.Buscar(LCarpeta, 'MiGuguel.Busqueda.Buscador');
  LHallado := False;
  for LEncontrado in LEncontrados do
    for LFixture in LEncontrado.Fixtures do
      if LFixture.NombreCompleto = 'MiGuguel.Tests.Busqueda.TTestsBuscador' then
        LHallado := True;
  Assert.IsTrue(LHallado, 'MiGuguel.Tests.Busqueda.TTestsBuscador debe salir para MiGuguel.Busqueda.Buscador');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsPruebasDe);

end.
