// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Tests.SumaUnidades;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  MiGuguel.Parsers.Registro;

type
  [TestFixture]
  TTestsSumaUnidades = class
  strict private
    FCarpeta: string;
    FRaiz: string;
    FConexion: TFDConnection;
    FRegistro: TRegistroAnalizadores;
    FTrabajoId: Integer;
    procedure Escribir(const ARuta, AContenido: string);
    function Ruta(const ARelativa: string): string;
    function IdDe(const ANombreArchivo: string): Integer;
  public
    [Setup] procedure Preparar;
    [TearDown] procedure Limpiar;

    [Test] procedure UnGrupoSinChoquesSePuedeJuntar;
    [Test] procedure UnNombreRepetidoEnDosUnidadesEsUnaColision;
    [Test] procedure UnUsoCircularEsUnCiclo;
    [Test] procedure UnDependienteQueVeDosVersionesEsAmbiguo;
    [Test] procedure UnaSolaUnidadNoSeValora;
    [Test] procedure LosNombresSeResuelvenSinMayusculasYSinRepetir;
    [Test] procedure UnidadesConLosMismosUsosSeAgrupan;
    [Test] procedure FusionaSinChoquesYDejaLasOriginales;
    [Test] procedure NoFusionaConNombreUsadoNombreMalOChoques;
  end;

implementation

uses
  System.IOUtils,
  System.SysUtils,
  System.StrUtils,
  MiGuguel.Busqueda.FusionUnidades,
  MiGuguel.Busqueda.MismosUsos,
  MiGuguel.Busqueda.SumaUnidades,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Migraciones,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Motor,
  MiGuguel.Nucleo.Rutas;

const
  RutaDllRelativa = '..\sqlite3.dll';

function TieneProblema(const AValoracion: TValoracionSuma; const ATipo: string): Boolean;
var
  LProblema: TProblemaSuma;
begin
  Result := False;
  for LProblema in AValoracion.Problemas do
    if LProblema.Tipo = ATipo then
      Exit(True);
end;

procedure TTestsSumaUnidades.Escribir(const ARuta, AContenido: string);
begin
  TDirectory.CreateDirectory(TPath.GetDirectoryName(ARuta));
  TFile.WriteAllText(ARuta, AContenido, TEncoding.UTF8);
end;

function TTestsSumaUnidades.Ruta(const ARelativa: string): string;
begin
  Result := TPath.Combine(FRaiz, ARelativa);
end;

function TTestsSumaUnidades.IdDe(const ANombreArchivo: string): Integer;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := FConexion;
    LConsulta.Open('SELECT id FROM archivos WHERE trabajo_id = ? AND nombre = ?', [FTrabajoId, ANombreArchivo]);
    Result := LConsulta.Fields[0].AsInteger;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
end;

procedure TTestsSumaUnidades.Preparar;
var
  LMotor: TMotorIndexador;
