// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Proyecto;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsProyecto = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    function IdArchivo(const ANombre: string): Integer;
    procedure EscribirConBom(const ARuta, AContenido: string);
    function Crear(const ANombre, ARuta: string): Integer;
    procedure Indexar(AId: Integer);
    function PrepararProyecto: Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure CadaIndexacionGuardaUnaFotografia;
    [Test] procedure ElMapaDeCalorCuentaLosCambios;
    [Test] procedure ElImpactoDistingueCodigoYTests;
    [Test] procedure UnArchivoViejoSinUsosEsZombi;
    [Test] procedure LaDocumentacionTieneSusCapas;
    [Test] procedure MarkdownYTextoSeBuscanComoCualquierArchivo;
  end;

implementation

uses
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Busqueda.Proyecto,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Fotos,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsProyecto.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-pro-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsProyecto.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

function TTestsProyecto.IdArchivo(const ANombre: string): Integer;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT id FROM archivos WHERE nombre = ?', [ANombre]);
    Result := LConsulta.Fields[0].AsInteger;
  finally
    LConsulta.Free;
  end;
end;

procedure TTestsProyecto.EscribirConBom(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

function TTestsProyecto.Crear(const ANombre, ARuta: string): Integer;
begin
  Result := TRepositorioTrabajos.Crear(FConexion, ANombre, ARuta, ['pas'], [], 1024 * 1024);
end;

procedure TTestsProyecto.Indexar(AId: Integer);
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

function TTestsProyecto.PrepararProyecto: Integer;
var
  LRaiz: string;
begin
  LRaiz := TPath.Combine(FRaiz, 'proyecto');
  // uno: unidad con una rutina. dos: usa uno desde la interface. test: usa uno desde una carpeta tests\.
  EscribirConBom(TPath.Combine(LRaiz, 'uno.pas'), 'unit uno;' + sLineBreak + 'interface' + sLineBreak +
    'procedure Calcular;' + sLineBreak + 'implementation' + sLineBreak + 'procedure Calcular;' + sLineBreak +
    'begin end;' + sLineBreak + 'end.');
  EscribirConBom(TPath.Combine(LRaiz, 'dos.pas'), 'unit dos;' + sLineBreak + 'interface' + sLineBreak +
    'uses uno;' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  EscribirConBom(TPath.Combine(LRaiz, 'tests\t.pas'), 'unit t;' + sLineBreak + 'interface' + sLineBreak +
    'uses uno;' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Result := Crear('proyecto', LRaiz);
  Indexar(Result);
end;

procedure TTestsProyecto.CadaIndexacionGuardaUnaFotografia;
var
  LHistorial: TArray<TFoto>;
begin
  PrepararProyecto;
  LHistorial := TFotos.Historial(FConexion, TRepositorioTrabajos.Listar(FConexion)[0].Id);
  Assert.AreEqual(1, Integer(Length(LHistorial)), 'una indexación completa, una fotografía');
  Assert.AreEqual(3, LHistorial[0].Archivos, 'uno, dos y tests\t');
  Assert.AreEqual(3, LHistorial[0].Unidades, 'tres unidades');
  Assert.IsTrue(LHistorial[0].Rutinas >= 1, 'la rutina Calcular');
end;

procedure TTestsProyecto.ElMapaDeCalorCuentaLosCambios;
var
  LMapa: TArray<TCarpetaCalor>;
  LTotal, I: Integer;
begin
  PrepararProyecto;
  LMapa := TCalor.Mapa(1, 50);
  LTotal := 0;
  for I := 0 to Integer(High(LMapa)) do
    Inc(LTotal, LMapa[I].Cambios);
  Assert.AreEqual(3, LTotal, 'los tres archivos son nuevos en la primera indexación');
end;

procedure TTestsProyecto.ElImpactoDistingueCodigoYTests;
var
  LImpacto: TImpactoArchivo;
begin
  PrepararProyecto;
  LImpacto := TImpactoArchivos.Calcular(IdArchivo('uno.pas'));
  Assert.AreEqual(1, Integer(Length(LImpacto.Unidades)), 'uno define una unidad');
  Assert.AreEqual(1, Integer(Length(LImpacto.Usuarios)), 'dos.pas la usa');
  Assert.AreEqual(1, Integer(Length(LImpacto.UsuariosTests)), 't.pas, en tests\, la usa');
  Assert.IsTrue(ContainsText(LImpacto.UsuariosTests[0], 'tests'), 'la ruta del test está en tests\');
end;

procedure TTestsProyecto.UnArchivoViejoSinUsosEsZombi;
var
  LZombis: TArray<TZombi>;
  LSolo, LUno: Boolean;
  I: Integer;
  LId: Integer;
begin
  LId := PrepararProyecto;
  // solo.pas: nadie lo usa ni tiene tests. uno.pas sí lo usa t.pas, así que no es zombi aunque sea viejo.
  EscribirConBom(TPath.Combine(FRaiz, 'proyecto\solo.pas'), 'unit solo;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'procedure Huerfana;' + sLineBreak + 'begin end;' + sLineBreak + 'end.');
  Indexar(LId);
  FConexion.ExecSQL('UPDATE archivos SET fecha_modificacion = ''2020-01-01 00:00:00''');
  LZombis := TZombis.Lista(180, 50);
  LSolo := False;
  LUno := False;
  for I := 0 to Integer(High(LZombis)) do
  begin
    if ContainsText(LZombis[I].Ruta, 'solo.pas') then
    begin
      LSolo := True;
      Assert.IsTrue(LZombis[I].RutinasSinUsos >= 1, 'Huerfana no tiene llamadas');
    end;
    if ContainsText(LZombis[I].Ruta, 'uno.pas') then
      LUno := True;
  end;
  Assert.IsTrue(LSolo, 'solo.pas es zombi: viejo, sin tests y con rutina sin usos');
  Assert.IsFalse(LUno, 'uno.pas no es zombi: t.pas, en tests\, lo usa');
end;

procedure TTestsProyecto.LaDocumentacionTieneSusCapas;
var
  LTexto: string;
begin
  PrepararProyecto;
  LTexto := TDocumentacion.Markdown(TRepositorioTrabajos.Listar(FConexion)[0].Id);
  Assert.IsTrue(ContainsText(LTexto, '# Arquitectura de proyecto'), 'título con el nombre del trabajo');
  Assert.IsTrue(ContainsText(LTexto, '### uno'), 'cada unidad tiene su sección');
  Assert.IsTrue(ContainsText(LTexto, '## Otras'), 'las unidades sin capa van en Otras');
end;

procedure TTestsProyecto.MarkdownYTextoSeBuscanComoCualquierArchivo;
var
  LRaiz: string;
  LId: Integer;
  LTotal: Integer;
  LResultados: TArray<TArchivoEncontrado>;
begin
  LRaiz := TPath.Combine(FRaiz, 'docs');
  EscribirConBom(TPath.Combine(LRaiz, 'manual.md'), '# Manual' + sLineBreak + 'El presupuesto anual se revisa en marzo.' + sLineBreak);
  EscribirConBom(TPath.Combine(LRaiz, 'notas.txt'), 'Reunión: el presupuesto del equipo.' + sLineBreak);
  EscribirConBom(TPath.Combine(LRaiz, 'ignorado.log'), 'presupuesto' + sLineBreak);
  LId := TRepositorioTrabajos.Crear(FConexion, 'docs', LRaiz, ['md', 'txt'], [], 1024 * 1024);
  Indexar(LId);
  LResultados := TBuscador.Contenido(TParserConsulta.Analizar('presupuesto'), 1, LTotal);
  Assert.AreEqual(2, LTotal, 'el .md y el .txt, pero no el .log: su extensión no está en el trabajo');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsProyecto);

end.
