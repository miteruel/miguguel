// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.TiposCalificador;

interface

uses
  DUnitX.TestFramework,
  MiGuguel.Parsers.Interfaz;

type
  /// <summary>
  /// El tipo de lo que va delante del punto (MiGuguel.Parsers.Pascal.Tipos), visto desde las referencias que guarda el analizador
  /// de Pascal: campos, propiedades, parámetros, variables locales, globales y en línea, Self y nombres de tipo; y lo que queda
  /// sin resolver a propósito (cadenas, with, nombres desconocidos).
  /// </summary>
  [TestFixture]
  TTestsTiposCalificador = class
  strict private
    FReferencias: TArray<TReferenciaAnalizada>;
    function TipoEn(const ANombre: string; ALinea: Integer): string;
  public
    [Setup] procedure Analizar;
    [Test] procedure CamposPropiedadesYSelf;
    [Test] procedure VariablesLocalesParametrosYGlobales;
    [Test] procedure VariablesEnLineaYNombresDeTipo;
    [Test] procedure LoQueNoSeSabeQuedaVacio;
    [Test] procedure UnaRutinaAnidadaVeLosParametrosDeLaDeFuera;
    [Test] procedure DosLlamadasHomonimasEnUnaLineaSonDosReferencias;
    [Test] procedure TipoPrincipalQuitaUnidadYGenericos;
    [Test] procedure UnaClaseSinCuerpoNoSeTragaLoQueSigue;
    [Test] procedure LosNombresDeUnidadLlevanSuMarca;
    [Test] procedure LosCamposDeLasClasesSalenConSuTipo;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Parsers.Pascal,
  MiGuguel.Parsers.Pascal.Lexer,
  MiGuguel.Parsers.Pascal.Tipos;

const
  // El número de línea de cada caso va en su comentario: las pruebas lo buscan por él.
  Fuente: array[0..54] of string = (
    'unit Prueba;',                                        // 1
    'interface',                                           // 2
    'type',                                                // 3
    '  TBuzon = class(TObject)',                           // 4
    '  private',                                           // 5
    '    FOtra: TOtra;',                                   // 6
    '    FA, FB: TBuzon;',                                 // 7
    '    procedure Nada(AX: TNada);',                      // 8
    '  public',                                            // 9
    '    procedure Leer;',                                 // 10
    '    property Otra: TOtra read FOtra;',                // 11
    '  end;',                                              // 12
    '  IServicio = interface',                             // 13
    '    procedure Leer;',                                 // 14
    '  end;',                                              // 15
    'var',                                                 // 16
    '  GBuzon: TBuzon;',                                   // 17
    'implementation',                                      // 18
    'procedure TBuzon.Leer;',                              // 19
    'var',                                                 // 20
    '  LA, LB: TOtra;',                                    // 21
    '  LLista: System.Generics.Collections.TList<TBuzon>;',// 22
    'begin',                                               // 23
    '  LA.Leer;',                                          // 24 totra (local)
    '  FOtra.Leer;',                                       // 25 totra (campo)
    '  Self.Leer;',                                        // 26 tbuzon
    '  Otra.Leer;',                                        // 27 totra (propiedad)
    '  GBuzon.Leer;',                                      // 28 tbuzon (global)
    '  TOtra.Crear;',                                      // 29 totra (nombre de tipo)
    '  LLista.Add(nil);',                                  // 30 tlist
    '  var LX := TOtra.Create;',                           // 31
    '  LX.Leer;',                                          // 32 totra (en línea, por el constructor)
    '  var LY: TBuzon := nil;',                            // 33
    '  LY.Leer;',                                          // 34 tbuzon (en línea, declarada)
    '  Desconocido.Leer;',                                 // 35 '' (no se sabe)
    '  LA.FOtra.Leer;',                                    // 36 '' (cadena: el tipo de FOtra pediría los miembros de LA)
    '  FA.Leer; FB.Leer;',                                 // 37 tbuzon (campos en lista)
    '  with LA do Leer;',                                  // 38 '' (sin punto)
    '  if True then begin LB.Leer; end;',                  // 39 totra (dentro de un begin anidado)
    'end;',                                                // 40
    'procedure Suelta(const AB: TBuzon; AC: Integer);',   // 41
    '  procedure Anidada;',                                // 42
    '  begin',                                             // 43
    '    AB.Leer;',                                        // 44 tbuzon (parámetro de la de fuera)
    '  end;',                                              // 45
    'var',                                                 // 46
    '  LZ: TOtra;',                                        // 47
    'begin',                                               // 48
    '  AB.Leer;',                                          // 49 tbuzon
    '  LZ.Leer;',                                          // 50 totra (local declarada tras la anidada)
    '  LA.Leer;',                                          // 51 '' (LA era de otra rutina)
    '  TBuzon(AB).Leer; GBuzon.Leer; LZ.Leer;',            // 52
    'end;',                                                // 53
    'end.',                                                // 54
    '');

