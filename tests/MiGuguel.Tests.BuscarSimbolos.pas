// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.BuscarSimbolos;

// sym: y tipo: juntos se refieren al mismo simbolo («la clase llamada TCliente*»), y una consulta de solo sym:/tipo: lista
// los simbolos con su tipo y su linea. Contra dos unidades Pascal de verdad, indexadas.

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsBuscarSimbolos = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure Escribir(const ANombre, ATexto: string);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure SymYTipoJuntosSeAplicanAlMismoSimbolo;
    [Test] procedure SimbolosListaLosQueCumplenLosDosFiltros;
    [Test] procedure SoloTipoListaTodosLosDeEseTipoYAceptaSinonimos;
    [Test] procedure LosFiltrosDeAmbitoSeAplicanALosSimbolos;
    [Test] procedure LosSimbolosSePaginan;
    [Test] procedure SoloSimbolosEsSinTextoLibre;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;
  Nl = sLineBreak;

procedure TTestsBuscarSimbolos.Escribir(const ANombre, ATexto: string);
begin
  TFile.WriteAllText(TPath.Combine(FRaiz, ANombre), ATexto, TEncoding.UTF8);
end;

procedure TTestsBuscarSimbolos.Preparar;
var
  LMotor: TMotorIndexador;
  LId: Integer;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-simbolos-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'codigo');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
  // uUno: la clase TCliente y el record TClienteDatos. uDos: otra clase (TPedido) y una funcion que tambien empieza por
  // TCliente. Con los filtros sueltos, uDos cumpliria «sym:TCliente* tipo:clase» sin tener ninguna clase TCliente.
  Escribir('uUno.pas', 'unit uUno;' + Nl + 'interface' + Nl + 'type' + Nl + '  TCliente = class' + Nl + '  public' + Nl +
    '    procedure Guardar;' + Nl + '  end;' + Nl + '  TClienteDatos = record' + Nl + '    Nombre: string;' + Nl +
    '  end;' + Nl + 'implementation' + Nl + 'procedure TCliente.Guardar;' + Nl + 'begin' + Nl + 'end;' + Nl + 'end.' + Nl);
  Escribir('uDos.pas', 'unit uDos;' + Nl + 'interface' + Nl + 'type' + Nl + '  TPedido = class' + Nl + '  end;' + Nl +
    'function TClienteFormato(const A: string): string;' + Nl + 'implementation' + Nl +
    'function TClienteFormato(const A: string): string;' + Nl + 'begin' + Nl + '  Result := A;' + Nl + 'end;' + Nl +
    'end.' + Nl);
  LId := TRepositorioTrabajos.Crear(FConexion, 'simbolos', FRaiz, ['pas'], [], MegaByte);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, LId));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsBuscarSimbolos.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsBuscarSimbolos.SymYTipoJuntosSeAplicanAlMismoSimbolo;
var
  LTotal: Integer;
  LArchivos: TArray<TArchivoEncontrado>;
