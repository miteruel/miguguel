// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Lecturas;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  /// <summary>
  /// Análisis que leen archivos del disco (profundidad de rutinas y llamadas descuadradas). Se ejecutan después de
  /// soltar el cerrojo de la base; estas pruebas comprueban que siguen dando los mismos resultados.
  /// </summary>
  [TestFixture]
  TTestsLecturas = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    FId: Integer;
    procedure EscribirArchivo(const ANombre, AContenido: string);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure ProfundidadesDetectaRutinasAnidadas;
    [Test] procedure DescuadradasDetectaLlamadaConMasArgumentos;
    [Test] procedure UnMetodoNoDescuadraUnaLlamadaQueNoLlegaAEl;
    [Test] procedure VendorSoloSeMiraSiSePide;
    [Test] procedure UsosEnTestsSeCuentanPorRutina;
    [Test] procedure RastroSeparaLasRutinasQueSeLlamanIgual;
    [Test] procedure RastroJuntaLaDeclaracionConSuImplementacion;
    [Test] procedure PrevisionConUnaIndexacionDeMenosDeUnSegundo;
    [Test] procedure LosUsosSoloCuentanDondeSeVeLaRutina;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Aridad,
  MiGuguel.Busqueda.Dificil,
  MiGuguel.Busqueda.Estilo,
  MiGuguel.Busqueda.Prediccion,
  MiGuguel.Datos.Ambito,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Instantaneas,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsLecturas.EscribirArchivo(const ANombre, AContenido: string);
begin
  TFile.WriteAllText(TPath.Combine(FRaiz, ANombre), AContenido, TEncoding.UTF8);
end;

procedure TTestsLecturas.Preparar;
var
  LMotor: TMotorIndexador;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-lec-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raiz');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;

  EscribirArchivo('Anidada.pas', 'unit Anidada;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'procedure Profunda(A: Integer);' + sLineBreak + 'begin' + sLineBreak +
    '  if A > 0 then' + sLineBreak + '  begin' + sLineBreak +
    '    if A > 1 then' + sLineBreak + '    begin' + sLineBreak +
    '      if A > 2 then' + sLineBreak + '      begin' + sLineBreak +
    '        if A > 3 then' + sLineBreak + '        begin' + sLineBreak +
    '          if A > 4 then' + sLineBreak + '          begin' + sLineBreak +
    '            A := 0;' + sLineBreak + '          end;' + sLineBreak +
    '        end;' + sLineBreak + '      end;' + sLineBreak + '    end;' + sLineBreak + '  end;' + sLineBreak +
    'end;' + sLineBreak + 'end.' + sLineBreak);
  // Sumar solo en la implementación: declarada también en la interfaz contaría dos veces y sería ambigua.
  EscribirArchivo('Llamadas.pas', 'unit Llamadas;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak +
    'procedure Sumar(A, B: Integer);' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak +
    'procedure Usa;' + sLineBreak + 'begin' + sLineBreak + '  Sumar(1, 2, 3);' + sLineBreak + 'end;' + sLineBreak +
    'end.' + sLineBreak);

  // Código de terceros bajo vendor\: los informes de calidad lo dejan fuera cuando se pide (ver MiGuguel.Datos.Ambito).
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'vendor'));
  EscribirArchivo('vendor\Ajena.pas', 'unit Ajena;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'procedure ProfundaAjena(A: Integer);' + sLineBreak + 'begin' + sLineBreak +
    '  if A > 0 then' + sLineBreak + '  begin' + sLineBreak +
    '    if A > 1 then' + sLineBreak + '    begin' + sLineBreak +
    '      if A > 2 then' + sLineBreak + '      begin' + sLineBreak +
    '        if A > 3 then' + sLineBreak + '        begin' + sLineBreak +
    '          if A > 4 then' + sLineBreak + '          begin' + sLineBreak +
    '            A := 0;' + sLineBreak + '          end;' + sLineBreak +
    '        end;' + sLineBreak + '      end;' + sLineBreak + '    end;' + sLineBreak + '  end;' + sLineBreak +
    'end;' + sLineBreak + 'end.' + sLineBreak);

  // Un archivo dentro de una carpeta tests: sus llamadas cuentan como usos en tests.
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'tests'));
  TFile.WriteAllText(TPath.Combine(FRaiz, 'tests\PruebaSumar.pas'), 'unit PruebaSumar;' + sLineBreak + 'interface' +
    sLineBreak + 'implementation' + sLineBreak + 'procedure Prueba;' + sLineBreak + 'begin' + sLineBreak +
    '  Sumar(1, 2);' + sLineBreak + 'end;' + sLineBreak + 'end.' + sLineBreak, TEncoding.UTF8);

  FId := TRepositorioTrabajos.Crear(FConexion, 'lecturas', FRaiz, ['pas'], [], 1024 * 1024);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, FId));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsLecturas.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsLecturas.ProfundidadesDetectaRutinasAnidadas;
