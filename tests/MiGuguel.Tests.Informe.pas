// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Informe;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsInforme = class
  public
    [Test] procedure RutinaSueltaSinUsosEsConfianzaAlta;
    [Test] procedure MetodoEsConfianzaMedia;
    [Test] procedure ManejadoresYNombresComunesBajan;
    [Test] procedure LasRutinasSeCuentanTodasYSalenPrimeroLasSeguras;
    [Test] procedure NombreSeguroNoDejaCaracteresRaros;
    [Test] procedure FusionIntercalaLosDosCriterios;
    [Test] procedure FusionRespetaELimite;
    [Test] procedure SinListasNoHayResultados;
  end;

implementation

uses
  MiGuguel.Busqueda.Confianza,
  System.SysUtils,
  MiGuguel.Busqueda.Informe,
  MiGuguel.Busqueda.Informes,
  MiGuguel.Busqueda.Intencion;

procedure TTestsInforme.RutinaSueltaSinUsosEsConfianzaAlta;
begin
  Assert.AreEqual('alta', TConfianzaMuerta.Nivel('ValidarNif'));
end;

procedure TTestsInforme.MetodoEsConfianzaMedia;
begin
  Assert.AreEqual('media', TConfianzaMuerta.Nivel('TFactura.Calcular'));
end;

procedure TTestsInforme.ManejadoresYNombresComunesBajan;
begin
  Assert.AreEqual('baja', TConfianzaMuerta.Nivel('TFormulario.OnClickBoton'), 'un manejador de evento se llama desde fuera');
  Assert.AreEqual('baja', TConfianzaMuerta.Nivel('TFactura.Create'), 'Create es común a casi todas las clases');
  Assert.AreEqual('baja', TConfianzaMuerta.Nivel('TTarea.Execute'));
  // Los métodos de las pruebas los llama DUnitX por RTTI: con la ruta, bajan.
  Assert.AreEqual('baja', TConfianzaMuerta.Nivel('TTestsCliente.GuardaBien', 'C:\p\tests\Cliente.Tests.pas'));
  Assert.AreEqual('media', TConfianzaMuerta.Nivel('TFactura.Calcular', 'C:\p\src\Factura.pas'));
  Assert.AreEqual('alta', TConfianzaMuerta.Nivel('Suelta', 'C:\p\tests\Ayudas.pas'), 'una rutina suelta sigue igual');
end;

procedure TTestsInforme.LasRutinasSeCuentanTodasYSalenPrimeroLasSeguras;
var
  LRutinas: TArray<TRutinaSinUsos>;
  LLineas: TArray<string>;
  I: Integer;
begin
  // Las más largas suelen ser de pruebas (confianza baja): no pueden tapar a las demás ni falsear la cuenta.
  SetLength(LRutinas, 62);
  for I := 0 to 61 do
  begin
    LRutinas[I].Ruta := 'C:\p\tests\Cosas.pas';
    LRutinas[I].Nombre := 'TTestsCosas.Prueba' + IntToStr(I);
  end;
  LRutinas[60].Ruta := 'C:\p\src\Factura.pas';
  LRutinas[60].Nombre := 'TFactura.Calcular';
  LRutinas[61].Nombre := 'Suelta';
  LLineas := TInforme.TextoRutinas(LRutinas).Split([sLineBreak], TStringSplitOptions.ExcludeEmpty);
  Assert.AreEqual(1 + TInforme.MaxRutinas, Integer(Length(LLineas)));
  Assert.AreEqual('- 62 en total. Confianza alta: 1, media: 1, baja: 60.', LLineas[0]);
  Assert.IsTrue(LLineas[1].StartsWith('- [alta] Suelta'), LLineas[1]);
  Assert.IsTrue(LLineas[2].StartsWith('- [media] TFactura.Calcular'), LLineas[2]);
  Assert.IsTrue(LLineas[3].StartsWith('- [baja] '), LLineas[3]);
end;

procedure TTestsInforme.NombreSeguroNoDejaCaracteresRaros;
begin
  Assert.AreEqual('Ventas-2026', TInforme.NombreSeguro('Ventas 2026'));
  Assert.AreEqual('a-b', TInforme.NombreSeguro('a/b'));
  Assert.AreEqual('trabajo', TInforme.NombreSeguro(''));
end;

procedure TTestsInforme.FusionIntercalaLosDosCriterios;
var
  LFusion: TArray<Integer>;
begin
  // El primero de cada criterio sube antes que el segundo de cualquiera de los dos.
  LFusion := TIntencion.Fusionar([10, 20, 30], [40, 10, 50], 10);
  Assert.AreEqual(10, LFusion[0], 'aparece primero en los dos criterios');
  Assert.IsTrue(Integer(Length(LFusion)) >= 4, 'incluye los resultados de ambos criterios');
end;

procedure TTestsInforme.FusionRespetaELimite;
var
  LFusion: TArray<Integer>;
begin
  LFusion := TIntencion.Fusionar([1, 2, 3, 4], [5, 6, 7, 8], 3);
  Assert.AreEqual(3, Integer(Length(LFusion)));
end;

procedure TTestsInforme.SinListasNoHayResultados;
var
  LFusion: TArray<Integer>;
begin
  LFusion := TIntencion.Fusionar([], [], 10);
  Assert.AreEqual(0, Integer(Length(LFusion)));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsInforme);

end.
