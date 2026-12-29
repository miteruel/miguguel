// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Resaltado;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>Resaltado de sintaxis Pascal de una línea con los términos de búsqueda marcados.</summary>
  [TestFixture]
  TTestsResaltadoLineaConTerminos = class
  public
    [Test] procedure ConservaElTextoOriginal;
    [Test] procedure EtiquetasBienAnidadas;
    [Test] procedure TerminoDentroDeUnaPalabraReservada;
    [Test] procedure TerminoDentroDeUnaCadena;
    [Test] procedure TerminoPartidoEntreDosSpans;
    [Test] procedure NoDistingueMayusculas;
    [Test] procedure CoincidenciasSolapadas;
    [Test] procedure CaracteresEspecialesSeEscapan;
    [Test] procedure SinTerminosIgualQueElResaltadorPascal;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils,
  MiGuguel.Web.ResaltadoPascal;

/// <summary>Quita las etiquetas HTML (el texto escapado no contiene '&lt;' sin escapar).</summary>
function QuitarEtiquetas(const AHtml: string): string;
var
  I: Integer;
  LDentro: Boolean;
begin
  Result := '';
  LDentro := False;
  for I := 1 to Length(AHtml) do
  begin
    if AHtml[I] = '<' then
      LDentro := True
    else if AHtml[I] = '>' then
      LDentro := False
    else if not LDentro then
      Result := Result + AHtml[I];
  end;
end;

/// <summary>Deshace el escapado de HTML. El '&amp;' va el último.</summary>
function DesescaparHtml(const ATexto: string): string;
begin
  Result := StringReplace(ATexto, '&lt;', '<', [rfReplaceAll]);
  Result := StringReplace(Result, '&gt;', '>', [rfReplaceAll]);
  Result := StringReplace(Result, '&quot;', '"', [rfReplaceAll]);
  Result := StringReplace(Result, '&#39;', '''', [rfReplaceAll]);
  Result := StringReplace(Result, '&amp;', '&', [rfReplaceAll]);
end;

/// <summary>True si cada etiqueta de span y mark se cierra en orden, sin cruzarse ni quedar abierta.</summary>
function EstaBienAnidado(const AHtml: string): Boolean;
var
  LPila: TStack<string>;
  I, Fin: Integer;
  LEtiqueta, LNombre: string;
begin
  LPila := TStack<string>.Create;
  try
    I := 1;
    while I <= Length(AHtml) do
    begin
      if AHtml[I] <> '<' then
      begin
        Inc(I);
        Continue;
      end;
      Fin := I;
      while (Fin <= Length(AHtml)) and (AHtml[Fin] <> '>') do
        Inc(Fin);
      LEtiqueta := Copy(AHtml, I + 1, Fin - I - 1);
      if (LEtiqueta <> '') and (LEtiqueta[1] = '/') then
      begin
        LNombre := Copy(LEtiqueta, 2, MaxInt);
        if (LPila.Count = 0) or (LPila.Peek <> LNombre) then
          Exit(False);
        LPila.Pop;
      end
      else
      begin
        LNombre := LEtiqueta;
        if Pos(' ', LNombre) > 0 then
          LNombre := Copy(LNombre, 1, Pos(' ', LNombre) - 1);
        LPila.Push(LNombre);
      end;
      I := Fin + 1;
    end;
    Result := LPila.Count = 0;
  finally
    LPila.Free;
  end;
end;

function Contiene(const AFragmento, ATexto: string): Boolean;
begin
  Result := Pos(AFragmento, ATexto) > 0;
end;

{ TTestsResaltadoLineaConTerminos }

procedure TTestsResaltadoLineaConTerminos.ConservaElTextoOriginal;
const
  Lineas: array[0..3] of string = (
    'x := Trim(A) + ''it''''s <ok> & "bien"'';',
    '{ comentario con <b> & "dobles" }',
    'if (a<b) and (c>d) then // fin & <fin>',
    '  begin  #13#10 $FF 3.14 {$R+} end.');
var
  LTerminos: TArray<string>;
  LLinea: string;
