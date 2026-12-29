// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.UsosCompilador;

// Lectura y filtro del informe de comprobar-uses-compilador: las líneas mal formadas se saltan y el filtro combina
// veredicto y unidad. Sin base: usa un informe temporal.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsUsosCompilador = class
  public
    [Test] procedure LeeSoloLasFilasConCincoCampos;
    [Test] procedure FiltraPorVeredictoYPorUnidad;
    [Test] procedure UnInformeQueNoExisteDaCero;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.UsosCompilador;

const
  Tab = #9;

procedure TTestsUsosCompilador.LeeSoloLasFilasConCincoCampos;
var
  LRuta: string;
  LFilas: TArray<TFilaUsoCompilador>;
begin
  LRuta := TPath.Combine(TPath.GetTempPath, 'miguguel-usos-' + TGUID.NewGuid.ToString + '.txt');
  try
    TFile.WriteAllText(LRuta,
      'sin_uso_compilador' + Tab + 'Web.Mcp.Calidad' + Tab + 'implementation' + Tab + 'Busqueda.Vision' + Tab + 'src\X.pas' + sLineBreak +
      'linea mal formada' + sLineBreak +
      'usada' + Tab + 'Otra' + Tab + 'interface' + Tab + 'Busqueda.Dependencias' + Tab + 'src\Y.pas' + sLineBreak,
      TEncoding.UTF8);
    LFilas := TUsosCompilador.Leer(LRuta);
    Assert.AreEqual(2, Integer(Length(LFilas)), 'la linea mal formada no cuenta');
    Assert.AreEqual('sin_uso_compilador', LFilas[0].Veredicto);
    Assert.AreEqual('Web.Mcp.Calidad', LFilas[0].Unidad);
    Assert.AreEqual('Busqueda.Vision', LFilas[0].Usa);
    Assert.AreEqual('usada', LFilas[1].Veredicto);
  finally
    TFile.Delete(LRuta);
  end;
end;

procedure TTestsUsosCompilador.FiltraPorVeredictoYPorUnidad;
var
  LFilas, LSinUso: TArray<TFilaUsoCompilador>;
  LFila: TFilaUsoCompilador;
begin
  SetLength(LFilas, 3);
  LFila := Default(TFilaUsoCompilador);
  LFila.Veredicto := 'sin_uso_compilador';
  LFila.Unidad := 'MiGuguel.Web.Mcp.Calidad';
  LFilas[0] := LFila;
  LFila.Unidad := 'MiGuguel.Web.Controladores.Ficha';
  LFilas[1] := LFila;
  LFila.Veredicto := 'usada';
  LFila.Unidad := 'MiGuguel.Web.Mcp.Calidad';
  LFilas[2] := LFila;

  Assert.AreEqual(3, Integer(Length(TUsosCompilador.Filtrar(LFilas, '', ''))), 'sin filtro, todas');
  LSinUso := TUsosCompilador.Filtrar(LFilas, 'sin_uso_compilador', '');
  Assert.AreEqual(2, Integer(Length(LSinUso)), 'solo las que sobran');
  LSinUso := TUsosCompilador.Filtrar(LFilas, 'sin_uso_compilador', 'ficha');
  Assert.AreEqual(1, Integer(Length(LSinUso)), 'sobran y la unidad contiene ficha');
  Assert.AreEqual('MiGuguel.Web.Controladores.Ficha', LSinUso[0].Unidad);
  // Dos filas son de MiGuguel.Web.Mcp.Calidad: las dos contienen «mcp» sin distinguir mayusculas.
  Assert.AreEqual(2, Integer(Length(TUsosCompilador.Filtrar(LFilas, '', 'MCP'))), 'la unidad se busca sin mayusculas');
end;

procedure TTestsUsosCompilador.UnInformeQueNoExisteDaCero;
begin
  Assert.AreEqual(0, Integer(Length(TUsosCompilador.Leer(TPath.Combine(TPath.GetTempPath, 'no-existe-' + TGUID.NewGuid.ToString)))));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsUsosCompilador);

end.
