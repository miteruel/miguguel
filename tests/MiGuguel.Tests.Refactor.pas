// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Refactor;

// refactor_seguro: el renombrado de un símbolo privado (puro). No toca archivos.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsRenombrar = class
  strict private
    function Unidad(const ACuerpo: string): string;
  public
    [Test] procedure RenombraTodasLasAparicionesDeUnSimboloPrivado;
    [Test] procedure NoCambiaComentariosNiCadenasNiDirectivas;
    [Test] procedure SinDistinguirMayusculasPeroConElNombreNuevoExacto;
    [Test] procedure NoToqueLoQueSoloEsParteDeOtroNombre;
    [Test] procedure UnSimboloPublicoSeRechaza;
    [Test] procedure UnNombreQueYaExisteSeRechaza;
    [Test] procedure UnNombreNuevoInvalidoSeRechaza;
    [Test] procedure UnSimboloQueNoExisteSeDice;
    [Test] procedure UnaUnidadSinImplementationSeRechaza;
    [Test] procedure ConservaLosFinalesDeLineaYElResto;
    [Test] procedure ResumeLasLineasQueCambian;
    [Test] procedure ComentariosDeVariasLineasYCadenasConComillasNoConfunden;
    [Test] procedure LaHuellaCambiaConElContenido;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.Refactor;

function TTestsRenombrar.Unidad(const ACuerpo: string): string;
begin
  Result := 'unit U;' + #13#10 + 'interface' + #13#10 + 'procedure Publica;' + #13#10 + 'implementation' + #13#10 + ACuerpo +
    #13#10 + 'procedure Publica;' + #13#10 + 'begin' + #13#10 + 'end;' + #13#10 + 'end.';
end;

procedure TTestsRenombrar.RenombraTodasLasAparicionesDeUnSimboloPrivado;
var
  LResultado: TResultadoRenombrar;