procedure TTestsTiposCalificador.Analizar;
var
  LAnalizador: IAnalizadorArchivo;
begin
  LAnalizador := TAnalizadorPascal.Create;
  FReferencias := LAnalizador.Analizar(string.Join(sLineBreak, Fuente)).Referencias;
end;

function TTestsTiposCalificador.TipoEn(const ANombre: string; ALinea: Integer): string;
var
  LReferencia: TReferenciaAnalizada;
  LEncontrada: Boolean;
begin
  Result := '';
  LEncontrada := False;
  for LReferencia in FReferencias do
    if (LReferencia.Linea = ALinea) and SameText(LReferencia.Nombre, ANombre) then
    begin
      Assert.IsFalse(LEncontrada, 'más de una referencia a ' + ANombre + ' en la línea ' + IntToStr(ALinea));
      LEncontrada := True;
      Result := LReferencia.Tipo;
    end;
  Assert.IsTrue(LEncontrada, 'no hay referencia a ' + ANombre + ' en la línea ' + IntToStr(ALinea));
end;

procedure TTestsTiposCalificador.CamposPropiedadesYSelf;
begin
  Assert.AreEqual('totra', TipoEn('leer', 25), 'un campo de la clase');
  Assert.AreEqual('tbuzon', TipoEn('leer', 26), 'Self es la clase de la rutina');
  Assert.AreEqual('totra', TipoEn('leer', 27), 'una propiedad de la clase');
end;

procedure TTestsTiposCalificador.VariablesLocalesParametrosYGlobales;
begin
  Assert.AreEqual('totra', TipoEn('leer', 24), 'una variable local');
  Assert.AreEqual('tbuzon', TipoEn('leer', 28), 'una variable global de la unidad');
  Assert.AreEqual('tbuzon', TipoEn('leer', 49), 'un parámetro');
  Assert.AreEqual('totra', TipoEn('leer', 50), 'una local declarada después de una rutina anidada');
  Assert.AreEqual('totra', TipoEn('leer', 39), 'dentro de un bloque anidado');
end;

procedure TTestsTiposCalificador.VariablesEnLineaYNombresDeTipo;
begin
  Assert.AreEqual('totra', TipoEn('crear', 29), 'TOtra.Crear: el propio nombre es un tipo');
  Assert.AreEqual('tlist', TipoEn('add', 30), 'un genérico calificado con su unidad: el nombre del tipo, sin más');
  Assert.AreEqual('totra', TipoEn('leer', 32), 'var LX := TOtra.Create');
  Assert.AreEqual('tbuzon', TipoEn('leer', 34), 'var LY: TBuzon := nil');
end;

