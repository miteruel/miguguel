// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Afirmaciones;

// verificar_afirmacion: la interpretación de la frase (pura) y la comprobación contra un índice real.

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Tests.BaseIndice;

type
  [TestFixture]
  TTestsInterpretarAfirmacion = class
  public
    [Test] procedure ReconoceLlamaA;
    [Test] procedure ReconoceNoSeUsa;
    [Test] procedure ReconoceEstaEn;
    [Test] procedure QuitaAdornosDelNombre;
    [Test] procedure LoDemasNoSeEntiende;
  end;

  [TestFixture]
  TTestsVerificarAfirmacion = class(TBaseIndice)
  strict private
    FTrabajo: Integer;
  protected
    procedure Montar; override;
  public
    [Test] procedure LlamaDentroDelCuerpoSeSostieneConCita;
    [Test] procedure LlamaQueNoApareceNoSeSostiene;
    [Test] procedure NoSeUsaSeSostieneSinUsosFueraDeLaDefinicion;
    [Test] procedure NoSeUsaConUsosNoSeSostiene;
    [Test] procedure EstaEnLaUnidadCorrectaSeSostiene;
    [Test] procedure EstaEnOtraUnidadNoSeSostiene;
    [Test] procedure UnNombreEnDosArchivosAvisaDeLaAmbiguedad;
    [Test] procedure UnNombreEnUnSoloArchivoNoLlevaAviso;
    [Test] procedure UnEventoDelFormularioEsUnUsoYNoOtraDefinicion;
    [Test] procedure UnNombreDesconocidoNoSeComprueba;
    [Test] procedure UnaFraseQueNoEncajaDiceQueNoSabe;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.Afirmaciones;

function Veredicto(const AFrase: string; ATrabajo: Integer; out AResultado: TResultadoAfirmacion): TVeredicto;
begin
  AResultado := TAfirmaciones.Verificar(ATrabajo, TAfirmaciones.Interpretar(AFrase));
  Result := AResultado.Veredicto;
end;

{ TTestsInterpretarAfirmacion }

procedure TTestsInterpretarAfirmacion.ReconoceLlamaA;
var
  LA: TAfirmacion;
begin
  LA := TAfirmaciones.Interpretar('CalcularTotal llama a Redondear.');
  Assert.IsTrue(LA.Forma = faLlama);
  Assert.AreEqual('CalcularTotal', LA.X);
  Assert.AreEqual('Redondear', LA.Y);
end;

procedure TTestsInterpretarAfirmacion.ReconoceNoSeUsa;
begin
  Assert.IsTrue(TAfirmaciones.Interpretar('Huerfana no se usa').Forma = faNoSeUsa);
  Assert.AreEqual('Huerfana', TAfirmaciones.Interpretar('Huerfana no se usa').X);
  Assert.IsTrue(TAfirmaciones.Interpretar('nadie usa Huerfana').Forma = faNoSeUsa);
  Assert.AreEqual('Huerfana', TAfirmaciones.Interpretar('nadie llama a Huerfana').X);
end;

procedure TTestsInterpretarAfirmacion.ReconoceEstaEn;
var
  LA: TAfirmacion;
begin
  LA := TAfirmaciones.Interpretar('Auxiliar está en la unidad Uno');
  Assert.IsTrue(LA.Forma = faEstaEn);
  Assert.AreEqual('Auxiliar', LA.X);
  Assert.AreEqual('Uno', LA.Y);
  Assert.IsTrue(TAfirmaciones.Interpretar('Auxiliar esta en Uno.pas').Forma = faEstaEn);
  Assert.AreEqual('Uno', TAfirmaciones.Interpretar('Auxiliar esta en Uno.pas').Y, 'se quita .pas');
end;

procedure TTestsInterpretarAfirmacion.QuitaAdornosDelNombre;
var
  LA: TAfirmacion;
begin
  LA := TAfirmaciones.Interpretar('la rutina `CalcularTotal()` llama a la función Redondear(x)');
  Assert.IsTrue(LA.Forma = faLlama);
  Assert.AreEqual('CalcularTotal', LA.X);
  Assert.AreEqual('Redondear', LA.Y);
end;

