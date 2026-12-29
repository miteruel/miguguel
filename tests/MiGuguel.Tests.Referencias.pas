// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Referencias;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsReferencias = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure Escribir(const ARuta, AContenido: string);
    function Crear(const ANombre, ARuta: string): Integer;
    procedure Indexar(AId: Integer);
    function ContarReferencias: Int64;
    function Contar(const ASql: string): Int64;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure ElAnalizadorRecogeIdentificadoresUnaVezPorLinea;
    [Test] procedure UsosEncuentraLasLlamadasConSuRutina;
    [Test] procedure UsosIgnoraComentariosYCadenas;
    [Test] procedure UsosAceptaNombreCalificadoYNoDistingueMayusculas;
    [Test] procedure UsosRespetaLosFiltrosDeLaConsulta;
    [Test] procedure ReindexarCompletaLasReferenciasQueFaltan;
    [Test] procedure ReindexarSinCambiosNoDuplicaLasDependenciasDeUnPrograma;
    [Test] procedure ReindexarSinCambiosNoVuelveALeerNada;
    [Test] procedure UnFormularioBinarioSeIndexaPasadoATextoYNoSeRelee;
    [Test] procedure UsosConLaClaseDelanteSoloCuentaLosArchivosQueLaNombran;
    [Test] procedure UsosSinDeclaracionesSoloDaLasLlamadas;
    [Test] procedure ElBloqueDeUnProgramaTieneReferencias;
    [Test] procedure UnProgramaIndexadoSinReferenciasSeCompletaUnaVez;
    [Test] procedure UnDprojNoTieneReferencias;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Parsers.Interfaz;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;

  FuenteEjemplo =
    'unit u;' + sLineBreak +                                  // 1
    'interface' + sLineBreak +                                // 2
    'type' + sLineBreak +                                     // 3
    '  TAlfa = class' + sLineBreak +                          // 4
    '  public' + sLineBreak +                                 // 5
    '    procedure Hacer;' + sLineBreak +                     // 6
    '    function CalcularIva(A: Integer): Integer;' + sLineBreak + // 7
    '  end;' + sLineBreak +                                   // 8
    'implementation' + sLineBreak +                           // 9
    'function TAlfa.CalcularIva(A: Integer): Integer;' + sLineBreak + // 10
    'begin' + sLineBreak +                                    // 11
    '  Result := A * 21 div 100;' + sLineBreak +              // 12
    'end;' + sLineBreak +                                     // 13
    'procedure TAlfa.Hacer;' + sLineBreak +                   // 14
    'begin' + sLineBreak +                                    // 15
    '  // llamamos a CalcularIva en un comentario' + sLineBreak + // 16
    '  Writeln(''CalcularIva en una cadena'');' + sLineBreak + // 17
    '  Writeln(CalcularIva(5));' + sLineBreak +               // 18
    'end;' + sLineBreak +                                     // 19
    'end.';                                                   // 20

procedure TTestsReferencias.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-ref-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsReferencias.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsReferencias.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

function TTestsReferencias.Crear(const ANombre, ARuta: string): Integer;
begin
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, ARuta, ['pas'], [], MegaByte);
end;

procedure TTestsReferencias.Indexar(AId: Integer);
var
  LMotor: TMotorIndexador;
begin
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, AId));
  finally
    LMotor.Free;
  end;
end;

function TTestsReferencias.ContarReferencias: Int64;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT COUNT(*) FROM referencias');
    Result := LConsulta.Fields[0].AsLargeInt;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
end;

procedure TTestsReferencias.ElAnalizadorRecogeIdentificadoresUnaVezPorLinea;
var
  LAnalisis: TResultadoAnalisis;
  LReferencia: TReferenciaAnalizada;
  LVeces: Integer;
