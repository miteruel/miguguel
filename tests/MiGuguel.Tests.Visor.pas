// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Visor;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TTestsResaltadoPascal = class
  public
    [Test] procedure ConservaElTextoOriginal;
    [Test] procedure CadaLineaEsHtmlEquilibrado;
    [Test] procedure ComentarioDeVariasLineasSeResaltaEnTodas;
    [Test] procedure PalabrasStringsNumerosYDirectivasSeMarcan;
    [Test] procedure UnIdentificadorEscapadoNoEsPalabraReservada;
    [Test] procedure LineasConNumeroYLineaActiva;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Web.ResaltadoPascal;

const
  // Comentarios de varias líneas, cadenas con '' y con <, >, &, comillas, y directivas.
  CodigoEjemplo =
    'unit Facturas;' + #13#10 +
    '{ Calcula el IVA:' + #13#10 +
    '  tipo fijo }' + #13#10 +
    'function Iva(A: Currency): Currency; // y <b> & "dobles"' + #13#10 +
    'const S = ''It''''s <ok> & "bien"'';' + #13#10 +
    '{$IFDEF DEBUG}' + #13#10 +
    'begin Result := A * 0.21; (* varias' + #13#10 +
    ' lineas *) end;' + #13#10 +
    'end.' + #13#10;

/// <summary>Quita las etiquetas HTML (todo lo que va entre '&lt;' y '&gt;'; el texto escapado no tiene más '&lt;').</summary>
function QuitarEtiquetas(const ATexto: string): string;
var
  I: Integer;
  LDentro: Boolean;
begin
  Result := '';
  LDentro := False;
  for I := 1 to Length(ATexto) do
  begin
    if ATexto[I] = '<' then
      LDentro := True
    else if ATexto[I] = '>' then
      LDentro := False
    else if not LDentro then
      Result := Result + ATexto[I];
  end;
end;

/// <summary>Deshace el escapado de TPlantillas/ResaltarPascalHtml. El '&amp;' va el último.</summary>
function DesescaparHtml(const ATexto: string): string;
begin
  Result := StringReplace(ATexto, '&lt;', '<', [rfReplaceAll]);
  Result := StringReplace(Result, '&gt;', '>', [rfReplaceAll]);
  Result := StringReplace(Result, '&quot;', '"', [rfReplaceAll]);
  Result := StringReplace(Result, '&#39;', '''', [rfReplaceAll]);
  Result := StringReplace(Result, '&amp;', '&', [rfReplaceAll]);
end;

/// <summary>Cierto si cada &lt;span&gt; de la línea tiene su cierre dentro de la misma línea.</summary>
function LineaEquilibrada(const ALinea: string): Boolean;
var
  I, LProfundidad: Integer;
begin
  LProfundidad := 0;
  I := 1;
  while I <= Length(ALinea) do
  begin
    if Copy(ALinea, I, 7) = '</span>' then
    begin
      Dec(LProfundidad);
      if LProfundidad < 0 then
        Exit(False);
      Inc(I, 7);
    end
    else if Copy(ALinea, I, 5) = '<span' then
    begin
      Inc(LProfundidad);
      Inc(I, 5);
    end
    else
      Inc(I);
  end;
  Result := LProfundidad = 0;
end;

{ TTestsResaltadoPascal }

procedure TTestsResaltadoPascal.ConservaElTextoOriginal;
var
  LHtml: string;
begin
  LHtml := ResaltarPascalHtml(CodigoEjemplo);
  Assert.AreEqual(CodigoEjemplo, DesescaparHtml(QuitarEtiquetas(LHtml)),
    'Quitar las etiquetas y desescapar debe dar el texto original');

  LHtml := ResaltarPascalHtml('x := ''<&>'' + "q"; // fin & <');
  Assert.AreEqual('x := ''<&>'' + "q"; // fin & <', DesescaparHtml(QuitarEtiquetas(LHtml)),
    'Caracteres HTML y comillas en cadenas y comentarios');

  Assert.AreEqual('', ResaltarPascalHtml(''), 'Texto vacío');
