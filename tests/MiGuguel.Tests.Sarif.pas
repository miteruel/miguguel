// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Sarif;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsSarif = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    FId: Integer;
    function Sarif(const AResultados: string): string;
    function Vigentes(ATrabajo: Integer): Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;
    [Test] procedure TraduceNivelesReglasYHerramientas;
    [Test] procedure ResuelveLasUrisDeArchivo;
    [Test] procedure SoloAceptaNombresDeLaCarpetaDeEntrega;
    [Test] procedure ImportaSoloLoDelIndiceYDesdeElNivelPedido;
    [Test] procedure UnaImportacionNuevaCierraLoQueYaNoSale;
    [Test] procedure UnTextoQueNoEsSarifSeRechaza;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Sarif,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Hallazgos,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';

procedure TTestsSarif.Preparar;
var
  LId: Integer;
  LMotor: TMotorIndexador;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-sarif-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'p');
  TDirectory.CreateDirectory(TPath.Combine(FRaiz, 'src'));
  TFile.WriteAllText(TPath.Combine(FRaiz, 'src\u.pas'), 'unit u;' + sLineBreak + 'interface' + sLineBreak +
    'implementation' + sLineBreak + 'procedure Hacer; begin end;' + sLineBreak + 'procedure Otra; begin end;' + sLineBreak +
    'end.', TEncoding.UTF8);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
  LId := TRepositorioTrabajos.Crear(FConexion, 'p', FRaiz, ['pas'], [], 1048576);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, LId));
  finally
    LMotor.Free;
  end;
  FId := LId;
end;

procedure TTestsSarif.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

/// <summary>Un SARIF como el de Atlas: rutas relativas a %SRCROOT% (la raíz del proyecto) y una regla con nivel por defecto.</summary>
function TTestsSarif.Sarif(const AResultados: string): string;
begin
  Result := '{"version": "2.1.0", "runs": [{"tool": {"driver": {"name": "Atlas", "version": "2.1.0", "rules": [' +
    '{"id": "r-err", "shortDescription": {"text": "Regla grave"}, "defaultConfiguration": {"level": "error"}}]}}, ' +
    '"originalUriBaseIds": {"%SRCROOT%": {"uri": "file:///' + FRaiz.Replace('\', '/').Replace(' ', '%20') + '/"}}, ' +
    '"results": [' + AResultados + ']}]}';
end;

function TTestsSarif.Vigentes(ATrabajo: Integer): Integer;
var
  LFiltro: TFiltroHallazgos;
begin
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := ATrabajo;
  LFiltro.Familia := 'sarif:atlas';
  LFiltro.SoloVigentes := True;
  LFiltro.Limite := 100;
  Result := Integer(Length(THallazgos.Listar(LFiltro)));
end;

const
  // Sin nivel: manda el de la regla (error). Línea 4 de u.pas.
  ResultadoGrave = '{"ruleId": "r-err", "message": {"text": "Algo grave"}, "locations": [{"physicalLocation": ' +
    '{"artifactLocation": {"uri": "src/u.pas", "uriBaseId": "%SRCROOT%"}, "region": {"startLine": 4}}}], ' +
    '"properties": {"confidence": "high"}}';
  ResultadoNota = '{"ruleId": "estilo", "level": "note", "message": {"text": "Cosa de estilo"}, "locations": [' +
    '{"physicalLocation": {"artifactLocation": {"uri": "src/u.pas", "uriBaseId": "%SRCROOT%"}, "region": {"startLine": 5}}}]}';
  ResultadoFuera = '{"ruleId": "r-err", "level": "warning", "message": {"text": "En otro"}, "locations": [' +
    '{"physicalLocation": {"artifactLocation": {"uri": "src/otro.pas", "uriBaseId": "%SRCROOT%"}, "region": {"startLine": 1}}}]}';

procedure TTestsSarif.TraduceNivelesReglasYHerramientas;
begin
  Assert.AreEqual('sarif:staticcodeanalyser', TImportadorSarif.FamiliaDe('StaticCodeAnalyser'));
  Assert.AreEqual('sarif:atlas', TImportadorSarif.FamiliaDe(' Atlas '));
  Assert.AreEqual('sarif:desconocida', TImportadorSarif.FamiliaDe(''));
  Assert.AreEqual('missing_begin_end', TImportadorSarif.TipoDe('missing-begin-end'));
  Assert.AreEqual('sca001', TImportadorSarif.TipoDe('SCA001'));
  Assert.AreEqual('sin_regla', TImportadorSarif.TipoDe('--'));
  Assert.AreEqual('grave', TImportadorSarif.SeveridadDe('error'));
  Assert.AreEqual('aviso', TImportadorSarif.SeveridadDe('warning'));
  Assert.AreEqual('info', TImportadorSarif.SeveridadDe('note'));
  Assert.AreEqual(-1, TImportadorSarif.RangoNivel('fatal'));
  Assert.IsTrue(THallazgos.FamiliaValida('sarif:atlas'));
  Assert.IsTrue(THallazgos.FamiliaValida('estatico'));
  Assert.IsFalse(THallazgos.FamiliaValida('sarif:'), 'sin herramienta');
  Assert.IsFalse(THallazgos.FamiliaValida('sarif:a b'), 'con espacio');
  Assert.IsFalse(THallazgos.FamiliaValida('otra'));
end;

procedure TTestsSarif.ResuelveLasUrisDeArchivo;
begin
  Assert.AreEqual('E:\x\a b.pas', TImportadorSarif.RutaDeUri('file:///E:/x/a%20b.pas', ''), 'absoluta, como la de StaticCodeAnalyser');
  Assert.AreEqual('C:\p\src\u.pas', TImportadorSarif.RutaDeUri('src/u.pas', 'C:\p'), 'relativa a su base');
  Assert.AreEqual('C:\p\u.pas', TImportadorSarif.RutaDeUri('src/../u.pas', 'C:\p'), 'los .. se resuelven');
  Assert.AreEqual('', TImportadorSarif.RutaDeUri('src/u.pas', ''), 'relativa sin base');
  Assert.AreEqual('', TImportadorSarif.RutaDeUri('https://ejemplo.com/u.pas', 'C:\p'), 'no es un archivo local');
end;

procedure TTestsSarif.SoloAceptaNombresDeLaCarpetaDeEntrega;
var
  LRuta, LError: string;
begin
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'a.sarif'), '{}');
  TFile.WriteAllText(TPath.Combine(FCarpeta, 'b.txt'), '{}');
  Assert.IsTrue(TImportadorSarif.RutaDeNombre(FCarpeta, 'a.sarif', LRuta, LError), LError);
  Assert.AreEqual(TPath.Combine(FCarpeta, 'a.sarif'), LRuta);
  Assert.IsFalse(TImportadorSarif.RutaDeNombre(FCarpeta, '..\a.sarif', LRuta, LError), 'nada de carpetas');
  Assert.IsFalse(TImportadorSarif.RutaDeNombre(FCarpeta, 'C:\a.sarif', LRuta, LError), 'nada de rutas');
  Assert.IsFalse(TImportadorSarif.RutaDeNombre(FCarpeta, 'b.txt', LRuta, LError), 'solo .sarif o .json');
  Assert.IsFalse(TImportadorSarif.RutaDeNombre(FCarpeta, 'c.sarif', LRuta, LError), 'no existe');
  Assert.AreEqual(1, Integer(Length(TImportadorSarif.ArchivosDe(FCarpeta))), 'solo a.sarif');