var
  LProfundidades: TArray<TProfundidadRutina>;
  LEncontrada: Boolean;
  LPar: TProfundidadRutina;
begin
  LProfundidades := TEstilo.Profundidades(FId);
  LEncontrada := False;
  for LPar in LProfundidades do
    if SameText(LPar.Nombre, 'Profunda') then
    begin
      LEncontrada := True;
      Assert.IsTrue(LPar.Profundidad >= 5, 'Cinco niveles de if anidados deben contar como profundidad 5 o más');
    end;
  Assert.IsTrue(LEncontrada, 'La rutina anidada debe aparecer en las profundidades');
end;

function Contiene(const AProfundidades: TArray<TProfundidadRutina>; const ANombre: string): Boolean;
var
  LPar: TProfundidadRutina;
begin
  Result := False;
  for LPar in AProfundidades do
    if SameText(LPar.Nombre, ANombre) then
      Exit(True);
end;

procedure TTestsLecturas.VendorSoloSeMiraSiSePide;
begin
  try
    // Por defecto (informes web, pruebas) se mira todo.
    TAmbito.FijarExcluirVendor(False);
    Assert.IsTrue(Contiene(TEstilo.Profundidades(FId), 'ProfundaAjena'), 'sin ámbito, vendor\ cuenta');
    // Las herramientas MCP lo dejan fuera salvo incluir_vendor=true.
    TAmbito.FijarExcluirVendor(True);
    Assert.IsFalse(Contiene(TEstilo.Profundidades(FId), 'ProfundaAjena'), 'con el ámbito, vendor\ no sale');
    Assert.IsTrue(Contiene(TEstilo.Profundidades(FId), 'Profunda'), 'el código propio sigue saliendo');
  finally
    TAmbito.FijarExcluirVendor(False);
  end;
  Assert.AreEqual('', TAmbito.SqlSinVendor('a'), 'sin ámbito no añade nada');
  TAmbito.FijarExcluirVendor(True);
  try
    Assert.IsTrue(TAmbito.SqlSinVendor('a').Contains('a.ruta_minusculas'));
    Assert.IsTrue(TAmbito.SqlSinVendor('').Contains('INSTR(ruta_minusculas'));
  finally
    TAmbito.FijarExcluirVendor(False);
  end;
  Assert.IsTrue(TAmbito.EsAfirmativo(' True '));
  Assert.IsTrue(TAmbito.EsAfirmativo('1'));
  Assert.IsFalse(TAmbito.EsAfirmativo(''));
  Assert.IsFalse(TAmbito.EsAfirmativo('false'));
end;

procedure TTestsLecturas.DescuadradasDetectaLlamadaConMasArgumentos;
var
  LLlamadas: TArray<TLlamadaDescuadrada>;
  LEncontrada: Boolean;
  LPar: TLlamadaDescuadrada;
begin
  LLlamadas := TAridad.Descuadradas(FId);
  LEncontrada := False;
  for LPar in LLlamadas do
    if SameText(LPar.Nombre, 'Sumar') then
    begin
      LEncontrada := True;
      Assert.AreEqual(3, LPar.Recibidos, 'Sumar(1, 2, 3) recibe 3 argumentos');
      Assert.AreEqual(2, LPar.Esperados, 'Sumar tiene 2 parámetros');
    end;
  Assert.IsTrue(LEncontrada, 'La llamada con argumentos de más debe aparecer como descuadrada');
