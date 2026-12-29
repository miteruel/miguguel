// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.Duplicados;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsDuplicados = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    procedure Escribir(const ARuta, AContenido: string);
    procedure Indexar(const ANombre: string);
    function IdDeFragmento(const ANombreArchivo, ASimbolo: string): Integer;
    procedure GuardarVector(AFragmentoId: Integer; const AVector: TArray<Single>);
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure NormalizarDejaNormaUno;
    [Test] procedure UnVectorNuloNoSeNormaliza;
    [Test] procedure DetectaCopiasExactasEntreArchivos;
    [Test] procedure LasRutinasCortasNoCuentan;
    [Test] procedure ElAmbitoLimitaLasCopias;
    [Test] procedure DetectaRutinasParecidasPorSusVectores;
    [Test] procedure ElUmbralDescartaLosMenosParecidos;
    [Test] procedure LasCopiasExactasNoSalenComoParecidas;
  end;

implementation

uses
  System.IOUtils,
  System.Math,
  System.SysUtils,
  Data.DB,
  FireDAC.Stan.Param,
  MiGuguel.Busqueda.Duplicados,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor;

const
  RutaDllRelativa = '..\sqlite3.dll';
  MegaByte = 1024 * 1024;
  Modelo = 'modelo-prueba';

  RutinaRepetida =
    'procedure Repetida;' + sLineBreak +
    'begin' + sLineBreak +
    '  Writeln(''esto se copia y se pega en varios sitios'');' + sLineBreak +
    'end;';

function Unidad(const ANombre, ARutinas: string): string;
begin
  Result := 'unit ' + ANombre + ';' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak +
    ARutinas + sLineBreak + 'end.';
end;

procedure TTestsDuplicados.Preparar;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-dup-' + TGUID.NewGuid.ToString);
  FRaiz := TPath.Combine(FCarpeta, 'raices');
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;
end;

procedure TTestsDuplicados.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsDuplicados.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

procedure TTestsDuplicados.Indexar(const ANombre: string);
var
  LMotor: TMotorIndexador;
  LId: Integer;
begin
  LId := TRepositorioTrabajos.Crear(FConexion, ANombre, TPath.Combine(FRaiz, ANombre), ['pas'], [], MegaByte);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, LId));
  finally
    LMotor.Free;
  end;
end;

function TTestsDuplicados.IdDeFragmento(const ANombreArchivo, ASimbolo: string): Integer;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT f.id FROM fragmentos f JOIN archivos a ON a.id = f.archivo_id ' +
      'JOIN simbolos s ON s.id = f.simbolo_id WHERE a.nombre = ? AND s.nombre = ?', [ANombreArchivo, ASimbolo]);
    Result := LConsulta.Fields[0].AsInteger;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
end;

procedure TTestsDuplicados.GuardarVector(AFragmentoId: Integer; const AVector: TArray<Single>);
var
  LComando: TFDCommand;
  LBytes: TBytes;
begin
  SetLength(LBytes, Length(AVector) * SizeOf(Single));
  Move(AVector[0], LBytes[0], Length(LBytes));
  LComando := TFDCommand.Create(nil);
  try
    LComando.Connection := FConexion;
    LComando.CommandText.Text := 'INSERT INTO embeddings (fragmento_id, modelo, indice, dimension, vector, fecha) ' +
      'VALUES (:f, :m, 0, :d, :v, ''2026-01-01'')';
    LComando.ParamByName('f').AsInteger := AFragmentoId;
    LComando.ParamByName('m').AsString := Modelo;
    LComando.ParamByName('d').AsInteger := Integer(Length(AVector));
    LComando.ParamByName('v').DataType := ftBlob;
    LComando.ParamByName('v').Value := LBytes;
    LComando.Execute;
  finally
    LComando.Free;
  end;
end;

procedure TTestsDuplicados.NormalizarDejaNormaUno;
var
  LVector: TArray<Single>;
begin
  LVector := TDuplicados.Normalizar([3, 4]);
  Assert.AreEqual(Single(0.6), LVector[0], 0.0001);
  Assert.AreEqual(Single(0.8), LVector[1], 0.0001);
  Assert.AreEqual(Single(1), TDuplicados.Producto(LVector, LVector), 0.0001);
end;

procedure TTestsDuplicados.UnVectorNuloNoSeNormaliza;
begin
  Assert.AreEqual(0, Integer(Length(TDuplicados.Normalizar([0, 0, 0]))));
end;

procedure TTestsDuplicados.DetectaCopiasExactasEntreArchivos;
var
  LGrupos: TArray<TGrupoExacto>;
begin
  Escribir(TPath.Combine(FRaiz, 'a\uno.pas'), Unidad('Uno', RutinaRepetida + sLineBreak + 'procedure SoloEnUno; begin Writeln(''unica de uno''); end;'));
  Escribir(TPath.Combine(FRaiz, 'a\dos.pas'), Unidad('Dos', RutinaRepetida));
  Indexar('a');

  LGrupos := TDuplicados.Exactos('', '', 40);
  Assert.AreEqual(1, Integer(Length(LGrupos)), 'un grupo de copias');
  Assert.AreEqual(2, Integer(Length(LGrupos[0].Fragmentos)));
  Assert.AreEqual('Repetida', LGrupos[0].Fragmentos[0].Simbolo);
  Assert.AreNotEqual(LGrupos[0].Fragmentos[0].ArchivoId, LGrupos[0].Fragmentos[1].ArchivoId, 'en archivos distintos');
end;

