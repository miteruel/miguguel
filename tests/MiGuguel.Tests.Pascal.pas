// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Pascal;

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Parsers.Interfaz;

type
  [TestFixture]
  TTestsLexerPascal = class
  public
    [Test] procedure ComentarioDeLlaveNoAnida;
    [Test] procedure ComentarioDeParentesisMezclado;
    [Test] procedure ComentarioDeLineaYDirectiva;
    [Test] procedure CadenaConComillaEscapada;
    [Test] procedure CaracteresLiteralesDecimalYHexadecimal;
    [Test] procedure IdentificadorEscapadoNoEsPalabraReservada;
    [Test] procedure LasLineasSeCuentanConCrLfYLf;
    [Test] procedure CadenaMultilineaNoDesplazaElCodigo;
  end;

  [TestFixture]
  TTestsAnalizadorPascal = class
  strict private
    FResultado: TResultadoAnalisis;
    function Buscar(const ANombre, ATipo: string; out ASimbolo: TSimboloAnalizado): Boolean;
  public
    [Setup] procedure Preparar;
    [Test] procedure ExtraeUnidadClasesRecordsYConstantes;
    [Test] procedure ClaseGuardaSuPadreEnLaFirma;
    [Test] procedure CabeceraDeMetodoDeClaseEnImplementacionNoTomaElCuerpoDeOtra;
    [Test] procedure AsignaPadreAMetodosYPropiedades;
    [Test] procedure MetodoDeImplementacionTieneLasLineasDelCuerpo;
    [Test] procedure ContarBeginEndConCaseTryYAnidadas;
    [Test] procedure ParteElCodigoEnFragmentosDeRutinaYDeSeccion;
    [Test] procedure LaCabeceraDeInterfazNoTieneCuerpo;
  end;

  [TestFixture]
  TTestsRegistroAnalizadores = class
  public
    [Test] procedure PascalEstaRegistradoPorExtension;
    [Test] procedure ExtensionSinAnalizadorUsaElGenerico;
    [Test] procedure UnNuevoAnalizadorSeRegistraSinTocarNada;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Parsers.Pascal,
  MiGuguel.Parsers.Pascal.Lexer,
  MiGuguel.Parsers.Registro;

const
  CodigoEjemplo =
    'unit Ejemplo;' + #13#10 +                  // 1
    'interface' + #13#10 +                      // 2
    'uses System.SysUtils;' + #13#10 +          // 3
    'type' + #13#10 +                           // 4
    '  TCliente = class(TObject)' + #13#10 +    // 5
    '  private' + #13#10 +                      // 6
    '    FNombre: string;' + #13#10 +           // 7
    '  public' + #13#10 +                       // 8
    '    procedure Guardar;' + #13#10 +         // 9
    '    function Nombre: string;' + #13#10 +   // 10
    '    property NombreCorto: string read FNombre;' + #13#10 + // 11
    '  end;' + #13#10 +                         // 12
    '  TColor = (Rojo, Verde);' + #13#10 +      // 13
    'const' + #13#10 +                          // 14
    '  MaxItems = 10;' + #13#10 +               // 15
    'procedure Global(A: Integer);' + #13#10 +  // 16
    'implementation' + #13#10 +                 // 17
    'procedure TCliente.Guardar;' + #13#10 +    // 18
    'var' + #13#10 +                            // 19
    '  I: Integer;' + #13#10 +                  // 20
    '  procedure Anidada;' + #13#10 +           // 21
    '  begin' + #13#10 +                        // 22
    '    I := 1;' + #13#10 +                    // 23
    '  end;' + #13#10 +                         // 24
    'begin' + #13#10 +                          // 25
    '  case I of' + #13#10 +                    // 26
    '    1: Anidada;' + #13#10 +                // 27
    '  end;' + #13#10 +                         // 28
    '  try' + #13#10 +                          // 29
    '    I := 2;' + #13#10 +                    // 30
    '  finally' + #13#10 +                      // 31
    '    I := 3;' + #13#10 +                    // 32
    '  end;' + #13#10 +                         // 33
    'end;' + #13#10 +                           // 34
    'function TCliente.Nombre: string;' + #13#10 + // 35
    'begin' + #13#10 +                          // 36
    '  Result := FNombre;' + #13#10 +           // 37
    'end;' + #13#10 +                           // 38
    'procedure Global(A: Integer);' + #13#10 +  // 39
    'begin' + #13#10 +                          // 40
    '  if A > 0 then' + #13#10 +                // 41
    '    Writeln(''ok'');' + #13#10 +           // 42
    'end;' + #13#10 +                           // 43
    'end.' + #13#10;                            // 44