begin
  LAnalisis := FRegistro.Obtener('pas').Analizar('unit u;' + sLineBreak + 'x := Valor + valor + VALOR;');
  LVeces := 0;
  for LReferencia in LAnalisis.Referencias do
    if (LReferencia.Nombre = 'valor') and (LReferencia.Linea = 2) then
      Inc(LVeces);
  Assert.AreEqual(1, LVeces, 'tres usos en la misma línea cuentan una vez y en minúsculas');
end;

procedure TTestsReferencias.UsosEncuentraLasLlamadasConSuRutina;
var
  LResultados: TArray<TArchivoEncontrado>;
  LTotal: Integer;
begin
  Escribir(TPath.Combine(FRaiz, 'a\u.pas'), FuenteEjemplo);
  Indexar(Crear('a', TPath.Combine(FRaiz, 'a')));

  LResultados := TBuscador.Usos('CalcularIva', TParserConsulta.Analizar(''), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'un archivo');
  // Declaración (7), definición (10) y llamada (18).
  Assert.AreEqual(3, Integer(Length(LResultados[0].Lineas)));
  Assert.AreEqual(7, LResultados[0].Lineas[0].Numero);
  Assert.AreEqual(10, LResultados[0].Lineas[1].Numero);
  Assert.AreEqual(18, LResultados[0].Lineas[2].Numero);
  Assert.AreEqual('TAlfa.Hacer', LResultados[0].Lineas[2].Contexto, 'la llamada está dentro de TAlfa.Hacer');
  Assert.IsTrue(LResultados[0].Lineas[2].Texto.Contains('Writeln(CalcularIva(5))'), 'incluye el texto de la línea');
end;

procedure TTestsReferencias.UsosIgnoraComentariosYCadenas;
var
  LResultados: TArray<TArchivoEncontrado>;
  LTotal, I: Integer;
begin
  Escribir(TPath.Combine(FRaiz, 'a\u.pas'), FuenteEjemplo);
  Indexar(Crear('a', TPath.Combine(FRaiz, 'a')));

  LResultados := TBuscador.Usos('calculariva', TParserConsulta.Analizar(''), 1, LTotal);
  for I := 0 to Integer(Length(LResultados[0].Lineas)) - 1 do
  begin
    Assert.AreNotEqual(16, LResultados[0].Lineas[I].Numero, 'el comentario no es un uso');
    Assert.AreNotEqual(17, LResultados[0].Lineas[I].Numero, 'la cadena no es un uso');
  end;
end;

procedure TTestsReferencias.UsosAceptaNombreCalificadoYNoDistingueMayusculas;
var
  LTotalA, LTotalB: Integer;
begin
  Escribir(TPath.Combine(FRaiz, 'a\u.pas'), FuenteEjemplo);
  Indexar(Crear('a', TPath.Combine(FRaiz, 'a')));

  TBuscador.Usos('TAlfa.CALCULARIVA', TParserConsulta.Analizar(''), 1, LTotalA);
  TBuscador.Usos('calcularIVA', TParserConsulta.Analizar(''), 1, LTotalB);
  Assert.AreEqual(1, LTotalA, 'el nombre calificado se reduce al último componente');
  Assert.AreEqual(1, LTotalB);
end;

procedure TTestsReferencias.UsosRespetaLosFiltrosDeLaConsulta;
var
  LTotal: Integer;