procedure TTestsDuplicados.LasRutinasCortasNoCuentan;
begin
  Escribir(TPath.Combine(FRaiz, 'a\uno.pas'), Unidad('Uno', RutinaRepetida));
  Escribir(TPath.Combine(FRaiz, 'a\dos.pas'), Unidad('Dos', RutinaRepetida));
  Indexar('a');
  Assert.AreEqual(1, Integer(Length(TDuplicados.Exactos('', '', 40))));
  Assert.AreEqual(0, Integer(Length(TDuplicados.Exactos('', '', 5000))), 'con un mínimo mayor que la rutina, nada');
end;

procedure TTestsDuplicados.ElAmbitoLimitaLasCopias;
begin
  Escribir(TPath.Combine(FRaiz, 'a\uno.pas'), Unidad('Uno', RutinaRepetida));
  Escribir(TPath.Combine(FRaiz, 'a\sub\dos.pas'), Unidad('Dos', RutinaRepetida));
  Indexar('a');
  Assert.AreEqual(1, Integer(Length(TDuplicados.Exactos('a', '', 40))));
  Assert.AreEqual(0, Integer(Length(TDuplicados.Exactos('otra', '', 40))), 'otra raíz');
  Assert.AreEqual(0, Integer(Length(TDuplicados.Exactos('', TPath.Combine(FRaiz, 'a\sub'), 40))),
    'dentro de la subcarpeta solo hay una copia');
end;

procedure TTestsDuplicados.DetectaRutinasParecidasPorSusVectores;
var
  LResultado: TResultadoParecidos;
begin
  Escribir(TPath.Combine(FRaiz, 'a\uno.pas'), Unidad('Uno', 'procedure Alfa; begin Writeln(''primera version de alfa, con un texto largo''); end;'));
  Escribir(TPath.Combine(FRaiz, 'a\dos.pas'), Unidad('Dos', 'procedure Beta; begin Writeln(''segunda version de beta, casi igual a alfa''); end;'));
  Escribir(TPath.Combine(FRaiz, 'a\tres.pas'), Unidad('Tres', 'procedure Gamma; begin Writeln(''algo completamente distinto en gamma''); end;'));
  Indexar('a');
  GuardarVector(IdDeFragmento('uno.pas', 'Alfa'), [1, 0, 0]);
  GuardarVector(IdDeFragmento('dos.pas', 'Beta'), [0.99, 0.1, 0]);
  GuardarVector(IdDeFragmento('tres.pas', 'Gamma'), [0, 1, 0]);

  LResultado := TDuplicados.Parecidos(Modelo, '', '', 0.95, 40);
  Assert.AreEqual(3, LResultado.Analizados);
  Assert.AreEqual(1, Integer(Length(LResultado.Pares)), 'solo Alfa y Beta se parecen');
  Assert.IsTrue(LResultado.Pares[0].Similitud > 0.99);
  // El orden dentro del par depende de qué archivo se indexó antes: se comprueba el conjunto.
  Assert.IsTrue(((LResultado.Pares[0].A.Simbolo = 'Alfa') and (LResultado.Pares[0].B.Simbolo = 'Beta')) or
    ((LResultado.Pares[0].A.Simbolo = 'Beta') and (LResultado.Pares[0].B.Simbolo = 'Alfa')));
  Assert.IsFalse(LResultado.Truncado);
end;

procedure TTestsDuplicados.ElUmbralDescartaLosMenosParecidos;
var
  LResultado: TResultadoParecidos;
begin
  Escribir(TPath.Combine(FRaiz, 'a\uno.pas'), Unidad('Uno', 'procedure Alfa; begin Writeln(''primera version de alfa, con un texto largo''); end;'));
  Escribir(TPath.Combine(FRaiz, 'a\dos.pas'), Unidad('Dos', 'procedure Beta; begin Writeln(''segunda version de beta, casi igual a alfa''); end;'));
  Indexar('a');
  GuardarVector(IdDeFragmento('uno.pas', 'Alfa'), [1, 0]);
  GuardarVector(IdDeFragmento('dos.pas', 'Beta'), [0.8, 0.6]);
  LResultado := TDuplicados.Parecidos(Modelo, '', '', 0.95, 40);
  Assert.AreEqual(0, Integer(Length(LResultado.Pares)), 'similitud 0,80 < 0,95');
  LResultado := TDuplicados.Parecidos(Modelo, '', '', 0.75, 40);
  Assert.AreEqual(1, Integer(Length(LResultado.Pares)), 'con un umbral más bajo sí');
  LResultado := TDuplicados.Parecidos('otro-modelo', '', '', 0.5, 40);
  Assert.AreEqual(0, LResultado.Analizados, 'los vectores son de otro modelo');
end;

procedure TTestsDuplicados.LasCopiasExactasNoSalenComoParecidas;
var
  LResultado: TResultadoParecidos;
begin
  Escribir(TPath.Combine(FRaiz, 'a\uno.pas'), Unidad('Uno', RutinaRepetida));
  Escribir(TPath.Combine(FRaiz, 'a\dos.pas'), Unidad('Dos', RutinaRepetida));
  Indexar('a');
  GuardarVector(IdDeFragmento('uno.pas', 'Repetida'), [1, 0]);
  GuardarVector(IdDeFragmento('dos.pas', 'Repetida'), [1, 0]);
  LResultado := TDuplicados.Parecidos(Modelo, '', '', 0.9, 40);
  Assert.AreEqual(2, LResultado.Analizados);
  Assert.AreEqual(0, Integer(Length(LResultado.Pares)), 'ya salen en «copias exactas»');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsDuplicados);

end.