{ TTestsLexerPascal }

procedure TTestsLexerPascal.ComentarioDeLlaveNoAnida;
var
  LTokens: TArray<TToken>;
begin
  // En Pascal '{ }' termina en la primera '}', aunque dentro haya '(*'.
  LTokens := TLexerPascal.Tokenizar('{ a (* b } x');
  Assert.AreEqual(2, Integer(Length(LTokens)));
  Assert.AreEqual(Ord(ttComentario), Ord(LTokens[0].Tipo));
  Assert.AreEqual('{ a (* b }', LTokens[0].Texto);
  Assert.AreEqual('x', LTokens[1].Texto);
end;

procedure TTestsLexerPascal.ComentarioDeParentesisMezclado;
var
  LTokens: TArray<TToken>;
begin
  LTokens := TLexerPascal.Tokenizar('(* { *) x');
  Assert.AreEqual(2, Integer(Length(LTokens)));
  Assert.AreEqual('(* { *)', LTokens[0].Texto);
  Assert.AreEqual('x', LTokens[1].Texto);
end;

procedure TTestsLexerPascal.ComentarioDeLineaYDirectiva;
var
  LTokens: TArray<TToken>;
begin
  LTokens := TLexerPascal.Tokenizar('// hola' + #10 + '{$IFDEF DEBUG}');
  Assert.AreEqual(Ord(ttComentario), Ord(LTokens[0].Tipo));
  Assert.AreEqual(Ord(ttDirectiva), Ord(LTokens[1].Tipo));
  Assert.AreEqual(2, Integer(LTokens[1].Linea));
end;

procedure TTestsLexerPascal.CadenaConComillaEscapada;
var
  LTokens: TArray<TToken>;
begin
  LTokens := TLexerPascal.Tokenizar('''It''''s'' ;');
  Assert.AreEqual(Ord(ttCadena), Ord(LTokens[0].Tipo));
  Assert.AreEqual('''It''''s''', LTokens[0].Texto);
  Assert.AreEqual(Ord(ttSimbolo), Ord(LTokens[1].Tipo));
end;

procedure TTestsLexerPascal.CaracteresLiteralesDecimalYHexadecimal;
var
  LTokens: TArray<TToken>;
begin
  LTokens := TLexerPascal.Tokenizar('#13#$0D');
  Assert.AreEqual(2, Integer(Length(LTokens)));
  Assert.AreEqual('#13', LTokens[0].Texto);
  Assert.AreEqual('#$0D', LTokens[1].Texto);
end;

procedure TTestsLexerPascal.IdentificadorEscapadoNoEsPalabraReservada;
var
  LTokens: TArray<TToken>;
begin
  LTokens := TLexerPascal.Tokenizar('&begin begin mi_variable');
  Assert.AreEqual(Ord(ttIdentificador), Ord(LTokens[0].Tipo));
  Assert.AreEqual('&begin', LTokens[0].Texto);
  Assert.AreEqual(Ord(ttPalabraReservada), Ord(LTokens[1].Tipo));
  Assert.AreEqual(Ord(ttIdentificador), Ord(LTokens[2].Tipo));
  Assert.AreEqual('mi_variable', LTokens[2].Texto);
end;

procedure TTestsLexerPascal.LasLineasSeCuentanConCrLfYLf;
var
  LTokens: TArray<TToken>;
begin
  LTokens := TLexerPascal.Tokenizar('a' + #13#10 + 'b' + #10 + 'c');
  Assert.AreEqual(1, Integer(LTokens[0].Linea));
  Assert.AreEqual(2, Integer(LTokens[1].Linea));
  Assert.AreEqual(3, Integer(LTokens[2].Linea));
end;

procedure TTestsLexerPascal.CadenaMultilineaNoDesplazaElCodigo;
var
  LTokens: TArray<TToken>;
  LFuente: string;
begin
  // El contenido tiene llaves y una comilla suelta: no es código. Lo que va después del cierre sí lo es.
  LFuente := 'X = ' + StringOfChar(#39, 3) + #10 + '{ "fr": "L''article" }' + #10 + 'uses A;' + #10 +
    StringOfChar(#39, 3) + ';' + #10 + 'uses B;';
  LTokens := TLexerPascal.Tokenizar(LFuente);
  Assert.AreEqual(7, Integer(Length(LTokens)), 'X = ; cadena ; uses B ;');
  Assert.AreEqual(Ord(ttCadena), Ord(LTokens[2].Tipo), 'la cadena multilinea entera');
  Assert.AreEqual(Ord(ttPalabraReservada), Ord(LTokens[4].Tipo), 'el uses de despues del cierre es codigo');
  Assert.AreEqual('uses', LTokens[4].Texto);
  Assert.AreEqual('B', LTokens[5].Texto);
  Assert.AreEqual(5, Integer(LTokens[4].Linea), 'las lineas siguen contandose bien');
end;

{ TTestsAnalizadorPascal }

procedure TTestsAnalizadorPascal.Preparar;
var
  LAnalizador: IAnalizadorArchivo;
begin
  LAnalizador := TAnalizadorPascal.Create;
  FResultado := LAnalizador.Analizar(CodigoEjemplo);
end;

procedure TTestsAnalizadorPascal.ClaseGuardaSuPadreEnLaFirma;
const
  Codigo = 'unit U;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
    '  TFoo = class(System.Classes.TComponent)' + sLineBreak + '  end;' + sLineBreak +
    '  TBar = class' + sLineBreak + '  end;' + sLineBreak + 'implementation' + sLineBreak + 'end.';
var
  LAnalizador: IAnalizadorArchivo;
  LSimbolo: TSimboloAnalizado;
begin
  LAnalizador := TAnalizadorPascal.Create;
  FResultado := LAnalizador.Analizar(Codigo);
  Assert.IsTrue(Buscar('TFoo', 'clase', LSimbolo), 'TFoo');
  Assert.AreEqual('System.Classes.TComponent', LSimbolo.Firma);
  Assert.IsTrue(Buscar('TBar', 'clase', LSimbolo), 'TBar');
  Assert.AreEqual('', LSimbolo.Firma, 'sin padre, firma vacía');
end;

procedure TTestsAnalizadorPascal.CabeceraDeMetodoDeClaseEnImplementacionNoTomaElCuerpoDeOtra;
const
  Codigo = 'unit U;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'type' + sLineBreak +
    '  TBar = class' + sLineBreak + '    procedure Metodo;' + sLineBreak + '  end;' + sLineBreak +
    'procedure TBar.Metodo;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak +
    'procedure Otra;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.';
var
  LAnalizador: IAnalizadorArchivo;
  LSimbolo: TSimboloAnalizado;
begin
  LAnalizador := TAnalizadorPascal.Create;
  FResultado := LAnalizador.Analizar(Codigo);
  // La cabecera dentro de la clase (línea 6) no tiene cuerpo: acaba en su propia línea, no en el begin de otra rutina.
  Assert.IsTrue(Buscar('Metodo', 'procedure', LSimbolo), 'Metodo');
  Assert.AreEqual(6, LSimbolo.LineaFin, 'la cabecera de la clase acaba en su línea');
  Assert.IsTrue(Buscar('Otra', 'procedure', LSimbolo), 'Otra');
  Assert.AreEqual(13, LSimbolo.LineaFin, 'Otra acaba en su end');
end;

function TTestsAnalizadorPascal.Buscar(const ANombre, ATipo: string; out ASimbolo: TSimboloAnalizado): Boolean;
var
  LSimbolo: TSimboloAnalizado;
begin
  for LSimbolo in FResultado.Simbolos do
    if SameText(LSimbolo.Nombre, ANombre) and SameText(LSimbolo.Tipo, ATipo) then
    begin
      ASimbolo := LSimbolo;
      Exit(True);
    end;
  Result := False;
end;

procedure TTestsAnalizadorPascal.ExtraeUnidadClasesRecordsYConstantes;
var
  LSimbolo: TSimboloAnalizado;
begin
  Assert.IsTrue(Buscar('Ejemplo', 'unit', LSimbolo), 'unit');
  Assert.AreEqual(1, LSimbolo.LineaInicio);
  Assert.AreEqual(44, LSimbolo.LineaFin, 'la unidad termina en end.');

  Assert.IsTrue(Buscar('TCliente', 'clase', LSimbolo), 'clase');
  Assert.AreEqual(5, LSimbolo.LineaInicio);
  Assert.AreEqual(12, LSimbolo.LineaFin);

  Assert.IsTrue(Buscar('TColor', 'type', LSimbolo), 'type');
  Assert.IsTrue(Buscar('MaxItems', 'const', LSimbolo), 'const');
  Assert.AreEqual(15, LSimbolo.LineaInicio);
  // Global se declara en la interfaz (16) y se implementa (39); la primera aparición es la declaración.
  Assert.IsTrue(Buscar('Global', 'procedure', LSimbolo), 'procedure');
  Assert.AreEqual(16, LSimbolo.LineaInicio);
end;

procedure TTestsAnalizadorPascal.AsignaPadreAMetodosYPropiedades;
var
  LSimbolo: TSimboloAnalizado;
begin
  Assert.IsTrue(Buscar('NombreCorto', 'property', LSimbolo), 'property');
  Assert.AreEqual('TCliente', LSimbolo.Padre);
  Assert.IsTrue(Buscar('Nombre', 'function', LSimbolo), 'function');
  Assert.AreEqual('TCliente', LSimbolo.Padre);
  Assert.IsTrue(Buscar('Anidada', 'procedure', LSimbolo), 'rutina anidada');
  Assert.AreEqual(21, LSimbolo.LineaInicio);
  Assert.AreEqual(24, LSimbolo.LineaFin);
end;

procedure TTestsAnalizadorPascal.MetodoDeImplementacionTieneLasLineasDelCuerpo;
var
  LSimbolo: TSimboloAnalizado;
  LEncontrado: Boolean;
begin
  // Guardar aparece dos veces: la declaración en la clase (línea 9) y la implementación (18..34).
  LEncontrado := False;
  for LSimbolo in FResultado.Simbolos do
    if SameText(LSimbolo.Nombre, 'Guardar') and (LSimbolo.LineaInicio = 18) then
    begin
      Assert.AreEqual('TCliente', LSimbolo.Padre);
      Assert.AreEqual(34, LSimbolo.LineaFin);
      LEncontrado := True;
    end;
  Assert.IsTrue(LEncontrado, 'implementación de Guardar');
  Assert.IsTrue(Buscar('Guardar', 'procedure', LSimbolo));
  Assert.AreEqual(9, LSimbolo.LineaInicio, 'la primera aparición es la declaración en la clase');
  Assert.AreEqual(9, LSimbolo.LineaFin, 'una declaración no tiene cuerpo');
end;

procedure TTestsAnalizadorPascal.ContarBeginEndConCaseTryYAnidadas;
var
  LFragmento: TFragmentoAnalizado;
  LEncontrado: Boolean;
begin
  // El fragmento de Guardar acaba en su 'end;' de la línea 34, no antes por el 'end;' de case o try.
  LEncontrado := False;
  for LFragmento in FResultado.Fragmentos do
    if (LFragmento.SimboloIndice >= 0) and (LFragmento.LineaInicio = 18) then
    begin
      Assert.AreEqual(34, LFragmento.LineaFin);
      LEncontrado := True;
    end;
  Assert.IsTrue(LEncontrado, 'fragmento de Guardar');
end;

procedure TTestsAnalizadorPascal.ParteElCodigoEnFragmentosDeRutinaYDeSeccion;
var
  LFragmento: TFragmentoAnalizado;
  LRutinas, LSecciones: Integer;
begin
  LRutinas := 0;
  LSecciones := 0;
  for LFragmento in FResultado.Fragmentos do
    if LFragmento.SimboloIndice >= 0 then
      Inc(LRutinas)
    else
      Inc(LSecciones);
  // Guardar, Anidada, Nombre y Global tienen cuerpo; la sección ocupa 1..17 y la línea 44.
  Assert.AreEqual(4, LRutinas);
  Assert.AreEqual(2, LSecciones);
end;

procedure TTestsAnalizadorPascal.LaCabeceraDeInterfazNoTieneCuerpo;
var
  LFragmento: TFragmentoAnalizado;
begin
  for LFragmento in FResultado.Fragmentos do
    Assert.IsFalse((LFragmento.LineaInicio = 9) or (LFragmento.LineaInicio = 10),
      'Guardar y Nombre de la clase no tienen cuerpo en la interfaz');
end;

{ TTestsRegistroAnalizadores }

type
  TAnalizadorFalso = class(TInterfacedObject, IAnalizadorArchivo)
  public
    function Extensiones: TArray<string>;
    function Analizar(const ATexto: string): TResultadoAnalisis;
  end;

function TAnalizadorFalso.Extensiones: TArray<string>;
begin
  Result := ['XYZ'];
end;

function TAnalizadorFalso.Analizar(const ATexto: string): TResultadoAnalisis;
begin
  Result := Default(TResultadoAnalisis);
end;

procedure TTestsRegistroAnalizadores.PascalEstaRegistradoPorExtension;
var
  LRegistro: TRegistroAnalizadores;
begin
  LRegistro := CrearRegistroPorDefecto;
  try
    Assert.IsTrue(LRegistro.TieneAnalizador('pas'));
    Assert.IsTrue(LRegistro.TieneAnalizador('PAS'), 'sin distinguir mayúsculas');
  finally
    LRegistro.Free;
  end;
end;

procedure TTestsRegistroAnalizadores.ExtensionSinAnalizadorUsaElGenerico;
var
  LRegistro: TRegistroAnalizadores;
  LResultado: TResultadoAnalisis;
begin
  LRegistro := CrearRegistroPorDefecto;
  try
    Assert.IsFalse(LRegistro.TieneAnalizador('rb'));
    LResultado := LRegistro.Obtener('rb').Analizar('var a = 1;' + #10 + 'var b = 2;');
    Assert.AreEqual(2, Integer(Length(LResultado.Lineas)));
    Assert.AreEqual(0, Integer(Length(LResultado.Simbolos)), 'el genérico no extrae símbolos');
    Assert.AreEqual(1, Integer(Length(LResultado.Fragmentos)));
  finally
    LRegistro.Free;
  end;
end;

procedure TTestsRegistroAnalizadores.UnNuevoAnalizadorSeRegistraSinTocarNada;
var
  LRegistro: TRegistroAnalizadores;
  LAnalizador: IAnalizadorArchivo;
begin
  LRegistro := CrearRegistroPorDefecto;
  try
    LAnalizador := TAnalizadorFalso.Create;
    LRegistro.Registrar(LAnalizador);
    Assert.IsTrue(LRegistro.TieneAnalizador('xyz'));
    Assert.IsTrue(LRegistro.Obtener('XYZ') = LAnalizador, 'la extensión devuelve el analizador nuevo');
  finally
    LRegistro.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsLexerPascal);
  TDUnitX.RegisterTestFixture(TTestsAnalizadorPascal);
  TDUnitX.RegisterTestFixture(TTestsRegistroAnalizadores);

end.