end;

procedure TTestsSarif.ImportaSoloLoDelIndiceYDesdeElNivelPedido;
var
  LResumen: TResumenSarif;
  LFiltro: TFiltroHallazgos;
  LLista: TArray<THallazgoRegistro>;
  LId: Integer;
begin
  LId := FId;
  LResumen := TImportadorSarif.Importar(LId, FRaiz, Sarif(ResultadoGrave + ',' + ResultadoNota + ',' + ResultadoFuera),
    TImportadorSarif.NivelPorDefecto, False);
  Assert.AreEqual(3, LResumen.Resultados);
  Assert.AreEqual(1, LResumen.Hallazgos, 'solo el grave: la nota queda por debajo y el otro no está en el índice');
  Assert.AreEqual(1, LResumen.PorDebajo);
  Assert.AreEqual(1, LResumen.FueraDelIndice);
  Assert.AreEqual(1, LResumen.Graves);
  Assert.AreEqual('Atlas 2.1.0', LResumen.Herramientas);
  Assert.AreEqual('sarif:atlas', LResumen.Familias);
  Assert.IsFalse(LResumen.Guardado);
  Assert.AreEqual(0, Vigentes(LId), 'la vista previa no escribe');

  LResumen := TImportadorSarif.Importar(LId, FRaiz, Sarif(ResultadoGrave + ',' + ResultadoNota + ',' + ResultadoFuera),
    'note', True);
  Assert.AreEqual(2, LResumen.Hallazgos, 'con note entra también la nota');
  LFiltro := Default(TFiltroHallazgos);
  LFiltro.TrabajoId := LId;
  LFiltro.Familia := 'sarif:atlas';
  LFiltro.Severidad := 'grave';
  LFiltro.Limite := 10;
  LLista := THallazgos.Listar(LFiltro);
  Assert.AreEqual(1, Integer(Length(LLista)));
  Assert.AreEqual('r_err', LLista[0].Tipo);
  Assert.AreEqual('alta', LLista[0].Confianza, 'properties.confidence');
  Assert.AreEqual(4, LLista[0].Linea);
  Assert.AreEqual('procedure Hacer; begin end;', LLista[0].Cita, 'la cita es la línea del disco');
  Assert.AreEqual('Algo grave', LLista[0].Texto);
end;

procedure TTestsSarif.UnaImportacionNuevaCierraLoQueYaNoSale;
var
  LResumen: TResumenSarif;
  LId: Integer;
begin
  LId := FId;
  TImportadorSarif.Importar(LId, FRaiz, Sarif(ResultadoGrave + ',' + ResultadoNota), 'note', True);
  Assert.AreEqual(2, Vigentes(LId));
  TImportadorSarif.Importar(LId, FRaiz, Sarif(ResultadoGrave), 'note', True);
  Assert.AreEqual(1, Vigentes(LId), 'la nota ya no sale');
  LResumen := TImportadorSarif.Importar(LId, FRaiz, Sarif(''), 'note', True);
  Assert.AreEqual(1, LResumen.Cerrados, 'u.pas ya no tiene nada de esta herramienta');
  Assert.AreEqual(0, Vigentes(LId));
end;

procedure TTestsSarif.UnTextoQueNoEsSarifSeRechaza;
begin
  Assert.WillRaise(
    procedure
    begin
      TImportadorSarif.Importar(1, FRaiz, '{"version": "2.1.0"}', 'warning', False);
    end, EArgumentException);
  Assert.WillRaise(
    procedure
    begin
      TImportadorSarif.Importar(1, FRaiz, 'no es json', 'warning', False);
    end, EArgumentException);
  Assert.WillRaise(
    procedure
    begin
      TImportadorSarif.Importar(1, FRaiz, Sarif(''), 'fatal', False);
    end, EArgumentException, 'nivel desconocido');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsSarif);

end.