begin
  LTerminos := ['begin', 'iva', '<', '&', '"', '''', 'it', 'FIN', 'end.', ' '];
  for LLinea in Lineas do
    Assert.AreEqual(LLinea, DesescaparHtml(QuitarEtiquetas(ResaltarLineaConTerminos(LLinea, LTerminos))),
      'El texto se conserva: ' + LLinea);
end;

procedure TTestsResaltadoLineaConTerminos.EtiquetasBienAnidadas;
var
  LTerminos: TArray<string>;
begin
  // Coincidencias que cruzan spans, comillas y comentarios, con términos que se solapan.
  LTerminos := ['d;', 'ab', 'aba', 'x', 'end', '''s', '//', 'mundo'];
  Assert.IsTrue(EstaBienAnidado(ResaltarLineaConTerminos('end; x := ''ababa'' // mundo', LTerminos)),
    'Etiquetas equilibradas y anidadas');
  Assert.IsTrue(EstaBienAnidado(ResaltarLineaConTerminos('{ comentario } begin', ['o', 'begin', '}'])),
    'Comentario y palabra reservada');
  Assert.IsTrue(EstaBienAnidado(ResaltarLineaConTerminos('', ['x'])), 'Línea vacía');
end;

procedure TTestsResaltadoLineaConTerminos.TerminoDentroDeUnaPalabraReservada;
var
  LHtml: string;
begin
  LHtml := ResaltarLineaConTerminos('x := begin;', ['begin']);
  Assert.IsTrue(Contiene('<span class="pas-kw"><mark>begin</mark></span>', LHtml),
    'El término va dentro del span de la palabra reservada: ' + LHtml);
end;

procedure TTestsResaltadoLineaConTerminos.TerminoDentroDeUnaCadena;
var
  LHtml: string;
begin
  LHtml := ResaltarLineaConTerminos('s := ''Hola mundo'';', ['mundo']);
  Assert.IsTrue(Contiene('<span class="pas-st">&#39;Hola <mark>mundo</mark>&#39;</span>', LHtml),
    'El término va dentro de la cadena: ' + LHtml);
end;

procedure TTestsResaltadoLineaConTerminos.TerminoPartidoEntreDosSpans;
var
  LHtml: string;
begin
  // «d;» cruza el span de la palabra reservada «end» y el texto sin clase «;».
  LHtml := ResaltarLineaConTerminos('end;', ['d;']);
  Assert.IsTrue(Contiene('<span class="pas-kw">en<mark>d</mark></span><mark>;</mark>', LHtml),
    'La coincidencia se parte en los límites del span: ' + LHtml);
  Assert.IsTrue(EstaBienAnidado(LHtml), 'Sigue bien anidada');
end;

procedure TTestsResaltadoLineaConTerminos.NoDistingueMayusculas;
var
  LHtml: string;
begin
  LHtml := ResaltarLineaConTerminos('Calcular IVA(BASE)', ['iva']);
  Assert.IsTrue(Contiene('<mark>IVA</mark>', LHtml), 'IVA en mayúsculas se marca con iva: ' + LHtml);
  LHtml := ResaltarLineaConTerminos('BEGIN', ['begin']);
  Assert.IsTrue(Contiene('<span class="pas-kw"><mark>BEGIN</mark></span>', LHtml),
    'BEGIN en mayúsculas se marca y resalta: ' + LHtml);
end;

procedure TTestsResaltadoLineaConTerminos.CoincidenciasSolapadas;
var
  LHtml: string;
begin
  LHtml := ResaltarLineaConTerminos('ababa', ['aba']);
  Assert.IsTrue(Contiene('<mark>ababa</mark>', LHtml), 'Las coincidencias solapadas se unen: ' + LHtml);
end;

procedure TTestsResaltadoLineaConTerminos.CaracteresEspecialesSeEscapan;
var
  LHtml: string;
begin
  LHtml := ResaltarLineaConTerminos('if a<b & "c" then', ['<', '&', '"c"']);
  Assert.IsTrue(Contiene('a<mark>&lt;</mark>b', LHtml), 'El < se escapa y se marca');
  Assert.IsTrue(Contiene('&amp;', LHtml), 'El & se escapa');
  Assert.IsTrue(Contiene('<mark>&quot;c&quot;</mark>', LHtml), 'Las comillas se escapan dentro de la marca: ' + LHtml);
  Assert.IsTrue(EstaBienAnidado(LHtml), 'Etiquetas equilibradas');
end;

procedure TTestsResaltadoLineaConTerminos.SinTerminosIgualQueElResaltadorPascal;
const
  Lineas: array[0..2] of string = (
    'procedure TFactura.Calcular(A: Currency); // IVA 21%',
    'const S = ''It''''s <ok> & "bien"'';',
    'x := $FF + 3.14 + #13 {$R+} (* a *)');
var
  LLinea: string;
  LVacios: TArray<string>;
begin
  LVacios := nil;
  for LLinea in Lineas do
  begin
    Assert.AreEqual(ResaltarPascalHtml(LLinea), ResaltarLineaConTerminos(LLinea, LVacios),
      'Sin términos, mismo resultado: ' + LLinea);
    Assert.AreEqual(ResaltarPascalHtml(LLinea), ResaltarLineaConTerminos(LLinea, ['']),
      'Un término vacío se ignora: ' + LLinea);
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsResaltadoLineaConTerminos);

end.