procedure TTestsTiposCalificador.LoQueNoSeSabeQuedaVacio;
begin
  Assert.AreEqual('', TipoEn('leer', 35), 'un nombre que no está declarado');
  Assert.AreEqual('', TipoEn('leer', 36), 'el final de una cadena A.B.C');
  Assert.AreEqual('', TipoEn('leer', 38), 'with: sin punto no hay calificador');
  Assert.AreEqual('', TipoEn('leer', 51), 'las locales de otra rutina no valen');
  Assert.AreEqual('', TipoEn('lb', 21), 'una declaración no es un uso calificado');
end;

procedure TTestsTiposCalificador.UnaRutinaAnidadaVeLosParametrosDeLaDeFuera;
begin
  Assert.AreEqual('tbuzon', TipoEn('leer', 44));
end;

procedure TTestsTiposCalificador.DosLlamadasHomonimasEnUnaLineaSonDosReferencias;
var
  LReferencia: TReferenciaAnalizada;
  LTipos: string;
begin
  // FA.Leer; FB.Leer: el mismo tipo, una sola referencia. TBuzon(AB).Leer (sin resolver), GBuzon.Leer y LZ.Leer: tres.
  Assert.AreEqual('tbuzon', TipoEn('leer', 37));
  LTipos := '';
  for LReferencia in FReferencias do
    if (LReferencia.Linea = 52) and (LReferencia.Nombre = 'leer') then
      LTipos := LTipos + '[' + LReferencia.Tipo + ']';
  Assert.AreEqual('[][tbuzon][totra]', LTipos, 'una por tipo y línea');
end;

procedure TTestsTiposCalificador.TipoPrincipalQuitaUnidadYGenericos;
var
  LTokens: TArray<TToken>;
begin
  LTokens := TLexerPascal.Tokenizar('System.Generics.Collections.TList<TFoo>');
  Assert.AreEqual('tlist', TTiposCalificador.TipoPrincipal(LTokens, 0, Integer(High(LTokens))));
  LTokens := TLexerPascal.Tokenizar('array of TFoo');
  Assert.AreEqual('', TTiposCalificador.TipoPrincipal(LTokens, 0, Integer(High(LTokens))), 'un array no es un tipo con métodos');
  LTokens := TLexerPascal.Tokenizar('const TFoo');
  Assert.AreEqual('tfoo', TTiposCalificador.TipoPrincipal(LTokens, 0, Integer(High(LTokens))));
end;

procedure TTestsTiposCalificador.UnaClaseSinCuerpoNoSeTragaLoQueSigue;
var
  LAnalizador: IAnalizadorArchivo;
  LReferencia: TReferenciaAnalizada;
  LCabecera, LUso: string;
begin
  // «EError = class(Exception);» no tiene cuerpo: si abriera bloque, se tragaría la clase siguiente y la implementación, y las
  // cabeceras de las rutinas saldrían con tipo (así se veían como usos de sí mismas).
  LAnalizador := TAnalizadorPascal.Create;
  FReferencias := LAnalizador.Analizar(string.Join(sLineBreak, ['unit X;', 'interface', 'type',
    '  EError = class(Exception);', '  EOtro = class(EError);', '  TB = class', '    FZ: TB;', '    procedure Foo;', '  end;',
    'implementation', 'procedure TB.Foo;', 'begin', '  FZ.Foo;', 'end;', 'end.'])).Referencias;
  LCabecera := '-';
  LUso := '-';
  for LReferencia in FReferencias do
    if LReferencia.Nombre = 'foo' then
      if LReferencia.Linea = 11 then
        LCabecera := LReferencia.Tipo
      else if LReferencia.Linea = 13 then
        LUso := LReferencia.Tipo;
  Assert.AreEqual('', LCabecera, 'la cabecera «procedure TB.Foo» no es un uso con tipo');
  Assert.AreEqual('tb', LUso, 'FZ.Foo: el campo de TB se encontró');
end;

procedure TTestsTiposCalificador.LosNombresDeUnidadLlevanSuMarca;
var
  LAnalizador: IAnalizadorArchivo;
  LReferencia: TReferenciaAnalizada;
  LMarcas: string;