begin
  FCarpeta := TPath.Combine(TPath.GetTempPath, 'miguguel-suma-' + TGUID.NewGuid.ToString);
  FRaiz := TRutas.Normalizar(TPath.Combine(FCarpeta, 'raiz'));
  TDirectory.CreateDirectory(FRaiz);
  TFabricaConexiones.Inicializar(
    TPath.GetFullPath(TPath.Combine(ExtractFilePath(ParamStr(0)), RutaDllRelativa)), TPath.Combine(FCarpeta, 'indice.db'));
  FConexion := TFabricaConexiones.Conexion;
  TMigraciones.Aplicar(FConexion);
  FRegistro := CrearRegistroPorDefecto;

  // Sin choques: P1 y P2 declaran nombres distintos.
  Escribir(Ruta('src\P1.pas'), 'unit P1;' + sLineBreak + 'interface' + sLineBreak + 'procedure UnoP1;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure UnoP1;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Escribir(Ruta('src\P2.pas'), 'unit P2;' + sLineBreak + 'interface' + sLineBreak + 'procedure UnoP2;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure UnoP2;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  // Colisión: C1 y C2 declaran Comun.
  Escribir(Ruta('src\C1.pas'), 'unit C1;' + sLineBreak + 'interface' + sLineBreak + 'procedure Comun;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure Comun;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Escribir(Ruta('src\C2.pas'), 'unit C2;' + sLineBreak + 'interface' + sLineBreak + 'procedure Comun;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure Comun;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  // Ciclo: M1 usa Y1, y Y1 usa M2 (del grupo).
  Escribir(Ruta('src\M1.pas'), 'unit M1;' + sLineBreak + 'interface' + sLineBreak + 'uses Y1;' + sLineBreak +
    'implementation' + sLineBreak + 'end.');
  Escribir(Ruta('src\Y1.pas'), 'unit Y1;' + sLineBreak + 'interface' + sLineBreak + 'uses M2;' + sLineBreak +
    'implementation' + sLineBreak + 'end.');
  Escribir(Ruta('src\M2.pas'), 'unit M2;' + sLineBreak + 'interface' + sLineBreak + 'procedure DosM2;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure DosM2;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  // Ambigüedad: G1 declara Cosa; Ext también; X usa a G1 y a Ext.
  Escribir(Ruta('src\G1.pas'), 'unit G1;' + sLineBreak + 'interface' + sLineBreak + 'procedure Cosa;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure Cosa;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Escribir(Ruta('src\G2.pas'), 'unit G2;' + sLineBreak + 'interface' + sLineBreak + 'procedure OtraG2;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure OtraG2;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Escribir(Ruta('src\Ext.pas'), 'unit Ext;' + sLineBreak + 'interface' + sLineBreak + 'procedure Cosa;' + sLineBreak +
    'implementation' + sLineBreak + 'procedure Cosa;' + sLineBreak + 'begin' + sLineBreak + 'end;' + sLineBreak + 'end.');
  Escribir(Ruta('src\X.pas'), 'unit X;' + sLineBreak + 'interface' + sLineBreak + 'uses G1, Ext;' + sLineBreak +
    'implementation' + sLineBreak + 'end.');

  // Q1 y Q2 usan lo mismo (C1 y C2); Q3 usa solo C1; Q0 no usa nada.
  Escribir(Ruta('src\Q1.pas'), 'unit Q1;' + sLineBreak + 'interface' + sLineBreak + 'uses C1, C2;' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Escribir(Ruta('src\Q2.pas'), 'unit Q2;' + sLineBreak + 'interface' + sLineBreak + 'uses C1, C2;' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Escribir(Ruta('src\Q3.pas'), 'unit Q3;' + sLineBreak + 'interface' + sLineBreak + 'uses C1;' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  Escribir(Ruta('src\Q0.pas'), 'unit Q0;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.');
  FTrabajoId := TRepositorioTrabajos.Crear(FConexion, 'suma', FRaiz, ['pas'], [], 1024 * 1024);
  LMotor := TMotorIndexador.Create(FConexion, FRegistro);
  try
    LMotor.Indexar(TRepositorioTrabajos.Obtener(FConexion, FTrabajoId));
  finally
    LMotor.Free;
  end;
end;

procedure TTestsSumaUnidades.Limpiar;
begin
  FreeAndNil(FRegistro);
  FConexion := nil;
  TFabricaConexiones.Liberar;
  if TDirectory.Exists(FCarpeta) then
    TDirectory.Delete(FCarpeta, True);
end;

procedure TTestsSumaUnidades.UnGrupoSinChoquesSePuedeJuntar;
var
  LValoracion: TValoracionSuma;
begin
  LValoracion := TSumaUnidades.Valorar(TArray<Integer>.Create(IdDe('P1.pas'), IdDe('P2.pas')));
  Assert.IsTrue(LValoracion.Puede, 'sin nombres repetidos ni usos circulares');
  Assert.AreEqual(2, Integer(Length(LValoracion.Unidades)));
  Assert.AreEqual(0, Integer(Length(LValoracion.Dependientes)));
end;

procedure TTestsSumaUnidades.UnNombreRepetidoEnDosUnidadesEsUnaColision;
var
  LValoracion: TValoracionSuma;
begin
  LValoracion := TSumaUnidades.Valorar(TArray<Integer>.Create(IdDe('C1.pas'), IdDe('C2.pas')));
  Assert.IsFalse(LValoracion.Puede);
  Assert.IsTrue(TieneProblema(LValoracion, 'colision'), 'Comun se declara en las dos');
end;

procedure TTestsSumaUnidades.UnUsoCircularEsUnCiclo;
var
  LValoracion: TValoracionSuma;
begin
  LValoracion := TSumaUnidades.Valorar(TArray<Integer>.Create(IdDe('M1.pas'), IdDe('M2.pas')));
  Assert.IsFalse(LValoracion.Puede);
  Assert.IsTrue(TieneProblema(LValoracion, 'ciclo'), 'M1 usa a Y1, que usa a M2');
end;

procedure TTestsSumaUnidades.UnDependienteQueVeDosVersionesEsAmbiguo;
var
  LValoracion: TValoracionSuma;
begin
  LValoracion := TSumaUnidades.Valorar(TArray<Integer>.Create(IdDe('G1.pas'), IdDe('G2.pas')));
  Assert.IsFalse(LValoracion.Puede);
  Assert.IsTrue(TieneProblema(LValoracion, 'ambiguo'), 'X usa G1 y Ext, y los dos declaran Cosa');
  Assert.AreEqual(1, Integer(Length(LValoracion.Dependientes)), 'X tendría que cambiar su uses');
  Assert.IsTrue(ContainsText(LValoracion.Dependientes[0], 'X.pas'), LValoracion.Dependientes[0]);
end;

procedure TTestsSumaUnidades.UnaSolaUnidadNoSeValora;
var
  LValoracion: TValoracionSuma;
begin
  LValoracion := TSumaUnidades.Valorar(TArray<Integer>.Create(IdDe('P1.pas')));
  Assert.IsFalse(LValoracion.Puede);
  Assert.IsTrue(TieneProblema(LValoracion, 'entrada'), 'hacen falta al menos dos');
end;

procedure TTestsSumaUnidades.LosNombresSeResuelvenSinMayusculasYSinRepetir;
var
  LNoEncontradas: TArray<string>;
  LIds: TArray<Integer>;
begin
  LIds := TSumaUnidades.IdsDeNombres(FTrabajoId, TArray<string>.Create('p1', 'P2', 'NoExiste', 'p1'), LNoEncontradas);
  Assert.AreEqual(2, Integer(Length(LIds)), 'p1 y P2, sin repetir p1');
  Assert.AreEqual(1, Integer(Length(LNoEncontradas)));
  Assert.AreEqual('NoExiste', LNoEncontradas[0]);
end;

procedure TTestsSumaUnidades.UnidadesConLosMismosUsosSeAgrupan;
var
  LGrupos: TArray<TGrupoMismosUsos>;
  LGrupo: TGrupoMismosUsos;
  LEncontrado: Boolean;
  LNombres: string;
begin
  LGrupos := TMismosUsos.Buscar(FTrabajoId, 1, 20);
  LEncontrado := False;
  for LGrupo in LGrupos do
  begin
    LNombres := string.Join(',', LGrupo.Unidades);
    if ContainsText(LNombres, 'Q1') then
    begin
      LEncontrado := True;
      Assert.AreEqual(2, Integer(Length(LGrupo.Unidades)), 'Q1 y Q2, sin Q3 ni Q0: ' + LNombres);
      Assert.IsTrue(ContainsText(LNombres, 'Q2'), LNombres);
    end;
  end;
  Assert.IsTrue(LEncontrado, 'Q1 y Q2 usan lo mismo');
end;

procedure TTestsSumaUnidades.FusionaSinChoquesYDejaLasOriginales;
var
  LRuta, LMensaje, LTexto: string;
begin
  Assert.IsTrue(TFusionUnidades.Fusionar(FTrabajoId, TArray<Integer>.Create(IdDe('Q1.pas'), IdDe('Q2.pas')),
    'FusionTest', LRuta, LMensaje), LMensaje);
  Assert.IsTrue(TFile.Exists(LRuta), 'se crea el fichero nuevo');
  LTexto := TFile.ReadAllText(LRuta, TEncoding.UTF8);
  Assert.IsTrue(ContainsText(LTexto, 'unit FusionTest;'), 'cabecera con el nombre nuevo');
  Assert.IsTrue(ContainsText(LTexto, 'C1, C2;'), 'los usos de Q1 y Q2 se unen, sin repetir');
  Assert.IsTrue(TFile.Exists(Ruta('src\Q1.pas')), 'la original Q1 no se toca');
  Assert.IsTrue(TFile.Exists(Ruta('src\Q2.pas')), 'la original Q2 no se toca');
end;

procedure TTestsSumaUnidades.NoFusionaConNombreUsadoNombreMalOChoques;
var
  LRuta, LMensaje: string;
begin
  Assert.IsFalse(TFusionUnidades.Fusionar(FTrabajoId, TArray<Integer>.Create(IdDe('Q1.pas'), IdDe('Q2.pas')),
    'P1', LRuta, LMensaje), 'P1 ya es una unidad');
  Assert.IsTrue(ContainsText(LMensaje, 'Ya hay una unidad'), LMensaje);
  Assert.IsFalse(TFusionUnidades.Fusionar(FTrabajoId, TArray<Integer>.Create(IdDe('Q1.pas'), IdDe('Q2.pas')),
    'Mal nombre', LRuta, LMensaje), 'nombre con espacio');
  Assert.IsTrue(ContainsText(LMensaje, 'no vale'), LMensaje);
  Assert.IsFalse(TFusionUnidades.Fusionar(FTrabajoId, TArray<Integer>.Create(IdDe('C1.pas'), IdDe('C2.pas')),
    'FusionColision', LRuta, LMensaje), 'C1 y C2 chocan');
  Assert.IsTrue(ContainsText(LMensaje, 'problema'), LMensaje);
  Assert.AreEqual('', LRuta, 'no se crea ningún fichero');
end;

initialization
  TDUnitX.RegisterTestFixture(TTestsSumaUnidades);

end.
