// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Calibracion;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsCalibracion = class
  public
    [Test] procedure ParseaUnCasoPorLineaIgnorandoComentarios;
    [Test] procedure UnCasoSinEsperadosSeDescarta;
    [Test] procedure CoincidePorNombreDeArchivo;
    [Test] procedure CoincidePorFinalDeRutaPorComponentes;
    [Test] procedure CoincidePorSimboloConOSinClase;
    [Test] procedure PrecisionYRecallDeUnCaso;
    [Test] procedure ElRangoEsElDelPrimerAcierto;
    [Test] procedure SoloCuentanLosKPrimeros;
    [Test] procedure UnCasoSinAciertosPuntuaCero;
    [Test] procedure ElResumenPromediaLosCasos;
    [Test] procedure EvaluarUsaElBuscadorYLosDatos;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.Calibracion;

function Res(const ARuta: string; const ASimbolos: TArray<string> = nil): TResultadoRanking;
begin
  Result.Ruta := ARuta;
  Result.Simbolos := ASimbolos;
end;

function Caso(const AConsulta: string; const AEsperados: TArray<string>): TCasoCalibracion;
begin
  Result.Consulta := AConsulta;
  Result.Esperados := AEsperados;
end;

procedure TTestsCalibracion.ParseaUnCasoPorLineaIgnorandoComentarios;
var
  LCasos: TArray<TCasoCalibracion>;
begin
  LCasos := TCalibracion.ParsearCasos('# comentario' + sLineBreak + sLineBreak + 'calcular iva => facturas.pas' + #13#10 +
    'guardar cliente => TCliente.Guardar | uCliente.pas  ');
  Assert.AreEqual(2, Integer(Length(LCasos)));
  Assert.AreEqual('calcular iva', LCasos[0].Consulta);
  Assert.AreEqual(1, Integer(Length(LCasos[0].Esperados)));
  Assert.AreEqual(2, Integer(Length(LCasos[1].Esperados)));
  Assert.AreEqual('uCliente.pas', LCasos[1].Esperados[1]);
end;

procedure TTestsCalibracion.UnCasoSinEsperadosSeDescarta;
begin
  Assert.AreEqual(0, Integer(Length(TCalibracion.ParsearCasos('solo una consulta' + sLineBreak + 'vacio =>' + sLineBreak +
    ' => algo'))));
end;

procedure TTestsCalibracion.CoincidePorNombreDeArchivo;
begin
  Assert.IsTrue(TCalibracion.Coincide('Facturas.pas', Res('C:\x\src\facturas.pas')));
  Assert.IsTrue(TCalibracion.Coincide('facturas', Res('C:\x\src\Facturas.pas')), 'sin extensión');
  Assert.IsFalse(TCalibracion.Coincide('factura', Res('C:\x\src\facturas.pas')), 'no basta con un prefijo');
  Assert.IsFalse(TCalibracion.Coincide('', Res('C:\x\a.pas')));
end;

procedure TTestsCalibracion.CoincidePorFinalDeRutaPorComponentes;
begin
  Assert.IsTrue(TCalibracion.Coincide('src\facturas.pas', Res('C:\x\src\facturas.pas')));
  Assert.IsTrue(TCalibracion.Coincide('src/facturas.pas', Res('C:\x\src\facturas.pas')), 'barra normal');
  Assert.IsFalse(TCalibracion.Coincide('rc\facturas.pas', Res('C:\x\src\facturas.pas')), 'por componentes completos');
end;

procedure TTestsCalibracion.CoincidePorSimboloConOSinClase;
begin
  Assert.IsTrue(TCalibracion.Coincide('Guardar', Res('c:\u.pas', ['guardar', 'tcliente.guardar'])));
  Assert.IsTrue(TCalibracion.Coincide('TCliente.Guardar', Res('c:\u.pas', ['guardar', 'tcliente.guardar'])));
  Assert.IsFalse(TCalibracion.Coincide('Borrar', Res('c:\u.pas', ['guardar'])));
end;

procedure TTestsCalibracion.PrecisionYRecallDeUnCaso;
var
  LMetricas: TMetricasCaso;
