// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.PerfilesAfectados;

// perfiles_afectados: en qué perfiles compila cada rutina. Solo texto: sin base de datos ni compilador.

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsPerfilesAfectados = class
  public
    [Test] procedure ImplementacionDentroDeIfndefSinIaQuedaExcluida;
    [Test] procedure IfdefSinIaCompileEnElBasico;
    [Test] procedure UnaCondicionQueElBasicoNoFijaEsCondicional;
    [Test] procedure LaRamaElseInvierteLaCondicion;
    [Test] procedure UnaCondicionFalsaDentroDeOtraGana;
    [Test] procedure ElFiltroPorRutinaIgnoraLasDemas;
    [Test] procedure UnMetodoTFooBarSeLlamaBar;
    [Test] procedure SoloLosSimbolosSinSonDelBasico;
    [Test] procedure DirectivasEnComentariosYCadenasNoCuentan;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.PerfilesAfectados;

function Unir(const ALineas: array of string): string;
var
  LLinea: string;
begin
  Result := '';
  for LLinea in ALineas do
    Result := Result + LLinea + sLineBreak;
end;

procedure TTestsPerfilesAfectados.ImplementacionDentroDeIfndefSinIaQuedaExcluida;
var
  LDecls: TArray<TDeclaracionPerfil>;
begin
  // El caso real: declarada en la interface, implementada dentro de {$IFNDEF SIN_IA} (E2065 en el básico).
  LDecls := TPerfilesAfectados.Analizar(Unir([
    'unit Uno;',
    'interface',
    'procedure Uno;',
    'implementation',
    '{$IFNDEF SIN_IA}',
    'procedure Uno;',
    'begin',
    'end;',
    '{$ENDIF}',
    'end.']), 'Uno');
  Assert.AreEqual(2, Integer(Length(LDecls)));
  Assert.IsTrue(LDecls[0].Seccion = 'interface', 'la primera es la declaración');
  Assert.IsTrue(LDecls[0].Estado = epIncluido, 'la declaración compila en el básico');
  Assert.AreEqual(3, LDecls[0].Linea);
  Assert.IsTrue(LDecls[1].Seccion = 'implementation');
  Assert.IsTrue(LDecls[1].Estado = epExcluido, 'la implementación queda fuera del básico');
  Assert.AreEqual(6, LDecls[1].Linea);
  Assert.IsTrue(Pos('IFNDEF SIN_IA', LDecls[1].Condiciones) > 0, 'la condición aparece en el resumen');
end;

procedure TTestsPerfilesAfectados.IfdefSinIaCompileEnElBasico;
var
  LDecls: TArray<TDeclaracionPerfil>;
begin
  LDecls := TPerfilesAfectados.Analizar(Unir([
    'unit Uno;',
    'interface',
    'implementation',
    '{$IFDEF SIN_IA}',
    'procedure Uno;',
    'begin',
    'end;',
    '{$ENDIF}',
    'end.']), 'Uno');
  Assert.AreEqual(1, Integer(Length(LDecls)));
  Assert.IsTrue(LDecls[0].Estado = epIncluido, 'SIN_IA está definido en el básico');
end;

procedure TTestsPerfilesAfectados.UnaCondicionQueElBasicoNoFijaEsCondicional;
var
  LDecls: TArray<TDeclaracionPerfil>;
begin
  LDecls := TPerfilesAfectados.Analizar(Unir([
    'unit Uno;',
    'interface',
    'implementation',
    '{$IFDEF DEBUG}',
    'procedure Uno;',
    'begin',
    'end;',
    '{$ENDIF}',
    'end.']), 'Uno');
  Assert.AreEqual(1, Integer(Length(LDecls)));
  Assert.IsTrue(LDecls[0].Estado = epCondicional, 'DEBUG no lo fija el básico');
end;

procedure TTestsPerfilesAfectados.LaRamaElseInvierteLaCondicion;
var
  LDecls: TArray<TDeclaracionPerfil>;
begin
  // {$IFNDEF SIN_IA} excluye la primera rama y {$ELSE} deja la segunda, que compila en el básico.
  LDecls := TPerfilesAfectados.Analizar(Unir([
    'unit Uno;',
    'interface',
    'implementation',
    '{$IFNDEF SIN_IA}',
    'procedure Uno;',
    'begin',
    'end;',
    '{$ELSE}',
    'procedure Uno;',
    'begin',
    'end;',
    '{$ENDIF}',
    'end.']), 'Uno');
  Assert.AreEqual(2, Integer(Length(LDecls)));
  Assert.IsTrue(LDecls[0].Estado = epExcluido, 'primera rama fuera');
  Assert.IsTrue(LDecls[1].Estado = epIncluido, 'rama ELSE dentro');
  Assert.IsTrue(Pos('ELSE', LDecls[1].Condiciones) > 0, 'la rama ELSE se marca en el resumen');