end;

procedure TTestsLecturas.UnMetodoNoDescuadraUnaLlamadaQueNoLlegaAEl;
var
  LMotor: TMotorIndexador;
  LLlamada: TLlamadaDescuadrada;
  LTexto: string;
begin
  EscribirArchivo('Base.pas', 'unit Base;' + sLineBreak + 'interface' + sLineBreak + 'type' + sLineBreak +
    '  TBase = class' + sLineBreak + '  public' + sLineBreak + '    class function FileExists: Boolean; static;' + sLineBreak +
    '    procedure Contar(A: Integer);' + sLineBreak + '  end;' + sLineBreak + 'implementation' + sLineBreak +
    'class function TBase.FileExists: Boolean;' + sLineBreak + 'begin' + sLineBreak + '  Result := True;' + sLineBreak +
    'end;' + sLineBreak + 'procedure TBase.Contar(A: Integer);' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak +
    'end.' + sLineBreak);
  // Hereda por una clase intermedia: la llamada sin objeto sí es a TBase.Contar.
  EscribirArchivo('Media.pas', 'unit Media;' + sLineBreak + 'interface' + sLineBreak + 'uses Base;' + sLineBreak + 'type' +
    sLineBreak + '  TMedia = class(TBase)' + sLineBreak + '  end;' + sLineBreak + 'implementation' + sLineBreak + 'end.' +
    sLineBreak);
  EscribirArchivo('Hija.pas', 'unit Hija;' + sLineBreak + 'interface' + sLineBreak + 'uses Media;' + sLineBreak + 'type' +
    sLineBreak + '  THija = class(TMedia)' + sLineBreak + '    procedure Hacer;' + sLineBreak + '  end;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure THija.Hacer;' + sLineBreak + 'begin' + sLineBreak + '  Contar(1, 2);' +
    sLineBreak + 'end;' + sLineBreak + 'end.' + sLineBreak);
  // Sin relación con TBase, aunque la nombre: FileExists es la de la RTL.
  EscribirArchivo('Ajeno.pas', 'unit Ajeno;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'uses System.SysUtils, Base;' + sLineBreak + 'procedure Mirar;' + sLineBreak + 'begin' + sLineBreak +
    '  if FileExists(''x'') then' + sLineBreak + '    TBase.FileExists;' + sLineBreak + 'end;' + sLineBreak + 'end.' +
    sLineBreak);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, FId));
  finally
    LMotor.Free;
  end;
  LTexto := '';
  for LLlamada in TAridad.Descuadradas(FId) do
    LTexto := LTexto + LowerCase(LLlamada.Nombre) + '@' + TPath.GetFileName(LLlamada.Ruta) + ' ';
  Assert.IsTrue(LTexto.Contains('contar@Hija.pas'), 'heredado: ' + LTexto);
  Assert.IsFalse(LTexto.Contains('fileexists'), 'la de la RTL: ' + LTexto);
end;

procedure TTestsLecturas.UsosEnTestsSeCuentanPorRutina;
var
  LConsulta: TFDQuery;
  LUsos: Integer;
begin
  TInstantaneas.Registrar(FConexion, FId, 'corrida-prueba');
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT usos_tests FROM instantaneas_rutinas WHERE trabajo_id = ? AND corrida = ? AND nombre_minusculas = ?',
      [FId, 'corrida-prueba', 'sumar']);
    Assert.IsFalse(LConsulta.Eof, 'Sumar debe tener una instantánea');
    LUsos := LConsulta.Fields[0].AsInteger;
    LConsulta.Close;
    Assert.AreEqual(1, LUsos, 'Sumar se llama una vez desde tests\PruebaSumar.pas');
    LConsulta.Open('SELECT usos_tests FROM instantaneas_rutinas WHERE trabajo_id = ? AND corrida = ? AND nombre_minusculas = ?',
      [FId, 'corrida-prueba', 'profunda']);
    Assert.IsFalse(LConsulta.Eof, 'Profunda debe tener una instantánea');
    Assert.AreEqual(0, LConsulta.Fields[0].AsInteger, 'Profunda no se llama desde ningún test');
  finally
    LConsulta.Free;
  end;