begin
  // Esperados: a.pas y b.pas. Ranking: a (acierto), x, b (acierto), y, z.
  LMetricas := TCalibracion.MetricasCaso(Caso('q', ['a.pas', 'b.pas']),
    [Res('c:\a.pas'), Res('c:\x.pas'), Res('c:\b.pas'), Res('c:\y.pas'), Res('c:\z.pas')], 5);
  Assert.AreEqual(2, LMetricas.Correctos);
  Assert.AreEqual(2, LMetricas.Encontrados);
  Assert.AreEqual(0.4, LMetricas.Precision, 0.0001, '2 correctos de 5');
  Assert.AreEqual(1.0, LMetricas.Recall, 0.0001, 'se encontraron los dos esperados');
end;

procedure TTestsCalibracion.ElRangoEsElDelPrimerAcierto;
var
  LMetricas: TMetricasCaso;
begin
  LMetricas := TCalibracion.MetricasCaso(Caso('q', ['b.pas']), [Res('c:\a.pas'), Res('c:\x.pas'), Res('c:\b.pas')], 10);
  Assert.AreEqual(3, LMetricas.Rango);
  Assert.AreEqual(1 / 3, LMetricas.ReciprocoRango, 0.0001);
end;

procedure TTestsCalibracion.SoloCuentanLosKPrimeros;
var
  LMetricas: TMetricasCaso;
begin
  LMetricas := TCalibracion.MetricasCaso(Caso('q', ['b.pas']), [Res('c:\a.pas'), Res('c:\x.pas'), Res('c:\b.pas')], 2);
  Assert.AreEqual(0, LMetricas.Rango, 'el acierto está en la posición 3, fuera del top 2');
  Assert.AreEqual(0.0, LMetricas.Recall, 0.0001);
end;

procedure TTestsCalibracion.UnCasoSinAciertosPuntuaCero;
var
  LMetricas: TMetricasCaso;
begin
  LMetricas := TCalibracion.MetricasCaso(Caso('q', ['a.pas']), nil, 5);
  Assert.AreEqual(0, LMetricas.Rango);
  Assert.AreEqual(0.0, LMetricas.Precision, 0.0001);
  Assert.AreEqual(0.0, LMetricas.ReciprocoRango, 0.0001);
end;

procedure TTestsCalibracion.ElResumenPromediaLosCasos;
var
  LModo: TMetricasModo;
  LCasos: TArray<TMetricasCaso>;
begin
  SetLength(LCasos, 2);
  LCasos[0] := TCalibracion.MetricasCaso(Caso('uno', ['a.pas']), [Res('c:\a.pas')], 5);
  LCasos[1] := TCalibracion.MetricasCaso(Caso('dos', ['b.pas']), [Res('c:\x.pas'), Res('c:\b.pas')], 5);
  LModo := TCalibracion.Resumir('prueba', LCasos);
  Assert.AreEqual(0.75, LModo.MRR, 0.0001, '(1 + 1/2) / 2');
  Assert.AreEqual(0.5, LModo.Acierto1, 0.0001, 'solo el primero acierta en 1.º');
  Assert.AreEqual(1.0, LModo.Recall, 0.0001);
  Assert.AreEqual(0.0, TCalibracion.Resumir('vacio', nil).MRR, 0.0001, 'sin casos, ceros');
end;

procedure TTestsCalibracion.EvaluarUsaElBuscadorYLosDatos;
var
  LModo: TMetricasModo;
begin
  LModo := TCalibracion.Evaluar('falso', [Caso('uno', ['a.pas']), Caso('dos', ['c.pas'])], 3,
    function(AConsulta: string): TArray<Integer>
    begin
      if AConsulta = 'uno' then
        Result := [1, 2, 3, 4]
      else
        Result := [9, 8];
    end,
    function(AId: Integer): TResultadoRanking
    begin
      Result := Res('c:\' + Chr(Ord('a') + AId - 1) + '.pas');
    end);
  Assert.AreEqual(2, Integer(Length(LModo.Casos)));
  Assert.AreEqual(1, LModo.Casos[0].Rango, 'id 1 es a.pas');
  Assert.AreEqual(0, LModo.Casos[1].Rango, 'ids 9 y 8 no son c.pas');
  Assert.AreEqual(0.5, LModo.Acierto1, 0.0001);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsCalibracion);

end.