end;

procedure TTestsPerfilesAfectados.UnaCondicionFalsaDentroDeOtraGana;
var
  LDecls: TArray<TDeclaracionPerfil>;
begin
  // Dentro de un IFNDEF SIN_IA (falso en el básico), un IFDEF DEBUG no la puede volver a incluir.
  LDecls := TPerfilesAfectados.Analizar(Unir([
    'unit Uno;',
    'interface',
    'implementation',
    '{$IFNDEF SIN_IA}',
    '{$IFDEF DEBUG}',
    'procedure Uno;',
    'begin',
    'end;',
    '{$ENDIF}',
    '{$ENDIF}',
    'end.']), 'Uno');
  Assert.AreEqual(1, Integer(Length(LDecls)));
  Assert.IsTrue(LDecls[0].Estado = epExcluido, 'la externa es falsa en el básico');
end;

procedure TTestsPerfilesAfectados.ElFiltroPorRutinaIgnoraLasDemas;
var
  LDecls: TArray<TDeclaracionPerfil>;
begin
  LDecls := TPerfilesAfectados.Analizar(Unir([
    'unit Uno;',
    'interface',
    'procedure Uno;',
    'procedure Dos;',
    'implementation',
    'procedure Uno;',
    'begin',
    'end;',
    'procedure Dos;',
    'begin',
    'end;',
    'end.']), 'dos');
  Assert.AreEqual(2, Integer(Length(LDecls)), 'declaración y implementación de Dos (sin distinguir mayúsculas)');
  Assert.IsTrue(SameText(LDecls[0].Nombre, 'Dos'));
  Assert.IsTrue(SameText(LDecls[1].Nombre, 'Dos'));
end;

procedure TTestsPerfilesAfectados.UnMetodoTFooBarSeLlamaBar;
var
  LDecls: TArray<TDeclaracionPerfil>;
begin
  LDecls := TPerfilesAfectados.Analizar(Unir([
    'unit Uno;',
    'interface',
    'type',
    '  TFoo = class',
    '    procedure Bar;',
    '  end;',
    'implementation',
    'procedure TFoo.Bar;',
    'begin',
    'end;',
    'end.']), 'Bar');
  Assert.AreEqual(2, Integer(Length(LDecls)));
  Assert.IsTrue(SameText(LDecls[1].Nombre, 'Bar'), 'TFoo.Bar cuenta como Bar');
  Assert.IsTrue(LDecls[1].Seccion = 'implementation');
end;

procedure TTestsPerfilesAfectados.SoloLosSimbolosSinSonDelBasico;
begin
  Assert.IsTrue(TPerfilesAfectados.DefinidoEnBasico('SIN_IA'));
  Assert.IsTrue(TPerfilesAfectados.DefinidoEnBasico('sin_api'), 'sin distinguir mayúsculas');
  Assert.IsFalse(TPerfilesAfectados.DefinidoEnBasico('DEBUG'));
  Assert.IsFalse(TPerfilesAfectados.DefinidoEnBasico('MSWINDOWS'));
end;

procedure TTestsPerfilesAfectados.DirectivasEnComentariosYCadenasNoCuentan;
var
  LDecls: TArray<TDeclaracionPerfil>;
begin
  // Un {$IF} en un comentario de línea, un {$IFNDEF} en una cadena y un comentario de llaves no abren condiciones.
  LDecls := TPerfilesAfectados.Analizar(Unir([
    'unit Uno;',
    'interface',
    'procedure Uno;',
    'implementation',
    '// {$IF expr} sin cerrar en un comentario',
    'const Texto = ''{$IFNDEF SIN_IA}'';',
    '{ {$IFDEF DEBUG} en llaves }',
    'procedure Uno;',
    'begin',
    'end;',
    'end.']), 'Uno');
  Assert.AreEqual(2, Integer(Length(LDecls)));
  Assert.IsTrue(LDecls[0].Estado = epIncluido, 'la declaración compila en el básico');
  Assert.IsTrue(LDecls[1].Estado = epIncluido, 'ninguna directiva real envuelve la implementación');
end;
initialization
  TDUnitX.RegisterTestFixture(TTestsPerfilesAfectados);

end.