begin
  Escribir(TPath.Combine(FRaiz, 'a\u.pas'), FuenteEjemplo);
  Escribir(TPath.Combine(FRaiz, 'b\v.pas'), FuenteEjemplo);
  Indexar(Crear('a', TPath.Combine(FRaiz, 'a')));
  Indexar(Crear('b', TPath.Combine(FRaiz, 'b')));

  TBuscador.Usos('calculariva', TParserConsulta.Analizar(''), 1, LTotal);
  Assert.AreEqual(2, LTotal, 'sin filtros, los dos archivos');
  TBuscador.Usos('calculariva', TParserConsulta.Analizar('raiz:b'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'raiz:b deja solo el archivo de esa raíz');
  TBuscador.Usos('calculariva', TParserConsulta.Analizar('ext:dfm'), 1, LTotal);
  Assert.AreEqual(0, LTotal, 'ext:dfm no tiene usos');
  TBuscador.Usos('   ', TParserConsulta.Analizar(''), 1, LTotal);
  Assert.AreEqual(0, LTotal, 'un nombre vacío no devuelve nada');
end;

function TTestsReferencias.Contar(const ASql: string): Int64;
begin
  Result := FConexion.ExecSQLScalar(ASql);
end;

procedure TTestsReferencias.UsosSinDeclaracionesSoloDaLasLlamadas;
var
  LResultados: TArray<TArchivoEncontrado>;
  LTotal: Integer;
begin
  // find_usages pide los usos sin las líneas donde se declara el nombre: ni la del tipo (7) ni la implementación (10).
  Escribir(TPath.Combine(FRaiz, 'a\u.pas'), FuenteEjemplo);
  Escribir(TPath.Combine(FRaiz, 'a\solo.pas'), 'unit solo;' + sLineBreak + 'interface' + sLineBreak +
    'procedure Huerfana;' + sLineBreak + 'implementation' + sLineBreak + 'procedure Huerfana;' + sLineBreak + 'begin' +
    sLineBreak + 'end;' + sLineBreak + 'end.');
  Indexar(Crear('a', TPath.Combine(FRaiz, 'a')));

  LResultados := TBuscador.Usos('CalcularIva', TParserConsulta.Analizar(''), 1, LTotal, 0, True);
  Assert.AreEqual(1, LTotal, 'un archivo');
  Assert.AreEqual(1, Integer(Length(LResultados[0].Lineas)), 'solo la llamada');
  Assert.AreEqual(18, LResultados[0].Lineas[0].Numero);
  Assert.AreEqual(1, LResultados[0].TotalLineas);
  // Una rutina que solo se declara no tiene usos; sin la opción sigue saliendo su archivo, como en la web.
  Assert.AreEqual(0, TBuscador.ContarUsos('Huerfana', TParserConsulta.Analizar(''), True));
  TBuscador.Usos('Huerfana', TParserConsulta.Analizar(''), 1, LTotal, 0, True);
  Assert.AreEqual(0, LTotal);
  Assert.AreEqual(1, TBuscador.ContarUsos('Huerfana', TParserConsulta.Analizar('')));
end;

procedure TTestsReferencias.UsosConLaClaseDelanteSoloCuentaLosArchivosQueLaNombran;
const
  Clases =
    'unit clases;' + sLineBreak +
    'interface' + sLineBreak +
    'type' + sLineBreak +
    '  TAlfa = class procedure Leer; end;' + sLineBreak +
    '  TBeta = class procedure Leer; end;' + sLineBreak +
    'implementation' + sLineBreak +
    'procedure TAlfa.Leer; begin end;' + sLineBreak +
    'procedure TBeta.Leer; begin end;' + sLineBreak +
    'end.';
var
  LTotal: Integer;
  LArchivos: TArray<TArchivoEncontrado>;
begin
  Escribir(TPath.Combine(FRaiz, 'c\clases.pas'), Clases);
  Escribir(TPath.Combine(FRaiz, 'c\usaalfa.pas'), 'unit usaalfa;' + sLineBreak + 'implementation' + sLineBreak +
    'uses clases;' + sLineBreak + 'procedure X; var A: TAlfa; begin A.Leer; end;' + sLineBreak + 'end.');
  Escribir(TPath.Combine(FRaiz, 'c\usabeta.pas'), 'unit usabeta;' + sLineBreak + 'implementation' + sLineBreak +
    'uses clases;' + sLineBreak + 'procedure Y; var B: TBeta; begin B.Leer; end;' + sLineBreak + 'end.');
  Indexar(Crear('c', TPath.Combine(FRaiz, 'c')));

  Assert.AreEqual(3, TBuscador.ContarUsos('Leer', TParserConsulta.Analizar('')), 'el nombre suelto: los tres archivos');
  LArchivos := TBuscador.Usos('TAlfa.Leer', TParserConsulta.Analizar(''), 1, LTotal);
  Assert.AreEqual(2, LTotal, 'con TAlfa delante: el que la declara y el que la usa, no el que usa TBeta');
  Assert.AreEqual(2, TBuscador.ContarUsos('TAlfa.Leer', TParserConsulta.Analizar('')));
  Assert.IsFalse(LArchivos[0].Ruta.EndsWith('usabeta.pas') or LArchivos[1].Ruta.EndsWith('usabeta.pas'));
  TBuscador.Usos('clases.TBeta.Leer', TParserConsulta.Analizar(''), 1, LTotal);
  Assert.AreEqual(2, LTotal, 'con la unidad delante cuenta la clase, el penúltimo componente');
  Assert.AreEqual('TBeta', TBuscador.ClaseDeUso('clases.TBeta.Leer'));
  Assert.AreEqual('', TBuscador.ClaseDeUso('Leer'));
  TBuscador.Usos('TGamma.Leer', TParserConsulta.Analizar(''), 1, LTotal);
  Assert.AreEqual(0, LTotal, 'una clase que nadie nombra no da usos');
end;

procedure TTestsReferencias.ElBloqueDeUnProgramaTieneReferencias;
var
  LTotal: Integer;
  LArchivos: TArray<TArchivoEncontrado>;
begin
  // En la medida del 2026-11-30, find_usages perdía tres usos que solo estaban en MiGuguel.dpr.
  Escribir(TPath.Combine(FRaiz, 'r\prog.dpr'), 'program prog;' + sLineBreak + 'uses' + sLineBreak +
    '  u in ''u.pas'';' + sLineBreak + 'begin' + sLineBreak + '  // CalcularIva en un comentario' + sLineBreak +
    '  TAlfa.Create.CalcularIva(1);' + sLineBreak + 'end.');
  Escribir(TPath.Combine(FRaiz, 'r\u.pas'), FuenteEjemplo);
  Indexar(TRepositorioTrabajos.Crear(FConexion, 'r', TPath.Combine(FRaiz, 'r'), ['pas', 'dpr'], [], MegaByte));

  LArchivos := TBuscador.Usos('TAlfa.CalcularIva', TParserConsulta.Analizar('ext:dpr'), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'la llamada del bloque principal es un uso');
  Assert.AreEqual(1, Integer(Length(LArchivos[0].Lineas)), 'el comentario no cuenta');
  Assert.AreEqual(6, LArchivos[0].Lineas[0].Numero);
end;

procedure TTestsReferencias.UnProgramaIndexadoSinReferenciasSeCompletaUnaVez;
var
  LId: Integer;
  LTotal: Integer;
  LUltima: Int64;
begin
  Escribir(TPath.Combine(FRaiz, 's\prog.dpr'), 'program prog;' + sLineBreak + 'uses u;' + sLineBreak + 'begin' + sLineBreak +
    '  Arrancar;' + sLineBreak + 'end.');
  LId := TRepositorioTrabajos.Crear(FConexion, 's', TPath.Combine(FRaiz, 's'), ['dpr'], [], MegaByte);
  Indexar(LId);
  // Como un programa indexado antes del 2026-11-30: sin referencias, con sus dependencias.
  FConexion.ExecSQL('DELETE FROM referencias');
  Indexar(LId);
  TBuscador.Usos('Arrancar', TParserConsulta.Analizar(''), 1, LTotal);
  Assert.AreEqual(1, LTotal, 'la pasada siguiente completa las referencias del programa');
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM dependencias'), 'sin duplicar sus dependencias');
  LUltima := Contar('SELECT COALESCE(MAX(rowid), 0) FROM referencias');
  Indexar(LId);
  Assert.AreEqual(LUltima, Contar('SELECT COALESCE(MAX(rowid), 0) FROM referencias'), 'y no lo vuelve a leer');
end;

procedure TTestsReferencias.UnDprojNoTieneReferencias;
var
  LAnalisis: TResultadoAnalisis;
begin
  LAnalisis := FRegistro.Obtener('dproj').Analizar('<Project><ItemGroup><DCCReference Include="u.pas"/></ItemGroup></Project>');
  Assert.AreEqual(0, Integer(Length(LAnalisis.Referencias)), 'un .dproj con unidades es XML');
  LAnalisis := FRegistro.Obtener('dproj').Analizar('<Project><PropertyGroup><Config>Debug</Config></PropertyGroup></Project>');
  Assert.AreEqual(0, Integer(Length(LAnalisis.Referencias)), 'tampoco uno sin unidades: no se lee como Pascal');
  LAnalisis := FRegistro.Obtener('dpk').Analizar('package p;' + sLineBreak + 'contains' + sLineBreak + '  Alfa in ''alfa.pas'';' +
    sLineBreak + 'end.');
  Assert.IsTrue(Length(LAnalisis.Referencias) > 0, 'un paquete sí');
end;

procedure TTestsReferencias.ReindexarSinCambiosNoDuplicaLasDependenciasDeUnPrograma;
var
  LId: Integer;
  LAntes: Int64;
begin
  // Antes del 2026-11-30 un .dpr no tenía referencias: se tomaba por «indexado antes del esquema v5», se releía en
  // cada pasada y sus dependencias se guardaban otra vez sin borrar las anteriores. Ahora las tiene, y completar borra
  // antes las dependencias.
  Escribir(TPath.Combine(FRaiz, 'p\prog.dpr'), 'program prog;' + sLineBreak + 'uses' + sLineBreak +
    '  System.SysUtils,' + sLineBreak + '  u in ''u.pas'';' + sLineBreak + 'begin' + sLineBreak + 'end.');
  Escribir(TPath.Combine(FRaiz, 'p\u.pas'), FuenteEjemplo);
  LId := TRepositorioTrabajos.Crear(FConexion, 'p', TPath.Combine(FRaiz, 'p'), ['pas', 'dpr'], [], MegaByte);
  Indexar(LId);
  LAntes := Contar('SELECT COUNT(*) FROM dependencias d JOIN archivos a ON a.id = d.archivo_id WHERE a.extension = ''dpr''');
  Assert.IsTrue(LAntes >= 2, 'el programa guarda sus dependencias');
  Indexar(LId);
  Indexar(LId);
  Assert.AreEqual(LAntes, Contar('SELECT COUNT(*) FROM dependencias d JOIN archivos a ON a.id = d.archivo_id WHERE a.extension = ''dpr'''),
    'reindexar sin cambios deja las mismas dependencias');
end;

procedure TTestsReferencias.ReindexarSinCambiosNoVuelveALeerNada;
var
  LId: Integer;
  LMotor: TMotorIndexador;
  LEstadisticas: TEstadisticasIndexado;
  LUltimaDependencia, LUltimaReferencia: Int64;
begin
  Escribir(TPath.Combine(FRaiz, 'q\prog.dpr'), 'program prog;' + sLineBreak + 'uses u;' + sLineBreak + 'begin' + sLineBreak + 'end.');
  Escribir(TPath.Combine(FRaiz, 'q\u.pas'), FuenteEjemplo);
  LId := TRepositorioTrabajos.Crear(FConexion, 'q', TPath.Combine(FRaiz, 'q'), ['pas', 'dpr'], [], MegaByte);
  Indexar(LId);
  // Un archivo que se relee y se vuelve a guardar deja filas nuevas: el rowid máximo sube.
  LUltimaDependencia := Contar('SELECT COALESCE(MAX(rowid), 0) FROM dependencias');
  LUltimaReferencia := Contar('SELECT COALESCE(MAX(rowid), 0) FROM referencias');
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LEstadisticas := LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, LId));
  finally
    LMotor.Free;
  end;
  Assert.AreEqual(2, LEstadisticas.ArchivosSinCambios, 'los dos archivos, sin cambios');
  Assert.AreEqual(0, LEstadisticas.ArchivosNuevos + LEstadisticas.ArchivosModificados);
  Assert.AreEqual(LUltimaDependencia, Contar('SELECT COALESCE(MAX(rowid), 0) FROM dependencias'),
    'el .dpr no se relee: sin referencias es lo normal en un programa');
  Assert.AreEqual(LUltimaReferencia, Contar('SELECT COALESCE(MAX(rowid), 0) FROM referencias'));
  Assert.IsTrue(Contar('SELECT COUNT(*) FROM referencias') > 0, 'no se pierde nada de la primera pasada');