end;

procedure TTestsResaltadoPascal.CadaLineaEsHtmlEquilibrado;
var
  LLineas: TArray<string>;
  LLinea: string;
begin
  LLineas := ResaltarPascalHtml(CodigoEjemplo).Split([#10]);
  // Nueve líneas de código más el trozo vacío tras el último salto.
  Assert.IsTrue(Length(LLineas) = 10, 'El ejemplo tiene nueve líneas');
  for LLinea in LLineas do
    Assert.IsTrue(LineaEquilibrada(LLinea), 'Línea sin equilibrar: ' + LLinea);
end;

procedure TTestsResaltadoPascal.ComentarioDeVariasLineasSeResaltaEnTodas;
var
  LLineas: TArray<string>;
begin
  LLineas := ResaltarPascalHtml('{ uno' + #13#10 + 'dos' + #13#10 + 'tres }' + #13#10 + 'x := 1;').Split([#10]);
  Assert.IsTrue(Length(LLineas) = 4, 'Cuatro líneas');
  Assert.IsTrue(Pos('class="pas-cm"', LLineas[0]) > 0, 'Primera línea del comentario');
  Assert.IsTrue(Pos('class="pas-cm"', LLineas[1]) > 0, 'Línea central del comentario');
  Assert.IsTrue(Pos('class="pas-cm"', LLineas[2]) > 0, 'Última línea del comentario');
  Assert.IsTrue(Pos('pas-cm', LLineas[3]) = 0, 'Después del comentario no hay resaltado de comentario');
end;

procedure TTestsResaltadoPascal.PalabrasStringsNumerosYDirectivasSeMarcan;
var
  LHtml: string;
begin
  LHtml := ResaltarPascalHtml('begin x := ''a'' + 10 + $FF; {$R+} // fin');
  Assert.IsTrue(Pos('<span class="pas-kw">begin</span>', LHtml) > 0, 'Palabra reservada');
  Assert.IsTrue(Pos('<span class="pas-st">&#39;a&#39;</span>', LHtml) > 0, 'Cadena escapada');
  Assert.IsTrue(Pos('<span class="pas-nm">10</span>', LHtml) > 0, 'Número decimal');
  Assert.IsTrue(Pos('<span class="pas-nm">$FF</span>', LHtml) > 0, 'Número hexadecimal');
  Assert.IsTrue(Pos('<span class="pas-dr">{$R+}</span>', LHtml) > 0, 'Directiva');
  Assert.IsTrue(Pos('<span class="pas-cm">// fin</span>', LHtml) > 0, 'Comentario de línea');
  Assert.IsTrue(Pos('pas-kw', ResaltarPascalHtml('x := Result;')) = 0, 'Un identificador normal no es palabra reservada');
end;

procedure TTestsResaltadoPascal.UnIdentificadorEscapadoNoEsPalabraReservada;
begin
  Assert.IsTrue(Pos('pas-kw', ResaltarPascalHtml('&begin')) = 0, '&begin es un identificador');
  Assert.IsTrue(Pos('pas-kw', ResaltarPascalHtml('BEGIN')) > 0, 'Las palabras reservadas no distinguen mayúsculas');
end;

procedure TTestsResaltadoPascal.LineasConNumeroYLineaActiva;
var
  LHtml: string;
  LFilas: Integer;
begin
  LHtml := LineasPascalHtml('a' + #10 + 'b' + #10, 2);
  Assert.IsTrue(Pos('<div class="linea" id="L1"><span class="num">1</span><span class="cod">a</span></div>', LHtml) > 0,
    'Primera fila');
  Assert.IsTrue(Pos('<div class="linea linea-activa" id="L2"><span class="num">2</span><span class="cod">b</span></div>', LHtml) > 0,
    'Segunda fila, activa');
  LFilas := Integer(Length(LHtml.Split(['<div class="linea']))) - 1;
  Assert.AreEqual(2, LFilas, 'Un texto que termina en salto no añade línea vacía');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsResaltadoPascal);

end.