begin
  LArchivos := TBuscador.Archivos(TParserConsulta.Analizar('sym:TCliente* tipo:clase'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'solo uUno tiene una clase TCliente*');
  Assert.AreEqual('uUno.pas', LArchivos[0].Nombre);
  TBuscador.Archivos(TParserConsulta.Analizar('sym:TCliente*'), 1, LTotal);
  Assert.AreEqual(2, LTotal, 'sym: solo: los dos tienen algo que empieza por TCliente');
  TBuscador.Archivos(TParserConsulta.Analizar('tipo:clase'), 1, LTotal);
  Assert.AreEqual(2, LTotal, 'tipo: solo: los dos tienen alguna clase');
end;

procedure TTestsBuscarSimbolos.SimbolosListaLosQueCumplenLosDosFiltros;
var
  LTotal, I: Integer;
  LSimbolos: TArray<TSimboloEncontrado>;
begin
  LSimbolos := TBuscador.Simbolos(TParserConsulta.Analizar('sym:TCliente* tipo:clase'), 1, 20, LTotal);
  Assert.AreEqual(1, LTotal);
  Assert.AreEqual('TCliente', LSimbolos[0].Nombre);
  Assert.AreEqual('clase', LSimbolos[0].Tipo);
  Assert.AreEqual(4, LSimbolos[0].Linea, 'la linea de la declaracion');
  Assert.IsTrue(LSimbolos[0].Ruta.EndsWith('uUno.pas'), LSimbolos[0].Ruta);
  Assert.IsTrue(LSimbolos[0].ArchivoId > 0);
  LSimbolos := TBuscador.Simbolos(TParserConsulta.Analizar('sym:TClienteFormato tipo:function'), 1, 20, LTotal);
  Assert.IsTrue(LTotal >= 1, 'la funcion (su declaracion en interface puede contar aparte)');
  for I := 0 to Integer(High(LSimbolos)) do
  begin
    Assert.AreEqual('function', LSimbolos[I].Tipo);
    Assert.IsTrue(LSimbolos[I].Ruta.EndsWith('uDos.pas'));
  end;
  TBuscador.Simbolos(TParserConsulta.Analizar('sym:TClienteFormato tipo:clase'), 1, 20, LTotal);
  Assert.AreEqual(0, LTotal, 'no es una clase');
end;

procedure TTestsBuscarSimbolos.SoloTipoListaTodosLosDeEseTipoYAceptaSinonimos;
var
  LTotal: Integer;
  LSimbolos: TArray<TSimboloEncontrado>;
begin
  LSimbolos := TBuscador.Simbolos(TParserConsulta.Analizar('tipo:record'), 1, 20, LTotal);
  Assert.AreEqual(1, LTotal);
  Assert.AreEqual('TClienteDatos', LSimbolos[0].Nombre);
  LSimbolos := TBuscador.Simbolos(TParserConsulta.Analizar('tipo:class'), 1, 20, LTotal);
  Assert.AreEqual(2, LTotal, 'class es clase');
  Assert.AreEqual('TCliente', LSimbolos[0].Nombre, 'por nombre');
  Assert.AreEqual('TPedido', LSimbolos[1].Nombre);
  Assert.AreEqual('interfaz', TBuscador.TipoDeSimbolo(' Interface '));
  Assert.AreEqual('function', TBuscador.TipoDeSimbolo('funcion'));
  Assert.AreEqual('procedure', TBuscador.TipoDeSimbolo('procedimiento'));
  Assert.AreEqual('const', TBuscador.TipoDeSimbolo('constante'));
  Assert.AreEqual('clase', TBuscador.TipoDeSimbolo('clase'));
  Assert.AreEqual('otracosa', TBuscador.TipoDeSimbolo('OtraCosa'), 'lo desconocido se deja');
  TBuscador.Simbolos(TParserConsulta.Analizar('tipo:otracosa'), 1, 20, LTotal);
  Assert.AreEqual(0, LTotal, 'un tipo que no existe no encuentra nada');
end;

procedure TTestsBuscarSimbolos.LosFiltrosDeAmbitoSeAplicanALosSimbolos;
var
  LTotal: Integer;
  LSimbolos: TArray<TSimboloEncontrado>;
begin
  LSimbolos := TBuscador.Simbolos(TParserConsulta.Analizar('tipo:clase archivo:uDos*'), 1, 20, LTotal);
  Assert.AreEqual(1, LTotal);
  Assert.AreEqual('TPedido', LSimbolos[0].Nombre);
  TBuscador.Simbolos(TParserConsulta.Analizar('tipo:clase raiz:otro'), 1, 20, LTotal);
  Assert.AreEqual(0, LTotal, 'otra raiz');
end;

procedure TTestsBuscarSimbolos.LosSimbolosSePaginan;
var
  LTotal: Integer;
  LSimbolos: TArray<TSimboloEncontrado>;
begin
  LSimbolos := TBuscador.Simbolos(TParserConsulta.Analizar('tipo:clase'), 2, 1, LTotal);
  Assert.AreEqual(2, LTotal, 'el total no depende de la pagina');
  Assert.AreEqual(1, Integer(Length(LSimbolos)));
  Assert.AreEqual('TPedido', LSimbolos[0].Nombre, 'la segunda por nombre');
end;

procedure TTestsBuscarSimbolos.SoloSimbolosEsSinTextoLibre;
begin
  Assert.IsTrue(TBuscador.SoloSimbolos(TParserConsulta.Analizar('sym:TCliente*')));
  Assert.IsTrue(TBuscador.SoloSimbolos(TParserConsulta.Analizar('tipo:clase ext:pas')));
  Assert.IsFalse(TBuscador.SoloSimbolos(TParserConsulta.Analizar('guardar sym:TCliente*')), 'con texto libre busca texto');
  Assert.IsFalse(TBuscador.SoloSimbolos(TParserConsulta.Analizar('ext:pas')), 'sin sym: ni tipo:');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsBuscarSimbolos);

end.
