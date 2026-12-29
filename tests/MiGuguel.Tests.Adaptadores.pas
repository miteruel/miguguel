// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Adaptadores;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsAdaptadores = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure EscribirTexto(const ARuta, AContenido: string);
    procedure EscribirZip(const ARuta: string; const ANombres: array of string; const AContenidos: array of TBytes);
    function Crear(const ANombre, ARuta: string; const AExtensiones: array of string): Integer;
    procedure Indexar(AId: Integer);
    function Encontrados(const APalabra: string): Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure CsvSeBusca;
    [Test] procedure DocxSeBuscaConEntidadesXml;
    [Test] procedure XlsxSeBuscaConCadenasCompartidasYNumeros;
    [Test] procedure ZipListaEntradasYBuscaSuTexto;
    [Test] procedure ZipBombaSeRechaza;
    [Test] procedure SqliteDeTercerosSeBusca;
    [Test] procedure SqliteDeTercerosEnteroGrandeEntero;
    [Test] procedure ElIndiceDeMiGuguelNoSeIndexa;
  end;

implementation

uses
  System.Classes,
  System.IOUtils,
  System.Zip,
  MiGuguel.Adaptadores.Interfaz,
  MiGuguel.Adaptadores.Sqlite,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsAdaptadores.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-ada-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsAdaptadores.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsAdaptadores.EscribirTexto(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

procedure TTestsAdaptadores.EscribirZip(const ARuta: string; const ANombres: array of string;
  const AContenidos: array of TBytes);
var
  LZip: TZipFile;
  I: Integer;
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  LZip := TZipFile.Create;
  try
    LZip.Open(ARuta, zmWrite);
    for I := 0 to Integer(High(ANombres)) do
      LZip.Add(AContenidos[I], ANombres[I]);
    LZip.Close;
  finally
    LZip.Free;
  end;
end;

function TTestsAdaptadores.Crear(const ANombre, ARuta: string; const AExtensiones: array of string): Integer;
var
  LExtensiones: TArray<string>;
  I: Integer;
begin
  SetLength(LExtensiones, Length(AExtensiones));
  for I := 0 to Integer(High(AExtensiones)) do
    LExtensiones[I] := AExtensiones[I];
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, ARuta, LExtensiones, [], 1024 * 1024);
end;

procedure TTestsAdaptadores.Indexar(AId: Integer);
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

function TTestsAdaptadores.Encontrados(const APalabra: string): Integer;
var
  LTotal: Integer;
begin
  TBuscador.Contenido(TParserConsulta.Analizar(APalabra), 1, LTotal);
  Result := LTotal;
end;

procedure TTestsAdaptadores.CsvSeBusca;
begin
  EscribirTexto(TPath.Combine(FRaiz, 'csv\clientes.csv'), 'nombre;ciudad' + sLineBreak + 'Maria;Valencia' + sLineBreak);
  Indexar(Crear('csv', TPath.Combine(FRaiz, 'csv'), ['csv']));
  Assert.AreEqual(1, Encontrados('valencia'), 'una fila del CSV');
end;

procedure TTestsAdaptadores.DocxSeBuscaConEntidadesXml;
var
  LXml: string;
begin
  LXml := '<?xml version="1.0"?><w:document xmlns:w="x"><w:body>' +
    '<w:p><w:r><w:t>Presupuesto anual</w:t></w:r></w:p>' +
    '<w:p><w:r><w:t xml:space="preserve">Ventas &amp; compras</w:t></w:r></w:p>' +
    '</w:body></w:document>';
  EscribirZip(TPath.Combine(FRaiz, 'docx\informe.docx'), ['word/document.xml'], [TEncoding.UTF8.GetBytes(LXml)]);
  Indexar(Crear('docx', TPath.Combine(FRaiz, 'docx'), ['docx']));
  Assert.AreEqual(1, Encontrados('presupuesto'), 'el párrafo del DOCX');
  Assert.AreEqual(1, Encontrados('ventas'), 'el texto con &amp; se decodifica');
end;

procedure TTestsAdaptadores.XlsxSeBuscaConCadenasCompartidasYNumeros;
var
  LLibro, LRelaciones, LCadenas, LHoja: string;
begin
  LLibro := '<workbook><sheets><sheet name="Ventas" sheetId="1" r:id="rId1"/></sheets></workbook>';
  LRelaciones := '<Relationships><Relationship Id="rId1" Target="worksheets/sheet1.xml"/></Relationships>';
  LCadenas := '<sst><si><t>Factura 2024</t></si></sst>';
  LHoja := '<worksheet><sheetData><row r="1">' +
    '<c r="A1" t="s"><v>0</v></c><c r="B1"><v>1500</v></c>' +
    '</row></sheetData></worksheet>';
  EscribirZip(TPath.Combine(FRaiz, 'xlsx\libro.xlsx'),
    ['xl/workbook.xml', 'xl/_rels/workbook.xml.rels', 'xl/sharedStrings.xml', 'xl/worksheets/sheet1.xml'],
    [TEncoding.UTF8.GetBytes(LLibro), TEncoding.UTF8.GetBytes(LRelaciones), TEncoding.UTF8.GetBytes(LCadenas),
     TEncoding.UTF8.GetBytes(LHoja)]);
  Indexar(Crear('xlsx', TPath.Combine(FRaiz, 'xlsx'), ['xlsx']));
  Assert.AreEqual(1, Encontrados('factura'), 'cadena compartida');
  Assert.AreEqual(1, Encontrados('1500'), 'número de una celda');