procedure TTestsInterpretarAfirmacion.LoDemasNoSeEntiende;
begin
  Assert.IsTrue(TAfirmaciones.Interpretar('el cielo es azul').Forma = faNoEntendida);
  Assert.IsTrue(TAfirmaciones.Interpretar('').Forma = faNoEntendida);
  Assert.IsTrue(TAfirmaciones.Interpretar('dos palabras llama a otra cosa rara').Forma = faNoEntendida,
    'un nombre con espacios no es un identificador');
end;

{ TTestsVerificarAfirmacion }

procedure TTestsVerificarAfirmacion.Montar;
begin
  Escribir(Raiz + '\proy\uno.pas', 'unit uno;' + sLineBreak + 'interface' + sLineBreak + 'procedure CalcularTotal;' + sLineBreak +
    'procedure Auxiliar;' + sLineBreak + 'procedure Huerfana;' + sLineBreak + 'implementation' + sLineBreak +
    'procedure Auxiliar;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak +
    'procedure CalcularTotal;' + sLineBreak + 'begin' + sLineBreak + '  Auxiliar;' + sLineBreak + 'end;' + sLineBreak +
    'procedure Huerfana;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Escribir(Raiz + '\proy\dos.pas', 'unit dos;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'uses uno;' + sLineBreak + 'procedure Principal;' + sLineBreak + 'begin' + sLineBreak + '  CalcularTotal;' + sLineBreak +
    'end;' + sLineBreak + 'end.');
  // «Gemela» se define en dos archivos: la frase no dice de cuál habla.
  Escribir(Raiz + '\proy\tres.pas', 'unit tres;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'procedure Gemela;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Escribir(Raiz + '\proy\cuatro.pas', 'unit cuatro;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'procedure Gemela;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  // Un manejador de evento asignado en el .dfm: el formulario lo usa, no lo vuelve a definir.
  Escribir(Raiz + '\proy\principal.pas', 'unit principal;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
    '  TFormaP = class' + sLineBreak + '    procedure BotonClick(Sender: TObject);' + sLineBreak + '  end;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure TFormaP.BotonClick(Sender: TObject);' + sLineBreak + 'begin' + sLineBreak +
    'end;' + sLineBreak + 'end.');
  Escribir(Raiz + '\proy\principal.dfm', 'object FormaP: TFormaP' + sLineBreak + '  object Boton: TButton' + sLineBreak +
    '    OnClick = BotonClick' + sLineBreak + '  end' + sLineBreak + 'end');
  FTrabajo := CrearEIndexar('proy', Raiz + '\proy', ['pas', 'dfm']);
end;

procedure TTestsVerificarAfirmacion.LlamaDentroDelCuerpoSeSostieneConCita;
var
  LResultado: TResultadoAfirmacion;
begin
  Assert.IsTrue(Veredicto('CalcularTotal llama a Auxiliar', FTrabajo, LResultado) = veSostenida, LResultado.Explicacion);
  Assert.IsTrue(Integer(Length(LResultado.Evidencia)) >= 1, 'sin cita no se sostiene');
  Assert.IsTrue(Pos('uno.pas', LResultado.Evidencia[0].Ruta) > 0, 'la cita es de uno.pas');
  Assert.IsTrue(LResultado.Evidencia[0].Linea > 0);
end;

procedure TTestsVerificarAfirmacion.LlamaQueNoApareceNoSeSostiene;
var
  LResultado: TResultadoAfirmacion;
begin
  Assert.IsTrue(Veredicto('Huerfana llama a Auxiliar', FTrabajo, LResultado) = veNoSostenida, LResultado.Explicacion);
end;

procedure TTestsVerificarAfirmacion.NoSeUsaSeSostieneSinUsosFueraDeLaDefinicion;
var
  LResultado: TResultadoAfirmacion;
begin
  Assert.IsTrue(Veredicto('Huerfana no se usa', FTrabajo, LResultado) = veSostenida, LResultado.Explicacion);
  Assert.IsTrue(Integer(Length(LResultado.Evidencia)) >= 1, 'cita la definición');
end;

procedure TTestsVerificarAfirmacion.NoSeUsaConUsosNoSeSostiene;
var
  LResultado: TResultadoAfirmacion;
begin
  Assert.IsTrue(Veredicto('CalcularTotal no se usa', FTrabajo, LResultado) = veNoSostenida, LResultado.Explicacion);
  Assert.IsTrue(Pos('dos.pas', LResultado.Evidencia[0].Ruta) > 0, 'dos.pas lo usa');
end;

procedure TTestsVerificarAfirmacion.EstaEnLaUnidadCorrectaSeSostiene;
var
  LResultado: TResultadoAfirmacion;
begin
  Assert.IsTrue(Veredicto('Auxiliar está en la unidad uno', FTrabajo, LResultado) = veSostenida, LResultado.Explicacion);
end;

procedure TTestsVerificarAfirmacion.EstaEnOtraUnidadNoSeSostiene;
var
  LResultado: TResultadoAfirmacion;
begin
  Assert.IsTrue(Veredicto('Auxiliar está en la unidad dos', FTrabajo, LResultado) = veNoSostenida, LResultado.Explicacion);
  Assert.IsTrue(Integer(Length(LResultado.Evidencia)) >= 1, 'dice dónde está de verdad');
end;

procedure TTestsVerificarAfirmacion.UnNombreEnDosArchivosAvisaDeLaAmbiguedad;
var
  LResultado: TResultadoAfirmacion;
begin
  // El veredicto no cambia (la cita es cierta), pero la explicación avisa de que hay otro «Gemela».
  Assert.IsTrue(Veredicto('Gemela está en la unidad tres', FTrabajo, LResultado) = veSostenida, LResultado.Explicacion);
  Assert.IsTrue(Pos('OJO', LResultado.Explicacion) > 0, 'avisa de la ambigüedad: ' + LResultado.Explicacion);
  Assert.IsTrue(Pos('2 archivos', LResultado.Explicacion) > 0, LResultado.Explicacion);
  Assert.IsTrue(Pos('cuatro.pas', LResultado.Explicacion) > 0, 'nombra el otro archivo: ' + LResultado.Explicacion);
  Veredicto('Gemela no se usa', FTrabajo, LResultado);
  Assert.IsTrue(Pos('OJO', LResultado.Explicacion) > 0, 'también en «no se usa»: ' + LResultado.Explicacion);
end;

procedure TTestsVerificarAfirmacion.UnNombreEnUnSoloArchivoNoLlevaAviso;
var
  LResultado: TResultadoAfirmacion;
begin
  Veredicto('Auxiliar está en la unidad uno', FTrabajo, LResultado);
  Assert.AreEqual(0, Pos('OJO', LResultado.Explicacion), 'una sola definición no avisa: ' + LResultado.Explicacion);
  Veredicto('CalcularTotal llama a Auxiliar', FTrabajo, LResultado);
  Assert.AreEqual(0, Pos('OJO', LResultado.Explicacion), LResultado.Explicacion);
end;

procedure TTestsVerificarAfirmacion.UnEventoDelFormularioEsUnUsoYNoOtraDefinicion;
var
  LResultado: TResultadoAfirmacion;
begin
  Assert.IsTrue(Veredicto('BotonClick no se usa', FTrabajo, LResultado) = veNoSostenida, LResultado.Explicacion);
  Assert.IsTrue(Pos('principal.dfm', LResultado.Evidencia[0].Ruta) > 0, 'el uso citado es el del formulario');
  Assert.IsFalse(Pos('OJO', LResultado.Explicacion) > 0, 'el .dfm no es otra definición: ' + LResultado.Explicacion);
  Assert.IsTrue(Veredicto('BotonClick está en la unidad principal', FTrabajo, LResultado) = veSostenida,
    LResultado.Explicacion);
  Assert.IsFalse(Pos('OJO', LResultado.Explicacion) > 0, LResultado.Explicacion);
end;

procedure TTestsVerificarAfirmacion.UnNombreDesconocidoNoSeComprueba;
var
  LResultado: TResultadoAfirmacion;
begin
  Assert.IsTrue(Veredicto('Inexistente llama a Auxiliar', FTrabajo, LResultado) = veNoSe, LResultado.Explicacion);
  Assert.IsTrue(Veredicto('Inexistente no se usa', FTrabajo, LResultado) = veNoSe, LResultado.Explicacion);
end;

procedure TTestsVerificarAfirmacion.UnaFraseQueNoEncajaDiceQueNoSabe;
var
  LResultado: TResultadoAfirmacion;
begin
  Assert.IsTrue(Veredicto('el cielo es azul', FTrabajo, LResultado) = veNoSe);
  Assert.IsTrue(Pos('No sé comprobar', LResultado.Explicacion) > 0);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsInterpretarAfirmacion);
  TDUnitX.RegisterTestFixture(TTestsVerificarAfirmacion);

end.