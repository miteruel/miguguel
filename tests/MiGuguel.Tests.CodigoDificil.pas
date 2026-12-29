// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.CodigoDificil;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsCodigoDificil = class
  public
    [Test] procedure PuntuacionSumaLongitudUsoYPenalizacion;
    [Test] procedure PreguntasSegunLaForma;
    [Test] procedure RutinaCortaSinPreguntas;
    [Test] procedure UnParametroDeClaseNoEsUnResultado;
    [Test] procedure CompararSeparaSoloUnoSoloOtroYDistintos;
    [Test] procedure CompararDiceQueLadoTieneLasFechasMasRecientes;
    [Test] procedure ImportarRechazaUnFormatoDesconocido;
  end;

implementation

uses
  MiGuguel.Busqueda.Dificil,
  System.SysUtils,
  MiGuguel.Busqueda.Comparar,
  MiGuguel.Busqueda.Conocimiento,
  MiGuguel.Busqueda.Revision;

procedure TTestsCodigoDificil.PuntuacionSumaLongitudUsoYPenalizacion;
begin
  // 100 líneas (10), 10 usos (2), sin notas y larga: penalización de 5.
  Assert.AreEqual(17, TCodigoDificil.Puntuar(100, 10, 0));
  // Con una nota la penalización no se aplica.
  Assert.AreEqual(12, TCodigoDificil.Puntuar(100, 10, 1));
  // Los topes: 5000 líneas aportan como mucho 10, 5000 usos como mucho 5, y la penalización sigue.
  Assert.AreEqual(20, TCodigoDificil.Puntuar(5000, 5000, 0));
end;

procedure TTestsCodigoDificil.PreguntasSegunLaForma;
var
  LPreguntas: TArray<string>;
  LTexto: string;
  LEncontrada: Boolean;
begin
  LPreguntas := TPreguntasRevision.Generar('CalcularTotal', 'function(ALinea: TLinea): TFactura', 10);
  LEncontrada := False;
  for LTexto in LPreguntas do
    if Pos('nil', LTexto) > 0 then
      LEncontrada := True;
  Assert.IsTrue(LEncontrada, 'un resultado de clase puede ser nil');

  LPreguntas := TPreguntasRevision.Generar('LeerDatos', 'procedure(out AError: string)', 10);
  Assert.IsTrue(Length(LPreguntas) >= 1, 'un parámetro out pide revisar todos los caminos');

  LPreguntas := TPreguntasRevision.Generar('GuardarVenta', 'procedure(AVenta: TVenta)', 10);
  Assert.IsTrue(Length(LPreguntas) >= 1, 'guardar puede fallar a mitad');
end;

procedure TTestsCodigoDificil.RutinaCortaSinPreguntas;
begin
  Assert.AreEqual(0, Integer(Length(TPreguntasRevision.Generar('Suma', 'function(A, B: Integer): Integer', 4))));
end;

procedure TTestsCodigoDificil.UnParametroDeClaseNoEsUnResultado;
begin
  // Un procedimiento con un parámetro de clase no devuelve nada, y una función puede devolver un entero.
  Assert.AreEqual(0, Integer(Length(TPreguntasRevision.Generar('BotonClick', 'BotonClick(Sender: TObject)', 4))));
  Assert.AreEqual(0, Integer(Length(TPreguntasRevision.Generar('Contar', 'Contar(ALista: TList): Integer', 4))));
  Assert.AreEqual(1, Integer(Length(TPreguntasRevision.Generar('Actual', 'Actual: TFactura', 4))), 'sin parámetros');
end;

procedure TTestsCodigoDificil.CompararSeparaSoloUnoSoloOtroYDistintos;
var
  LA, LB: TArray<TArchivoComparado>;
  LResultado: TComparacionTrabajos;
begin
  SetLength(LA, 3);
  LA[0].Ruta := 'a.pas';
  LA[0].Tamano := 10;
  LA[1].Ruta := 'b.pas';
  LA[1].Tamano := 20;
  LA[2].Ruta := 'c.pas';
  LA[2].Tamano := 5;
  SetLength(LB, 3);
  LB[0].Ruta := 'A.pas';
  LB[0].Tamano := 10;
  LB[1].Ruta := 'b.pas';
  LB[1].Tamano := 21;
  LB[2].Ruta := 'd.pas';
  LB[2].Tamano := 7;

  LResultado := TComparador.Comparar(LA, LB);
  Assert.AreEqual(1, LResultado.Iguales, 'a.pas es igual aunque cambie la mayúscula');
  Assert.AreEqual(1, Integer(Length(LResultado.SoloA)));
  Assert.AreEqual('c.pas', LResultado.SoloA[0]);
  Assert.AreEqual(1, Integer(Length(LResultado.SoloB)));
  Assert.AreEqual('d.pas', LResultado.SoloB[0]);
  Assert.AreEqual(1, Integer(Length(LResultado.Distintos)));
  Assert.AreEqual(21, Integer(LResultado.Distintos[0].TamanoB));
end;

procedure TTestsCodigoDificil.ImportarRechazaUnFormatoDesconocido;
begin
  Assert.WillRaise(
    procedure
    begin
      TConocimiento.Importar('{"formato":"otra-cosa","notas":[],"decisiones":[]}', 'C:\proyecto');
    end,
    EArgumentException);
end;

procedure TTestsCodigoDificil.CompararDiceQueLadoTieneLasFechasMasRecientes;
var
  LA, LB: TArray<TArchivoComparado>;
  LResultado: TComparacionTrabajos;
begin
  // a.pas: el lado A es más nuevo. b.pas: el lado B es más nuevo. Las fechas solo se miran si el tamaño difiere.
  SetLength(LA, 2);
  LA[0].Ruta := 'a.pas';
  LA[0].Tamano := 10;
  LA[0].Fecha := '2026-11-05 10:00:00.000';
  LA[1].Ruta := 'b.pas';
  LA[1].Tamano := 20;
  LA[1].Fecha := '2026-10-01 10:00:00.000';
  SetLength(LB, 2);
  LB[0].Ruta := 'a.pas';
  LB[0].Tamano := 11;
  LB[0].Fecha := '2026-10-01 10:00:00.000';
  LB[1].Ruta := 'b.pas';
  LB[1].Tamano := 21;
  LB[1].Fecha := '2026-11-05 10:00:00.000';
  LResultado := TComparador.Comparar(LA, LB);
  Assert.AreEqual(1, LResultado.MasRecientesA, 'a.pas es más nuevo en A');
  Assert.AreEqual(1, LResultado.MasRecientesB, 'b.pas es más nuevo en B');
  Assert.AreEqual('2026-11-05 10:00:00.000', LResultado.Distintos[0].FechaA, 'la fecha de cada lado viaja con la diferencia');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsCodigoDificil);

end.
