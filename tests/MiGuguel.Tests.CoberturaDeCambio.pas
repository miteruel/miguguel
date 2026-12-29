// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.CoberturaDeCambio;

// cobertura_de_cambio: qué rutinas tocadas nombra alguna prueba. Sin git ni base de datos: la lista de cambios se arma a mano.

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Busqueda.DiffSemantico;

type
  [TestFixture]
  TTestsCoberturaDeCambio = class
  strict private
    FCarpeta: string;
    function Cambio(const ANombre: string; ATipo: TTipoCambioRutina): TCambioRutina;
    function Archivo(const ARuta, AEstado: string; const ACambios: TArray<TCambioRutina>): TDiffArchivo;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure UnaRutinaNombradaPorUnaPruebaDeSuUnidadEstaCubierta;
    [Test] procedure UnidadConPruebasSinNombrarLaRutinaSeDistingue;
    [Test] procedure UnaUnidadSinPruebasNoTieneCobertura;
    [Test] procedure UnNombreGenericoSoloEnOtraUnidadNoCuenta;
    [Test] procedure LasQuitadasLosBorradosYLasPruebasNoPiden;
    [Test] procedure SinCarpetaDePruebasDiceElMotivo;
    [Test] procedure ElNombreDeUnMetodoSeBuscaSinSuClase;
    [Test] procedure LasRutasConBarraNormalDeGitFuncionan;
    [Test] procedure UnaLlamadaCalificadaNombraLaRutina;
    [Test] procedure UnNombreDentroDeOtroMasLargoNoCuenta;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.CoberturaDeCambio;

function TTestsCoberturaDeCambio.Cambio(const ANombre: string; ATipo: TTipoCambioRutina): TCambioRutina;
begin
  Result := Default(TCambioRutina);
  Result.Nombre := ANombre;
  Result.Tipo := ATipo;
  Result.Linea := 10;
end;

function TTestsCoberturaDeCambio.Archivo(const ARuta, AEstado: string; const ACambios: TArray<TCambioRutina>): TDiffArchivo;
begin
  Result := Default(TDiffArchivo);
  Result.Ruta := ARuta;
  Result.Estado := AEstado;
  Result.Cambios := ACambios;
end;

procedure TTestsCoberturaDeCambio.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-cob-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
  // Una prueba que menciona la unidad Uno y la rutina Auxiliar, pero no CalcularTotal; y otra que habla de Nombre en otra unidad.
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'Tests.Uno.pas'), 'unit Tests.Uno;' + sLineBreak + 'uses Uno;' + sLineBreak +
    'procedure Probar; begin Auxiliar; end;');
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'Tests.Cuatro.pas'), 'unit Tests.Cuatro;' + sLineBreak + 'uses Cuatro;' + sLineBreak +
    'procedure Probar; begin TCuatro.Calcular; MuchoCalcularMas; end;');
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'Tests.Otra.pas'), 'unit Tests.Otra;' + sLineBreak + 'uses Otra;' + sLineBreak +
    'procedure Probar; begin Nombre; end;');
end;

procedure TTestsCoberturaDeCambio.Limpiar;
begin
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsCoberturaDeCambio.UnaRutinaNombradaPorUnaPruebaDeSuUnidadEstaCubierta;
var
  LFilas: TArray<TCoberturaRutina>;
  LError: string;
begin
  LFilas := TCoberturaDeCambio.Evaluar(FCarpeta, [Archivo('src\Uno.pas', 'modificado', [Cambio('Auxiliar', tcrCuerpo)])], LError);
  Assert.AreEqual('', LError);
  Assert.AreEqual(1, Integer(Length(LFilas)));
  Assert.IsTrue(LFilas[0].Nivel = ncNombrada);
  Assert.IsTrue(Pos('Tests.Uno.pas', LFilas[0].Pruebas) > 0, 'dice qué prueba la nombra');
end;

procedure TTestsCoberturaDeCambio.UnidadConPruebasSinNombrarLaRutinaSeDistingue;
var
  LFilas: TArray<TCoberturaRutina>;
  LError: string;
begin
  LFilas := TCoberturaDeCambio.Evaluar(FCarpeta, [Archivo('src\Uno.pas', 'modificado', [Cambio('CalcularTotal', tcrAnadida)])], LError);
  Assert.IsTrue(LFilas[0].Nivel = ncSoloUnidad, 'Uno tiene pruebas, pero ninguna nombra CalcularTotal');
  Assert.IsTrue(Pos('Tests.Uno.pas', LFilas[0].Pruebas) > 0, 'cita la prueba de la unidad');
end;

procedure TTestsCoberturaDeCambio.UnaUnidadSinPruebasNoTieneCobertura;
var
  LFilas: TArray<TCoberturaRutina>;
  LError: string;
