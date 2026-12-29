// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.BancoBusqueda;

// banco_busqueda: métricas, historial y carga del banco (puros, con archivos temporales) y una medida real contra un índice.

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Tests.BaseIndice;

type
  [TestFixture]
  TTestsBancoBusqueda = class
  strict private
    FCarpeta: string;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure CalculaAciertoYMrr;
    [Test] procedure SinCasosTodoEsCero;
    [Test] procedure ElHistorialSeGuardaYSeLeeUnoPorTrabajo;
    [Test] procedure ElHistorialDevuelveSoloLasUltimas;
    [Test] procedure CargaLosCasosYSaltaLosIncompletos;
    [Test] procedure UnBancoQueNoEsUnaListaDaError;
    [Test] procedure UnBancoQueNoExisteDaError;
  end;

  [TestFixture]
  TTestsMedirBanco = class(TBaseIndice)
  strict private
    FTrabajo: Integer;
  protected
    procedure Montar; override;
  public
    [Test] procedure MideElPuestoDeCadaConsulta;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.BancoBusqueda;

function Medida(const ATrabajo, AFecha: string; AAcierto1: Double): TMedidaBanco;
begin
  Result := Default(TMedidaBanco);
  Result.Trabajo := ATrabajo;
  Result.Fecha := AFecha;
  Result.Casos := 4;
  Result.Acierto1 := AAcierto1;
  Result.Acierto5 := 0.5;
  Result.MRR := 0.4;
end;

{ TTestsBancoBusqueda }

procedure TTestsBancoBusqueda.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-banco-' + TGUID.NewGuid.ToString);
  TDirectory.CreateDirectory(FCarpeta);
end;

procedure TTestsBancoBusqueda.Limpiar;
begin
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsBancoBusqueda.CalculaAciertoYMrr;
var
  LMedida: TMedidaBanco;
begin
  LMedida := TBancoBusqueda.Calcular([1, 3, 0, 6]);
  Assert.AreEqual(4, LMedida.Casos);
  Assert.AreEqual(0.25, LMedida.Acierto1, 0.0001, 'uno de cuatro en el puesto 1');
  Assert.AreEqual(0.5, LMedida.Acierto5, 0.0001, 'dos de cuatro en los cinco primeros: el 6 y el 0 no');
  Assert.AreEqual((1 + 1 / 3 + 0 + 1 / 6) / 4, LMedida.MRR, 0.0001);
end;

procedure TTestsBancoBusqueda.SinCasosTodoEsCero;
var
  LMedida: TMedidaBanco;
begin
  LMedida := TBancoBusqueda.Calcular([]);
  Assert.AreEqual(0, LMedida.Casos);
  Assert.AreEqual(0.0, LMedida.MRR, 0.0001);
end;

procedure TTestsBancoBusqueda.ElHistorialSeGuardaYSeLeeUnoPorTrabajo;
var
  LRuta: string;
  LLeidas: TArray<TMedidaBanco>;
begin
  LRuta := TPath.Combine(FCarpeta, 'datos\banco.jsonl');
  TBancoBusqueda.Guardar(LRuta, Medida('uno', '2026-11-13T10:00:00', 0.33));
  TBancoBusqueda.Guardar(LRuta, Medida('otro', '2026-11-13T10:05:00', 0.9));
  TBancoBusqueda.Guardar(LRuta, Medida('uno', '2026-11-13T11:00:00', 0.5));
  LLeidas := TBancoBusqueda.LeerHistorial(LRuta, 'uno', 10);
  Assert.AreEqual(2, Integer(Length(LLeidas)), 'solo las del trabajo uno');
  Assert.AreEqual('2026-11-13T10:00:00', LLeidas[0].Fecha, 'de la más antigua a la más reciente');
  Assert.AreEqual(0.5, LLeidas[1].Acierto1, 0.0001);
  Assert.AreEqual(4, LLeidas[1].Casos);
end;

procedure TTestsBancoBusqueda.ElHistorialDevuelveSoloLasUltimas;
var
  LRuta: string;
  LLeidas: TArray<TMedidaBanco>;
  I: Integer;