begin
  LResultado := TRefactor.Renombrar(Unidad('function Ayudante(N: Integer): Integer;' + #13#10 + 'begin' + #13#10 + '  Result := Ayudante(N - 1) + 1;' + #13#10 + 'end;'),
    'Ayudante', 'Auxiliar');
  Assert.IsTrue(LResultado.Posible, LResultado.Motivo);
  Assert.AreEqual(2, LResultado.Apariciones, 'la declaración y la llamada recursiva');
  Assert.IsTrue(Pos('function Auxiliar(', LResultado.Texto) > 0);
  Assert.IsTrue(Pos('Auxiliar(N - 1)', LResultado.Texto) > 0);
  Assert.IsFalse(Pos('Ayudante', LResultado.Texto) > 0);
end;

procedure TTestsRenombrar.NoCambiaComentariosNiCadenasNiDirectivas;
var
  LResultado: TResultadoRenombrar;
begin
  LResultado := TRefactor.Renombrar(Unidad('// Ayudante se usa aquí' + #13#10 + '{ Ayudante en llaves }' + #13#10 + '(* Ayudante en paréntesis *)' + #13#10 +
    '{$IFDEF Ayudante}' + #13#10 + 'const Texto = ''Ayudante en una cadena'';' + #13#10 + 'procedure Ayudante;' + #13#10 + 'begin' + #13#10 + 'end;'),
    'Ayudante', 'Auxiliar');
  Assert.IsTrue(LResultado.Posible, LResultado.Motivo);
  Assert.AreEqual(1, LResultado.Apariciones, 'solo la declaración');
  Assert.IsTrue(Pos('// Ayudante se usa', LResultado.Texto) > 0, 'comentario de línea intacto');
  Assert.IsTrue(Pos('{ Ayudante en llaves }', LResultado.Texto) > 0);
  Assert.IsTrue(Pos('(* Ayudante en paréntesis *)', LResultado.Texto) > 0);
  Assert.IsTrue(Pos('{$IFDEF Ayudante}', LResultado.Texto) > 0, 'directiva intacta');
  Assert.IsTrue(Pos('''Ayudante en una cadena''', LResultado.Texto) > 0, 'cadena intacta');
  Assert.IsTrue(Pos('procedure Auxiliar;', LResultado.Texto) > 0);
end;

procedure TTestsRenombrar.SinDistinguirMayusculasPeroConElNombreNuevoExacto;
var
  LResultado: TResultadoRenombrar;
begin
  // Pascal no distingue mayúsculas: ayudante y AYUDANTE son el mismo símbolo.
  LResultado := TRefactor.Renombrar(Unidad('procedure Ayudante;' + #13#10 + 'begin' + #13#10 + 'end;' + #13#10 + 'procedure Otra;' + #13#10 + 'begin' + #13#10 +
    '  AYUDANTE;' + #13#10 + '  ayudante;' + #13#10 + 'end;'), 'Ayudante', 'Auxiliar');
  Assert.AreEqual(3, LResultado.Apariciones);
  Assert.AreEqual(3, Integer(Length(LResultado.Texto.Split(['Auxiliar']))) - 1, 'las tres quedan con el nombre nuevo exacto');
end;

procedure TTestsRenombrar.NoToqueLoQueSoloEsParteDeOtroNombre;
var
  LResultado: TResultadoRenombrar;
begin
  LResultado := TRefactor.Renombrar(Unidad('procedure Calc;' + #13#10 + 'begin' + #13#10 + 'end;' + #13#10 + 'procedure CalcularTodo;' + #13#10 + 'begin' + #13#10 +
    '  Calc;' + #13#10 + 'end;'), 'Calc', 'Sumar');
  Assert.AreEqual(2, LResultado.Apariciones);
  Assert.IsTrue(Pos('procedure CalcularTodo;', LResultado.Texto) > 0, 'CalcularTodo no es Calc');
end;

procedure TTestsRenombrar.UnSimboloPublicoSeRechaza;
var
  LResultado: TResultadoRenombrar;
begin
  LResultado := TRefactor.Renombrar(Unidad('procedure Otra;' + #13#10 + 'begin' + #13#10 + 'end;'), 'Publica', 'Nueva');
  Assert.IsFalse(LResultado.Posible);
  Assert.IsTrue(Pos('interface', LResultado.Motivo) > 0, LResultado.Motivo);
end;

procedure TTestsRenombrar.UnNombreQueYaExisteSeRechaza;
var
  LResultado: TResultadoRenombrar;
begin
  LResultado := TRefactor.Renombrar(Unidad('procedure Uno;' + #13#10 + 'begin' + #13#10 + 'end;' + #13#10 + 'procedure Dos;' + #13#10 + 'begin' + #13#10 + 'end;'), 'Uno', 'dos');
  Assert.IsFalse(LResultado.Posible);
  Assert.IsTrue(Pos('ya existe', LResultado.Motivo) > 0, LResultado.Motivo);
end;

procedure TTestsRenombrar.UnNombreNuevoInvalidoSeRechaza;
begin
  Assert.IsFalse(TRefactor.Renombrar(Unidad('procedure Uno;' + #13#10 + 'begin' + #13#10 + 'end;'), 'Uno', 'begin').Posible, 'palabra reservada');
  Assert.IsFalse(TRefactor.Renombrar(Unidad('procedure Uno;' + #13#10 + 'begin' + #13#10 + 'end;'), 'Uno', '1Dos').Posible, 'empieza por cifra');
  Assert.IsFalse(TRefactor.Renombrar(Unidad('procedure Uno;' + #13#10 + 'begin' + #13#10 + 'end;'), 'Uno', 'Dos Tres').Posible, 'con espacio');
  Assert.IsFalse(TRefactor.Renombrar(Unidad('procedure Uno;' + #13#10 + 'begin' + #13#10 + 'end;'), 'Uno', 'Result').Posible, 'Result');
  Assert.IsFalse(TRefactor.Renombrar(Unidad('procedure Uno;' + #13#10 + 'begin' + #13#10 + 'end;'), 'Uno', 'uno').Posible, 'igual que el viejo');
  Assert.IsFalse(TRefactor.Renombrar(Unidad('procedure Uno;' + #13#10 + 'begin' + #13#10 + 'end;'), 'Uno', '').Posible, 'vacío');
end;

procedure TTestsRenombrar.UnSimboloQueNoExisteSeDice;
var
  LResultado: TResultadoRenombrar;
begin
  LResultado := TRefactor.Renombrar(Unidad('procedure Uno;' + #13#10 + 'begin' + #13#10 + 'end;'), 'NoEsta', 'Otro');
  Assert.IsFalse(LResultado.Posible);
  Assert.IsTrue(Pos('No encuentro', LResultado.Motivo) > 0, LResultado.Motivo);
end;

procedure TTestsRenombrar.UnaUnidadSinImplementationSeRechaza;
var
  LResultado: TResultadoRenombrar;
begin
  LResultado := TRefactor.Renombrar('program P;' + #13#10 + 'procedure Uno;' + #13#10 + 'begin' + #13#10 + 'end;' + #13#10 + 'begin' + #13#10 + 'end.', 'Uno', 'Dos');
  Assert.IsFalse(LResultado.Posible);
  Assert.IsTrue(Pos('implementation', LResultado.Motivo) > 0, LResultado.Motivo);
end;

procedure TTestsRenombrar.ConservaLosFinalesDeLineaYElResto;
var
  LViejo: string;
  LResultado: TResultadoRenombrar;
begin
  LViejo := Unidad('procedure Uno;' + #13#10 + 'begin' + #13#10 + 'end;');
  LResultado := TRefactor.Renombrar(LViejo, 'Uno', 'Primero');
  Assert.AreEqual(LViejo.Replace('Uno', 'Primero'), LResultado.Texto, 'solo cambia el identificador: finales de línea y espacios iguales');
end;

procedure TTestsRenombrar.ResumeLasLineasQueCambian;
var
  LResultado: TResultadoRenombrar;
begin
  LResultado := TRefactor.Renombrar(Unidad('procedure Uno;' + #13#10 + 'begin' + #13#10 + 'end;' + #13#10 + 'procedure Otra;' + #13#10 + 'begin' + #13#10 + '  Uno;' + #13#10 + 'end;'), 'Uno', 'Primero');
  Assert.AreEqual(2, Integer(Length(LResultado.Cambios)));
  Assert.AreEqual('procedure Uno;', LResultado.Cambios[0].Antes);
  Assert.AreEqual('procedure Primero;', LResultado.Cambios[0].Despues);
  Assert.IsTrue(LResultado.Cambios[0].Linea > 0);
end;

procedure TTestsRenombrar.ComentariosDeVariasLineasYCadenasConComillasNoConfunden;
var
  LResultado: TResultadoRenombrar;
begin
  LResultado := TRefactor.Renombrar(Unidad('{ un comentario' + #13#10 + '  de varias líneas con Uno dentro }' + #13#10 + 'const Frase = ''it''''s Uno'';' + #13#10 +
    'procedure Uno;' + #13#10 + 'begin' + #13#10 + 'end;'), 'Uno', 'Primero');
  Assert.IsTrue(LResultado.Posible, LResultado.Motivo);
  Assert.AreEqual(1, LResultado.Apariciones, 'solo la declaración: ni el comentario largo ni la cadena con comilla doble');
  Assert.IsTrue(Pos('de varias líneas con Uno dentro', LResultado.Texto) > 0);
  Assert.IsTrue(Pos('it''''s Uno', LResultado.Texto) > 0);
end;

procedure TTestsRenombrar.LaHuellaCambiaConElContenido;
var
  LA, LB: string;
begin
  LA := TRefactor.Huella(TEncoding.UTF8.GetBytes('unit U;'));
  LB := TRefactor.Huella(TEncoding.UTF8.GetBytes('unit V;'));
  Assert.AreEqual(12, Length(LA), 'doce hexadecimales');
  Assert.AreEqual(LA, TRefactor.Huella(TEncoding.UTF8.GetBytes('unit U;')), 'el mismo contenido da la misma huella');
  Assert.AreNotEqual(LA, LB, 'otro contenido, otra huella');
  Assert.AreEqual(12, Length(TRefactor.Huella(nil)), 'un archivo vacío también tiene huella');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsRenombrar);

end.