begin
  LFilas := TCoberturaDeCambio.Evaluar(FCarpeta, [Archivo('src\Sola.pas', 'nuevo', [Cambio('Zeta', tcrAnadida)])], LError);
  Assert.IsTrue(LFilas[0].Nivel = ncNinguna);
end;

procedure TTestsCoberturaDeCambio.UnNombreGenericoSoloEnOtraUnidadNoCuenta;
var
  LFilas: TArray<TCoberturaRutina>;
  LError: string;
begin
  // Nombre aparece en una prueba, pero de otra unidad: para Uno no cuenta.
  LFilas := TCoberturaDeCambio.Evaluar(FCarpeta, [Archivo('src\Uno.pas', 'modificado', [Cambio('Nombre', tcrCuerpo)])], LError);
  Assert.IsTrue(LFilas[0].Nivel = ncSoloUnidad, 'la prueba que dice Nombre no es de la unidad Uno');
end;

procedure TTestsCoberturaDeCambio.LasQuitadasLosBorradosYLasPruebasNoPiden;
var
  LFilas: TArray<TCoberturaRutina>;
  LError: string;
begin
  LFilas := TCoberturaDeCambio.Evaluar(FCarpeta, [
    Archivo('src\Uno.pas', 'modificado', [Cambio('Vieja', tcrQuitada)]),
    Archivo('src\Borrado.pas', 'borrado', [Cambio('Algo', tcrQuitada), Cambio('Otra', tcrAnadida)]),
    Archivo('tests\Tests.Uno.pas', 'modificado', [Cambio('Probar', tcrCuerpo)])], LError);
  Assert.AreEqual(0, Integer(Length(LFilas)), 'ninguna de esas necesita una prueba');
end;

procedure TTestsCoberturaDeCambio.SinCarpetaDePruebasDiceElMotivo;
var
  LError: string;
begin
  TCoberturaDeCambio.Evaluar(TPath.Combine(FCarpeta, 'no-existe'), [], LError);
  Assert.IsTrue(Pos('No hay carpeta de pruebas', LError) > 0);
end;

procedure TTestsCoberturaDeCambio.ElNombreDeUnMetodoSeBuscaSinSuClase;
var
  LFilas: TArray<TCoberturaRutina>;
  LError: string;
begin
  LFilas := TCoberturaDeCambio.Evaluar(FCarpeta, [Archivo('src\Uno.pas', 'modificado', [Cambio('TUno.Auxiliar', tcrFirma)])], LError);
  Assert.IsTrue(LFilas[0].Nivel = ncNombrada, 'la prueba nombra Auxiliar, no TUno.Auxiliar');
end;

procedure TTestsCoberturaDeCambio.LasRutasConBarraNormalDeGitFuncionan;
var
  LFilas: TArray<TCoberturaRutina>;
  LError: string;
begin
  // Git da las rutas con «/»: la unidad es Uno, no «src/Uno», y una carpeta tests/ también se reconoce.
  LFilas := TCoberturaDeCambio.Evaluar(FCarpeta, [Archivo('src/Uno.pas', 'modificado', [Cambio('Auxiliar', tcrCuerpo)]),
    Archivo('tests/Tests.Uno.pas', 'modificado', [Cambio('Probar', tcrCuerpo)])], LError);
  Assert.AreEqual(1, Integer(Length(LFilas)), 'el archivo de tests no pide pruebas');
  Assert.AreEqual('Uno', LFilas[0].Unidad);
  Assert.IsTrue(LFilas[0].Nivel = ncNombrada);
end;

procedure TTestsCoberturaDeCambio.UnaLlamadaCalificadaNombraLaRutina;
var
  LFilas: TArray<TCoberturaRutina>;
  LError: string;
begin
  LFilas := TCoberturaDeCambio.Evaluar(FCarpeta, [Archivo('src\Cuatro.pas', 'modificado', [Cambio('TCuatro.Calcular', tcrCuerpo)])], LError);
  Assert.IsTrue(LFilas[0].Nivel = ncNombrada, 'TCuatro.Calcular en la prueba nombra Calcular');
end;

procedure TTestsCoberturaDeCambio.UnNombreDentroDeOtroMasLargoNoCuenta;
var
  LFilas: TArray<TCoberturaRutina>;
  LError: string;
begin
  // La prueba dice MuchoCalcularMas: eso no es la rutina Mas, ni la rutina Calcular suelta.
  LFilas := TCoberturaDeCambio.Evaluar(FCarpeta, [Archivo('src\Cuatro.pas', 'modificado', [Cambio('Mas', tcrCuerpo)])], LError);
  Assert.IsTrue(LFilas[0].Nivel = ncSoloUnidad, 'Mas solo aparece dentro de MuchoCalcularMas');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsCoberturaDeCambio);

end.