begin
  LRuta := TPath.Combine(FCarpeta, 'banco.jsonl');
  for I := 1 to 5 do
    TBancoBusqueda.Guardar(LRuta, Medida('uno', '2026-11-13T10:0' + IntToStr(I) + ':00', I / 10));
  LLeidas := TBancoBusqueda.LeerHistorial(LRuta, 'uno', 2);
  Assert.AreEqual(2, Integer(Length(LLeidas)));
  Assert.AreEqual('2026-11-13T10:04:00', LLeidas[0].Fecha);
  Assert.AreEqual('2026-11-13T10:05:00', LLeidas[1].Fecha);
  Assert.AreEqual(0, Integer(Length(TBancoBusqueda.LeerHistorial(TPath.Combine(FCarpeta, 'no.jsonl'), 'uno', 3))), 'sin archivo no hay historial');
end;

procedure TTestsBancoBusqueda.CargaLosCasosYSaltaLosIncompletos;
var
  LRuta, LError: string;
  LCasos: TArray<TCasoBanco>;
begin
  LRuta := TPath.Combine(FCarpeta, 'banco.json');
  TFile.WriteAllText(LRuta, '[{"consulta":"TBuscador","esperado":"Buscador.pas"},{"consulta":"sin esperado"},' +
    '{"esperado":"sin consulta.pas"},{"consulta":" otra ","esperado":" Otra.pas "}]', TEncoding.UTF8);
  LCasos := TBancoBusqueda.Cargar(LRuta, LError);
  Assert.AreEqual('', LError);
  Assert.AreEqual(2, Integer(Length(LCasos)), 'se saltan los que no tienen consulta o esperado');
  Assert.AreEqual('otra', LCasos[1].Consulta, 'se recortan los espacios');
  Assert.AreEqual('Otra.pas', LCasos[1].Esperado);
end;

procedure TTestsBancoBusqueda.UnBancoQueNoEsUnaListaDaError;
var
  LRuta, LError: string;
begin
  LRuta := TPath.Combine(FCarpeta, 'malo.json');
  TFile.WriteAllText(LRuta, '{"consulta":"x"}', TEncoding.UTF8);
  TBancoBusqueda.Cargar(LRuta, LError);
  Assert.IsTrue(Pos('lista JSON', LError) > 0);
end;

procedure TTestsBancoBusqueda.UnBancoQueNoExisteDaError;
var
  LError: string;
begin
  TBancoBusqueda.Cargar(TPath.Combine(FCarpeta, 'no-esta.json'), LError);
  Assert.IsTrue(Pos('No existe', LError) > 0);
end;

{ TTestsMedirBanco }

procedure TTestsMedirBanco.Montar;
begin
  Escribir(Raiz + '\proy\uno.pas', 'unit uno;' + sLineBreak + 'interface' + sLineBreak + 'procedure CalcularTotalUnico;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure CalcularTotalUnico;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Escribir(Raiz + '\proy\dos.pas', 'unit dos;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  FTrabajo := CrearEIndexar('proy', Raiz + '\proy', ['pas']);
end;

procedure TTestsMedirBanco.MideElPuestoDeCadaConsulta;
var
  LCasos: TArray<TCasoBanco>;
  LResultados: TArray<TResultadoCaso>;
  LMedida: TMedidaBanco;
begin
  SetLength(LCasos, 2);
  LCasos[0].Consulta := 'CalcularTotalUnico';
  LCasos[0].Esperado := 'uno.pas';
  LCasos[1].Consulta := 'palabraqueNoExisteEnNingunSitio';
  LCasos[1].Esperado := 'dos.pas';
  LMedida := TBancoBusqueda.Medir('proy', LCasos, 10, LResultados);
  Assert.AreEqual(2, Integer(Length(LResultados)));
  Assert.AreEqual(1, LResultados[0].Puesto, 'uno.pas sale el primero');
  Assert.AreEqual('uno.pas', LResultados[0].Primero);
  Assert.AreEqual(0, LResultados[1].Puesto, 'no sale');
  Assert.AreEqual(0.5, LMedida.Acierto1, 0.0001);
  Assert.AreEqual('proy', LMedida.Trabajo);
  Assert.IsTrue(LMedida.Fecha <> '');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsBancoBusqueda);
  TDUnitX.RegisterTestFixture(TTestsMedirBanco);

end.