end;

procedure TTestsLecturas.RastroSeparaLasRutinasQueSeLlamanIgual;
const
  Insertar = 'INSERT INTO instantaneas_rutinas (trabajo_id, corrida, ruta, nombre, nombre_minusculas, firma, lineas, ' +
    'usos_tests) VALUES (?, ?, ?, ''Texto'', ''texto'', ?, 3, 0)';
var
  LRastros: TArray<TRastroRutina>;
begin
  // Tres rutinas «Texto»: una en a.pas que no cambia, y dos en b.pas (de clases distintas) de las que cambia la segunda.
  // Antes salían como una sola rutina que cambiaba de firma en cada fila.
  FConexion.ExecSQL(Insertar, [FId, 'c1', 'a.pas', 'Texto(A: string): string']);
  FConexion.ExecSQL(Insertar, [FId, 'c1', 'b.pas', 'Texto: Integer']);
  FConexion.ExecSQL(Insertar, [FId, 'c1', 'b.pas', 'Texto(B: Boolean)']);
  FConexion.ExecSQL(Insertar, [FId, 'c2', 'a.pas', 'Texto(A: string): string']);
  FConexion.ExecSQL(Insertar, [FId, 'c2', 'b.pas', 'Texto: Integer']);
  FConexion.ExecSQL(Insertar, [FId, 'c2', 'b.pas', 'Texto(B: Boolean; C: Integer)']);
  LRastros := TInstantaneas.RastroPorSitio(FId, 'TEXTO');
  Assert.AreEqual(3, Integer(Length(LRastros)));
  Assert.AreEqual('a.pas', LRastros[0].Ruta);
  Assert.AreEqual(2, Integer(Length(LRastros[0].Puntos)));
  Assert.AreEqual(LRastros[0].Puntos[0].Firma, LRastros[0].Puntos[1].Firma, 'la de a.pas no cambia');
  Assert.AreEqual('b.pas', LRastros[1].Ruta);
  Assert.AreEqual(1, LRastros[1].Orden);
  Assert.AreEqual(LRastros[1].Puntos[0].Firma, LRastros[1].Puntos[1].Firma, 'la primera de b.pas tampoco');
  Assert.AreEqual(2, LRastros[2].Orden);
  Assert.AreEqual('Texto(B: Boolean; C: Integer)', LRastros[2].Puntos[1].Firma, 'la segunda de b.pas sí cambia');
end;

procedure TTestsLecturas.RastroJuntaLaDeclaracionConSuImplementacion;
const
  Insertar = 'INSERT INTO instantaneas_rutinas (trabajo_id, corrida, ruta, nombre, nombre_minusculas, firma, lineas, ' +
    'usos_tests) VALUES (?, ?, ?, ?, ?, ?, ?, 0)';
var
  LRastros: TArray<TRastroRutina>;
begin
  // ContarClientes declarada en interface (1 línea) e implementada (4): una sola rutina, no dos.
  FConexion.ExecSQL(Insertar, [FId, 'c1', 'Datos.pas', 'ContarClientes', 'contarclientes', 'ContarClientes: Integer', 1]);
  FConexion.ExecSQL(Insertar, [FId, 'c1', 'Datos.pas', 'ContarClientes', 'contarclientes', 'ContarClientes: Integer', 4]);
  FConexion.ExecSQL(Insertar, [FId, 'c2', 'Datos.pas', 'ContarClientes', 'contarclientes', 'ContarClientes: Int64', 1]);
  FConexion.ExecSQL(Insertar, [FId, 'c2', 'Datos.pas', 'ContarClientes', 'contarclientes', 'ContarClientes: Int64', 4]);
  // Un evento de un formulario no es otra rutina.
  FConexion.ExecSQL(Insertar, [FId, 'c2', 'Principal.dfm', 'TForma.ContarClientes', 'contarclientes', 'OnClick de Boton', 1]);
  LRastros := TInstantaneas.RastroPorSitio(FId, 'ContarClientes');
  Assert.AreEqual(1, Integer(Length(LRastros)), 'declaración e implementación son la misma rutina');
  Assert.AreEqual(2, Integer(Length(LRastros[0].Puntos)), 'un punto por indexación');
  Assert.AreEqual('ContarClientes: Int64', LRastros[0].Puntos[1].Firma);

  // Dos abstractas sin cuerpo en la misma clase (sobrecargas): no hay implementación con la que juntarlas.
  FConexion.ExecSQL(Insertar, [FId, 'c1', 'Base.pas', 'TBase.Leer', 'leer', 'Leer: string', 1]);
  FConexion.ExecSQL(Insertar, [FId, 'c1', 'Base.pas', 'TBase.Leer', 'leer', 'Leer(A: Integer): string', 1]);
  Assert.AreEqual(2, Integer(Length(TInstantaneas.RastroPorSitio(FId, 'Leer'))));