end;

procedure TTestsReferencias.UnFormularioBinarioSeIndexaPasadoATextoYNoSeRelee;
var
  LId: Integer;
  LEntrada: TStringStream;
  LSalida: TBytesStream;
  LMotor: TMotorIndexador;
  LEstadisticas: TEstadisticasIndexado;
begin
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'f'));
  LEntrada := TStringStream.Create('object Form1: TForm1'#13#10'  object Button1: TButton'#13#10 +
    '    OnClick = Button1Click'#13#10'  end'#13#10'end'#13#10, TEncoding.ASCII);
  LSalida := TBytesStream.Create;
  try
    ObjectTextToResource(LEntrada, LSalida);
    TFile.WriteAllBytes(TPath.Combine(FRaiz, 'f\Form1.dfm'), Copy(LSalida.Bytes, 0, LSalida.Size));
  finally
    LSalida.Free;
    LEntrada.Free;
  end;
  LId := TRepositorioTrabajos.Crear(FConexion, 'f', TPath.Combine(FRaiz, 'f'), ['dfm'], [], MegaByte);
  Indexar(LId);
  Assert.AreEqual(Int64(1), Contar('SELECT COUNT(*) FROM archivos WHERE codificacion_detectada = ''formulario-binario'''),
    'antes se quitaba del índice como binario');
  Assert.AreEqual(Int64(0), Contar('SELECT COUNT(*) FROM ignorados'));
  Assert.IsTrue(Contar('SELECT COUNT(*) FROM lineas_fts WHERE texto LIKE ''%Button1Click%''') > 0, 'su texto se busca');

  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LEstadisticas := LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, LId));
  finally
    LMotor.Free;
  end;
  Assert.AreEqual(1, LEstadisticas.ArchivosSinCambios, 'la segunda pasada no lo relee');
  Assert.AreEqual(0, LEstadisticas.ArchivosNuevos + LEstadisticas.ArchivosModificados);
end;

procedure TTestsReferencias.ReindexarCompletaLasReferenciasQueFaltan;
var
  LId: Integer;
  LAntes: Int64;
  LTotal: Integer;
begin
  Escribir(TPath.Combine(FRaiz, 'a\u.pas'), FuenteEjemplo);
  LId := Crear('a', TPath.Combine(FRaiz, 'a'));
  Indexar(LId);
  LAntes := ContarReferencias;
  Assert.IsTrue(LAntes > 0, 'el primer indexado guarda referencias');

  // Simula un archivo indexado antes del esquema v5: sin referencias y sin cambios en disco.
  FConexion.ExecSQL('DELETE FROM referencias');
  Assert.AreEqual(Int64(0), ContarReferencias);
  Indexar(LId);
  Assert.AreEqual(LAntes, ContarReferencias, 'reindexar sin cambios restaura las referencias');
  TBuscador.Usos('calculariva', TParserConsulta.Analizar(''), 1, LTotal);
  Assert.AreEqual(1, LTotal);
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsReferencias);

end.