end;

procedure TTestsAdaptadores.ZipListaEntradasYBuscaSuTexto;
var
  LBinario: TBytes;
  I: Integer;
begin
  SetLength(LBinario, 256);
  for I := 0 to 255 do
    LBinario[I] := Byte(I);
  EscribirZip(TPath.Combine(FRaiz, 'zip\paquete.zip'), ['notas.txt', 'datos.bin'],
    [TEncoding.UTF8.GetBytes('revisión de auditoria' + sLineBreak), LBinario]);
  Indexar(Crear('zip', TPath.Combine(FRaiz, 'zip'), ['zip']));
  Assert.AreEqual(1, Encontrados('auditoria'), 'el texto del .txt dentro del ZIP');
  Assert.AreEqual(1, Encontrados('datos.bin'), 'el nombre de la entrada binaria aparece en el listado');
end;

procedure TTestsAdaptadores.ZipBombaSeRechaza;
var
  LRuta: string;
  LCeros: TBytes;
begin
  SetLength(LCeros, 21 * 1024 * 1024);
  LRuta := TPath.Combine(FRaiz, 'bomba\bomba.zip');
  EscribirZip(LRuta, ['relleno.bin'], [LCeros]);
  Indexar(Crear('bomba', TPath.Combine(FRaiz, 'bomba'), ['zip']));
  Assert.AreEqual(0, Encontrados('relleno.bin'), 'un ZIP con una entrada de 21 MB no se indexa');
end;

procedure TTestsAdaptadores.SqliteDeTercerosSeBusca;
var
  LConexion: TFDConnection;
  LRuta: string;
begin
  LRuta := TPath.Combine(FRaiz, 'bd\terceros.db');
  TDirectory.CreateDirectory(TPath.GetDirectoryName(LRuta));
  LConexion := TFDConnection.Create(nil);
  try
    LConexion.DriverName := 'SQLite';
    LConexion.LoginPrompt := False;
    LConexion.Params.Database := LRuta;
    LConexion.Connected := True;
    LConexion.ExecSQL('CREATE TABLE clientes (nombre TEXT, ciudad TEXT)');
    LConexion.ExecSQL('INSERT INTO clientes VALUES (''Luis Abad'', ''Sevilla'')');
    LConexion.Connected := False;
  finally
    LConexion.Free;
  end;
  Indexar(Crear('bd', TPath.Combine(FRaiz, 'bd'), ['db']));
  Assert.AreEqual(1, Encontrados('sevilla'), 'la fila de la tabla externa');
end;

procedure TTestsAdaptadores.SqliteDeTercerosEnteroGrandeEntero;
var
  LConexion: TFDConnection;
  LRuta: string;
  LAdaptador: IAdaptadorFormato;
  LFragmentos: TArray<TFragmentoExtraido>;
  LFragmento: TFragmentoExtraido;
  LFila: string;
begin
  // FireDAC lee una columna INTEGER de SQLite en 32 bits: 3000000000 llegaba como -1294967296 al texto indexado.
  LRuta := TPath.Combine(FRaiz, 'bd\grandes.db');
  TDirectory.CreateDirectory(TPath.GetDirectoryName(LRuta));
  LConexion := TFDConnection.Create(nil);
  try
    LConexion.DriverName := 'SQLite';
    LConexion.LoginPrompt := False;
    LConexion.Params.Database := LRuta;
    LConexion.Connected := True;
    LConexion.ExecSQL('CREATE TABLE archivos (nombre TEXT, tamano INTEGER)');
    LConexion.ExecSQL('INSERT INTO archivos VALUES (''copia.vhdx'', 3000000000)');
    LConexion.Connected := False;
  finally
    LConexion.Free;
  end;
  LAdaptador := TAdaptadorSqlite.Create;
  LFragmentos := LAdaptador.Extraer(LRuta);
  LFila := '';
  for LFragmento in LFragmentos do
    if LFragmento.Ubicacion = 'tabla archivos fila 1' then
      LFila := LFragmento.Texto;
  Assert.AreEqual('nombre=copia.vhdx | tamano=3000000000', LFila);
end;

procedure TTestsAdaptadores.ElIndiceDeMiGuguelNoSeIndexa;
var
  LConexion: TFDConnection;
  LRuta: string;
begin
  LRuta := TPath.Combine(FRaiz, 'propio\miguguel.db');
  TDirectory.CreateDirectory(TPath.GetDirectoryName(LRuta));
  LConexion := TFDConnection.Create(nil);
  try
    LConexion.DriverName := 'SQLite';
    LConexion.LoginPrompt := False;
    LConexion.Params.Database := LRuta;
    LConexion.Connected := True;
    LConexion.ExecSQL('CREATE TABLE secretos (valor TEXT)');
    LConexion.ExecSQL('INSERT INTO secretos VALUES (''clave interna'')');
    LConexion.Connected := False;
  finally
    LConexion.Free;
  end;
  Indexar(Crear('propio', TPath.Combine(FRaiz, 'propio'), ['db']));
  Assert.AreEqual(0, Encontrados('clave'), 'miguguel.db no se indexa aunque esté en el trabajo');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsAdaptadores);

end.