begin
  // «uses MiGuguel.Web.Exportar» no es una llamada a un método Exportar: antes salvaba del código muerto a cualquiera.
  LAnalizador := TAnalizadorPascal.Create;
  FReferencias := LAnalizador.Analizar(string.Join(sLineBreak, ['unit Mi.Unidad;', 'interface', 'uses Mi.Web.Exportar,',
    '  System.SysUtils;', 'implementation', 'end.'])).Referencias;
  LMarcas := '';
  for LReferencia in FReferencias do
    if (LReferencia.Nombre = 'exportar') or (LReferencia.Nombre = 'unidad') or (LReferencia.Nombre = 'sysutils') then
      LMarcas := LMarcas + LReferencia.Nombre + '=' + LReferencia.Tipo + ';';
  Assert.AreEqual('unidad=' + TTiposCalificador.MarcaUnidad + ';exportar=' + TTiposCalificador.MarcaUnidad + ';sysutils=' +
    TTiposCalificador.MarcaUnidad + ';', LMarcas);
end;

procedure TTestsTiposCalificador.LosCamposDeLasClasesSalenConSuTipo;
const
  Campos: array[0..24] of string = (
    'unit Campos;',                                 // 1
    'interface',                                    // 2
    'type',                                         // 3
    '  TNodo = class',                              // 4
    '  private',                                    // 5
    '    FPadre: TNodo;',                           // 6  directo
    '    FHijos: array of TNodo;',                  // 7  array
    '    FTabla: array[0..3] of TOtra;',            // 8  array con límites
    '    FLista: TObjectList<TNodo>;',              // 9  el genérico: tobjectlist
    '    FA, FB: Unidad.TOtra;',                    // 10 dos, sin la unidad
    '    class var FCuenta: Integer;',              // 11
    '    FPuntero: ^TNodo;',                        // 12 sin identificador principal: no sale
    '    procedure Hacer(AParam: TNodo);',          // 13 parámetro: no es campo
    '  public',                                     // 14
    '    property Padre: TNodo read FPadre;',       // 15 propiedad: no es campo
    '  end;',                                       // 16
    '  TDatos = record',                            // 17
    '    Nombre: string;',                          // 18
    '  end;',                                       // 19
    'implementation',                               // 20
    'procedure TNodo.Hacer(AParam: TNodo);',        // 21
    'var',                                          // 22
    '  LLocal: TNodo;',                             // 23 variable local: no es campo
    'begin end;',                                   // 24
    'end.');                                        // 25
  Esperados: array[0..7] of string = ('TNodo.FPadre:tnodo:directo:6', 'TNodo.FHijos:tnodo:array:7',
    'TNodo.FTabla:totra:array:8', 'TNodo.FLista:tobjectlist:directo:9', 'TNodo.FA:totra:directo:10',
    'TNodo.FB:totra:directo:10', 'TNodo.FCuenta:integer:directo:11', 'TDatos.Nombre:string:directo:18');
var
  LAnalizador: IAnalizadorArchivo;
  LResultado: TResultadoAnalisis;
  LVistos: string;
  I: Integer;
begin
  LAnalizador := TAnalizadorPascal.Create;
  LResultado := LAnalizador.Analizar(string.Join(sLineBreak, Campos));
  LVistos := '';
  for I := 0 to Integer(High(LResultado.Campos)) do
    LVistos := LVistos + ' ' + LResultado.Campos[I].Clase + '.' + LResultado.Campos[I].Nombre + ':' +
      LResultado.Campos[I].Tipo + ':' + LResultado.Campos[I].Forma + ':' + IntToStr(LResultado.Campos[I].Linea);
  Assert.AreEqual(' ' + string.Join(' ', Esperados), LVistos,
    'los campos con su tipo, sin propiedades, parámetros, variables locales ni punteros');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsTiposCalificador);

end.