end;

procedure TTestsLecturas.PrevisionConUnaIndexacionDeMenosDeUnSegundo;
var
  LTexto: string;
begin
  // Las fechas van al segundo: una indexación pequeña empieza y acaba en el mismo. Antes decía que no había ninguna.
  FConexion.ExecSQL('UPDATE trabajos SET fecha_inicio = ?, fecha_fin = ?, archivos_procesados = 5, archivos_totales = 5 ' +
    'WHERE id = ?', ['2026-12-12 10:00:00', '2026-12-12 10:00:00', FId]);
  LTexto := TPrediccion.Texto(FId);
  Assert.IsTrue(Pos('menos de 1 s para 5 archivos', LTexto) > 0, LTexto);
  Assert.IsFalse(Pos('Todavía no hay', LTexto) > 0, LTexto);
  FConexion.ExecSQL('UPDATE trabajos SET fecha_fin = NULL WHERE id = ?', [FId]);
  Assert.IsTrue(Pos('Todavía no hay', TPrediccion.Texto(FId)) > 0, 'sin fecha de fin no hay medida');
end;

procedure TTestsLecturas.LosUsosSoloCuentanDondeSeVeLaRutina;
var
  LMotor: TMotorIndexador;
  LRutina: TRutinaDificil;
  LUsosUno, LUsosDos: Integer;
begin
  // Dos unidades con una rutina «Analizar»; Cliente solo usa UnoA y la llama tres veces. Antes las dos sumaban
  // las mismas llamadas, porque el índice guarda nombres, no a qué rutina apunta cada uno.
  EscribirArchivo('UnoA.pas', 'unit UnoA;' + sLineBreak + 'interface' + sLineBreak + 'procedure Analizar;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure Analizar;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  EscribirArchivo('DosB.pas', 'unit DosB;' + sLineBreak + 'interface' + sLineBreak + 'procedure Analizar;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure Analizar;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  EscribirArchivo('Cliente.pas', 'unit Cliente;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    'uses UnoA;' + sLineBreak + 'procedure Usa;' + sLineBreak + 'begin' + sLineBreak + '  Analizar;' + sLineBreak +
    '  Analizar;' + sLineBreak + '  Analizar;' + sLineBreak + 'end;' + sLineBreak + 'end.');
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, FId));
  finally
    LMotor.Free;
  end;
  LUsosUno := -1;
  LUsosDos := -1;
  for LRutina in TCodigoDificil.Ranking(FId, 1000) do
    if SameText(LRutina.Nombre, 'Analizar') then
    begin
      if LRutina.Ruta.EndsWith('UnoA.pas', True) then
        LUsosUno := LRutina.Usos
      else if LRutina.Ruta.EndsWith('DosB.pas', True) then
        LUsosDos := LRutina.Usos;
    end;
  Assert.IsTrue((LUsosUno >= 0) and (LUsosDos >= 0), 'las dos Analizar salen en el ranking');
  Assert.AreEqual(3, LUsosUno - LUsosDos, Format('las tres llamadas de Cliente son de UnoA (UnoA %d, DosB %d)',
    [LUsosUno, LUsosDos]));
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsLecturas);

end.
